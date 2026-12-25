import copy
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import AsyncMock, patch

import custom_game
import tabletop_mcp

GAME = json.loads(Path("games/masters.json").read_text())


class Custom(unittest.TestCase):
    def test_fixture(self):
        cards = GAME["cards"]
        self.assertEqual(len(cards), 108)
        self.assertEqual(len({c["id"][:3] for c in cards}), 12)
        for group in range(1,5):
            self.assertEqual(sum(c["group"] == group for c in cards), 27)
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            custom_game.build(GAME,root)
            deck = json.loads((root/"Deck.json").read_text())["ObjectStates"][0]
            self.assertEqual(len(deck["CustomDeck"]), 2)
            self.assertEqual(len(set(deck["DeckIDs"])),108)
            self.assertTrue(all(i%100<54 for i in deck["DeckIDs"]))
            self.assertEqual(len({c["GMNotes"] for c in deck["ContainedObjects"]}),108)
            self.assertTrue((root/"Global.lua").is_file())

    def test_validation(self):
        for patch_data in (dict(power=4),dict(id="ARI2"),dict(effect=2),dict(id="evil()")):
            game=copy.deepcopy(GAME)
            game["cards"][0].update(patch_data)
            with self.assertRaises(ValueError):
                custom_game.validate(game)
        game=dict(GAME, cards=GAME["cards"][:6], opening=2, rules="sandbox")
        custom_game.validate(game)


class Projection(unittest.IsolatedAsyncioTestCase):
    async def test_private_zones(self):
        player=dict(hand=5,gold=1,wounds=1,field={"ARI1":False},cards=["SECRET"])
        state=dict(game="masters",phase="turn",actor="White",turn="White",round=1,
                   White=player,Blue=player,codex=98,burial=0,bag=["SECRET"],seed=100)
        public=tabletop_mcp.sanitize("game_state",state)
        self.assertNotIn("SECRET", str(public))
        self.assertNotIn("seed",public)
        with patch("bridge.request",new_callable=AsyncMock) as call:
            args=dict(revision="a"*32+"-1",request_id="b"*32)
            for cmd in ("peek", "eval()", "draw;end", "challenge", "draw\nend"):
                self.assertEqual((await tabletop_mcp.invoke("game_play",dict(args,command=cmd)))["error"],"invalid_arguments")
            call.assert_not_called()
            call.return_value=dict(revision="a"*32+"-2",result=dict(accepted=True,bag=["SECRET"]))
            r=await tabletop_mcp.invoke("game_play",dict(args,command="respond"))
            self.assertEqual(r["result"],{"accepted":True})
