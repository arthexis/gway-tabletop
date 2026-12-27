"""Editor observation and a local, expiring owner workflow. No remote script payload."""
import argparse
import json
import os
from pathlib import Path
import secrets
import socket
import stat
import subprocess
import sys
import time

import bridge
import tabletop as editor

FIELDS = {
    "editor_probe": (),
    "save_prepare": ("ticket", "request_id"),
    "save_verify": ("ticket",),
    "reload_preview": ("ticket", "copy_id"),
    "reload_request": ("ticket", "copy_id", "request_id"),
}
WRITES = {"save_prepare", "reload_request"}
DURATION = 240
RELOAD_WAIT = 30
UTILITY_REV = "04a05be8b68489c2953cc7dddb69cda8cac73638"


def probe():
    try:
        with editor.listen() as server:
            editor.quiet(server)
            with socket.create_connection((bridge.HOST, bridge.GAME_PORT), timeout=1) as client:
                client.sendall(b'{"messageID":0}')
            packet = editor.receive(server, 3, allow_print=False)
            rows = packet.get("scriptStates")
            if (packet["messageID"] != 1 or not isinstance(rows, list)
                    or not all(isinstance(row, dict) and isinstance(row.get("guid"), str)
                               and isinstance(row.get("script",""), str)
                               and isinstance(row.get("ui",""), str) for row in rows)):
                return {"error":"unexpected_callback"}
            return {"result":{"editor":"responded", "lua":"unknown"}}
    except ConnectionRefusedError:
        return {"error":"editor_offline"}
    except (OSError, editor.Stop):
        return {"error":"editor_unavailable"}


def folder(number):
    if os.name != "nt":
        return Path.home() if number == 28 else Path.home()/"Documents"
    # Remote launches with a stripped environment. Use Windows known folders.
    import ctypes
    buf = ctypes.create_unicode_buffer(260)
    if ctypes.windll.shell32.SHGetFolderPathW(None, number, None, 0, buf) != 0:
        raise ValueError("profile unavailable")
    return Path(buf.value)


def root():
    return folder(28)/"GWay Tabletop Approvals"


def secure(path, directory=False):
    info = path.lstat()
    if (not (stat.S_ISDIR if directory else stat.S_ISREG)(info.st_mode)
            or getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT
            or (not directory and info.st_nlink != 1)
            or (os.name != "nt" and (info.st_uid != os.getuid() or info.st_mode & 0o077))):
        raise ValueError("unsafe approval storage")


def record(path, value):
    # An interrupted/partial record fails closed. Never replace or resubmit a claim.
    fd = os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
    with os.fdopen(fd, "w", encoding="ascii") as out:
        json.dump(value, out)
        out.flush()
        os.fsync(out.fileno())


def read(path):
    secure(path)
    if path.stat().st_size > 1024:
        raise ValueError("invalid record")
    return json.loads(path.read_bytes())


def phase(d):
    for label in ("outcome_unknown", "reload_observed", "cancelled", "mismatch",
                  "reload_sent", "reload_request", "verified", "save_prepare"):
        if (d/label).exists():
            if label == "reload_observed":
                try:
                    if read(d/label) is not True:
                        return "outcome_unknown"
                except (ValueError, OSError):
                    return "outcome_unknown"
            return label
    return "armed"


def operation(name, args):
    if (name not in FIELDS or set(args) != set(FIELDS[name])
            or not all(bridge.valid("request_id", v) for v in args.values())):
        return {"error":"invalid_arguments"}
    if name == "editor_probe":
        return probe()
    try:
        base = root()
        secure(base, True)
        d = base/args["ticket"]
        secure(d, True)
        meta = read(d/"owner")
        current = phase(d)
        expired = not 0 <= time.time()-meta["created"] < DURATION
        if name == "save_verify":
            if current == "reload_sent":
                current = "outcome_unknown"
            if expired and current in ("armed","save_prepare","reload_request"):
                current = "expired"
            result = {"state":current}
            if (d/"verified").exists():
                copy = read(d/"verified")
                if not bridge.valid("request_id", copy):
                    raise ValueError("invalid receipt")
                result["copy_id"] = copy
            return {"result":result}
        if expired:
            return {"error":"expired"}
        if name.startswith("reload_"):
            if (not meta["reload"] or (d/"blocked").exists() or not (d/"verified").exists()
                    or args["copy_id"] != read(d/"verified")):
                return {"error":"forbidden"}
            if name == "reload_preview":
                return {"result":{"eligible":current=="verified", "local_confirmation":True,
                                  "discards_unsaved":True}}
        path = d/name
        expected = "armed" if name=="save_prepare" else "verified"
        if not path.exists():
            if current != expected:
                return {"error":"not_ready"}
            if name=="reload_request" and read(d/"save_prepare")==args["request_id"]:
                return {"error":"request_conflict"}
            try:
                record(path,args["request_id"])
            except FileExistsError:
                pass
        if read(path) != args["request_id"]:
            return {"error":"request_conflict"}
        return {"request_id":args["request_id"],"result":{"requested":True,"check":"save_verify"}}
    except (OSError, ValueError, KeyError, TypeError, RecursionError):
        return {"error":"ticket_unavailable"}


