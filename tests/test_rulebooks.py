import json
from pathlib import Path
import unittest
from unittest.mock import patch

import custom_game
import rulebooks as books
import tabletop


class Rulebooks(unittest.TestCase):
    def test_explicit_binding(self):
        def bind(mode, spec=books.STANDARD, old=None):
            return books.bind(old, mode=mode, deck_spec=spec, deck_id="original")

        tomo = bind("tomo")
        self.assertEqual(bind("tomo", old=tomo), tomo)
        self.assertEqual(tomo.manifest(), bind("tomo").manifest())
        self.assertEqual(json.loads(tomo.manifest())["mode"], "tomo")
        self.assertNotEqual(tomo.namespace, bind("poker").namespace)
        for mode, spec in [("tomo", books.MASTERS_FIXTURE), ("masters", books.STANDARD),
                           ("poker", books.MASTERS_FIXTURE), ("auto", books.STANDARD)]:
            with self.assertRaises(ValueError):
                bind(mode, spec)
        with self.assertRaises(ValueError):
            bind("poker", old=tomo)

    def test_fixture_only(self):
        b = books.Binding("masters", books.MASTERS_FIXTURE, "prototype")
        fixture = json.loads(Path(books.masters.FIXTURE).read_text(encoding="utf-8"))
        custom_game.validate(fixture)
        self.assertEqual(len(fixture["cards"]), 108)
        with self.assertRaises(ValueError):
            books.pinned_global(b)

    def test_target_and_digest(self):
        for mode in ("poker", "tomo"):
            b = books.Binding(mode, books.STANDARD, "deck")
            rev, path, sha = tabletop.TARGETS[mode]
            self.assertEqual(path, books.BOOKS[mode].SOURCE)
            # Shallow CI checkouts lack historical Git objects. Supply exact LF bytes.
            data = Path(path).read_bytes().replace(b"\r\n", b"\n")
            self.assertEqual(tabletop.digest(data), sha)
            with patch("tabletop.subprocess.run") as run:
                run.return_value.returncode = 0
                run.return_value.stdout = data
                self.assertEqual(books.pinned_global(b).encode(), data)
                self.assertEqual(run.call_args.args[0][-1], f"{rev}:{path}")
                run.return_value.stdout = data + b" "
                with self.assertRaises(tabletop.Stop):
                    books.pinned_global(b)
