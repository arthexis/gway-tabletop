"""One-shot, loopback-only Tabletop Simulator poker bridge."""

import argparse
import asyncio
import re
import json
import sys
from uuid import uuid4

HOST = "127.0.0.1"
GAME_PORT, REPLY_PORT = 39999, 39998
PROTOCOL = "gway-tabletop/1"
LIMIT = 8192


READS = {"game_state": "", "game_hand": "", "poker": "", "events": "", "diagnostics": "", "order": "deck", "list": "", "inspect": "deck", "snapshot": "", "hand": "player"}
WRITES = {"game_play": "command", "exchange": "slots", "shuffle": "deck", "cut": "deck count", "draw": "deck x z",
          "deal": "deck player count", "move": "card x z", "flip": "card",
          "collect": ""}
READS.update(table_plan="", object_inspect="", table_status="", table_inventory="", notebook_read="")
WRITES.update(table_commit="", object_highlight="handle", chat_announce="text", notebook_write="text")
SCHEMA = {"ping": "", **READS, **WRITES}


def valid(key, value):
    if key == "text":
        return (type(value) is str and 0 < len(value) <= 240 and value.isprintable()
                and value.strip() != "" and not set(value).intersection("[]<>")
                and len(value.encode("utf8")) <= 240)
    if key == "command":
        return isinstance(value, str) and 1 <= len(value) <= 128 and re.fullmatch(
            r"(?:draw|end|choose [1-9][0-9]?|(?:summon|gold|destroy|bury) [A-Z][A-Z0-9_]{0,11}|"
            r"(?:challenge|power)(?: [A-Z][A-Z0-9_]{0,11})+|respond(?: [A-Z][A-Z0-9_]{0,11})*)", value)
    if key == "slots":
        return isinstance(value, str) and (value == "keep" or
            (0 < len(value) <= 5 and re.fullmatch("1?2?3?4?5?", value)))
    if key == "count":
        return type(value) is int and 1 <= value <= 54
    if key in ("x", "z"):
        return type(value) in (int, float) and -40 <= value <= 40
    patterns = {"handle": "[a-f0-9]{32}", "deck": "[a-f0-9]{6}", "card": "[a-f0-9]{6}",
                "player": "[A-Z][a-z]{1,11}", "revision": "[a-f0-9]{32}-[0-9]+",
                "request_id": "[a-f0-9]{32}"}
    return isinstance(value, str) and re.fullmatch(patterns[key], value)


async def ping(**options):
    return await request("ping", timeout=options.pop("timeout", 5), **options)


async def request(action, *, request_id=None, game_port=GAME_PORT, reply_port=REPLY_PORT,
                  timeout=25, **params):
    if request_id is None:
        request_id = uuid4().hex
    if action not in SCHEMA or not valid("request_id", request_id):
        raise ValueError("Invalid action or request ID")
    keys = set(SCHEMA[action].split())
    if action in WRITES:
        keys.add("revision")
    if keys != params.keys() or not all(valid(k, v) for k, v in params.items()):
        raise ValueError(f"{action} requires valid arguments {sorted(keys)}")
    header = dict(protocol=PROTOCOL, request_id=request_id)
    packet = dict(messageID=2, customMessage=dict(header, action=action, **params))

    def matches(msg):
        if action == "ping":
            return msg == dict(header, action="pong")
        return (isinstance(msg, dict) and msg.get("protocol") == PROTOCOL
                and msg.get("request_id") == request_id and msg.get("action") == action
                and (isinstance(msg.get("error"), str) or
                     (valid("revision", msg.get("revision")) and
                      isinstance(msg.get("result"), dict))))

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
                    and matches(frame.get("customMessage")) and not done.done()):
                done.set_result(frame["customMessage"])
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
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("action", nargs="?", choices=SCHEMA, default="ping")
    for name in ("deck", "card", "player", "revision", "request-id", "slots", "command", "text", "handle"):
        parser.add_argument("--" + name)
    parser.add_argument("--count", type=int)
    parser.add_argument("--x", type=float)
    parser.add_argument("--z", type=float)
    args = {k: v for k, v in vars(parser.parse_args()).items() if v is not None}
    args.setdefault("request_id", uuid4().hex)
    try:
        reply = asyncio.run(request(**args, timeout=5 if args["action"] == "ping" else 25))
        print(json.dumps(reply))
        if "error" in reply:
            sys.exit(1)
    except ValueError as exc:
        parser.error(str(exc))
    except TimeoutError:
        sys.exit(f"No matching reply for {args['request_id']}. Check snapshot before retrying.")
    except OSError as exc:
        sys.exit(f"Check TTS on 39999 and editor conflicts on 39998. {exc}")
