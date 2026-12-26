"""Exercise the actual CLI, local backup and both TCP directions without TTS."""
import contextlib
import io
import json
import os
from pathlib import Path
import socket
import sys
import tempfile
import threading
import unittest
from unittest.mock import patch

import tabletop as app


class Update(unittest.TestCase):
    def setUp(self):
        self.ctx = contextlib.ExitStack()
        self.addCleanup(self.ctx.close)
        self.home = Path(self.ctx.enter_context(tempfile.TemporaryDirectory()))
        self.ctx.enter_context(patch.object(Path, "home", return_value=self.home))
        self.path = self.home / "TS_Save_1.json"
        self.table = dict(SaveName="Mesa de prueba", LuaScript="old", XmlUI="<UI/>",
                          ObjectStates=[dict(GUID="ab1234", LuaScript="object", XmlUI="<Panel/>")])
        self.path.write_text(json.dumps(self.table), encoding="utf8")
        self.live = [dict(name="Global", guid="-1", script="old", ui="<UI/>"),
                     dict(name="Figurine", guid="ab1234", script="object", ui="<Panel/>")]
        self.ctx.enter_context(patch.dict(app.SOURCES, {app.digest(b"old"): "poker"}))
        self.ctx.enter_context(patch.dict(app.TARGETS, {"tomo": ("a"*40, "lua/Tomo.lua", app.digest(b"new"))}))
        self.git = self.ctx.enter_context(patch.object(app.subprocess, "run"))
        self.git.return_value.returncode = 0
        self.git.return_value.stdout = b"new"
        self.ctx.enter_context(patch.object(sys, "stdin", new=io.StringIO()))
        sys.stdin.isatty = lambda: True
        self.ctx.enter_context(patch("builtins.input", side_effect=lambda q: self.answer(q)))
        self.ctx.enter_context(patch.object(app.bridge, "REPLY_PORT", 0))
        self.game = self.ctx.enter_context(socket.socket())
        self.game.bind((app.bridge.HOST, 0))
        self.game.listen()
        self.ctx.enter_context(patch.object(app.bridge, "GAME_PORT", self.game.getsockname()[1]))
        self.calls = []
        self.mode = "normal"
        self.reply = None
        self.events = []
        listen = app.listen

        def setup():
            server = listen()
            self.reply = server.getsockname()
            return server
        self.ctx.enter_context(patch.object(app, "listen", setup))
        self.ctx.enter_context(patch.object(app, "print", self.output, create=True))
        self.thread = threading.Thread(target=self.serve, daemon=True)
        self.thread.start()
        self.addCleanup(self.stop)

    def stop(self):
        with socket.create_connection(self.game.getsockname(), timeout=2):
            pass
        self.thread.join(3)
        self.assertFalse(self.thread.is_alive())

    def callback(self, obj):
        with socket.create_connection(self.reply, timeout=2) as sock:
            sock.sendall(json.dumps(obj).encode())

    def serve(self):
        while True:
            sock, _ = self.game.accept()
            with sock, sock.makefile("rb") as f:
                data = f.read()
            if not data:
                return
            packet = json.loads(data)
            self.calls.append(packet)
            if packet["messageID"] == 1:
                self.live[0] = packet["scriptStates"][0]
                if self.mode == "terminal":
                    self.live[0]["script"] = self.live[0]["script"].removesuffix("\n")
                if self.mode == "lua":
                    self.callback(dict(messageID=3, error="private diagnostic"))
                    continue
                if self.mode == "wrong":
                    self.live[0]["script"] = "unexpected"
            if self.mode == "readback" and len(self.calls) == 5:
                self.live[1]["ui"] = "changed"
            self.callback(dict(messageID=1, scriptStates=self.live))

    def output(self, *args, **kwargs):
        self.events.append(args[0])
        if "NOW" in args[0]:
            if self.mode != "wrong save":
                stamp = self.path.stat().st_mtime_ns + 2_000_000_000
                os.utime(self.path, ns=(stamp, stamp))
            self.callback(dict(messageID=6))

    def answer(self, q):
        if self.mode == "cancel":
            return ""
        if self.mode == "edit":
            self.live[0]["ui"] = "<Changed/>"
        if self.mode == "switch":
            self.callback(dict(messageID=1, scriptStates=self.live))
        return q.split("Type ")[1].split(" to reload")[0]

    def cli(self, *flags):
        app.main(["update-global", "--save", str(self.path), "--to", "tomo", *flags])

    def rejects(self, mode, sends=0):
        self.mode = mode
        err = io.StringIO()
        with contextlib.redirect_stderr(err), self.assertRaises(SystemExit):
            self.cli("--apply")
        self.assertNotIn("private diagnostic", err.getvalue())
        self.assertEqual(sum(p["messageID"] == 1 for p in self.calls), sends)
        self.assertTrue(all(p["messageID"] in (0, 1) for p in self.calls))
        self.assertNotIn("Verified Global SHA-256", self.events)

    def test_default_is_read_only(self):
        self.cli()
        self.assertEqual(self.calls, [{"messageID": 0}])
        self.assertFalse((self.home / ".gway-tabletop").exists())

    def test_cli_round_trip(self):
        original = json.loads(json.dumps(self.live))
        self.cli("--apply")
        self.assertEqual([p["messageID"] for p in self.calls], [0, 0, 0, 1, 0])
        self.assertEqual(self.calls[3]["scriptStates"],
                         [dict(name="Global", guid="-1", script="new", ui="<UI/>")])
        backup, = self.home.glob(".gway-tabletop/backups/*.json")
        self.assertEqual(json.loads(backup.read_text(encoding="utf8"))["scriptStates"], original)
        self.assertIn("Verified Global SHA-256", self.events)

    def final_lf(self):
        self.table["LuaScript"] = "old\n"
        self.path.write_text(json.dumps(self.table), encoding="utf8")
        self.ctx.enter_context(patch.dict(app.SOURCES, {
            app.digest(b"old\n"): "poker", app.digest(b"new\n"): "tomo"}))
        self.git.return_value.stdout = b"new\n"
        app.TARGETS["tomo"] = ("a"*40, "lua/Tomo.lua", app.digest(b"new\n"))

    def test_terminal_lf_round_trip(self):
        self.final_lf()
        self.mode = "terminal"
        self.cli("--dry-run")
        self.assertEqual(self.calls, [{"messageID": 0}])
        self.cli("--apply")
        self.assertEqual(self.calls[4]["scriptStates"][0]["ui"], "<UI/>")
        self.assertIn("Verified Global SHA-256", self.events)

    def test_terminal_lf_never_masks_xml(self):
        self.final_lf()
        for present in (True, False):
            if present:
                self.live[0]["ui"] = ""
            else:
                del self.live[0]["ui"]
            err = io.StringIO()
            with contextlib.redirect_stderr(err), self.assertRaises(SystemExit):
                self.cli("--apply")
            self.assertIn("editor ui " + ("empty" if present else "absent"), err.getvalue())
            self.assertNotIn("<UI/>", err.getvalue())
        self.assertEqual(self.calls, [{"messageID": 0}]*2)

    def test_reject_other_whitespace_or_object_change(self):
        self.final_lf()
        for value in ("old ", "old\n\n", "old\r", "ol"):
            self.live[0]["script"] = value
            self.rejects("normal")
        self.live[0]["script"] = "old"
        self.live[1]["script"] += "\n"
        self.rejects("normal")

    def test_wrong_pin(self):
        self.git.return_value.stdout = b"arbitrary"
        self.rejects("pin")
        self.assertFalse(self.calls)

    def test_customized_global(self):
        self.table["LuaScript"] = self.live[0]["script"] = "local customization"
        self.path.write_text(json.dumps(self.table), encoding="utf8")
        self.rejects("custom")

    def test_busy_editor(self):
        with socket.socket() as other:
            other.bind((app.bridge.HOST, 0))
            other.listen()
            with patch.object(app.bridge, "REPLY_PORT", other.getsockname()[1]):
                self.rejects("busy")
        self.assertFalse(self.calls)

    def test_not_interactive(self):
        sys.stdin.isatty = lambda: False
        self.rejects("pipe")

    def test_backup_failure(self):
        with patch.object(app, "backup", side_effect=OSError("disk full")):
            self.rejects("disk full")

    def test_timeout(self):
        with app.listen() as listener, self.assertRaises(socket.timeout):
            app.receive(listener, 0.02)

    def test_active_hand(self):
        self.table["LuaScriptState"] = "playing"
        self.path.write_text(json.dumps(self.table), encoding="utf8")
        self.rejects("active")
        self.assertFalse(self.calls)

    def test_already_installed(self):
        self.table["LuaScript"] = self.live[0]["script"] = "new"
        self.path.write_text(json.dumps(self.table), encoding="utf8")
        with patch.dict(app.SOURCES, {app.digest(b"new"): "tomo"}):
            self.cli("--apply")
        self.assertEqual(self.calls, [{"messageID": 0}])

    def test_duplicate(self):
        self.live.append(self.live[0])
        self.rejects("duplicate")

    def test_pending_object_edit(self):
        self.live[1]["script"] = "unsaved"
        self.rejects("edit")

    def test_cancel(self):
        self.rejects("cancel")

    def test_changed_before_write(self):
        self.rejects("edit")

    def test_game_switch(self):
        self.rejects("switch")

    def test_wrong_save(self):
        with patch.object(app.time, "sleep"):
            self.rejects("wrong save")

    def test_lua_error(self):
        self.rejects("lua", 1)

    def test_bad_callback(self):
        self.rejects("wrong", 1)

    def test_bad_readback(self):
        self.rejects("readback", 1)


class ReleasePins(unittest.TestCase):
    def test_targets_match_reviewed_checkout(self):
        for mode, (_, path, expected) in app.TARGETS.items():
            with self.subTest(mode=mode):
                source = (app.ROOT / path).read_bytes().replace(b"\r\n", b"\n")
                self.assertEqual(app.digest(source), expected)
