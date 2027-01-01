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

    def test_preview(self):
        import csv
        import hashlib
        import io
        import zipfile
        from PIL import Image
        from masters_preview import SIGNS
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)/"new"
            archive = Path(tmp)/"demo.zip"
            manifest = Path(tmp)/"demo.csv"
            with zipfile.ZipFile(archive, "w") as z, manifest.open("w", newline="") as f:
                writer = csv.writer(f)
                writer.writerow("card_id sign artist object_id title discipline filename sha256".split())
                for i in range(108):
                    stream = io.BytesIO()
                    Image.new("RGB",(8,10),(i,0,0)).save(stream,"PNG")
                    data = stream.getvalue()
                    z.writestr(str(i),data)
                    writer.writerow([f"{i+1:03}", SIGNS[i//9], "Ingres" if i==57 else "Sample",
                                     459106 if i==57 else i,"Test","Demo",i,hashlib.sha256(data).hexdigest()])
            cmd = [sys.executable,"masters_preview.py",str(out),str(archive),str(manifest)]
            subprocess.run(cmd,check=True)
            save = json.loads((out/"Masters.json").read_text(encoding="utf8"))
            deck, = save["ObjectStates"]
            self.assertEqual(len(set(deck["DeckIDs"])),108)
            self.assertEqual(len(set(c["GUID"] for c in deck["ContainedObjects"])),108)
            self.assertEqual(deck["DeckIDs"][:4],[81000,81027,81103,81127])
            self.assertEqual(len(list(out.glob("*.png"))),109)
            self.assertEqual(len(deck["CustomDeck"]),2)
            self.assertNotEqual(subprocess.run(cmd,capture_output=True).returncode,0)
            manifest.write_text(manifest.read_text().replace("Ingres","Unknown"))
            self.assertNotEqual(subprocess.run([*cmd[:2],str(out)+"2",*cmd[3:]],capture_output=True).returncode,0)
