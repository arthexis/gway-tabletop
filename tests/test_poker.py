import json
import tempfile
import unittest
from pathlib import Path

from PIL import Image

from poker import build


class Poker(unittest.TestCase):
    def test_saved_objects(self):
        ids = {"gway:poker:"+r+s for s in "CDHS" for r in "A 2 3 4 5 6 7 8 9 10 J Q K".split()}
        jokers = {"gway:poker:JOKER_RED", "gway:poker:JOKER_BLACK"}
        with tempfile.TemporaryDirectory() as temp:
            for n in (54, 52):
                path = build(temp) if n == 54 else build(temp, include_jokers=False)
                deck, *reserve = json.loads(path.read_text())["ObjectStates"]
                active = deck["ContainedObjects"]
                self.assertEqual(len(active), n)
                self.assertEqual(len(reserve), 54-n)
                self.assertTrue(all(c["Locked"] for c in reserve))
                self.assertEqual({c["GMNotes"] for c in active}, ids | jokers if n == 54 else ids)
                self.assertEqual({c["GMNotes"] for c in active+reserve}, ids | jokers)
                self.assertEqual(deck["DeckIDs"], [c["CardID"] for c in active])
                with Image.open(Path(temp)/"faces.png") as sheet:
                    cells = set()
                    for card in active+reserve:
                        key, i = divmod(card["CardID"], 100)
                        data = deck["CustomDeck"][str(key)]
                        w = sheet.width // data["NumWidth"]
                        h = sheet.height // data["NumHeight"]
                        y, x = divmod(i, data["NumWidth"])
                        cells.add(sheet.crop((x*w,y*h,(x+1)*w,(y+1)*h)).tobytes())
                    self.assertEqual(len(cells), 54)
