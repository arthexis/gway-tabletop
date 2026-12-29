"""GWay node provider. Only the local bridge may access TTS editor sockets."""

import asyncio
import json
import re
import sys
from uuid import uuid4

import bridge
import lifecycle

VERSION = "2025-03-26"
MAX_FRAME = 32768
# Private observations require the same admission as mutations.
TOOLS = {
    "table_plan": ("table_plan", "Read a short-lived host choice, allowed actions and effects. No hand contents."),
    "table_commit": ("table_commit", "Commit one host-prepared lab operation. Stop on uncertain results."),
    "events_since": ("events", "Resume poker events after a snapshot revision. Refresh snapshot on a gap."),
    "editor_probe": ("editor_probe", "Check editor response independently from Lua. Returns no script contents."),
    "save_prepare": ("save_prepare", "Ask the armed owner console to observe one new manual TTS save. No disk save command."),
    "save_verify": ("save_verify", "Check the local ticket receipt. Never returns paths or contents."),
    "reload_preview": ("reload_preview", "Check eligibility for a locally confirmed Save & Play of the fresh copy."),
    "reload_request": ("reload_request", "Request local confirmation to reload the active fresh copy. Unsaved changes are discarded. Check save_verify."),
    "table_status": ("table_status", "Observe whether the standalone utility adapter is enabled. No process control."),
    "table_inventory": ("table_inventory", "Public object counts and optional host-shared native turn color."),
    "object_inspect": ("object_inspect", "Inspect only the host-granted public figurine. No arbitrary target."),
    "object_highlight": ("object_highlight", "Consume one host-approved two-second public highlight."),
    "notebook_read": ("notebook_read", "Read only this session's managed public Grey GWay Rules tab."),
    "notebook_write": ("notebook_write", "Create or replace only this session's managed public Grey GWay Rules text."),
    "chat_announce": ("chat_announce", "Send plain text to everyone as GWay, never as a player. Public only."),
    "game_state": ("game_state", "Custom game public zones, turn, Gold and Wound counts."),
    "game_hand": ("game_hand", "Read only the custom game's assigned Blue hand."),
    "game_play": ("game_play", "Play one Blue command in the custom game with the current revision."),
    "poker_state": ("poker", "Read the draw phase. Assistant cards only on its turn, both hands at showdown."),
    "poker_exchange": ("exchange", "Discard once by ascending 1-based positions, e.g. 135 or keep. Never disclose choices before showdown."),
    "events": ("events", "Last 32 reconciled changes. Refresh snapshot after gaps or epoch changes."),
    "diagnostics": ("diagnostics", "Developer view only. Return counts without private identifiers."),
    "status": ("ping", "Check TTS Global ping without changing the table."),
    "deck_list": ("list", "List managed table decks and their counts."),
    "snapshot": ("snapshot", "Read the revision, counts, table handles and public faces."),
    "deck_inspect": ("inspect", "Read deck size and orientation without its order."),
    "deck_order": ("order", "Read private deck order in referee or developer view."),
    "hand_inspect": ("hand", "Read a hand allowed by the locally selected view."),
    "deck_shuffle": ("shuffle", "Shuffle one deck and verify its order changed."),
    "deck_cut": ("cut", "Split a deck leaving at least two cards per pile."),
    "deck_draw": ("draw", "Draw one card to clear table coordinates x,z."),
    "deck_deal": ("deal", "Deal count cards to the specified seat."),
    "card_move": ("move", "Move a loose table card to x,z."),
    "card_flip": ("flip", "Turn over a loose table card."),
    "deck_collect": ("collect", "Collect all active cards including hands. Leave reserve jokers."),
}
PUBLIC = {"table_status", "table_inventory", "notebook_read", "game_state", "events", "status", "deck_list", "snapshot", "deck_inspect"}
FIELDS = {
    "ticket": {"type":"string","pattern":"^[a-f0-9]{32}$","description":"Short-lived ticket from the local host console."},
    "copy_id": {"type":"string","pattern":"^[a-f0-9]{32}$","description":"Opaque verified copy receipt."},
    "text": {"type": "string", "minLength": 1, "maxLength": 240,
             "description": "Public plain text, one line up to 240 UTF-8 bytes without markup."},
    "command": {"type": "string", "maxLength": 128,
                "description": "choose N, draw, summon ID, gold ID, power IDs, challenge IDs, respond [IDs], bury ID, destroy ID, end"},
    "handle": {"type":"string", "pattern":"^[a-f0-9]{32}$", "description":"Use only the current object_inspect handle."},
    "slots": {"type": "string", "minLength": 1, "pattern": "^(keep|1?2?3?4?5?)$"},
    "deck": {"type": "string", "pattern": "^[a-f0-9]{6}$"},
    "card": {"type": "string", "pattern": "^[a-f0-9]{6}$"},
    "player": {"type": "string", "pattern": "^[A-Z][a-z]{1,11}$"},
    "count": {"type": "integer", "minimum": 1, "maximum": 54},
    "revision": {"type": "string", "pattern": "^[a-f0-9]{32}-[0-9]+$",
                 "description": "Use the revision from a fresh snapshot."},
    "request_id": {"type": "string", "pattern": "^[a-f0-9]{32}$",
                   "description": "Unique mutation ID. Preserve it and all arguments on retry."},
    **{k: {"type": "number", "minimum": -40, "maximum": 40} for k in ("x", "z")},
}
ERRORS = frozenset("""outcome_unknown order_disabled disabled invalid_arguments request_conflict busy stale_revision
invalid_identity missing_card moving overlapping_hands invalid_index foreign_cards
locked_object check_reserve forbidden unknown_deck unknown_target invalid_count
unknown_hand place_one_card_on_table check_table timeout_check_table""".split())


