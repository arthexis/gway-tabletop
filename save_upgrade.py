"""Offline copy-on-write upgrades for reviewed TTS Globals. Never contact a game."""
import argparse
import json
import os
import re
import stat
import subprocess
import tempfile
from decimal import Decimal
from pathlib import Path

import tabletop
from tabletop import ROOT, Stop, digest, require, unique

# Offline only. Never expand the editor or Remote reload allowlist.
LAB = ("57ac3af7c36ec95edc5ed76690201738168405de", "lua/Lab.lua",
       "7dddc275e8cae5e44acc90b9dc9362830d3aa9f1db6b3425579290a280f778b2")
PREVIOUS_LAB = "2603694c9bc440b5668b487b8701f946f93c9a3d1254fb96b55221d0a5eb1d5e"
TARGETS = {**tabletop.TARGETS, "lab": LAB}
SOURCES = {**tabletop.SOURCES, PREVIOUS_LAB: "lab", LAB[2]: "lab"}


def pinned(mode):
    return tabletop.pinned_source(*TARGETS[mode])



LIMIT = 128 * 1024 * 1024
HASH = re.compile("[0-9a-f]{64}")
BOM = b"\xef\xbb\xbf"


def read_file(path, limit=LIMIT):
    before = path.lstat()
    require(stat.S_ISREG(before.st_mode) and before.st_size <= limit,
            "Expected a bounded regular file.")
    with path.open("rb") as stream:
        data = stream.read(limit + 1)
        actual = os.fstat(stream.fileno())
    after = path.lstat()
    require(len(data) == before.st_size == actual.st_size == after.st_size
            and os.path.samestat(before, actual) and os.path.samestat(actual, after)
            and before.st_mtime_ns == after.st_mtime_ns, "File changed during read.")
    return data


def invalid_number(_):
    raise Stop("Invalid JSON number.")


def parse(text):
    try:
        return json.loads(text, object_pairs_hook=unique, parse_constant=invalid_number,
                          parse_float=Decimal)
    except (ValueError, RecursionError, ArithmeticError):
        raise Stop("Invalid JSON.") from None


def validate(table, *, keep_script=False):
    require(type(table) is dict and type(table.get("SaveName")) is str and table["SaveName"].strip()
            and type(table.get("ObjectStates")) is list and type(table.get("LuaScript", "")) is str
            and type(table.get("LuaScriptState", "")) is str and type(table.get("XmlUI", "")) is str,
            "Expected a named JSON table with Global Lua.")
    ids = set()

    def check(obj):
        require(type(obj) is dict and type(obj.get("GUID")) is str
                and re.fullmatch("[a-f0-9]{6}", obj["GUID"]) and obj["GUID"] not in ids,
                "Invalid or repeated object identity.")
        ids.add(obj["GUID"])
        for key in ("LuaScript", "LuaScriptState", "XmlUI"):
            require(type(obj.get(key, "")) is str, "Invalid object script field.")
        for key in ("ContainedObjects", "ChildObjects"):
            require(type(obj.get(key, [])) is list, "Invalid child list.")
            for item in obj.get(key, []):
                check(item)
        require(type(obj.get("States", {})) is dict, "Invalid object states.")
        for item in obj.get("States", {}).values():
            check(item)

    for obj in table["ObjectStates"]:
        check(obj)
    sha = digest(table.get("LuaScript", "").replace("\r\n", "\n").encode())
    if keep_script:
        return "preserved", sha
    mode = SOURCES.get(sha)
    require(mode in ("poker", "tomo", "lab") and mode in TARGETS, "Unknown or customized Global. Preserve the original.")
    state = table.get("LuaScriptState", "")
    if mode == "lab":
        if state:
            payload = parse(state)
            require(type(payload) is dict and set(payload) == {"version", "completed", "interrupted"}
                    and type(payload["version"]) is int and payload["version"] == 2
                    and type(payload["completed"]) is int and 0 <= payload["completed"] <= 1000000
                    and payload["interrupted"] is False,
                    "Interrupted or unsupported lab. Reconcile locally before migration.")
    elif mode == "poker":
        require(state in ("", "setup"), "Finish the hand and save a clean setup first.")
    elif state:
        payload = parse(state)
        require(type(payload) is dict and type(payload.get("version")) is int
                and payload["version"] == 1 and payload.get("groups") in ([], {}),
                "Unsupported state or active groups. Keep this save on its current version.")
        require(payload.get("well") in (None, {}, [], {"members": []}, {"members": {}})
                and all(payload.get(k) in (None, {}, []) for k in ("piles", "arms", "revealed")),
                "Active Tomo structures require dedicated migration.")
    return mode, sha


