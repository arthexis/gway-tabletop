import asyncio
import json
import socket
import unittest

from bridge import HOST, LIMIT, ping, request


class Transport(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        with socket.socket() as sock:
            sock.bind((HOST, 0))
            self.port = sock.getsockname()[1]
        self.inbox = asyncio.Queue()

        async def game(reader, writer):
            self.inbox.put_nowait(json.loads(await reader.read()))
            writer.close()

        self.game = await asyncio.start_server(game, HOST, 0)
        self.opts = dict(game_port=self.game.sockets[0].getsockname()[1],
                         reply_port=self.port)
        self.addAsyncCleanup(self.game.wait_closed)
        self.addCleanup(self.game.close)

    async def send(self, *parts):
        _, writer = await asyncio.open_connection(HOST, self.port)
        for part in parts:
            writer.write(part)
            await writer.drain()
            await asyncio.sleep(0)
        writer.close()
        await writer.wait_closed()

    async def test_round_trip(self):
        task = asyncio.create_task(ping(**self.opts))
        frame = await asyncio.wait_for(self.inbox.get(), 2)
        self.assertEqual(frame["messageID"], 2)
        msg = frame["customMessage"]
        self.assertEqual(msg["protocol"], "gway-tabletop/1")
        self.assertEqual(msg["action"], "ping")
        self.assertRegex(msg["request_id"], "^[a-f0-9]{32}$")
        pong = dict(msg, action="pong")

        def encode(mid=4, **updates):
            return json.dumps(dict(messageID=mid, customMessage=dict(pong, **updates))).encode()

        for bad in [b"[]", b"{", b"\xff", encode(1), encode(request_id="old"),
                    encode(protocol="other"), encode(action="ping"), b" " * LIMIT + encode()]:
            await self.send(bad)
        await asyncio.sleep(0.02)
        self.assertFalse(task.done())
        data = encode()
        await self.send(data[:10], data[10:])
        self.assertEqual(await task, pong)

    async def test_timeout_releases_listener_with_stalled_peer(self):
        task = asyncio.create_task(ping(**self.opts, timeout=0.5))
        await asyncio.wait_for(self.inbox.get(), 2)
        reader, writer = await asyncio.open_connection(HOST, self.port)
        try:
            with self.assertRaises(TimeoutError):
                await asyncio.wait_for(asyncio.shield(task), 2)
            self.assertTrue(task.done())
            self.assertEqual(await asyncio.wait_for(reader.read(), 1), b"")
        finally:
            writer.close()
            await writer.wait_closed()
        async with await asyncio.start_server(lambda *_: None, HOST, self.port):
            pass

    async def test_port_conflict_prevents_dispatch(self):
        with socket.socket() as busy:
            busy.bind((HOST, self.port))
            busy.listen()
            with self.assertRaises(OSError):
                await ping(**self.opts)
            self.assertTrue(self.inbox.empty())

    async def test_typed_deal_and_receipt(self):
        args = dict(deck="abcdef", count=2, player="White", revision="a"*32+"-1")
        task = asyncio.create_task(request("deal", **args, **self.opts, timeout=2))
        msg = (await asyncio.wait_for(self.inbox.get(), 1))["customMessage"]
        self.assertEqual(msg["action"], "deal")
        for k, v in args.items():
            self.assertEqual(msg[k], v)
        receipt = dict(protocol=msg["protocol"], request_id=msg["request_id"],
                       action="deal", result={"verified": True, "active": 54},
                       revision="a"*32+"-2")
        for wrong in ({"action": "move"}, {"request_id": "0"*32}, {"revision": 2}, {}):
            await self.send(json.dumps(dict(messageID=4, customMessage=receipt | wrong)).encode())
        self.assertEqual(await task, receipt)

    async def test_rejected_before_socket(self):
        options = dict(deck="abcdef", count=1, player="White", revision="a"*32+"-1")
        for bad in ({"count": False}, {"count": 0}, {"revision": None}, {"code": "x"},
                    {"request_id": "abc"}, {"deck": "zzz"}, {"player": "White!"}):
            with self.assertRaises(ValueError):
                await request("deal", **(options | bad), **self.opts)
        for action in ("eval", "move"):
            with self.assertRaises(ValueError):
                await request(action, card="123abc", x=float("nan"), z=2,
                              revision=options["revision"], **self.opts)
        self.assertTrue(self.inbox.empty())
