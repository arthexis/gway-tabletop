import unittest
from unittest.mock import AsyncMock, patch

import tabletop_mcp as mcp

REV = "a"*32 + "-1"
ARGS = dict(revision=REV, request_id="b"*32)


class Lab(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        mock = patch("bridge.request", new_callable=AsyncMock)
        self.call = mock.start()
        self.addCleanup(mock.stop)

    async def test_cursor(self):
        self.call.return_value = dict(revision=REV[:-1]+"4", result=dict(
            truncated=True, entries=[dict(seq=i, kind="drop", secret="private") for i in (3, 4)]))
        for cursor, gap, n in ((REV, True, 0), (REV[:-1]+"2", False, 2),
                               (REV[:-1]+"4", False, 0), (REV[:-1]+"5", True, 0),
                               ("b"*32+"-2", True, 0)):
            out = await mcp.invoke("events_since", dict(revision=cursor))
            self.assertEqual(out["result"]["refresh"], gap)
            self.assertEqual(len(out["result"]["entries"]), n)
            self.assertNotIn("private", str(out))

    async def test_bound_plan(self):
        for args in (dict(player="Blue"), dict(guid="abcdef"), dict(lua="x")):
            self.assertEqual((await mcp.invoke("table_plan", args))["error"], "invalid_arguments")
        self.call.assert_not_called()
        view = dict(adapter="lab_v1", operation="join", selected=2, occupied=0,
                    capacity=16, members=dict(Card=0, Deck=0, Figurine=0),
                    bound=True, audience="public", steam_id="secret")
        self.call.return_value = dict(revision=REV, result=view)
        result = await mcp.invoke("table_plan", {})
        self.assertEqual(result["result"]["operation"], "join")
        self.assertNotIn("secret", str(result))
        view["bound"] = False
        self.assertEqual((await mcp.invoke("table_plan", {}))["error"], "provider_unavailable")
        self.call.return_value = dict(revision=REV[:-1]+"2", result=dict(verified=True, cards=["secret"]))
        self.assertEqual((await mcp.invoke("table_commit", ARGS))["result"], dict(verified=True))
        self.call.side_effect = TimeoutError()
        self.call.reset_mock()
        self.assertEqual((await mcp.invoke("table_commit", ARGS))["error"], "outcome_unknown")
        self.call.assert_awaited_once()

    async def test_private_hand(self):
        self.call.return_value = dict(revision=REV, result=dict(count=1, cards=["AS"], owner="secret"))
        out = await mcp.invoke("hand_inspect", dict(player="White"))
        self.assertEqual(out["result"], dict(count=1, cards=["AS"]))
        self.call.return_value = dict(error="forbidden", cards=["AS"])
        self.assertNotIn("AS", str(await mcp.invoke("hand_inspect", dict(player="Blue"))))

    async def test_confirmed_action_catalog(self):
        for op in ("move", "rotate", "deposit", "extract", "play", "focus", "notify", "cruzar"):
            adapter = "tomo_v1" if op == "cruzar" else "lab_v2"
            view = dict(adapter=adapter, operation=op, selected=1, occupied=0, completed=3,
                        capacity=16 if op == "deposit" else 0, members=dict(Card=0, Deck=0, Figurine=0),
                        bound=True, audience="public", owner="private", actions=["private"])
            self.call.return_value = dict(revision=REV, result=view)
            out = (await mcp.invoke("table_plan", {}))["result"]
            self.assertEqual(out["actions"], [op])
            self.assertEqual(out["reveals_card"], op == "play")
            if adapter == "lab_v2":
                self.assertEqual(out["completed"], 3)
            self.assertNotIn("private", str(out))
            view["adapter"] = "lab_v2" if op == "cruzar" else "tomo_v1"
            self.assertEqual((await mcp.invoke("table_plan", {}))["error"], "provider_unavailable")
            self.call.return_value = dict(revision=REV[:-1]+"2", result=dict(verified=True))
            self.assertTrue((await mcp.invoke("table_commit", ARGS))["result"]["verified"])

    async def test_existing_actions(self):
        self.call.return_value = dict(revision=REV, result=dict(decks={"abcdef": 52}))
        self.assertEqual((await mcp.invoke("deck_list", {}))["result"]["decks"], {"abcdef": 52})
        cases = {"deck_shuffle": dict(deck="abcdef"), "deck_cut": dict(deck="abcdef", count=5),
                 "deck_draw": dict(deck="abcdef", x=1, z=0), "card_move": dict(card="abcdef", x=1, z=0),
                 "card_flip": dict(card="abcdef"), "deck_collect": {}}
        self.call.return_value = dict(revision=REV[:-1]+"2", result=dict(active=52, verified=True))
        for name, args in cases.items():
            out = await mcp.invoke(name, ARGS | args)
            self.assertTrue(out["result"]["verified"])
        player = dict(hand=1, gold=2, wounds=0, field={}, cards=["private"])
        self.call.return_value = dict(revision=REV, result=dict(
            game="masters", phase="turn", turn="Blue", round=1, codex=106, burial=0,
            White=player, Blue=player))
        state = (await mcp.invoke("game_state", {}))["result"]
        self.assertNotIn("private", str(state))
        self.call.return_value = dict(revision=REV, result=dict(
            cards=[dict(id="ARI1", power=3, effect=0)], wounds=[], White="private"))
        hand = (await mcp.invoke("game_hand", {}))["result"]
        self.assertEqual(hand["cards"][0]["id"], "ARI1")
        self.assertNotIn("private", str(hand))
        self.call.return_value = dict(revision=REV[:-1]+"2", result=dict(accepted=True))
        self.assertTrue((await mcp.invoke("game_play", ARGS | dict(command="end")))["result"]["accepted"])

    async def test_generic_plans_and_receipts(self):
        empty = {"spawn", "handup", "handdown", "note", "erase", "nextturn"}
        values = dict(roll=5, increment=11, decrement=9, start=0, pause=4, resume=4)
        for op in sorted(empty | set(values) | {"lock", "unlock", "ping", "camera",
                                               "mark", "score", "guard", "remove"}):
            view = dict(adapter="lab_v3", operation=op, selected=int(op not in empty),
                        capacity=0, occupied=0, members=dict(Card=0, Deck=0, Figurine=0),
                        completed=1, value=10, bound=True, audience="public", hand="secret")
            self.call.return_value = dict(revision=REV, result=view)
            out = (await mcp.invoke("table_plan", {}))["result"]
            self.assertEqual(out["actions"], [op])
            self.assertNotIn("secret", str(out))
            self.assertEqual("value" in out, op in ("score", "increment", "decrement"))
            view["adapter"] = "lab_v2"
            self.assertEqual((await mcp.invoke("table_plan", {}))["error"], "provider_unavailable")
            expected = dict(verified=True)
            if op in values:
                expected.update(operation=op, value=values[op])
            self.call.return_value = dict(revision=REV[:-1]+"2", result=expected | dict(note="secret"))
            self.assertEqual((await mcp.invoke("table_commit", ARGS))["result"], expected)

    async def test_bad_generic_receipts_are_uncertain(self):
        for op, value in (("roll", True), ("roll", 7), ("pause", -1), ("decrement", 999),
                          ("note", 1), ("private", 1), ("start", "secret")):
            self.call.return_value = dict(revision=REV[:-1]+"2",
                                          result=dict(verified=True, operation=op, value=value))
            out = await mcp.invoke("table_commit", ARGS)
            self.assertEqual(out["error"], "outcome_unknown")
            self.assertNotIn("secret", str(out))
