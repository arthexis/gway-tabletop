import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET


class Lab(unittest.TestCase):
    def test_cli(self):
        root = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory() as tmp:
            for i in (1, 2):
                out = Path(tmp) / ("lab " + str(i))
                cmd = [sys.executable, "masters_lab.py", str(out), "--pair", str(i)]
                subprocess.run(cmd, cwd=root, check=True)
                save = json.loads((out/"Halo.json").read_text(encoding="utf8"))
                self.assertEqual(len(save["ObjectStates"]), 2)
                config = save["LuaScript"].split("\n", 1)[0]
                xml = json.JSONDecoder().raw_decode(config.split('["xml"]=', 1)[1])[0]
                panels = ET.fromstring("<UI>"+xml+"</UI>")
                self.assertEqual(len(panels), 4)
                for card in save["ObjectStates"]:
                    key = card["GMNotes"].split(":")[-1]
                    for seat in ("White", "Blue"):
                        panel = panels.find(f"./Panel[@id='{seat}{key}']")
                        self.assertEqual(panel.get("visibility"), seat)
                        self.assertEqual(panel.get("active"), "false")
                        for element in panel.iter():
                            self.assertEqual(element.get("raycastTarget"), "false")
                        self.assertIsNotNone(panel.find("./Image[@image='marine']"))
                self.assertNotEqual(subprocess.run(cmd, cwd=root, capture_output=True).returncode, 0)