def fields(action):
    if action in lifecycle.FIELDS:
        return lifecycle.FIELDS[action]
    keys = bridge.SCHEMA[action].split()
    if action in bridge.WRITES:
        keys.extend(("revision", "request_id"))
    return keys


def declarations():
    for name, (action, description) in TOOLS.items():
        keys = ["revision"] if name == "events_since" else fields(action)
        properties = {k: FIELDS[k] for k in keys}
        if action == "cut":
            properties["count"] = dict(FIELDS["count"], minimum=2, maximum=52)
        yield dict(name=name, description=description,
                   inputSchema=dict(type="object", properties=properties,
                                    required=keys, additionalProperties=False),
                   annotations=dict(readOnlyHint=name in PUBLIC,
                                    destructiveHint=action in bridge.WRITES or action in lifecycle.WRITES))


def require(ok):
    if not ok:
        raise ValueError("invalid response")


def count(n):
    require(type(n) is int and 0 <= n <= 54)
    return n


def card(value):
    require(isinstance(value, str) and re.fullmatch(
        r"(?:[A2-9JQK]|10)[SHDC]|JOKER_(?:RED|BLACK)", value))
    return value


def mapping(value, key, sanitize):
    # TTS may serialize an empty Lua table as an empty array.
    if value == []:
        return {}
    require(type(value) is dict and len(value) <= 54)
    result = {}
    for k, v in value.items():
        require(bridge.valid(key, k))
        result[k] = sanitize(v)
    return result


