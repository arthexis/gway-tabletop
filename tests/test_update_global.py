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
                if self.mode in ("omitted", "empty", "bad-ui", "late-ui"):
                    self.live[0] = self.live[0].copy()
                    self.live[0].pop("ui")
                    if self.mode == "empty":
                        self.live[0]["ui"] = ""
                    if self.mode == "bad-ui":
                        self.live[0]["ui"] = "<Button/>"
                if self.mode in ("terminal", "omitted", "empty", "bad-ui", "late-ui"):
                    self.live[0]["script"] = self.live[0]["script"].removesuffix("\n")
                if self.mode == "lua":
                    self.callback(dict(messageID=3, error="private diagnostic"))
                    continue
                if self.mode == "wrong":
                    self.live[0]["script"] = "unexpected"
            if self.mode == "late-ui" and len(self.calls) == 5:
                self.live[0]["ui"] = "<Button/>"
            if self.mode == "readback" and len(self.calls) == 5:
                self.live[1]["ui"] = "changed"
            self.callback(dict(messageID=1, scriptStates=self.live))

    def output(self, *args, **kwargs):
        self.events.append(args[0])
        if "NOW" in args[0]:
            if self.mode in ("title", "lf", "ui", "object", "same stamp"):
                data = dict(self.table)
                if self.mode == "title":
                    data["SaveName"] = "private title"
                elif self.mode == "lf":
                    data["LuaScript"] = "old"
                elif self.mode == "ui":
                    data["XmlUI"] = ""
                elif self.mode == "object":
                    data["ObjectStates"] = []
                else:
                    data["Date"] = "changed"
                old = self.path.stat().st_mtime_ns
                self.path.write_text(json.dumps(data), encoding="utf8")
                os.utime(self.path, ns=(old, old))
            if self.mode not in ("wrong save", "same stamp"):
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

    def omitted_ui(self, xml, empty=False):
        self.table["XmlUI"] = xml
        self.final_lf()
        self.live[0].pop("ui", None)
        if empty:
            self.live[0]["ui"] = ""

    def test_reported_editor_projection(self):
        xml = "<!--" + "x"*74 + "-->"
        self.assertEqual(len(xml), 81)
        self.omitted_ui(xml)
        self.mode = "omitted"
        self.cli("--dry-run")
        self.assertEqual(self.calls, [{"messageID": 0}])
        self.cli("--apply")
        self.assertEqual(self.calls[4]["scriptStates"][0]["ui"], xml)
        backup, = self.home.glob(".gway-tabletop/backups/*.json")
        data = json.loads(backup.read_text(encoding="utf8"))
        self.assertEqual(data["savedGlobal"], {"script": "old\n", "ui": xml})
        self.assertNotIn("ui", data["scriptStates"][0])
        self.assertIn("Verified Global SHA-256", self.events)

    def test_explicit_empty_preserves_multiple_comments(self):
        xml = " \t\r\n<!----><!-- ☆ - uno -->\n"
        self.omitted_ui(xml, empty=True)
        self.mode = "empty"
        self.cli("--apply")
        self.assertEqual(self.calls[3]["scriptStates"][0]["ui"], xml)
        self.assertIn("Verified Global SHA-256", self.events)
        self.assertTrue(app.inert_ui("\t\r\n "))

    def test_reject_non_comment_or_malformed_ui(self):
        for xml in ("<!--a--b-->", "<!--a--->", "<!--", "<!-->", "<!--<!--x-->",
                    "<!--\x01-->", "<!--\uffff-->", "\u00a0", "&#32;", "text",
                    "<!--ok--><Panel/>", "<![CDATA[ ]]>", "<?xml version='1.0'?>",
                    "<!DOCTYPE x>", "<?tool?>", "<!--ok-->x"):
            with self.subTest(xml=xml):
                self.omitted_ui(xml)
                self.rejects("normal")
        self.assertTrue(all(p["messageID"] == 0 for p in self.calls))

    def test_object_ui_is_always_exact(self):
        self.table["ObjectStates"][0]["XmlUI"] = "<!--note-->"
        self.live[1]["ui"] = ""
        self.omitted_ui("<!--note-->")
        self.rejects("normal")

    def test_reject_different_editor_comment(self):
        self.omitted_ui("<!--one-->")
        self.live[0]["ui"] = "<!--two-->"
        self.rejects("normal")

    def test_reject_ui_change_at_confirmation(self):
        self.omitted_ui("<!--note-->")
        self.rejects("edit")

    def test_reject_ui_change_in_callback(self):
        self.omitted_ui("<!--note-->")
        self.rejects("bad-ui", 1)

    def test_reject_ui_change_in_readback(self):
        self.omitted_ui("<!--note-->")
        self.rejects("late-ui", 1)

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

    def test_check_save_same_bytes_new_timestamp(self):
        self.omitted_ui("<!--keep-->")
        self.cli("--check-save")
        self.assertEqual(self.calls, [{"messageID": 0}]*2)
        self.assertFalse((self.home / ".gway-tabletop").exists())
        self.assertIn("Manual save verified. No backup, update or reload.", self.events)

    def test_delayed_write_after_callback(self):
        self.mode = "wrong save"
        stamp = self.path.stat().st_mtime_ns + 2_000_000_000
        waits = []
        def delayed(seconds):
            waits.append(seconds)
            if len(waits) == 45:
                os.utime(self.path, ns=(stamp, stamp))
        with patch.object(app.time, "sleep", delayed):
            self.cli("--check-save")
        self.assertGreater(len(waits), 45)
        self.assertEqual(self.calls, [{"messageID": 0}]*2)

    def test_specific_save_failures_never_reload(self):
        for mode, message in (("wrong save", "unchanged mtime (bytes same)"),
                              ("same stamp", "unchanged mtime (bytes changed)"),
                              ("title", "SaveName changed"), ("object", "GUID ab1234 removed"),
                              ("lf", "GUID -1 Lua lost final LF"),
                              ("ui", "GUID -1 XML lost comments/whitespace")):
            self.omitted_ui("<!--private text-->")
            self.mode = mode
            err = io.StringIO()
            with patch.object(app.time, "sleep"), contextlib.redirect_stderr(err), self.assertRaises(SystemExit):
                self.cli("--apply")
            self.assertIn(message, err.getvalue())
            self.assertNotIn("private", err.getvalue())
        self.assertTrue(all(p["messageID"] == 0 for p in self.calls))

    def test_wrong_save(self):
        with patch.object(app.time, "sleep"):
            self.rejects("wrong save")

    def test_lua_error(self):
        self.rejects("lua", 1)

    def test_bad_callback(self):
        self.rejects("wrong", 1)

    def test_bad_readback(self):
        self.rejects("readback", 1)


    def bind(self):
        self.table["ObjectStates"].append(dict(Name="Card", GUID="123abc"))
        self.path.write_text(json.dumps(self.table), encoding="utf8")
        self.ctx.enter_context(patch.dict(app.SOURCES, {app.digest(b"old"): "tomo",
                                                      app.digest(b"new"): "tomo"}))
        with patch("builtins.input", return_value="YES"):
            app.main(["bind-global", "--save", str(self.path), "--to", "tomo"])
        self.assertTrue(all(p["messageID"] == 0 for p in self.calls))
        self.calls.clear()

    def bound_reject(self, sends=0):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            app.main(["update-bound"])
        self.assertEqual(sum(p["messageID"] == 1 for p in self.calls), sends)

    def test_bound_cli_and_repeat(self):
        self.bind()
        with patch("builtins.input", side_effect=AssertionError("No repeated phrase")):
            app.main(["update-bound"])
        self.assertEqual([m["messageID"] for m in self.calls], [0, 0, 0, 1, 0])
        self.assertEqual(self.live[0]["ui"], "<UI/>")
        self.assertEqual(self.live[1]["script"], "object")
        self.assertEqual(len(list((app.binding_file().parent / "backups").glob("*.json"))), 1)
        raw = app.binding_file().read_text()
        self.assertNotIn("123abc", raw)
        self.assertNotIn("<Panel/>", raw)
        self.assertEqual(app.read_binding()["current"], app.digest(b"new"))
        self.table["LuaScript"] = "new"
        self.path.write_text(json.dumps(self.table), encoding="utf8")
        self.calls.clear()
        app.main(["update-bound"])
        self.assertEqual(self.calls, [{"messageID": 0}])

    def test_bound_wrong_slot_or_population(self):
        self.bind()
        for changes in (dict(SaveName="Other"), dict(LuaScript="new"),
                        dict(ObjectStates=[self.table["ObjectStates"][0], dict(Name="Card", GUID="abcdef")])):
            self.path.write_text(json.dumps(dict(self.table, **changes)), encoding="utf8")
            self.bound_reject()
        self.assertFalse(self.calls)

    def test_bound_changed_folder(self):
        self.bind()
        folder = self.home / "elsewhere"
        folder.mkdir()
        self.path.rename(folder / self.path.name)
        self.bound_reject()
        self.assertFalse(self.calls)

    def test_bound_pending_edits(self):
        self.bind()
        self.live[1]["script"] = "uncommitted"
        self.bound_reject()

    def test_bound_accidental_save(self):
        self.bind()
        self.mode = "wrong save"
        with patch.object(app.time, "sleep"):
            self.bound_reject()

    def test_bound_switched_at_save(self):
        self.bind()
        original = self.output

        def switch(*args, **kwargs):
            if "NOW" in args[0]:
                self.table["ObjectStates"][1]["GUID"] = "abcdef"
                self.path.write_text(json.dumps(self.table), encoding="utf8")
            original(*args, **kwargs)

        with patch.object(app, "print", switch):
            self.bound_reject()

    def test_bound_interrupted_reload_cannot_replay(self):
        self.bind()
        self.mode = "lua"
        self.bound_reject(1)
        self.assertEqual(json.loads(app.binding_file().read_text())["status"], "pending")
        self.calls.clear()
        self.bound_reject()
        self.assertFalse(self.calls)

    def test_bound_cancel_rebind(self):
        self.bind()
        previous = app.binding_file().read_bytes()
        with patch("builtins.input", return_value="NO"), contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            app.main(["bind-global", "--save", str(self.path), "--to", "tomo"])
        self.assertEqual(app.binding_file().read_bytes(), previous)
        self.assertTrue(all(p["messageID"] == 0 for p in self.calls))


class ReleasePins(unittest.TestCase):
    def test_targets_match_reviewed_checkout(self):
        for mode, (_, path, expected) in app.TARGETS.items():
            with self.subTest(mode=mode):
                source = (app.ROOT / path).read_bytes().replace(b"\r\n", b"\n")
                self.assertEqual(app.digest(source), expected)