def reviewed(script):
    normalized = script.replace("\r\n","\n")
    if editor.digest(normalized.encode()) in {item[2] for item in editor.TARGETS.values()}:
        return True
    blob = subprocess.run(["git","--no-replace-objects","cat-file","blob",
                           UTILITY_REV+":lua/Utility.lua"], cwd=editor.ROOT, timeout=5,
                          env={**os.environ,"GIT_NO_LAZY_FETCH":"1",
                               "GIT_TERMINAL_PROMPT":"0"}, capture_output=True)
    return blob.returncode == 0 and normalized.encode() == blob.stdout


def check_session():
    if os.name == "nt":
        from native_entry import session_state
        editor.require(session_state()=="unlocked", "No unlocked interactive session.")


def wait_for(d, name, deadline):
    while time.monotonic() < deadline:
        check_session()
        if (d/name).exists():
            editor.require(bridge.valid("request_id",read(d/name)), "Invalid request.")
            return
        time.sleep(.25)
    raise editor.Stop("Approval expired.")


def check_slot(path):
    info = path.lstat()
    editor.require(stat.S_ISREG(info.st_mode) and info.st_nlink == 1
                   and info.st_size <= 128*1024*1024
                   and not getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT
                   and path.resolve(strict=True)==path, "Expected a new regular local copy.")


def verify(path, title, baseline):
    check_slot(path)
    first = editor.saved(path)
    time.sleep(.3)
    check_slot(path)
    editor.require(first == editor.saved(path) and first[0]==title,
                   "Wrong title or unstable copy.")
    expected = first[2]
    if expected != baseline:
        # TTS can omit one terminal LF and inert Global comments in its editor projection.
        script, ui = expected["-1"]
        live, xml = baseline["-1"]
        compatible = ((script == live or (script == live+"\n" and reviewed(script)))
                      and (ui == xml or (not xml and editor.inert_ui(ui))))
        editor.require(compatible and {**baseline,"-1":(script,ui)} == expected,
                       "Save and editor scripts/XML differ.")
    return first


def eligible_copy(path, latest):
    script, ui = latest[2]["-1"]
    if len(latest[2]) != 1 or not editor.inert_ui(ui) or not reviewed(script):
        return False
    raw = path.read_bytes()
    editor.require(editor.digest(raw)==latest[1], "Copy changed.")
    data = editor.decode(raw)
    # ObjectStates alone misses nested decks, alternate states and containers.
    stack = [v for k,v in data.items() if k not in ("LuaScript","XmlUI")]
    while stack:
        item = stack.pop()
        if isinstance(item, list):
            stack.extend(item)
        elif isinstance(item, dict):
            for key, value in item.items():
                if key.casefold() in ("luascript","xmlui") and value:
                    return False
                stack.append(value)
    return True