def sanitize(name, data):
    require(type(data) is dict)
    if name == "table_plan":
        adapter, op = data["adapter"], data["operation"]
        effects = {
            "inspect": "observe", "join": "ordered_pile", "move": "center",
            "rotate": "yaw_plus_90", "deposit": "empty_zone", "extract": "top_to_center",
            "play": "reveal_to_center", "focus": "host_overlay", "notify": "host_message",
            "cruzar": "cross_one_visible_material",
        }
        generic = {
            "lock": "lock_owned_figure", "unlock": "unlock_owned_figure",
            "roll": "roll_public_d6", "handup": "raise_empty_first_hand",
            "handdown": "restore_empty_first_hand", "ping": "ping_public_target",
            "camera": "host_camera", "nextturn": "pass_native_turn",
            "note": "update_host_count_tab", "score": "show_public_counter",
            "mark": "draw_one_line", "erase": "remove_owned_line",
            "guard": "prevent_delete_and_cut_30s", "spawn": "one_test_cube",
            "remove": "remove_owned_cube", "increment": "counter_plus_one",
            "decrement": "counter_minus_one", "start": "start_stopwatch",
            "pause": "pause_stopwatch", "resume": "resume_stopwatch",
        }
        allowed = {"lab_v3": generic, "lab_v1": ("inspect", "join"), "lab_v2": set(effects) - {"cruzar"},
                   "tomo_v1": ("cruzar",)}
        effects.update(generic)
        require(op in allowed[adapter] and data["bound"] is True and data["audience"] == "public")
        require(type(data["selected"]) is int)
        if adapter == "lab_v3":
            empty = op in ("handup", "handdown", "nextturn", "note", "spawn", "erase")
            require(data["selected"] == (0 if empty else 1) and data["capacity"] == 0)
        else:
            require(1 <= data["selected"] <= 2)
        require(type(data["capacity"]) is int and data["capacity"] in (0, 16))
        members = {key: count(data["members"][key]) for key in ("Card", "Deck", "Figurine")}
        require(sum(members.values()) == count(data["occupied"]) <= data["capacity"])
        out = dict(adapter=adapter, operation=op, bound=True, selected=data["selected"],
                   occupied=data["occupied"], capacity=data["capacity"], audience="public",
                   members=members)
        if adapter == "lab_v1":
            return out
        if adapter != "lab_v3":
            require(data["selected"] == (2 if op == "join" else 1) or op == "inspect")
        if adapter in ("lab_v2", "lab_v3"):
            require(type(data["completed"]) is int and 0 <= data["completed"] <= 1000000)
            out["completed"] = data["completed"]
        # Exactly the local actor's confirmed choice is legal. Do not reflect Lua text.
        if op in ("increment", "decrement", "score"):
            require(type(data["value"]) is int and 0 <= data["value"] <= 999)
            out["value"] = data["value"]
        out.update(actions=[] if op == "inspect" else [op], preview=effects[op],
                   reveals_card=op == "play")
        return out
    if name == "table_commit":
        require(data["verified"] is True)
        if "operation" in data:
            op, value = data["operation"], data["value"]
            limits = {"roll": (1, 6), "increment": (1, 999), "decrement": (0, 998),
                      "start": (0, 86399), "pause": (0, 86399), "resume": (0, 86399)}
            low, high = limits[op]
            require(type(value) is int and low <= value <= high)
            return dict(verified=True, operation=op, value=value)
        return {"verified": True}
    if name == "table_status":
        require(type(data["enabled"]) is bool)
        return {"enabled": data["enabled"]}
    if name == "table_inventory":
        keys = ("cards", "decks", "zones", "pieces")
        require(all(type(data[k]) is int and 0 <= data[k] <= 100000 for k in keys))
        result = {k:data[k] for k in keys}
        if "native_turn" in data:
            turn = data["native_turn"]
            require(type(turn) is dict and turn["state"] in ("active","unknown","disabled"))
            result["native_turn"] = {"state": turn["state"]}
            if turn["state"] == "active":
                require(turn["color"] in ("White","Brown","Red","Orange","Yellow",
                                          "Green","Teal","Blue","Purple","Pink"))
                result["native_turn"]["color"] = turn["color"]
        return result
    if name == "object_inspect":
        require(bridge.valid("handle", data["handle"]) and type(data["yaw"]) is int
                and 0 <= data["yaw"] < 360 and type(data["public_zone"]) is bool
                and type(data["highlight_allowed"]) is bool)
        return {k:data[k] for k in ("handle","yaw","public_zone","highlight_allowed")}
    if name == "notebook_read":
        exists, body = data["exists"], data["body"]
        require(type(exists) is bool and (bridge.valid("text", body) if exists else body == ""))
        return {"exists":exists, "body":body}
    if name in ("chat_announce", "notebook_write", "object_highlight"):
        require(data["accepted"] is True)
        return {"accepted":True}
    if name.startswith("game_"):
        def identifier(key):
            require(type(key) is str and re.fullmatch("[A-Z][A-Z0-9_]{0,11}", key))
            return key

        def integer(n, limit=216):
            require(type(n) is int and 0 <= n <= limit)
            return n

        if name == "game_play":
            require(data["accepted"] is True)
            return {"accepted": True}
        if name == "game_hand":
            cards, wounds = data["cards"], data["wounds"]
            cards, wounds = ([] if cards == {} else cards), ([] if wounds == {} else wounds)
            require(type(cards) is list and len(cards) <= 216 and type(wounds) is list and len(wounds) <= 20)
            return dict(cards=[dict(id=identifier(x["id"]), power=integer(x["power"],3),
                                    effect=integer(x["effect"],3)) for x in cards],
                        wounds=[integer(n,20) for n in wounds])
        require(type(data["game"]) is str and re.fullmatch("[a-z][a-z0-9_]{0,23}", data["game"]))
        require(data["phase"] in ("choose", "turn", "response", "finished"))
        result = dict(game=data["game"], phase=data["phase"], round=integer(data["round"], 10**9),
                      codex=integer(data["codex"]), burial=integer(data["burial"]))
        for key in ("actor", "turn", "winner", "last"):
            if key in data:
                require(data[key] in ("White", "Blue"))
                result[key] = data[key]
        for color in ("White", "Blue"):
            player = data[color]
            field = player["field"]
            if field == []:
                field = {}
            require(type(field) is dict and all(type(t) is bool for t in field.values()))
            result[color] = dict(hand=integer(player["hand"],236), wounds=integer(player["wounds"],20),
                                 gold=integer(player["gold"],10**9),
                                 field={identifier(k): v for k,v in field.items()})
        return result
    if name == "poker_state":
        phase = data["phase"]
        require(phase in ("idle", "human", "assistant", "showdown"))
        result = {"phase": phase}
        if phase == "idle":
            return result
        require(count(data["active"]) in (52, 54))
        result["active"] = data["active"]
        seen = set()
        for seat in (("assistant", "human") if phase == "showdown" else
                     ("assistant",) if phase == "assistant" else ()):
            ids = data[seat]
            require(type(ids) is list and len(ids) == 5)
            result[seat] = [card(x) for x in ids]
            for key in result[seat]:
                require(key not in seen and (data["active"] == 54 or not key.startswith("JOKER")))
                seen.add(key)
        if phase == "showdown":
            require(data["winner"] in ("human", "assistant", "tie"))
            result["winner"] = data["winner"]
            for k in ("human_rank", "assistant_rank"):
                require(data[k] in ("high_card", "pair", "two_pair", "trips", "straight",
                                    "flush", "full_house", "quads", "straight_flush", "five_kind"))
                result[k] = data[k]
        return result
    if name == "events":
        rows = data["entries"]
        require(type(rows) is list and 1 <= len(rows) <= 32 and type(data["truncated"]) is bool)
        clean = []
        for row in rows:
            require(type(row) is dict and type(row["seq"]) is int and row["seq"] >= 1
                    and (not clean or row["seq"] == clean[-1]["seq"] + 1)
                    and row["kind"] in ("sync", "operation", "reconcile", "drop",
                                        "randomize", "group", "split", "zone", "setup"))
            clean.append(dict(seq=row["seq"], kind=row["kind"]))
        require(data["truncated"] == (clean[0]["seq"] > 1))
        return dict(entries=clean, truncated=data["truncated"])
    if name == "diagnostics":
        require(type(data["sequence"]) is int and data["sequence"] >= 1
                and type(data["retained"]) is int and 0 <= data["retained"] <= 128
                and count(data["active"]) in (52, 54))
        return {k: data[k] for k in ("active", "sequence", "retained")}
    if name in ("deck_list", "snapshot"):
        result = {"decks": mapping(data["decks"], "deck", count)}
        if name == "snapshot":
            require(type(data["playing"]) is bool)
            result.update(playing=data["playing"], active=count(data["active"]),
                          reserve=count(data["reserve"]),
                          cards=mapping(data["cards"], "card",
                                        lambda v: v if v == "hidden" else card(v)),
                          hands=mapping(data["hands"], "player", count))
            require(result["active"] in (52, 54) and
                    result["active"] + result["reserve"] == 54 and
                    sum(result["decks"].values()) + len(result["cards"])
                    + sum(result["hands"].values()) == result["active"])
        return result
    if name == "deck_inspect":
        require(type(data["face_down"]) is bool)
        return dict(count=count(data["count"]), face_down=data["face_down"])
    if name in ("deck_order", "hand_inspect"):
        key = "order" if name == "deck_order" else "cards"
        values = data[key]
        if values == {}:
            values = []
        require(type(values) is list and len(values) == count(data["count"]))
        ids = [card(x) for x in values]
        require(len(set(ids)) == len(ids))
        return {"count": len(ids), key: ids}
    require(data["verified"] is True and count(data["active"]) in (52, 54))
    return dict(verified=True, active=data["active"])