def matching_commit(mode, sha):
    """Identify a matching source in local history. Never infer a save's creation commit."""
    target, path, expected = TARGETS[mode]
    if sha == expected:
        return target

    def git(*args):
        result = subprocess.run(["git", "--no-replace-objects", *args], cwd=ROOT,
                                env={**os.environ, "GIT_NO_LAZY_FETCH": "1",
                                     "GIT_TERMINAL_PROMPT": "0"},
                                capture_output=True, timeout=5)
        return result.stdout if result.returncode == 0 else b""

    history = git("log", "-64", "--format=%H", target, "--", path)
    for commit in history.decode("ascii").splitlines():
        if re.fullmatch("[a-f0-9]{40}", commit) and digest(git("cat-file", "blob", commit+":"+path)) == sha:
            return commit
    return None


def rewrite(text, patches):
    """Replace only approved JSON string tokens, preserving even number spelling and whitespace."""
    decoder = json.JSONDecoder(parse_float=Decimal)
    spans = []
    whitespace = re.compile(r"[ \t\r\n]*")

    def skip(i):
        return whitespace.match(text, i).end()

    def visit(i, path):
        if path in patches:
            old, end = decoder.raw_decode(text, i)
            require(type(old) is str, "Invalid patch target.")
            spans.append((i, end, json.dumps(patches[path], ensure_ascii=True)))
            return end
        if text[i] not in "[{":
            return decoder.raw_decode(text, i)[1]
        mapping = text[i] == "{"
        i = skip(i + 1)
        index = 0
        while text[i] not in "]}":
            key = index
            if mapping:
                key, i = decoder.raw_decode(text, i)
                i = skip(skip(i) + 1)
            i = skip(visit(i, path + (key,)))
            index += 1
            if text[i] == ",":
                i = skip(i + 1)
        return i + 1

    visit(skip(0), ())
    require(len(spans) == len(patches), "Patch target missing.")
    chunks, cursor = [], 0
    for start, stop, token in spans:
        chunks.extend((text[cursor:start], token))
        cursor = stop
    return "".join(chunks) + text[cursor:]


def publish(path, data, guard):
    """Link a fully written sibling into an unused name. No clobbering fallback."""
    if os.path.lexists(path):
        require(read_file(path) == data, "Destination occupied. Select a different unused slot.")
        guard()
        return "already_verified"
    stream = tempfile.NamedTemporaryFile(dir=path.parent, prefix=".gway-", delete=False)
    staged = Path(stream.name)
    try:
        with stream:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        guard()
        require(read_file(staged) == data, "Staged bytes changed.")
        try:
            os.link(staged, path)
            require(read_file(path) == data, "Publication uncertain. Check the destination.")
            guard()
        except (OSError, Stop, KeyboardInterrupt):
            raise Stop("Publication uncertain. Inspect with --check before retrying.") from None
        return "created"
    finally:
        staged.unlink(missing_ok=True)


def transform_drift(left, right):
    """Supplement the strict diff with fixed labels. Never infer equivalence."""
    flags = set()
    missing = object()

    def inspect(a, b, scope, position=False):
        if a is missing and b is missing:
            return
        if type(a) is not dict or type(b) is not dict:
            flags.add(scope + "_unresolved")
            return
        for axis in "xyz":
            key = axis if position else "pos" + axis.upper()
            x, y = a.get(key, missing), b.get(key, missing)
            if x is missing and y is missing:
                continue
            if type(x) not in (int, Decimal) or type(y) not in (int, Decimal):
                flags.add(scope + "_unresolved")
            elif x != y:
                flags.add(scope + "_position_" + axis)

    def rows(table):
        hands = table.get("Hands", {})
        return hands.get("HandTransforms", []) if type(hands) is dict else None

    first, second = rows(left), rows(right)
    if type(first) is not list or type(second) is not list or len(first) != len(second):
        flags.add("hand_unresolved")
    else:
        for a, b in zip(first, second):
            if (type(a) is not dict or type(b) is not dict
                    or type(a.get("Color")) is not str or not a["Color"]
                    or a["Color"] != b.get("Color") or a.get("GUID", missing) != b.get("GUID", missing)):
                flags.add("hand_unresolved")
                continue
            inspect(a.get("Transform", missing), b.get("Transform", missing), "hand")
            inspect(a.get("Position", missing), b.get("Position", missing), "hand", position=True)

    # No guessing a seat from an object's name, tint, location or Hands boolean.
    objects = {obj["GUID"]: obj for obj in right["ObjectStates"]}
    if len(objects) != len(left["ObjectStates"]):
        flags.add("object_unresolved")
    for a in left["ObjectStates"]:
        b = objects.get(a["GUID"])
        if b is None:
            flags.add("object_unresolved")
        else:
            inspect(a.get("Transform", missing), b.get("Transform", missing), "object")
    return sorted(flags)


