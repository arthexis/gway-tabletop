# Tabletop capability audit

The source provider advertises **35** tools over stdio. A declaration does not mean that a particular Global implements the action, that a remote node has registered it or that this conversation has a live TTS connection. Use a trusted local editor session only. Loopback and correlation IDs do not authenticate other local processes.

## Independent utility table

Only on a **new blank offline test table**, install [Utility.lua](lua/Utility.lua) as Global. Never replace a game Global. No automatic integration with Poker, Tomo or Masters. The adapter starts disabled. A host typing `!table on` grants all four utility operations below to the local provider, including **public** announcements and page writes. `!table off`, reload, a seat change or a disconnect revokes the grant and invalidates receipts. Do not enable on an untrusted machine. No remote activation.

Run `py -3 tabletop_mcp.py` as a newline JSON-RPC provider. Example read-only request after MCP initialization

```json
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"table_status","arguments":{}}}
```

Every successful utility reply carries request_id, revision and result. Reads take no arguments. Writes require text, revision and a fresh 32-character lowercase hexadecimal request_id. Use the last utility revision, never a revision from a different adapter. Text is one printable line up to 240 UTF-8 bytes with no angle or square brackets.

| Name | Result and boundary |
|---|---|
| table_status | enabled boolean. A response proves the utility handler ran. A timeout is inconclusive. |
| table_inventory | cards, decks, pieces and zones counts for objects explicitly tagged GWayPublic. Zones are Scripting zones only. Card, Deck and Figurine require resting, face up, hands disabled, no hand membership, no zones and no holder. Missing visibility evidence excludes an object. No contents, names, positions or IDs. Tag only intentionally public objects. |
| notebook_read | exists and body for the managed Grey GWay Rules page only. No other pages or titles returned. |
| notebook_write | accepted after creation or replacement and a read-back check. Must own the unchanged public page in this session. A previous session's page, duplicate, moved index or human edit blocks the operation. No deletion, adoption or color change. |
| chat_announce | accepted after printToAll with a fixed GWay prefix. No impersonation, private destination, slash command or chat history. Acceptance cannot prove client delivery. |

The utility revision tracks write attempts, not object changes. Retry uncertain writes only with identical arguments and ID in the same session. After 128 attempts new writes stop. Do not re-enable to retry. A new session loses tab ownership and prior receipts. No automatic save. A timeout can mean outcome_unknown. A failed read-back may already have changed the page. Inspect locally before further action.

## Coverage and acceptance

| Surface | Implemented contract | Gaps |
|---|---|---|
| Transport | status uses editor 2 → Lua → 4, with request correlation. Local CLI, MCP stdio and offline federation contract tests. | No deployment implied. No general process control. |
| Utility | Five operations above and two host-granted figurine operations below. Lua doubles, provider validation and pinned federation tests. | No live UI acceptance. Identity-bound recipients, page permissions and persistence [#30](https://github.com/arthexis/gway-tabletop/issues/30). |
| Poker Global | snapshot, deck_list, deck_inspect, events, diagnostics, hand_inspect, deck_order, deck_shuffle, deck_cut, deck_draw, deck_deal, card_move, card_flip, deck_collect, poker_state, poker_exchange. Private access depends on local view and phase. | No generic ownership, focus or selection. A local face check does not verify remote play. |
| Custom Global | game_state, game_hand and game_play. Logical zones, rounds and assigned Blue actions only. | Masters fixture semantics only. The separate #26 gallery does not implement game actions or MCP focus. |
| Tomo | Local gestures, Notebook, turns of cards, groups, pawns, marks and save callbacks in its own Global. | No external handler. No remote unlocked catalog, Pase or Suerte executor. See [#19](https://github.com/arthexis/gway-tabletop/issues/19) and [#31](https://github.com/arthexis/gway-tabletop/issues/31). |
| Persistence and recovery | Local update-global checks a selected save. Prior human testing verified an updater reload. | [Owner-assisted fresh copies and reload](LIFECYCLE.md) require local participation. No unattended disk save or engine restart. [#29](https://github.com/arthexis/gway-tabletop/issues/29) tracks fresh-copy verification and recovery. |

The [editor protocol](https://api.tabletopsimulator.com/externaleditorapi/) offers script retrieval (0) independently of a custom Lua handler. Save & Play (1) replaces scripts and reloads the last save, losing unsaved changes. Game Saved (6) is a notification from TTS. Neither supplies a save-to-new-slot request. Arbitrary execution (3) is excluded. Rewind checkpoints, object reload and onSave serialization are not a new disk save. No documented general engine start/stop was found. Without an editor even editor-side recovery is unavailable.

Native references include [Notes](https://api.tabletopsimulator.com/notes/), [Notebook audiences](https://kb.tabletopsimulator.com/player-guides/notebook/), [base functions](https://api.tabletopsimulator.com/base/) and [events](https://api.tabletopsimulator.com/events/). Validate real tab indices, tag and hand visibility, duplicate receipts, seat revocation and chat rendering in a disposable table only when explicitly authorized.

## One public figurine · #31

Use a dedicated blank solo utility fixture with no hiding scripts, active hiders or custom game rules. TTS has no complete getter for scripted invisibility. The host must verify the piece is public. Do not use this with a private table. Neither call accepts a GUID, world coordinates, chat text or a recipient. Both require execute admission.

1. Put one unscripted native Figurine on the open table. Disable hands for it. Add GWayPublic, leave it unlocked, face up and stationary. Optionally place it inside one public GWayPublic Scripting zone.
2. Enable the utility with !table on. As host select exactly this piece and type !piece inspect for observation only, or !piece highlight for observation and one public two-second gold outline. Keep it selected. !piece off revokes the grant. Each grant lasts at most 30 seconds. The handle is an opaque selector, not authentication.
3. Call object_inspect with no arguments. It returns only a handle, rounded yaw in degrees, public_zone and highlight_allowed plus the normal receipt and revision. No identity, position, list of selected objects, zone name or contents. To consume a highlight use object_highlight with that handle, revision and a fresh request_id. An accepted receipt records the native call, not guaranteed client rendering. Retry only with the same ID and arguments within the session. After uncertainty inspect locally before another grant.
4. Test deselection, moving the piece, a hand, a differently tagged zone, two overlapping zones, disconnected host, a stale handle and expiry. Expect refusal and no second highlight. Never operate game saves for this test. The new Utility source requires separate pin review before any reload workflow.

The adapter checks [selection](https://api.tabletopsimulator.com/player/instance/#getselectedobjects), all hand memberships and [zone.getObjects(true)](https://api.tabletopsimulator.com/object/#getobjects) because getZones alone can omit tag-incompatible zones. It rejects scripted objects and hidden-zone fixtures. [highlightOn](https://api.tabletopsimulator.com/object/#highlighton) has a fixed duration. No movement, rotation, game effects or private chat are implemented.

## Native turn observation · #31

With the standalone utility adapter already enabled, the host can type `!table turns on` to add a public native_turn field to table_inventory. Turn sharing is off by default. Use `!table turns off` to revoke it. Reset, reload, a seat change or disconnection also clears permission. The provider cannot opt in remotely.

[Turns](https://api.tabletopsimulator.com/turns/) is sampled at read time. Disabled yields state disabled. A recognized playing color yields active and color. Missing or ambiguous information yields unknown. No order, player identity, hand contents or game-specific permissions are inferred. Changes do not advance the utility write revision. No turn changes are made.

On an isolated table compare two native turn colors, disable Turns, revoke sharing and change seats. Physical verification is pending. This modified Global requires independent pin review before use with owner-assisted reload in #34.
