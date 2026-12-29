"""Synthetic saves only. No editor, game, TTS directory or network."""
import contextlib
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

import save_upgrade as app


class Upgrade(unittest.TestCase):
    def setUp(self):
        stack = self.enterContext(contextlib.ExitStack())
        self.root = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        stack.enter_context(patch.object(Path, "home", return_value=self.root))
        self.source = self.root / "TS_Save_1.json"
        self.dest = self.root / "TS_Save_2.json"
        self.raw = app.BOM + Path("tests/saved_table.json").read_bytes().replace(b"\r\n", b"\n")
        self.source.write_bytes(self.raw)
        old = app.digest(b"__REVIEWED_GLOBAL__")
        self.target = Path("lua/Global.lua").read_text(encoding="utf-8")
        stack.enter_context(patch.dict(app.SOURCES, {old: "poker"}))
        stack.enter_context(patch.object(app, "pinned", return_value=self.target))
        stack.enter_context(patch.object(app, "matching_commit", return_value=None))

    def run_copy(self, **args):
        return app.run(self.source, self.dest, **args)

    def test_preview_apply_check_and_rollback(self):
        view = self.run_copy()
        self.assertEqual(view["status"], "preview")
        self.assertEqual(list(self.root.iterdir()), [self.source])
        self.assertEqual(self.run_copy(check=True)["status"], "absent")
        self.assertEqual(self.run_copy(apply=view["plan"])["status"], "created")
        self.assertEqual(self.run_copy(apply=view["plan"])["status"], "already_verified")
        self.assertEqual(self.source.read_bytes(), self.raw)
        expected = self.raw.replace(b'"__REVIEWED_GLOBAL__"', json.dumps(self.target).encode(), 1)
        self.assertEqual(self.dest.read_bytes(), expected)
        self.assertEqual(self.run_copy(check=True)["status"], "verified")
        self.assertEqual(app.run(self.dest, self.root/"unused.json")["status"], "already_current")
        recovery = self.root / "TS_Save_3.json"
        self.source.write_bytes(b"overwritten later")
        back = app.run(None, recovery, rollback=view["backup_id"])
        app.run(None, recovery, rollback=view["backup_id"], apply=back["plan"])
        self.assertEqual(recovery.read_bytes(), self.raw)
        backup = next(self.root.rglob("*.bak"))
        backup.write_bytes(b"tampered")
        with self.assertRaises(app.Stop):
            app.run(None, recovery, rollback=view["backup_id"])

    def test_reject_invalid_json_and_scripts(self):
        for data in (self.raw + b"!", self.raw.replace(b'"setup"', b'"playing"'),
                     self.raw.replace(b'"setup"', b'"interrupted"'),
                     self.raw.replace(b'abc002', b'abc001'), self.raw.replace(b'abc004', b'bad'),
                     self.raw.replace(b'"SaveName":', b'"SaveName":"x","SaveName":'),
                     self.raw.replace(b'__REVIEWED_GLOBAL__', b'unknown'),
                     self.raw.replace(b'100,101', b'100,NaN')):
            self.source.write_bytes(data)
            with self.assertRaises(app.Stop):
                self.run_copy()
        self.source.write_bytes(self.raw)
        with patch.object(app, "pinned", return_value="unreviewed"), self.assertRaises(app.Stop):
            self.run_copy()
        self.assertFalse(self.dest.exists())

    def test_drift_and_clobber_refused(self):
        token = self.run_copy()["plan"]
        self.source.write_bytes(self.raw + b" ")
        with self.assertRaises(app.Stop):
            self.run_copy(apply=token)
        self.assertFalse(self.dest.exists())
        self.source.write_bytes(self.raw)
        self.dest.write_bytes(b"another game")
        self.assertEqual(self.run_copy(check=True)["status"], "different")
        with self.assertRaises(app.Stop):
            self.run_copy(apply=token)
        self.assertEqual(self.dest.read_bytes(), b"another game")
        with self.assertRaises(app.Stop):
            app.run(self.source, self.source)

    def test_uncertain_commit_reconciles_without_second_write(self):
        token = self.run_copy()["plan"]
        real_link = os.link

        def lost_reply(src, dst):
            real_link(src, dst)
            if dst == self.dest:
                raise OSError("private")

        with patch("os.link", side_effect=lost_reply) as link:
            with self.assertRaisesRegex(app.Stop, "uncertain"):
                self.run_copy(apply=token)
            self.assertEqual(self.run_copy(check=True)["status"], "verified")
            self.assertEqual(self.run_copy(apply=token)["status"], "already_verified")
            self.assertEqual(link.call_count, 2)

    def test_racing_writer(self):
        token = self.run_copy()["plan"]
        real_link = os.link

        def race(src, dst):
            if dst == self.dest:
                dst.write_bytes(b"racing writer")
            real_link(src, dst)

        with patch("os.link", side_effect=race), self.assertRaises(app.Stop):
            self.run_copy(apply=token)
        self.assertEqual(self.dest.read_bytes(), b"racing writer")
        self.assertEqual(self.source.read_bytes(), self.raw)

    def test_cli_receipts(self):
        out, err = io.StringIO(), io.StringIO()
        args = ["--save", str(self.source), "--output", str(self.dest)]
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            app.main(args)
            self.source.write_bytes(b"PRIVATE_SYNTHETIC_MARKER")
            with self.assertRaises(SystemExit):
                app.main(args)
        self.assertEqual(json.loads(out.getvalue())["status"], "preview")
        for secret in ("PRIVATE_", "abc002", "TS_Save_", "__REVIEWED_GLOBAL__", "old.png"):
            self.assertNotIn(secret, out.getvalue() + err.getvalue())

    def test_images_scoped_and_pinned(self):
        png, manifest = self.root/"new.png", self.root/"manifest.json"
        Image.new("RGB", (64, 32)).save(png)
        rule = dict(old="file:///old.png", file=png.name, sha256=app.digest(png.read_bytes()))
        manifest.write_text(json.dumps([rule]))
        view = self.run_copy(assets=manifest)
        self.assertEqual(view["image_references"], 3)
        self.run_copy(assets=manifest, apply=view["plan"])
        data = json.loads(self.dest.read_bytes())
        self.assertEqual(data["FutureField"]["ImageURL"], rule["old"])
        self.assertEqual(data["ObjectStates"][0]["CustomDeck"]["1"]["FaceURL"], png.resolve().as_uri())
        self.assertEqual(data["ObjectStates"][0]["DeckIDs"], [100, 101])
        self.assertEqual(data["ObjectStates"][-1]["CustomImage"]["ImageURL"], png.resolve().as_uri())
        for change in (dict(old="absent"), dict(file="../new.png"), dict(sha256="bad")):
            manifest.write_text(json.dumps([rule | change]))
            with self.assertRaises(app.Stop):
                self.run_copy(assets=manifest)

    def test_tomo_empty_state_and_guard(self):
        data = json.loads(self.raw)
        data["LuaScriptState"] = json.dumps(dict(version=1, groups=[], well=dict(members=[])))
        sha = app.digest(b"__REVIEWED_GLOBAL__")
        with patch.dict(app.SOURCES, {sha: "tomo"}):
            self.assertEqual(app.validate(data)[0], "tomo")
            for payload in (dict(version=2, groups=[]), dict(version=1, groups=[{}]),
                            dict(version=1, groups=[], well=dict(failed=True))):
                data["LuaScriptState"] = json.dumps(payload)
                with self.assertRaises(app.Stop):
                    app.validate(data)

    def test_staging_failure_preserves_original(self):
        view = self.run_copy()
        with patch("os.fsync", side_effect=OSError("interrupted")), self.assertRaises(OSError):
            self.run_copy(apply=view["plan"])
        self.assertFalse(self.dest.exists())
        self.assertEqual(self.source.read_bytes(), self.raw)
        self.assertFalse(list(self.root.rglob(".gway-*.*")))

    def test_tamper_after_preview(self):
        token = self.run_copy()["plan"]
        real_link = os.link

        def alter_after_backup(src, dst):
            real_link(src, dst)
            if dst.suffix == ".bak":
                self.source.write_bytes(self.raw + b" ")

        with patch("os.link", side_effect=alter_after_backup), self.assertRaises(app.Stop):
            self.run_copy(apply=token)
        self.assertFalse(self.dest.exists())
        self.assertEqual(next(self.root.rglob("*.bak")).read_bytes(), self.raw)

    def test_active_custom_checkpoint_and_rollback(self):
        data = json.loads(self.raw)
        data["LuaScript"] = "-- private custom script"
        data["LuaScriptState"] = '{"groups":[{"id":"private"}],"serial":7,"turn":"Blue"}'
        raw = json.dumps(data, indent=3).encode()
        self.source.write_bytes(raw)
        with self.assertRaises(app.Stop):
            self.run_copy()
        view = self.run_copy(keep_script=True)
        self.assertFalse(view["global_changed"])
        self.run_copy(keep_script=True, apply=view["plan"])
        self.assertEqual(self.dest.read_bytes(), raw)
        self.assertTrue(self.run_copy(compare=True)["byte_identical"])
        undo = self.root / "restored.json"
        back = app.run(None, undo, rollback=view["backup_id"])
        app.run(None, undo, rollback=view["backup_id"], apply=back["plan"])
        self.assertEqual(undo.read_bytes(), raw)
        app.pinned.assert_not_called()
        app.matching_commit.assert_not_called()

    def test_keep_script_changes_only_image_tokens(self):
        raw = self.raw.replace(b'"setup"', b'"playing"')
        self.source.write_bytes(raw)
        png, spec = self.root/"edition.png", self.root/"art.json"
        Image.new("RGB", (32, 16)).save(png)
        spec.write_text(json.dumps([dict(old="file:///old.png", file=png.name,
                                         sha256=app.digest(png.read_bytes()))]))
        args = dict(keep_script=True, assets=spec)
        preview = self.run_copy(**args)
        self.run_copy(**args, apply=preview["plan"])
        self.assertEqual(self.run_copy(**args, check=True)["status"], "verified")
        self.assertEqual(self.dest.read_bytes(),
                         raw.replace(b"file:///old.png", png.resolve().as_uri().encode(), 3))
        self.assertEqual(self.run_copy(compare=True)["changed"], ["deck_definitions", "image_definitions"])
        self.assertEqual(self.source.read_bytes(), raw)
        with self.assertRaises(app.Stop):
            self.run_copy(assets=spec)

    def test_detect_drift_without_values_or_private_keys(self):
        data = json.loads(self.raw)
        data["Hands"]["Enable"] = 1  # true and 1 are different JSON values
        data["Turns"]["TurnColor"] = "White"
        data["ObjectStates"][0]["DeckIDs"].reverse()
        data["ObjectStates"][0]["Transform"]["posX"] = 100
        data["ObjectStates"][0]["ContainedObjects"][1]["LuaScriptState"] = "private"
        data["PRIVATE_SYNTHETIC_MARKER"] = "abc002"
        self.dest.write_text(json.dumps(data))
        result = self.run_copy(compare=True)
        self.assertEqual(result, dict(status="different", byte_identical=False,
                                      changed=["decks", "hands", "other", "poses", "script_state", "turns"]))
        self.dest.write_bytes(self.raw + b" ")
        self.assertEqual(self.run_copy(compare=True),
                         dict(status="equivalent", byte_identical=False, changed=[]))
        with self.assertRaises(app.Stop):
            self.run_copy(compare=True, keep_script=True)
        with self.assertRaises(app.Stop):
            self.run_copy(compare=True, assets=self.dest)
        self.assertFalse(list(self.root.rglob("*.bak")))

    def test_plan_verification_requires_both_files(self):
        view = self.run_copy()
        self.assertEqual(view["planned_changes"], ["scripts"])
        self.assertEqual(view["state_migration"], "preserve_serialized_state")
        token = view["plan"]
        self.assertEqual(self.run_copy(verify_plan=token),
                         dict(status="unconfirmed", backup="absent", destination="absent"))
        self.assertEqual(list(self.root.iterdir()), [self.source])
        self.run_copy(apply=token)
        self.assertEqual(self.run_copy(verify_plan=token),
                         dict(status="verified", backup="verified", destination="verified"))
        backup = next(self.root.rglob("*.bak"))
        recovery = self.root / "TS_Save_3.json"
        restore = app.run(None, recovery, rollback=view["backup_id"])
        self.assertEqual(restore["state_migration"], "restore_exact_backup")
        app.run(None, recovery, rollback=view["backup_id"], apply=restore["plan"])
        self.assertEqual(app.run(None, recovery, rollback=view["backup_id"],
                                 verify_plan=restore["plan"])["status"], "verified")
        backup.write_bytes(b"changed")
        self.assertEqual(self.run_copy(check=True)["status"], "verified")
        self.assertEqual(self.run_copy(verify_plan=token),
                         dict(status="unconfirmed", backup="different", destination="verified"))
        self.assertEqual(backup.read_bytes(), b"changed")
        self.source.write_bytes(self.raw + b" ")
        with self.assertRaises(app.Stop):
            self.run_copy(verify_plan=token)

    def test_checkpoint_verification_cli_is_private_and_read_only(self):
        view = self.run_copy(keep_script=True)
        self.assertEqual(view["planned_changes"], [])
        args = ["--save", str(self.source), "--output", str(self.dest),
                "--keep-script", "--verify-plan", view["plan"]]
        self.run_copy(keep_script=True, apply=view["plan"])
        self.dest.write_bytes(b"private-marker")
        with contextlib.redirect_stdout(io.StringIO()) as out, self.assertRaises(SystemExit) as ex:
            app.main(args)
        self.assertEqual(ex.exception.code, 2)
        self.assertEqual(json.loads(out.getvalue()),
                         dict(status="unconfirmed", backup="verified", destination="different"))
        self.assertEqual(self.dest.read_bytes(), b"private-marker")
        for flags in (dict(check=True), dict(compare=True), dict(apply=view["plan"])):
            with self.assertRaises(app.Stop):
                self.run_copy(verify_plan=view["plan"], keep_script=True, **flags)
        with self.assertRaises(app.Stop):
            self.run_copy(verify_plan=view["plan"])

    def test_hand_round_trip_diagnostic(self):
        data = json.loads(self.raw)
        rows = data["Hands"]["HandTransforms"] = [
            {"GUID": f"aaa00{i}", "Color": f"synthetic{i}", "Transform": {"posY": 3.571}}
            for i in range(6)]
        self.source.write_text(json.dumps(data))
        view = self.run_copy()
        self.run_copy(apply=view["plan"])
        result = self.run_copy(compare=True, geometry=True)
        self.assertEqual(result["changed"], ["scripts"])
        self.assertEqual(result["position_diagnostics"], [])
        # Synthetic post-load drift, no raw physical save or player data.
        self.source.write_bytes(self.dest.read_bytes())
        data["LuaScript"] = self.target
        for row in rows:
            row["Transform"]["posY"] = 4.940
        self.dest.write_text(json.dumps(data))
        before = self.source.read_bytes(), self.dest.read_bytes()
        args = ["--save", str(self.source), "--output", str(self.dest), "--compare", "--geometry"]
        with contextlib.redirect_stdout(io.StringIO()) as out, self.assertRaises(SystemExit) as ex:
            app.main(args)
        self.assertEqual(ex.exception.code, 2)
        self.assertEqual(json.loads(out.getvalue()),
                         dict(status="different", changed=["poses"], byte_identical=False,
                              position_diagnostics=["hand_position_y"]))
        self.assertEqual(before, (self.source.read_bytes(), self.dest.read_bytes()))
        self.assertNotIn("position_diagnostics", self.run_copy(compare=True))
        with self.assertRaises(app.Stop):
            self.run_copy(geometry=True)

    def test_geometry_never_waives_small_changes_or_guesses_identity(self):
        data = json.loads(self.raw)
        self.source.write_text(json.dumps(data))
        hand = data["Hands"]["HandTransforms"][0]
        hand["Position"]["y"] = 1.000000000001
        data["ObjectStates"][0]["Transform"]["posX"] = 99
        data["ObjectStates"].reverse()
        self.dest.write_text(json.dumps(data))
        result = self.run_copy(compare=True, geometry=True)
        self.assertEqual(result["status"], "different")
        self.assertEqual(result["position_diagnostics"], ["hand_position_y", "object_position_x"])
        hand["Color"] = "other"
        data["ObjectStates"].pop()
        self.dest.write_text(json.dumps(data))
        self.assertEqual(self.run_copy(compare=True, geometry=True)["position_diagnostics"],
                         ["hand_unresolved", "object_unresolved"])
