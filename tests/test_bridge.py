import asyncio
import json
import socket
import unittest

from bridge import HOST, LIMIT, ping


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