def compare_saves(source, output, *, geometry=False):
    """Read-only, conservative comparison. Never emit user keys, GUIDs or values."""
    require(source is not None and source.suffix.lower() == output.suffix.lower() == ".json",
            "Select two saved JSON files.")
    before, after = read_file(source), read_file(output)
    left, right = (parse(data.decode("utf-8-sig")) for data in (before, after))
    for table in (left, right):
        validate(table, keep_script=True)
    changes = set()
    categories = {"Hands": "hands", "Turns": "turns", "LuaScriptState": "script_state",
                  "LuaScript": "scripts", "XmlUI": "ui", "Transform": "poses",
                  "GUID": "identity", "DeckIDs": "decks", "CardID": "decks",
                  "CustomDeck": "deck_definitions", "CustomImage": "image_definitions",
                  "ContainedObjects": "containers", "ChildObjects": "children",
                  "States": "object_states", "ObjectStates": "objects"}

    def diff(a, b, category="other"):
        if type(a) is not type(b):
            changes.add(category)
        elif isinstance(a, dict):
            for key in a.keys() | b.keys():
                kind = categories.get(key, category)
                if key not in a or key not in b:
                    changes.add(kind)
                else:
                    diff(a[key], b[key], kind)
        elif isinstance(a, list):
            if len(a) != len(b):
                changes.add(category)
            for x, y in zip(a, b):
                diff(x, y, category)
        elif a != b:
            changes.add(category)

    diff(left, right)
    require(read_file(source) == before and read_file(output) == after,
            "Save changed during comparison.")
    result = dict(status="different" if changes else "equivalent",
                  byte_identical=before == after, changed=sorted(changes))
    if geometry:
        result["position_diagnostics"] = transform_drift(left, right)
    return result


