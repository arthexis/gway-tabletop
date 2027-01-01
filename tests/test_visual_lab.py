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

    def test_card_overlays_cross_edges_and_share_badge_axis(self):
        x,y=visual_lab.MARGIN
        for index in range(3):
            for mode in ("table","hand"):
                box,circles=visual_lab.badge_layout(index,mode)
                self.assertEqual(len(circles),index+1)
                self.assertEqual(box[1]+box[3],min(b for a,b in circles)+max(b for a,b in circles))
                overlay=visual_lab.card_overlay(index,mode,"La última vigilia del invierno")
                alpha=overlay.getchannel("A")
                self.assertTrue(alpha.crop((x,0,x+480,y)).getbbox())
                self.assertTrue(alpha.crop((0,y,x,y+640)).getbbox())
                self.assertTrue(alpha.crop((x+480,y,alpha.width,y+640)).getbbox())
                if mode=="hand":
                    self.assertIsNone(alpha.crop((0,y+190,alpha.width,alpha.height)).getbbox())
            table,hand=(visual_lab.badge_layout(index,mode) for mode in ("table","hand"))
            self.assertEqual(table[0][::2],hand[0][::2])
            self.assertEqual([a for a,b in table[1]],[a for a,b in hand[1]])

    def test_explicit_values_can_render_without_lab_art(self):
        art=Image.new("RGB",(480,640),"#215956")
        opts=dict(art=art,power=7,symbols=["blade","cup","thread"])
        table=visual_lab.card_composite(0,"table","Provenance",**opts)
        hand=visual_lab.card_composite(0,"hand","Provenance",**opts)
        self.assertNotEqual(table.tobytes(),hand.tobytes())
        self.assertEqual(art.getpixel((200,200)),table.getpixel((252,248))[:3])
        self.assertEqual(art.getpixel((200,200)),hand.getpixel((252,248))[:3])
        with self.assertRaises(ValueError):
            visual_lab.card_composite(0,"hand","Provenance",art=art,power=7,symbols=["unknown"])
