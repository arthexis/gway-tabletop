import asyncio
import json
import os
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import AsyncMock, patch

import tabletop_mcp as mcp

RID = "a"*32
REV = "b"*32+"-2"
DEAL = dict(request_id=RID, revision=REV, deck="123abc", count=2, player="White")


def rpc(method, **params):
    return dict(jsonrpc="2.0", id=1, method=method, params=params)


class Provider(unittest.IsolatedAsyncioTestCase):
    def test_stdio(self):
        frames = [rpc("initialize"), {"jsonrpc": "2.0", "method": "notifications/initialized"},
                  rpc("tools/list"), rpc("tools/call", name="eval"), rpc("ping")]
        proc = subprocess.run([sys.executable, "tabletop_mcp.py"], timeout=5, check=True,
                              capture_output=True, text=True,
                              input="".join(json.dumps(x)+"\n" for x in frames))
        init, catalog, invalid, pong = [json.loads(line)["result"] for line in proc.stdout.splitlines()]
        self.assertEqual(init["protocolVersion"], "2025-03-26")
        self.assertEqual(len(catalog["tools"]), 35)
        self.assertTrue(invalid["isError"])
        self.assertEqual(pong, {})
        self.assertFalse(proc.stderr)

    async def test_refuse_overrides_and_notifications(self):
        with patch("bridge.request", new_callable=AsyncMock) as call:
            for bad in ({"node": "other"}, {"scope": "execute"}, {"request_id": None},
                        {"timeout": 5}, {"code": "x"}, {"count": True}, {"revision": ""}):
                result = await mcp.invoke("deck_deal", DEAL | bad)
                self.assertEqual(result["error"], "invalid_arguments")
            msg = rpc("tools/call", name="deck_deal", arguments=DEAL)
            del msg["id"]
            self.assertIsNone(await mcp.dispatch(msg))
            call.assert_not_called()

    async def test_offline_reconnect_and_receipts(self):
        with patch("bridge.request", new_callable=AsyncMock) as call:
            call.side_effect = [ConnectionRefusedError(), {}, TimeoutError("private"),
                                {"revision": REV, "result": {"active": 54, "verified": True}},
                                {"error": "stale_revision"}, {"error": "private"}]
            self.assertEqual(await mcp.invoke("status", {}), {"connected": False})
            self.assertEqual(await mcp.invoke("status", {}), {"connected": True})
            self.assertEqual(await mcp.invoke("deck_deal", DEAL),
                             dict(error="outcome_unknown", request_id=RID))
            receipt = await mcp.invoke("deck_deal", DEAL)
            self.assertEqual(receipt["request_id"], RID)
            self.assertTrue(receipt["result"]["verified"])
            call.assert_awaited_with("deal", **DEAL, timeout=6)
            self.assertEqual((await mcp.invoke("deck_deal", DEAL))["error"], "stale_revision")
            self.assertEqual((await mcp.invoke("deck_deal", DEAL))["error"], "invalid_reply")
            self.assertEqual(call.await_count, 6)

    async def test_redact(self):
        data = dict(order=["AS", "2S"], count=2, face_down=True, secret="private")
        with patch("bridge.request", new_callable=AsyncMock) as call:
            call.return_value = dict(revision=REV, result=data)
            args = {"deck": "123abc"}
            public = await mcp.invoke("deck_inspect", args)
            self.assertEqual(public["result"], dict(count=2, face_down=True))
            private = await mcp.invoke("deck_order", args)
            self.assertEqual(private["result"]["order"], ["AS", "2S"])
            del data["order"]
            self.assertEqual((await mcp.invoke("deck_order", args))["error"], "order_disabled")
            data.update(active=52, reserve=2, decks={"123abc": 50}, hands={"White": 1},
                        cards={"abcdef": "hidden"}, playing=True)
            result = await mcp.invoke("snapshot", {})
            self.assertNotIn("private", str(result))
            self.assertEqual(result["result"]["active"], 52)
            data["hands"]["White"] = ["AS"]
            self.assertEqual((await mcp.invoke("snapshot", {}))["error"], "provider_unavailable")

    async def test_event_projection_and_error_privacy(self):
        with patch("bridge.request", new_callable=AsyncMock) as call:
            row = dict(seq=2, kind="drop", guid="123abc", secret="JOKER_RED")
            page = dict(entries=[dict(seq=1, kind="sync"), row], truncated=False,
                        player="White", cards=["AS"])
            call.return_value = dict(revision=REV, result=page)
            public = await mcp.invoke("events", {})
            self.assertEqual(public["result"], dict(truncated=False, entries=[
                dict(seq=1, kind="sync"), dict(seq=2, kind="drop")]))
            for bad in ({"kind": "AS"}, {"seq": True}, {"seq": 3}):
                page["entries"][1] = row | bad
                self.assertEqual((await mcp.invoke("events", {}))["error"], "provider_unavailable")
            call.return_value = dict(error="JOKER_RED 123abc")
            result = await mcp.invoke("events", {})
            self.assertEqual(result["error"], "invalid_reply")
            self.assertNotIn("JOKER_RED", str(result))
            call.return_value = dict(revision=REV, result=dict(
                sequence=2, retained=3, active=52, history=["AS"]))
            self.assertEqual((await mcp.invoke("diagnostics", {}))["result"],
                             dict(sequence=2, retained=3, active=52))
            call.reset_mock()
            for name in ("events", "snapshot", "hand_inspect", "diagnostics"):
                self.assertEqual((await mcp.invoke(name, {"view": "developer"}))["error"],
                                 "invalid_arguments")
            call.assert_not_called()

    async def test_duel_private_projection(self):
        bot = ["AS", "KH", "2H", "10C", "JOKER_RED"]
        human = ["3C", "4S", "5H", "6C", "7H"]
        state = dict(active=54, human=human, assistant=bot, phase="human",
                     winner="human", human_rank="straight", assistant_rank="pair")
        with patch("bridge.request", new_callable=AsyncMock) as call:
            call.return_value = dict(revision=REV, result=state)
            view = await mcp.invoke("poker_state", {})
            self.assertEqual(view["result"], {"phase": "human", "active": 54})
            state["phase"] = "assistant"
            view = await mcp.invoke("poker_state", {})
            self.assertEqual(view["result"], dict(phase="assistant", active=54, assistant=bot))
            state["phase"] = "showdown"
            self.assertEqual((await mcp.invoke("poker_state", {}))["result"], state)
            state["active"] = 52
            self.assertEqual((await mcp.invoke("poker_state", {}))["error"], "provider_unavailable")
            call.reset_mock()
            args = dict(revision=REV, request_id=RID)
            for slots in ("", "55", "32", "0", 1, "AS", "keep "):
                self.assertEqual((await mcp.invoke("poker_exchange", dict(args, slots=slots)))["error"],
                                 "invalid_arguments")
            call.assert_not_called()
            call.return_value = dict(revision=REV, result=dict(active=54, verified=True, human=human))
            for slots in ("keep", "135", "12345"):
                receipt = await mcp.invoke("poker_exchange", dict(args, slots=slots))
                self.assertEqual(receipt["result"], dict(active=54, verified=True))
                call.assert_awaited_with("exchange", timeout=6, slots=slots, **args)

    async def test_native_turn(self):
        counts = dict(cards=1, decks=0, pieces=0, zones=0)
        with patch("bridge.request", new_callable=AsyncMock) as call:
            async def inventory(turn):
                call.return_value = dict(revision=REV, result=dict(counts, native_turn=turn))
                response = await mcp.dispatch(rpc("tools/call", name="table_inventory", arguments={}))
                return json.loads(response["result"]["content"][0]["text"])
            for state in ("unknown", "disabled"):
                data = await inventory(dict(state=state, color="Blue", order=["SECRET"]))
                self.assertEqual(data["result"],dict(counts,native_turn=dict(state=state)))
            active = dict(state="active",color="Blue")
            data = await inventory(dict(active, order=["SECRET"], steam_id="SECRET"))
            self.assertEqual(data["result"],dict(counts,native_turn=active))
            for bad in ("Grey","Black","SECRET",None):
                self.assertEqual((await inventory(dict(active,color=bad)))["error"],"provider_unavailable")

    async def test_utility(self):
        async def run(name, **args):
            msg = await mcp.dispatch(rpc("tools/call", name=name, arguments=args))
            return json.loads(msg["result"]["content"][0]["text"])

        with patch("bridge.request", new_callable=AsyncMock) as call:
            args = dict(revision=REV, request_id=RID)
            for text in ("", "  ", "x"*241, "á"*121, "[red]", "<b>", "a\nb", None):
                self.assertEqual((await run("chat_announce", text=text, **args))["error"], "invalid_arguments")
            for bad in (dict(player="Blue"), dict(color="Black"), dict(index=0), dict(lua="x")):
                self.assertEqual((await run("notebook_write", text="x", **bad, **args))["error"], "invalid_arguments")
            call.assert_not_called()
            for name, result in [("table_status",dict(enabled=False)),
                                 ("table_inventory",dict(cards=2,decks=1,zones=1,pieces=0)),
                                 ("notebook_read",dict(exists=True,body="Pública"))]:
                call.return_value = dict(revision=REV, result=dict(result, hidden="SECRET"))
                self.assertEqual((await run(name))["result"], result)
            call.return_value = dict(revision=REV, result=dict(exists=False,body="SECRET"))
            self.assertEqual((await run("notebook_read"))["error"], "provider_unavailable")
            for name in ("chat_announce","notebook_write"):
                call.return_value = dict(revision=REV, result=dict(accepted=True, hidden="SECRET"))
                self.assertEqual((await run(name, text="Hola", **args))["result"], {"accepted":True})
                call.assert_awaited_with(name, text="Hola", timeout=6, **args)
                call.side_effect = TimeoutError()
                self.assertEqual((await run(name, text="Hola", **args))["error"], "outcome_unknown")
                call.side_effect = None

    async def test_utility_stdio_loopback(self):
        import socket
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        seen = []

        async def fake(reader, writer):
            packet = json.loads(await reader.read())
            writer.close()
            seen.append(packet)
            q = packet["customMessage"]
            _, out = await asyncio.open_connection("127.0.0.1", port)
            response = {**q, "revision": REV, "result": {"accepted": True, "private": "SECRET"}}
            out.write(json.dumps(dict(messageID=4, customMessage=response)).encode())
            await out.drain()
            out.close()
            await out.wait_closed()

        async with await asyncio.start_server(fake, "127.0.0.1", 0) as server:
            game = server.sockets[0].getsockname()[1]
            # Test process only. No provider argument exposes transport overrides.
            start = ("import bridge, functools, runpy; "
                     f"bridge.request=functools.partial(bridge.request,game_port={game},reply_port={port}); "
                     "runpy.run_path('tabletop_mcp.py',run_name='__main__')")
            args = dict(text="Prueba", revision=REV, request_id=RID)
            frame = rpc("tools/call", name="notebook_write", arguments=args)
            proc = await asyncio.create_subprocess_exec(
                sys.executable, "-c", start, stdin=subprocess.PIPE, stdout=subprocess.PIPE)
            data, _ = await asyncio.wait_for(proc.communicate((json.dumps(frame)+"\n").encode()), 12)
        self.assertEqual(proc.returncode, 0)
        self.assertEqual(seen, [dict(messageID=2, customMessage=dict(
            protocol=mcp.bridge.PROTOCOL, action="notebook_write", **args))])
        receipt = json.loads(json.loads(data)["result"]["content"][0]["text"])
        self.assertEqual(receipt, dict(request_id=RID, revision=REV, result={"accepted":True}))

    async def test_public_piece(self):
        import functools
        import socket
        view = dict(handle="d"*32, yaw=359, public_zone=True, highlight_allowed=True)
        args = dict(handle=view["handle"], revision=REV, request_id=RID)
        seen = []
        async def fake(reader, writer):
            frame = json.loads(await reader.read())["customMessage"]
            writer.close()
            seen.append(frame)
            _, out = await asyncio.open_connection("127.0.0.1", reply_port)
            result = view if frame["action"] == "object_inspect" else {"accepted":True}
            response = dict(frame, revision=REV, result=dict(result, guid="SECRET", hand=["SECRET"]))
            out.write(json.dumps(dict(messageID=4,customMessage=response)).encode())
            await out.drain()
            out.close()
            await out.wait_closed()
        async def call(name, data):
            response = await mcp.dispatch(rpc("tools/call",name=name,arguments=data))
            return json.loads(response["result"]["content"][0]["text"])
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            reply_port = sock.getsockname()[1]
        async with await asyncio.start_server(fake,"127.0.0.1",0) as server:
            request = functools.partial(mcp.bridge.request,game_port=server.sockets[0].getsockname()[1],
                                        reply_port=reply_port)
            with patch("bridge.request",request):
                for bad in ({"guid":"123abc"},{"handle":"123abc"},{"lua":"x"},{"duration":10}):
                    self.assertEqual((await call("object_highlight",args | bad))["error"],"invalid_arguments")
                self.assertEqual((await call("object_inspect",{}))["result"],view)
                self.assertEqual((await call("object_highlight",args))["result"],{"accepted":True})
                view["yaw"] = True
                self.assertEqual((await call("object_inspect",{}))["error"],"provider_unavailable")
        self.assertEqual([x["action"] for x in seen],["object_inspect","object_highlight","object_inspect"])
        self.assertEqual(seen[1],dict(args,protocol=mcp.bridge.PROTOCOL,action="object_highlight"))

    async def test_real_loopback(self):
        async def fake(reader, writer):
            frame = json.loads(await reader.read())["customMessage"]
            writer.close()
            self.assertEqual(frame["request_id"], RID)
            self.assertEqual(frame["action"], "deal")
            _, out = await asyncio.open_connection("127.0.0.1", reply_port)
            response = {**frame, "result": {"verified": True, "active": 52}}
            out.write(json.dumps(dict(messageID=4, customMessage=response)).encode())
            await out.drain()
            out.close()
            await out.wait_closed()

        import socket
        import functools
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            reply_port = sock.getsockname()[1]
        async with await asyncio.start_server(fake, "127.0.0.1", 0) as server:
            request = functools.partial(mcp.bridge.request, game_port=server.sockets[0].getsockname()[1],
                                        reply_port=reply_port)
            with patch("bridge.request", request):
                msg = await mcp.dispatch(rpc("tools/call", name="deck_deal", arguments=DEAL))
        receipt = json.loads(msg["result"]["content"][0]["text"])
        self.assertEqual(receipt["result"], {"verified": True, "active": 52})


@unittest.skipUnless(os.name == "posix", "POSIX registration")
class Manifest(unittest.TestCase):
    def test_fixed_launcher(self):
        import provider_manifest
        for file in ("gway-tabletop-mcp", "gway-tabletop-windows"):
            path = str(Path(file).resolve())
            data = provider_manifest.manifest("c"*40, path)
            self.assertEqual(data["argv"], [path])
            self.assertEqual(data["source_id"], "tabletop")
            for rev, exe in [("main", path), ("f"*40, file),
                             ("f"*40, str(Path("bridge.py").resolve()))]:
                with self.assertRaises(ValueError):
                    provider_manifest.manifest(rev, exe)
