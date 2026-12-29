import json
from pathlib import Path
import tempfile
import unittest

from PIL import Image

import visual_lab


class VisualLab(unittest.TestCase):
    def test_scene(self):
        with tempfile.TemporaryDirectory() as path:
            out=Path(path)/"visual"
            visual_lab.build(out)
            doc=json.loads((out/"VisualLab.json").read_bytes())
            self.assertEqual(doc["LuaScript"],(out/"Global.lua").read_text(encoding="utf-8"))
            self.assertEqual(doc["Table"],"Table_Round")
            objects={o["GUID"]:o for o in doc["ObjectStates"]}
            self.assertEqual(len(objects),len(doc["ObjectStates"]))
            events=visual_lab.events()
            self.assertEqual([e["kind"] for e in events[:9]],["challenge"]*9)
            self.assertTrue(all(e["source"] in objects and e["target"] in objects for e in events))
            self.assertEqual(len({o["CardID"] for o in objects.values() if o["Name"]=="Card"}),12)
            self.assertFalse(any(api in doc["LuaScript"] for api in ("getHandObjects","WebRequest")))
            with Image.open(out/"Lab-Faces.png") as face:
                self.assertEqual(face.size,(1920,2560))
            with self.assertRaises(FileExistsError):
                visual_lab.build(out)
