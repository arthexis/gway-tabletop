import json
from pathlib import Path
import unittest
import xml.etree.ElementTree as ET


class Halo(unittest.TestCase):
    def test_contact_sheet(self):
        root = Path(__file__).resolve().parents[1]
        folder = root / "design/masters-halo"
        data = json.loads((root / "games/masters.json").read_text(encoding="utf8"))
        cards = {c["id"]: c for c in data["cards"]}
        svg = ET.parse(folder / "contact.svg")
        groups = svg.findall("{*}g")
        self.assertEqual(len(groups), 4)
        for panel, key in zip(groups, ("ARI2", "CAN2", "LIB2", "CAP2")):
            labels = [n.text for n in panel.findall(".//{*}text")]
            self.assertTrue(any(key in label for label in labels))
            self.assertIn(str(cards[key]["power"]), labels)
            self.assertIn("EFECTO   /   " + str(cards[key]["effect"]), labels)
            self.assertEqual(len(panel.findall("{*}use")), 1)
        art = svg.find(".//{*}g[@id='art']")
        self.assertIsNotNone(art)
        self.assertFalse(art.findall(".//{*}text"))
        self.assertFalse(svg.findall(".//{*}image"))
