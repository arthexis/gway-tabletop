"""Synthetic image bytes only. No TTS client or outside assets."""
import csv
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from PIL import Image

import art_deck as art
import save_upgrade as upgrade


class ArtDeck(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.enterContext(patch.object(Path, "home", return_value=self.root))
        self.csv = self.root/"manifest.csv"
        self.archive = self.root/"input.zip"
        raw = io.BytesIO()
        Image.new("RGB", (80, 40), "red").save(raw, format="PNG")
        with zipfile.ZipFile(self.archive, "w") as z:
            z.writestr("test.png", raw.getvalue())
        self.row = dict(short_name="Sample", power="0", power_status="approved",
                        art_status="authorized", source="Synthetic only", filename="test.png",
                        sha256=art.digest(raw.getvalue()), ability="PRIVATE_MARKER")

    def write(self, rows):
        with self.csv.open("w", encoding="utf-8", newline="") as stream:
            out = csv.DictWriter(stream, fieldnames=sorted(art.FIELDS | {"ability"}))
            out.writeheader()
            out.writerows(rows)

    def test_108(self):
        rows = [dict(self.row, card_id=f"{n:03}") for n in range(1,109)]
        for row in rows[-7:]:
            row.update(power="", power_status="absent", art_status="placeholder",
                       filename="not-in-archive.png", short_name="")
        rows[0].update(power_status="provisional")
        self.write(reversed(rows))
        folder = self.root/"preview"
        with self.assertRaises(ValueError):
            art.build(folder, self.archive, self.csv)
        art.build(folder, self.archive, self.csv, preview=True)
        scene = json.loads((folder/"Scene.json").read_bytes())
        deck = scene["ObjectStates"][0]
        self.assertEqual(json.loads((folder/"Deck.json").read_bytes())["ObjectStates"], [deck])
        self.assertEqual((scene["LuaScript"], scene["XmlUI"]), ("", ""))
        self.assertEqual(len(list((folder/"proofs").glob("*.png"))), 108)
        self.assertEqual(deck["DeckIDs"], list(range(81000,81054))+list(range(81100,81154)))
        self.assertEqual(len({c["GUID"] for c in deck["ContainedObjects"]}), 108)
        self.assertNotIn("PRIVATE_MARKER", json.dumps(scene))
        index = json.loads((folder/"inspection.json").read_bytes())
        self.assertEqual(index["001"]["ability"], "PRIVATE_MARKER")
        self.assertEqual(index["001"]["power"], "0")
        self.assertEqual(index["108"]["sha256"], "")
        with Image.open(folder/"back.png") as back:
            for n in (810, 811):
                with Image.open(folder/f"faces{n}.png") as sheet:
                    self.assertEqual(sheet.size, (4032,4032))
                    self.assertEqual(sheet.crop((3584,3456,4032,4032)).tobytes(), back.tobytes())
        with Image.open(folder/"proofs/001.png") as face:
            self.assertEqual(face.getpixel((448,504)), (255,0,0))

    def test_update_preserves_live_layout(self):
        old, new = self.root/"first", self.root/"second"
        rows = [dict(self.row, card_id=k) for k in ("001", "002")]
        self.write(rows)
        art.build(old, self.archive, self.csv, count=2)
        rows[0]["power"] = "17"
        self.write(rows)
        art.build(new, self.archive, self.csv, count=2, previous=old)
        self.assertNotEqual((old/"faces810.png").read_bytes(), (new/"faces810.png").read_bytes())
        live = json.loads((old/"Scene.json").read_bytes())
        deck = live["ObjectStates"][0]
        deck["DeckIDs"].reverse()
        deck["ContainedObjects"].reverse()
        deck["Transform"]["posX"] = 9
        live["LuaScriptState"] = "synthetic saved data"
        src, dst = self.root/"source.json", self.root/"copy.json"
        raw = json.dumps(live).encode()
        src.write_bytes(raw)
        args = dict(assets=new/"update.json", keep_script=True)
        plan = upgrade.run(src, dst, **args)["plan"]
        upgrade.run(src, dst, apply=plan, **args)
        self.assertEqual(upgrade.run(src, dst, verify_plan=plan, **args)["status"], "verified")
        self.assertEqual(src.read_bytes(), raw)
        self.assertEqual(dst.read_bytes(), raw.replace(old.resolve().as_uri().encode(), new.resolve().as_uri().encode()))
        self.assertEqual(upgrade.run(src, dst, compare=True)["changed"], ["deck_definitions"])
        with self.assertRaises(FileExistsError):
            art.build(new, self.archive, self.csv, count=2)

    def test_manifest_guards(self):
        for bad in (dict(card_id="002"), dict(power=""), dict(power_status="provisional"),
                    dict(art_status="uncertain"), dict(source=""), dict(sha256="0"*64)):
            self.write([dict(self.row, card_id="001") | bad, dict(self.row, card_id="002")])
            with self.assertRaises(ValueError):
                art.build(self.root/"invalid", self.archive, self.csv, count=2)