async def invoke(name, args):
    if type(name) is not str or name not in TOOLS or type(args) is not dict:
        return {"error": "invalid_tool_call"}
    action = TOOLS[name][0]
    if action in lifecycle.FIELDS:
        return await asyncio.to_thread(lifecycle.operation, action, args)
    if name == "events_since":
        if (set(args) != {"revision"} or not bridge.valid("revision", args["revision"])
                or len(args["revision"]) > 48):
            return {"error": "invalid_arguments"}
        page = await invoke("events", {})
        if "error" in page:
            return page
        epoch, seq = args["revision"].split("-")
        rows = page["result"]["entries"]
        gap = (epoch != page["revision"].split("-")[0]
               or not rows[0]["seq"] - 1 <= int(seq) <= rows[-1]["seq"])
        page["result"] = dict(refresh=gap, entries=[] if gap else
                              [row for row in rows if row["seq"] > int(seq)])
        return page
    if (set(args) != set(fields(action)) or
            not all(bridge.valid(k, v) for k, v in args.items()) or
            (action == "cut" and not 2 <= args["count"] <= 52)):
        return {"error": "invalid_arguments"}
    params = dict(args)
    request_id = params.pop("request_id", None) or uuid4().hex
    receipt = {"request_id": request_id}
    try:
        reply = await bridge.request(action, request_id=request_id, timeout=6, **params)
        if name == "status":
            return {"connected": True}
        if "error" in reply:
            code = reply["error"]
            return dict(receipt, error=code if code in ERRORS else "invalid_reply")
        data = reply["result"]
        if name == "deck_order" and "order" not in data:
            return dict(receipt, error="order_disabled")
        require(bridge.valid("revision", reply["revision"]))
        if name == "table_commit":
            require(args["revision"].endswith("-1")
                    and reply["revision"] == args["revision"][:-1] + "2")
        result = sanitize(name, data)
        if name == "events":
            require(result["entries"][-1]["seq"] == int(reply["revision"].split("-")[1]))
        return dict(receipt, revision=reply["revision"], result=result)
    except ConnectionRefusedError:
        return {"connected": False} if name == "status" else dict(receipt, error="offline")
    except (OSError, ValueError, KeyError, TypeError):
        # Never expose raw exceptions, editor events or ambiguous write outcomes.
        code = "outcome_unknown" if action in bridge.WRITES else "provider_unavailable"
        return dict(receipt, error=code)


