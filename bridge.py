"""One-shot, loopback-only Tabletop Simulator transport probe."""

import asyncio
import json
import sys
from uuid import uuid4

HOST = "127.0.0.1"
PROTOCOL = "gway-tabletop/1"
LIMIT = 8192


async def ping(*, game_port=39999, reply_port=39998, timeout=5):
    request_id = uuid4().hex
    header = dict(protocol=PROTOCOL, request_id=request_id)
    packet = dict(messageID=2, customMessage=dict(header, action="ping"))
    expected = dict(header, action="pong")
    done = asyncio.get_running_loop().create_future()
    clients = set()

    async def receive(reader, writer):
        clients.add(writer)
        try:
            data = bytearray()
            while len(data) <= LIMIT:
                chunk = await reader.read(LIMIT + 1 - len(data))
                if not chunk:
                    break
                data.extend(chunk)
            if len(data) > LIMIT:
                return
            frame = json.loads(data.decode("utf-8"))
            if (isinstance(frame, dict) and frame.get("messageID") == 4
                    and frame.get("customMessage") == expected and not done.done()):
                done.set_result(expected)
        except (ValueError, RecursionError, OSError):
            pass  # Ignore unrelated editor traffic without logging its contents.
        finally:
            clients.discard(writer)
            writer.close()

    async with asyncio.timeout(timeout):
        async with await asyncio.start_server(receive, HOST, reply_port) as server:
            try:
                _, writer = await asyncio.open_connection(HOST, game_port)
                try:
                    writer.write(json.dumps(packet).encode())
                    await writer.drain()
                finally:
                    writer.close()
                    await writer.wait_closed()
                return await done
            finally:
                server.close()
                for client in clients:
                    client.close()


if __name__ == "__main__":
    try:
        print(json.dumps(asyncio.run(ping())))
    except TimeoutError:
        sys.exit("No matching pong in 5 seconds. Check the Global script.")
    except OSError as exc:
        sys.exit(f"Check TTS on 39999 and editor conflicts on 39998. {exc}")