def host(path, allow_reload, announce=print, confirm=input):
    check_session()
    editor.require(not os.path.lexists(path), "Slot occupied.")
    base = root()
    base.mkdir(mode=0o700,exist_ok=True)
    secure(base, True)
    if os.name=="nt":
        from install_provider import private_acl
        private_acl(base)
    ticket = secrets.token_hex(16)
    title = "GWay Copy "+secrets.token_hex(6)
    d = base/ticket
    d.mkdir(mode=0o700)
    deadline = time.monotonic()+DURATION
    with editor.listen() as server:
        baseline = editor.states(editor.exchange(server))
        record(d/"owner", {"created":time.time(),"reload":allow_reload})
        try:
            announce("Ticket",ticket,flush=True)
            wait_for(d,"save_prepare",deadline)
            editor.require(not os.path.lexists(path) and editor.states(editor.exchange(server))==baseline,
                           "Occupied slot or editor changed.")
            editor.quiet(server)
            announce("Save a NEW copy in TTS now. Stop play. Use exactly",title,flush=True)
            frame = editor.receive(server,max(.01,deadline-time.monotonic()),allow_print=False)
            editor.require(frame["messageID"]==6, "Expected one native save notification.")
            check_session()
            latest = verify(path,title,baseline)
            editor.require(editor.states(editor.exchange(server))==baseline and
                           time.monotonic()<deadline, "Changed editor or expired.")
            eligible = allow_reload and eligible_copy(path, latest)
            if allow_reload and not eligible:
                record(d/"blocked",True)
            record(d/"verified",secrets.token_hex(16))
            announce("Copy verified.",flush=True)
            if not eligible:
                return
            wait_for(d,"reload_request",deadline)
            announce("Reload discards unsaved changes. Verify active copy, no edits and no other editor.",
                     path,title,latest[1],flush=True)
            phrase = "RELOAD "+title
            if confirm("Type "+phrase+" to proceed: ") != phrase:
                record(d/"cancelled",True)
                return
            check_session()
            editor.require(time.monotonic()<deadline, "Approval expired.")
            check_slot(path)
            raw = path.read_bytes()
            editor.require(editor.digest(raw)==latest[1], "Copy changed.")
            fd = os.open(d/"backup.json", os.O_WRONLY | os.O_EXCL | os.O_CREAT, 0o600)
            with os.fdopen(fd, "wb") as backup:
                backup.write(raw)
                backup.flush()
                os.fsync(backup.fileno())
            editor.require(verify(path,title,baseline)==latest
                           and editor.states(editor.exchange(server))==baseline
                           and time.monotonic()<deadline, "Changed or expired.")
            check_session()
            editor.quiet(server)
            # The editor round trip may have blocked while a writer replaced the slot.
            check_slot(path)
            editor.require(editor.saved(path)==latest, "Copy changed during editor readback.")
            check_session()
            editor.require(time.monotonic()<deadline, "Approval expired.")
            record(d/"reload_sent",True)
            # No script replacement. TTS reloads the current save, not a path.
            with socket.create_connection((bridge.HOST,bridge.GAME_PORT),timeout=2) as client:
                client.sendall(b'{"messageID":1,"scriptStates":[]}')
            callback = editor.receive(server,RELOAD_WAIT)
            editor.require(callback["messageID"]==1 and editor.states(callback.get("scriptStates"))==baseline
                           and editor.states(editor.exchange(server))==baseline, "Reload uncertain.")
            editor.quiet(server,.5)
            check_session()
            check_slot(path)
            editor.require(editor.saved(path)==latest, "Copy changed after reload.")
            record(d/"reload_observed",True)
            announce("Reload callback and editor readback matched. Verify the table locally.")
        except (Exception,KeyboardInterrupt):
            sent = (d/"reload_sent").exists()
            record(d/"outcome_unknown" if sent else d/"mismatch",True)
            if sent:
                raise editor.Stop("Outcome unknown. Inspect locally. Never replay.") from None
            raise


def main():
    parser = argparse.ArgumentParser(allow_abbrev=False)
    parser.add_argument("--slot",required=True,type=int)
    parser.add_argument("--allow-reload",action="store_true")
    args = parser.parse_args()
    if not sys.stdin.isatty() or not 1 <= args.slot <= 999999:
        parser.error("Use a local interactive terminal and unused slot number.")
    try:
        parent = folder(5)/"My Games"/"Tabletop Simulator"/"Saves"
        editor.require(parent.resolve(strict=True)==parent and not str(parent).startswith("\\\\"),
                       "Expected the local Documents TTS Saves directory.")
        path = parent/f"TS_Save_{args.slot}.json"
        editor.require(not list(parent.glob(path.stem+".*")), "Slot occupied.")
        print("Local copy only. Never overwrite an existing save.",path)
        host(path,args.allow_reload)
    except (editor.Stop,OSError,ValueError,subprocess.SubprocessError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