def error(rid, code, message):
    return dict(jsonrpc="2.0", id=rid, error=dict(code=code, message=message))


async def dispatch(req, *, session_check=None):
    if (type(req) is not dict or req.get("jsonrpc") != "2.0"
            or type(req.get("method")) is not str):
        return error(None, -32600, "Invalid request")
    if "id" not in req:
        return None  # A notification can never execute a tool.
    rid = req["id"]
    if type(rid) not in (str, int):
        return error(None, -32600, "Invalid request")
    method = req["method"]
    if method == "initialize":
        result = dict(protocolVersion=VERSION, capabilities={"tools": {}},
                      serverInfo=dict(name="gway-tabletop", version="1"))
    elif method == "ping":
        result = {}
    elif method == "tools/list":
        result = {"tools": list(declarations())}
    elif method == "tools/call":
        params = req.get("params")
        if type(params) is not dict:
            return error(rid, -32602, "Invalid params")
        name = params.get("name")
        if session_check is None:
            data = await invoke(name, params.get("arguments", {}))
        elif name == "status":
            # A correlated ping says nothing about permission to operate a table.
            data = await invoke(name, params.get("arguments", {}))
            data["session"] = session_check()
        elif session_check() != "unlocked":
            data = {"error": "session_unavailable"}
        else:
            data = await invoke(name, params.get("arguments", {}))
            if session_check() != "unlocked":
                write = type(name) is str and name in TOOLS and (TOOLS[name][0] in bridge.WRITES or name in lifecycle.WRITES)
                data = {"error": "outcome_unknown" if write else "session_unavailable"}
        result = {"content": [{"type": "text", "text": json.dumps(data)}],
                  "isError": "error" in data}
    else:
        return error(rid, -32601, "Method not found")
    return dict(jsonrpc="2.0", id=rid, result=result)


def main(*, session_check=None):
    stream = sys.stdin.buffer
    while raw := stream.readline(MAX_FRAME + 1):
        if len(raw) > MAX_FRAME:
            return
        try:
            reply = asyncio.run(dispatch(json.loads(raw), session_check=session_check))
        except (ValueError, RecursionError):
            reply = error(None, -32700, "Parse error")
        if reply is not None:
            sys.stdout.buffer.write(json.dumps(reply, separators=(",", ":")).encode() + b"\n")
            sys.stdout.buffer.flush()


if __name__ == "__main__":
    main()
