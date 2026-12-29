"""Offline migration must not broaden live reload authority."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import save_upgrade as app
import tabletop


class LabUpgrade(unittest.TestCase):
    def test_reviewed_release(self):
        raw = Path("lua/Lab.lua").read_bytes().replace(b"\r\n", b"\n")
        self.assertEqual(app.digest(raw), app.LAB[2])
        self.assertNotIn("lab", tabletop.TARGETS)
        self.assertNotIn(app.PREVIOUS_LAB, tabletop.SOURCES)
        self.assertNotIn(app.LAB[2], tabletop.SOURCES)

    def test_lab_copy(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            src, dst = root/"old.json", root/"copy.json"
            old = app.digest(b"old lab fixture")
            test = json.loads(Path("tests/saved_table.json").read_bytes())
            test["LuaScript"] = "old lab fixture"
            new = Path("lua/Lab.lua").read_text(encoding="utf-8")
            with (patch.dict(app.SOURCES, {old: "lab"}), patch.object(Path, "home", return_value=root),
                  patch.object(app, "pinned", return_value=new), patch.object(app, "matching_commit")):
                state = dict(version=2, completed=77, interrupted=False)
                for update in (dict(version=3), dict(interrupted=True), dict(owner="private"),
                               dict(completed=True), dict(completed=-1)):
                    test["LuaScriptState"] = json.dumps(state | update)
                    src.write_text(json.dumps(test))
                    with self.assertRaises(app.Stop):
                        app.run(src, dst)
                    self.assertFalse(dst.exists())
                test["LuaScriptState"] = json.dumps(state)
                src.write_text(json.dumps(test))
                plan = app.run(src, dst)
                self.assertEqual(plan["mode"], "lab")
                app.run(src, dst, apply=plan["plan"])
                self.assertEqual(json.loads(src.read_bytes()), test)
                self.assertEqual(json.loads(dst.read_bytes()), test | {"LuaScript": new})
                self.assertEqual(app.run(src, dst, check=True)["status"], "verified")
