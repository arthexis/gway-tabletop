"""Local, interactive TTS Global updater. No remote control or Lua execution API."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import select
import socket
import subprocess
import sys
import tempfile
import time

import bridge

ROOT = Path(__file__).resolve().parent
LIMIT = 16 * 1024 * 1024
# Source-only pins. Updating a release requires review of this manifest.
TARGETS = {
    "poker": ("6291bd227c3b5aabd14b39cc79bf893581935950", "lua/Global.lua",
              "299f52c5555276e5d0d3293355fb7a9d93f453f8c21aa9c98f6f82238ffeba7a"),
    "tomo": ("33983c5ef4d50789b7d233d36ab99db8e0ad48fa", "lua/Tomo.lua",
             "4c60b611f39272aab8489aef02717d5d9959fae1d17e40e61c853c0586e71b2f"),
}
# Only known Poker sources can migrate to Tomo. Never discard a Tomo state.
SOURCES = {
    "22f6abb8c211e60034695b8db0eec0cd9a0330f0274a25cda21377f92af41aec": "poker",  # cc97a0f
    "f3197de40c24de1aea5c706112abfb9760b848df5c125f75b2cca0617ddc4bb7": "tomo",  # b2b92a7
    "c9f01f62fd0f90703f9c3738e306f03a48e464d1b14f314330bd2991d372ca11": "tomo",  # 1b4ee38
    "b9d5bd820cae0c0eacc17afec8d6ee00e512c7a59e2b59c47d5fa4b54c40bda5": "tomo",  # 29331a6
    "2f9f5bdc9fa1f844b5f1cbe1fd057cc636fa0d8d0fca5321cdf1e81222ab23ab": "tomo",  # f0b211c
    "5dddc9a52fead504699a21f17c944b0ce7df5c9a08e4f1b4b78562890a74724e": "tomo",  # 7ca6ada
    "8452faab18308b6cde41e3e826f3fd5c6354ccca9960ba1b0befe0fe46f36006": "tomo",  # 60db8b0
    "671d24e8a642e62c2a9a201f8ea3d212840742bb292385a6705c4b690583fb82": "tomo",  # 24b6b26
    "b57b8ea659245d360ee42760d4352f7bbbcfa2bc2840d4af7f15a0ea44c9adab": "tomo",  # f407546
    "9cab8a956c38bb2833b7ba3a616fe52bda08f1d20d3dc62f6e2ab0f8f0687124": "tomo",  # ccab539
    "f81d41b96d96113cdbcf4fe34b46d6e19bfe50d31302d0e261bd4c9b3a5b8ea6": "tomo",  # 6eeaa9c
    "5dd9988e6635ea1b827017c90cbfafdf7dfe09407988e6325fe0bd5a64b36f2f": "tomo",  # cb505cc
    "4fa96f945ee40add35a4428b89345261c02bd347a76ce16c551907e046fc1087": "poker",  # b592ac5
    "be7012f4113c78ec63259f11cd98b0d49866679005cd5e85bfff977d50938180": "tomo",  # d96b4d9
    "0696619e4979b7f43d9a14482bf5925eed22f3d3635be0b30091167083631a37": "tomo",  # c4a86e5
    "2eca5bc94a80f2ba512a2296f79ddf10568716139e752e6b93729e1609c8c83e": "poker",  # 2e964b5
    **{values[2]: mode for mode, values in TARGETS.items()},
}


class Stop(Exception):
    pass


def require(condition, reason):
    if not condition:
        raise Stop(reason)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def pinned(mode):
    return pinned_source(*TARGETS[mode])


def pinned_source(rev, path, expected):
    result = subprocess.run(
        ["git", "--no-replace-objects", "cat-file", "blob", f"{rev}:{path}"],
        cwd=ROOT, capture_output=True, timeout=10,
        env={**os.environ, "GIT_NO_LAZY_FETCH": "1", "GIT_TERMINAL_PROMPT": "0"})
    require(result.returncode == 0, f"Missing pinned Git object {rev}. See README.")
    require(digest(result.stdout) == expected, "Pinned Lua digest mismatch.")
    return result.stdout.decode("utf-8")


def unique(pairs):
    obj = dict(pairs)
    require(len(obj) == len(pairs), "Duplicate JSON key.")
    return obj


def decode(data):
    try:
        return json.loads(data.decode("utf-8-sig"), object_pairs_hook=unique)
    except (ValueError, RecursionError):
        raise Stop("Invalid JSON or encoding.") from None


def states(items):
    require(isinstance(items, list), "Missing scriptStates.")
    out = {}
    for item in items:
        require(isinstance(item, dict), "Bad script entry.")
        guid = item.get("guid")
        require(isinstance(guid, str) and re.fullmatch(r"-1|[0-9a-f]{6}", guid)
                and guid not in out, "Missing, invalid or duplicate GUID.")
        script, ui = item.get("script", ""), item.get("ui", "")
        require(isinstance(script, str) and isinstance(ui, str), "Invalid Lua or XML.")
        if guid == "-1":
            require(item.get("name") == "Global" and script, "Missing Global script.")
        out[guid] = (script, ui)
    require("-1" in out, "No Global in this table.")
    return out


def saved(path):
    before = path.stat()
    require(path.is_file() and path.suffix.lower() == ".json" and before.st_size <= 128*1024*1024,
            "Choose a local TTS JSON save up to 128 MiB.")
    raw = path.read_bytes()
    after = path.stat()
    require(before.st_mtime_ns == after.st_mtime_ns and len(raw) == before.st_size == after.st_size,
            "Save changed during read.")
    data = decode(raw)
    require(isinstance(data, dict) and isinstance(data.get("SaveName"), str)
            and data["SaveName"].strip() and isinstance(data.get("ObjectStates"), list),
            "Expected a named TTS table save.")
    require(data.get("LuaScriptState") not in ("playing", "interrupted"),
            "Finish the Poker hand and save before updating.")
    items = [dict(name="Global", guid="-1", script=data.get("LuaScript"), ui=data.get("XmlUI", ""))]
    for obj in data["ObjectStates"]:
        require(isinstance(obj, dict), "Invalid table object.")
        if obj.get("LuaScript") or obj.get("XmlUI"):
            items.append(dict(guid=obj.get("GUID"), script=obj.get("LuaScript", ""),
                              ui=obj.get("XmlUI", "")))
    return data["SaveName"], digest(raw), states(items), before.st_mtime_ns


def listen():
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        if hasattr(socket, "SO_EXCLUSIVEADDRUSE"):
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        sock.bind((bridge.HOST, bridge.REPLY_PORT))
        sock.listen(8)
        return sock
    except OSError:
        sock.close()
        raise Stop("Cannot reserve 39998. Close other editors and bridge clients.") from None


def receive(server, timeout, *, allow_print=True):
    deadline = time.monotonic() + timeout
    while True:
        server.settimeout(max(0.001, deadline - time.monotonic()))
        client, _ = server.accept()
        with client:
            buf = bytearray()
            while True:
                remaining = deadline - time.monotonic()
                require(remaining > 0, "TTS callback timeout.")
                client.settimeout(remaining)
                chunk = client.recv(65536)
                if not chunk:
                    break
                buf.extend(chunk)
                require(len(buf) <= LIMIT, "TTS callback too large.")
        frame = decode(buf)
        require(isinstance(frame, dict) and type(frame.get("messageID")) is int,
                "Invalid TTS callback.")
        mid = frame["messageID"]
        require(mid != 3, "TTS reported a Lua error. Check the in-game console.")
        if mid != 2 or not allow_print:  # Do not print potentially private in-game console messages.
            return frame
        require(time.monotonic() < deadline, "TTS callback timeout.")


def quiet(server, seconds=0):
    deadline = time.monotonic() + seconds
    for _ in range(100):
        if not select.select([server], [], [], max(0, deadline - time.monotonic()))[0]:
            return
        require(receive(server, 1, allow_print=False)["messageID"] == 2,
                "Unexpected editor traffic or table change.")
    raise Stop("Editor is busy.")


def exchange(server, replacement=None):
    quiet(server)
    packet = {"messageID": 0}
    if replacement is not None:
        packet = {"messageID": 1, "scriptStates": [replacement]}
    with socket.create_connection((bridge.HOST, bridge.GAME_PORT), timeout=5) as client:
        client.sendall(json.dumps(packet, ensure_ascii=False).encode("utf-8"))
    frame = receive(server, 30 if replacement else 8)
    require(frame["messageID"] == 1, "Unexpected response to editor request.")
    return frame.get("scriptStates")


def backup(name, fingerprint, items, mode, saved_global):
    folder = Path.home() / ".gway-tabletop" / "backups"
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    with tempfile.NamedTemporaryFile("w", dir=folder, prefix="global-", suffix=".json",
                                     encoding="utf-8", delete=False) as f:
        json.dump(dict(table=name, save_sha256=fingerprint, scriptStates=items,
                       savedGlobal=dict(script=saved_global[0], ui=saved_global[1]),
                       target=TARGETS[mode]), f, ensure_ascii=False)
        f.flush()
        os.fsync(f.fileno())
    print("Private script backup", f.name)


def inert_ui(xml):
    """Recognize only XML 1.0 S and Comment tokens. Never expand entities."""
    if re.search(r"[^\t\n\r\x20-\ud7ff\ue000-\ufffd\U00010000-\U0010ffff]", xml):
        return False
    pos = 0
    while pos < len(xml):
        if xml[pos] in " \t\r\n":
            pos += 1
            continue
        if not xml.startswith("<!--", pos):
            return False
        # The first double hyphen must close this comment. This also
        # rejects a nested opener, a trailing hyphen and a missing end.
        end = xml.find("--", pos + 4)
        if end < 0 or not xml.startswith("-->", end):
            return False
        pos = end + 3
    return True


def check_snapshot(items, expected, reason):
    """Check reviewed Global Lua and saved XML against the editor projection.

    The expected Global has already passed the source or target digest check.
    Return the raw snapshot so subsequent reads must match it exactly.
    """
    live = states(items)
    for guid in sorted(live.keys() | expected.keys()):
        if guid not in live or guid not in expected:
            side = "save" if guid in expected else "editor"
            raise Stop(f"{reason} GUID {guid} only in {side}.")
        for i, field in enumerate(("Lua", "XML")):
            a, b = expected[guid][i], live[guid][i]
            if a == b:
                continue
            if (guid == "-1" and i == 0 and a == b + "\n"
                    and digest(a.encode()) in SOURCES):
                print("Global Lua: editor omitted the reviewed final LF.")
                continue
            if guid == "-1" and i == 1 and not b and inert_ui(a):
                print("Global UI: editor omitted only XML whitespace/comments. Preserving saved XML.")
                continue
            kind = "content"
            if i == 1 and not b:
                obj = next(item for item in items if item["guid"] == guid)
                kind = "editor ui empty" if "ui" in obj else "editor ui absent"
            elif a.replace("\r\n", "\n") == b.replace("\r\n", "\n"):
                kind = "line endings"
            raise Stop(f"{reason} GUID {guid} {field} ({kind}), "
                       f"expected {digest(a.encode())[:12]}, editor {digest(b.encode())[:12]}.")
    return live


def confirmed_save(path, initial):
    """Message 6 alone cannot identify a slot. Require a stable changed mtime."""
    name, fingerprint, original, stamp = initial
    stable = False
    previous = None
    for _ in range(100):
        try:
            info = path.stat()
            current = (info.st_mtime_ns, info.st_size)
        except (FileNotFoundError, PermissionError):
            current = None  # replacement still in progress
        if current and current[0] != stamp and current == previous:
            stable = True
            break
        previous = current
        time.sleep(0.1)
    latest = saved(path)
    failures = []
    if latest[3] == stamp:
        same = latest[1] == fingerprint
        failures.append(f"unchanged mtime (bytes {'same' if same else 'changed'})")
    elif not stable or (latest[3], path.stat().st_size) != current:
        failures.append("unstable file")
    if latest[0] != name:
        failures.append("SaveName changed")
    # Compare the two JSON saves exactly. Editor omissions are not proof
    # that a change on disk is safe to discard.
    for guid in sorted(original.keys() | latest[2].keys()):
        if guid not in original or guid not in latest[2]:
            failures.append(f"GUID {guid} {'added' if guid in latest[2] else 'removed'}")
            break
        for field, a, b in zip(("Lua", "XML"), original[guid], latest[2][guid]):
            if a == b:
                continue
            kind = "content"
            if field == "Lua" and a == b + "\n":
                kind = "lost final LF"
            elif field == "XML" and not b and inert_ui(a):
                kind = "lost comments/whitespace"
            elif a.replace("\r\n", "\n") == b.replace("\r\n", "\n"):
                kind = "line endings"
            failures.append(f"GUID {guid} {field} {kind} {digest(a.encode())[:12]} -> {digest(b.encode())[:12]}")
        if len(failures) >= 4:
            break
    require(not failures, "Save event received. " + ", ".join(failures))
    return latest


def binding_file():
    return Path.home() / ".gway-tabletop" / "bound-save.json"


def read_binding():
    file = binding_file()
    require(not file.is_symlink() and file.is_file() and file.stat().st_size <= 32768,
            "No regular binding. Use bind-global first.")
    record = decode(file.read_bytes())
    require(isinstance(record, dict) and record.get("version") == 1
            and record.get("status") == "ready"
            and isinstance(record.get("path"), str) and Path(record["path"]).is_absolute()
            and isinstance(record.get("mode"), str) and record["mode"] in TARGETS,
            "Invalid or interrupted binding. Inspect TTS and explicitly bind again.")
    return record


def write_binding(record):
    file = binding_file()
    file.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    require(not file.is_symlink(), "Invalid binding path.")
    with tempfile.NamedTemporaryFile("w", dir=file.parent, encoding="utf8", delete=False) as f:
        json.dump(record, f, sort_keys=True)
        f.flush()
        os.fsync(f.fileno())
    try:
        os.replace(f.name, file)
    finally:
        Path(f.name).unlink(missing_ok=True)


def table_record(path, snapshot, mode, script):
    """Bind a slot and stable card population, independent of hands and stack order."""
    name, fingerprint, original, _ = snapshot
    raw = path.read_bytes()
    require(digest(raw) == fingerprint, "Save changed during identification.")
    data = decode(raw)
    cards = []
    pending = list(data["ObjectStates"])
    while pending:
        obj = pending.pop()
        require(isinstance(obj, dict), "Invalid object.")
        children = obj.get("ContainedObjects") or []
        require(isinstance(children, list), "Invalid container.")
        pending.extend(children)
        if obj.get("Name") in ("Card", "CardCustom"):
            guid = obj.get("GUID")
            require(isinstance(guid, str) and re.fullmatch("[0-9a-f]{6}", guid),
                    "Cannot verify this card population.")
            cards.append(guid)
    require(cards and len(set(cards)) == len(cards),
            "Binding requires distinct persistent card GUIDs. Use update-global instead.")
    # No card faces, positions, hand membership or individual GUIDs in the local record.
    fields = {**original, "-1": (script.replace("\r\n", "\n"), original["-1"][1])}
    signature = json.dumps([name, sorted(cards), fields], sort_keys=True).encode()
    return dict(version=1, path=str(path), mode=mode, status="ready",
                signature=digest(signature), current=digest(fields["-1"][0].encode()))


def update(args):
    binding = args.action == "bind-global"
    bound = args.action == "update-bound"
    if bound:
        record = read_binding()
        args.save, args.to = Path(record["path"]), record["mode"]
        args.apply = True
    target = pinned(args.to)
    revision, _, expected = TARGETS[args.to]
    require(not args.save.is_symlink(), "Choose a regular local save, not a symlink.")
    path = args.save.resolve(strict=True)
    name, fingerprint, original, stamp = saved(path)
    script, ui = original["-1"]
    current = digest(script.replace("\r\n", "\n").encode("utf-8"))
    print("Table", ascii(name), ascii(str(path)))
    print("Save SHA-256", fingerprint)
    print("Current Global SHA-256 (LF)", current)
    print("Target", args.to, revision, expected)
    require(current in SOURCES, "Unknown or customized Global. Nothing overwritten.")
    require(SOURCES[current] == "poker" or args.to == "tomo", "Cannot discard Tomo state.")
    if bound or binding:
        require(SOURCES[current] == args.to, "Use update-global for an explicit mode change.")
        initial = table_record(path, (name, fingerprint, original, stamp), args.to, script)
        if bound:
            require(record == initial, "Bound table, save or script changed. Inspect and bind again.")
    with listen() as server:
        items = exchange(server)
        baseline = check_snapshot(items, original, "Loaded scripts/XML differ from the selected save.")
        if current == expected and not binding:
            print("Already current. No reload.")
            return
        if not binding and not args.apply and not args.check_save:
            print("Dry run only. No backup, update or reload.")
            return
        require(sys.stdin.isatty(), "Manual save requires a local interactive terminal.")
        print("Save & Play discards unsaved changes. Close editors and stop play.")
        if bound or binding:
            quiet(server)
            require(saved(path) == (name, fingerprint, original, stamp), "Save changed before request.")
        print("Save the current table over the selected local copy NOW (120 s).", flush=True)
        require(receive(server, 120)["messageID"] == 6, "Expected a manual game save.")
        latest = confirmed_save(path, (name, fingerprint, original, stamp))
        items = exchange(server)
        require(states(items) == baseline, "Table changed during save.")
        if binding or bound:
            require(table_record(path, latest, args.to, script) == initial,
                    "Save identity changed during manual save.")
        if binding:
            require(input("Bind this local save and rulebook? Type YES: ") == "YES", "Cancelled.")
            require(states(exchange(server)) == baseline and saved(path) == latest, "Table changed.")
            write_binding(initial)
            print("Bound locally. No update or reload.")
            return
        if args.check_save:
            print("Manual save verified. No backup, update or reload.")
            return
        backup(name, latest[1], items, args.to, original["-1"])
        if bound:
            require(read_binding() == record, "Binding changed during update.")
            next_record = table_record(path, latest, args.to, target)
        else:
            phrase = f"SAVED CLEAN {latest[1][:12]} {expected[:12]}"
            print("Confirm the same table, no pending edits and permission for Save & Play.")
            require(input(f"Type {phrase} to reload: ") == phrase, "Cancelled.")
        require(saved(path) == latest and states(exchange(server)) == baseline,
                "Table or scripts changed during confirmation.")
        updated = {**original, "-1": (target, ui)}
        replacement = dict(name="Global", guid="-1", script=target, ui=ui)
        if bound:
            # Never retry an uncertain Save & Play automatically, even after a crash.
            write_binding(dict(record, status="pending"))
            require(saved(path) == latest, "Save changed. Inspect and rebind.")
        try:
            callback = check_snapshot(exchange(server, replacement), updated,
                                      "Reload callback did not match the reviewed scripts/XML.")
            require(states(exchange(server)) == callback, "Global readback mismatch.")
            quiet(server, 1)
        except (Stop, OSError, KeyboardInterrupt) as exc:
            raise Stop(f"Reload unverified. Inspect TTS before retrying. {exc}") from None
        if bound:
            write_binding(next_record)
        print("Verified Global SHA-256", expected)
        print("Save the updated table in TTS after checking it.")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("action", choices=["update-global", "bind-global", "update-bound"])
    parser.add_argument("--to", choices=TARGETS)
    parser.add_argument("--save", type=Path)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--dry-run", action="store_true")
    group.add_argument("--check-save", action="store_true", help="Observe a manual save without reloading")
    group.add_argument("--apply", action="store_true")
    try:
        args = parser.parse_args(argv)
        if args.action == "update-bound":
            if args.save or args.to:
                parser.error("update-bound takes no parameters")
        elif not args.save or not args.to:
            parser.error("--save and --to required")
        if args.action != "update-global" and (args.dry_run or args.check_save or args.apply):
            parser.error("Flags are only available with update-global")
        update(args)
    except (Stop, OSError, EOFError, KeyboardInterrupt, subprocess.TimeoutExpired) as exc:
        parser.exit(1, f"Stopped. {exc}\n")


if __name__ == "__main__":
    main()