def run(source, output, *, apply=None, check=False, rollback=None, assets=None,
        keep_script=False, compare=False, verify_plan=None, geometry=False):
    require(not geometry or compare, "Use --geometry only with --compare.")
    if verify_plan is not None:
        require(not (compare or check or apply is not None) and HASH.fullmatch(verify_plan),
                "Supply one original preview plan for verification only.")
    if compare:
        require(not any((apply is not None, check, rollback is not None, assets, keep_script)),
                "Compare takes only --save and --output.")
        return compare_saves(source, output, geometry=geometry)
    require(not (keep_script and rollback is not None), "Use rollback without upgrade flags.")
    require(output.suffix.lower() == ".json" and output.parent.is_dir()
            and not output.is_symlink(), "Choose a fresh JSON slot in an existing folder.")
    history = Path.home() / ".gway-tabletop" / "save-history"
    if rollback is not None:
        require(HASH.fullmatch(rollback) and source is None and assets is None, "Invalid rollback.")
        source = history / (rollback + ".bak")
    else:
        require(source is not None and source.suffix.lower() == ".json", "Select a JSON save.")
    require(source.resolve() != output.resolve(), "Use a separate destination.")
    if output.exists():
        require(not source.samefile(output), "Destination aliases the original.")
    raw = read_file(source)
    fingerprint = digest(raw)
    require(rollback is None or rollback == fingerprint, "Backup digest mismatch.")
    text = raw.decode("utf-8-sig")
    table = parse(text)
    preserve = keep_script or rollback is not None
    mode, current = validate(table, keep_script=preserve)
    revision, target_sha = None, current
    patches, resources = {}, {}
    if not preserve:
        revision, _, target_sha = TARGETS[mode]
        target = pinned(mode)
        require(digest(target.encode()) == target_sha and target.strip(), "Invalid pinned script.")
        if current != target_sha:
            patches[("LuaScript",)] = target
    if assets:
        from save_assets import replacements
        resources = replacements(table, assets, patches, read_file, parse)
    if patches:
        updated = rewrite(text, patches)
        for keys, new in patches.items():
            obj = table
            for key in keys[:-1]:
                obj = obj[key]
            obj[keys[-1]] = new
        require(parse(updated) == table and validate(table, keep_script=preserve) == (mode, target_sha),
                "Verification failed. No migration.")
        candidate = (BOM if raw.startswith(BOM) else b"") + updated.encode()
    else:
        candidate = raw
    require(len(candidate) <= LIMIT, "Updated save exceeds size limit.")
    token = digest(json.dumps([fingerprint, digest(candidate), revision, str(source.resolve()),
                               str(output.resolve()), rollback, keep_script,
                               sorted(resources.values())]).encode())

    def guard():
        require(read_file(source) == raw, "Source changed. Preview again.")
        for path, expected in resources.items():
            require(digest(read_file(path)) == expected, "Local image changed.")

    changes = []
    if ("LuaScript",) in patches:
        changes.append("Replace Global Lua with the reviewed same-game version.")
        if mode == "lab":
            changes.append("Preserve the lab count. Renew local permissions after loading.")
        if revision == "6291bd227c3b5aabd14b39cc79bf893581935950":
            changes.append("Poker bridge access resets on seat or connection changes.")
    if keep_script:
        changes.append("Preserve every script and serialized state without executing them.")
    if resources:
        changes.append("Use pinned local PNGs. Keep the original card IDs and layout.")
    if rollback:
        changes.append("Restore the complete original JSON into a new slot.")
    result = dict(mode=mode, changes=changes,
                  source_commit=None if preserve else matching_commit(mode, current), source_lua=current,
                  target_commit=revision, target_lua=target_sha, backup_id=fingerprint,
                  preserved="all_other_saved_fields", mode_change=False,
                  global_changed=("LuaScript",) in patches, image_references=len(patches)
                  - int(("LuaScript",) in patches), plan=token, reload="manual_load_copy")
    result["state_migration"] = "restore_exact_backup" if rollback else "preserve_serialized_state"
    result["planned_changes"] = sorted({"scripts" if path == ("LuaScript",) else
                                        "deck_definitions" if "CustomDeck" in path else
                                        "image_definitions" for path in patches})
    if verify_plan is not None:
        require(verify_plan == token, "Plan changed. Check the original inputs and checkout.")
        require(not history.is_symlink(), "Invalid backup directory.")
        backup = history / (fingerprint + ".bak")

        def inspect(path, expected):
            if not os.path.lexists(path):
                return "absent"
            return "verified" if read_file(path) == expected else "different"

        destination = inspect(output, candidate)
        recovery = inspect(backup, raw)
        guard()
        require(destination == inspect(output, candidate) and recovery == inspect(backup, raw),
                "Files changed during verification.")
        return dict(status="verified" if destination == recovery == "verified" else "unconfirmed",
                    destination=destination, backup=recovery)
    if check:
        guard()
        result["status"] = ("absent" if not os.path.lexists(output) else
                            "verified" if read_file(output) == candidate else "different")
    elif not patches and not preserve:
        result.update(status="already_current", reload="none")
    elif apply is None:
        guard()
        result["status"] = ("preview" if not os.path.lexists(output) else
                            "already_verified" if read_file(output) == candidate else "occupied")
    else:
        require(apply == token, "Plan changed. Preview again.")
        if rollback is None:
            history.mkdir(parents=True, mode=0o700, exist_ok=True)
            require(not history.is_symlink(), "Invalid backup directory.")
            publish(history / (fingerprint + ".bak"), raw, guard)
        result["status"] = publish(output, candidate, guard)
    return result


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    src = parser.add_mutually_exclusive_group(required=True)
    src.add_argument("--save", dest="source", type=Path)
    src.add_argument("--rollback", help="Recover an exact backup into a new slot")
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--assets", type=Path, help="Optional local image manifest")
    parser.add_argument("--keep-script", action="store_true",
                        help="Make a checkpoint or update images without changing any script")
    parser.add_argument("--geometry", action="store_true",
                        help="With --compare, flag position axes without coordinates or identities")
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--compare", action="store_true", help="Report only changed field categories")
    action.add_argument("--verify-plan", metavar="PLAN",
                        help="Read-only check of preview, destination and original backup")
    action.add_argument("--apply", metavar="PLAN")
    action.add_argument("--check", action="store_true")
    action.add_argument("--dry-run", action="store_true", help="Preview only (default)")
    args = vars(parser.parse_args(argv))
    args.pop("dry_run")
    try:
        result = run(**args)
    except Stop as exc:
        parser.exit(1, f"Stopped. {exc}\n")
    except (OSError, ValueError, RuntimeError, ArithmeticError, subprocess.TimeoutExpired, KeyboardInterrupt):
        parser.exit(1, "Stopped. Check the inputs and use --check before retrying.\n")
    print(json.dumps(result, indent=2))
    if result["status"] in ("absent", "different", "occupied", "unconfirmed"):
        raise SystemExit(2)


if __name__ == "__main__":
    main()
