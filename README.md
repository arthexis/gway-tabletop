# gway-tabletop

Local Python and Lua bridge for Tabletop Simulator and GWay MCP.
[Roadmap and acceptance criteria](https://github.com/arthexis/gway-tabletop/issues/1).

## P0 probe

On the Windows host with Python 3.11 or newer, open a dedicated blank test save
in Tabletop Simulator. Close external editor integrations using TCP 39998.
Paste [Global.lua](lua/Global.lua) into Scripting → Lua Editor → Global, then
Save & Play. Use a copy because this replaces Global and reloads the save.

From the repository root run `py -3 bridge.py` twice. Each invocation should
print a JSON pong with protocol `gway-tabletop/1` and a different 32-character
hex request ID, then exit successfully. Record the game build and output on
issue #1. Load a blank save without the handler and verify a timeout within
five seconds. With TTS closed, expect a connection failure.

The probe binds 127.0.0.1:39998 before sending one custom message (ID 2) to
127.0.0.1:39999. It expects one UTF-8 JSON document per connection terminated
by EOF and accepts only a matching custom reply (ID 4) up to 8192 bytes.
The request ID correlates replies and provides no authentication.
Keep both ports local. Never forward the editor API to the network.
See the [external editor protocol](https://api.tabletopsimulator.com/externaleditorapi/).

## P1 local poker deck

Use Python 3.11+ and a fresh output folder. The local generator writes
GWayPoker.json, faces.png and back.png there. Regenerating replaces those
three files. The transport probe still uses the standard library alone.

```powershell
py -3 -m pip install "Pillow>=10.1,<14"
py -3 poker.py .\poker54
py -3 poker.py .\poker52 --no-include-jokers
```

The first command after installation creates 54 cards by default. The second
uses `include_jokers=False`, placing both jokers outside the 52-card deck.
Copy one JSON file into the game's `Saves\Saved Objects` directory and keep its
image folder in place. Local file URLs are intended for solo host testing.
Load Global.lua as above, then spawn GWayPoker once from Saved Objects on a
clear table with at least 12 units free to the right. Save the game.

As host, right-click the table and choose **Poker: 52 cards** or **Poker: 54
cards**. Wait for confirmation. The two reserve jokers are locked separately.
Use **Poker: begin hand** before dealing manually. Collect the active cards in
one pile before **Poker: end hand**. The explicit hand flag persists across
saves. Automatic tracking of manual play belongs to P4.

Each card carries its logical ID in GM Notes. Use one managed set per save.
Keep reserve cards on the table and do not mix in other cards or move cards
during setup. A timeout may leave a partial change. Inspect the table and
collect all 54 cards into one deck before retrying if necessary. No missing
card is silently regenerated. External controls start disabled.

### Live acceptance checklist

1. Verify both generated variants, including red and black joker faces,
   orientation, common backs, and reload with images present.
2. Toggle 54 → 52 → 52 → 54 twice. Verify reserve locks, counts and no clones.
3. Begin a hand, save and reload. Verify setup is blocked. Split the deck,
   leave a single card, regroup and end the hand. Check setup works again.

## Automated checks

With Pillow installed, run `python -m unittest discover -s tests -v`,
`lua tests/global.lua`, `lua tests/poker.lua` and `lua tests/operations.lua` from the repository root.
These use a simulated TCP peer and Lua test doubles for the game engine.

## P2 local operations

Use a dedicated solo save with one managed deck on a clear table. Install the
matching Global.lua first, sit as a player and right-click the table as host.
Choose **Poker: toggle local bridge**. This allows local processes to control
the table and read your hand until toggled off or the save is reloaded.
Leave the editor ports on loopback. Do not enable this on an untrusted PC.
No MCP server is started. The host can still run the ping probe at any time.

With one unsplit deck, try this from the repository root in PowerShell.

```powershell
$s = py -3 bridge.py snapshot | ConvertFrom-Json
$s.result | ConvertTo-Json -Depth 5
$deck = @($s.result.decks.psobject.Properties.Name)[0]
py -3 bridge.py inspect --deck $deck
$id = [guid]::NewGuid().ToString('N')
py -3 bridge.py shuffle --deck $deck --revision $s.revision --request-id $id
$s = py -3 bridge.py snapshot | ConvertFrom-Json
py -3 bridge.py deal --deck $deck --player White --count 2 --revision $s.revision
py -3 bridge.py hand --player White
$s = py -3 bridge.py snapshot | ConvertFrom-Json
py -3 bridge.py collect --revision $s.revision
```

Replace White with your seat. Use **Poker: begin hand** before dealing and
**Poker: end hand** after collecting to lock joker setup during play.
Every write requires `--revision` from a fresh read. Refresh handles after
splitting or grouping cards. Choose clear coordinates on the table.

| Action | Additional arguments | Effect |
| --- | --- | --- |
| list | | Table deck GUIDs and counts |
| snapshot | | Active count, reserves, table decks, loose cards, hand counts and hand lock |
| inspect | --deck GUID | Count and orientation. Host must explicitly enable **Poker: toggle deck order** for ordered IDs |
| hand | --player White | Only the enabling host's hand |
| shuffle | --deck GUID | Verify changed order |
| cut | --deck GUID --count 10 | Split into two piles, at least two cards each |
| draw | --deck GUID --x -6 --z 1 | Draw one top card to the table |
| deal | --deck GUID --count 2 --player White | Deal to one valid hand zone |
| move | --card GUID --x -9 --z 2 | Move one loose table card |
| flip | --card GUID | Turn over one loose table card |
| collect | | Combine active piles, loose cards and hands, leaving both locked reserves alone. Keep at least one active object on the table |

The bridge serializes writes. Reusing the same mutation ID and arguments
returns its original receipt within the last 128 completed writes of the
enabled session. Reuse with changed arguments fails. A reload or disabling
the bridge clears receipts. A stale revision requires a new read.
An uncertain outcome (timeout or connection failure) can be partial. Inspect
the table before issuing another command. Never automatically retry with a
new ID. Manual changes are compared at scan time. Avoid touching the table
during operations. A shuffle that preserves the exact order cannot be
confirmed and times out.

For live acceptance repeat with 52 and 54 active cards. Verify split sizes,
draw and flip a loose card, check the host hand, collect and compare counts.
Repeat the same deal with the original ID and revision and verify only one
deal occurred. Disable controls and confirm snapshot returns disabled.

## P3 GWay Remote provider

The provider speaks newline-delimited MCP JSON-RPC over stdio (2025-03-26).
It uses only Python 3.11+ and the standard library. The existing GWay gateway
authenticates the caller, adds and consumes the routing argument `node`, and
enforces OAuth before dispatch. Restrict direct stdio access to the trusted
operator. A local caller can otherwise invoke every declared tool.

| GWay scope | Federated names (prefix each with `tabletop__`) |
| --- | --- |
| gway:read | status, deck_list, snapshot, deck_inspect |
| gway:execute for private reads | hand_inspect, deck_order |
| gway:execute for mutations | deck_shuffle, deck_cut, deck_draw, deck_deal, card_move, card_flip, deck_collect |

The read projection drops order even if local order inspection is enabled.
A snapshot includes visible loose card faces, table handles, counts and
revision. Hand values are restricted to the enabling host by Lua. Order also
requires the explicit local order toggle. Use a trusted solo test save.
Status pings Global and can succeed while table controls are disabled.

### Offline Windows smoke test

From the checkout, run the following in PowerShell. It lists all 13 local
names without contacting a game or registering anything.

```powershell
@(
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"test","version":"1"}}}'
  '{"jsonrpc":"2.0","method":"notifications/initialized"}'
  '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
) | py -3 tabletop_mcp.py
```

After registration a client can read `tabletop__snapshot` with a registered
node ID, then use the returned revision and deck GUID in `tabletop__deck_deal`.
This is an illustrative argument object. Supply real values and a fresh ID.

```json
{"node":"test-host","deck":"abcdef","player":"White","count":2,
 "revision":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb-1","request_id":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}
```

Allow six seconds for the local editor exchange within the GWay stdio budget.
A write may continue in Lua after an MCP timeout. On `outcome_unknown` or a
transport failure, inspect the table. Reconcile using the original request ID
and unchanged arguments within the same enabled session. Never generate a new
ID for an uncertain write. There are no automatic retries. Receipts live in
Lua, with the P2 retention and reload limits above.

### Registration artifacts (inactive)

Use an immutable, trusted checkout pinned to a full commit. Choose one executable.

- `gway-tabletop-mcp` starts the provider beside the game on a POSIX host with
  /usr/bin/python3 and shared loopback. Keep the launcher beside its modules.
- `gway-tabletop-windows` connects the POSIX node to a separately provisioned
  Windows host over SSH stdio. It requires a protected /etc/gway-tabletop/ssh_config
  with a fixed tabletop-windows alias, dedicated identity and pinned host key.
  Restrict that key on Windows to a forced command running the matching
  tabletop_mcp.py with a fixed Python path and no forwarding or shell.
  The literal command name sent over SSH is gway-tabletop-mcp. Do not expose
  the game's editor ports. SSH availability is required for discovery in this
  configuration. Distinguish a missing SSH route from a reachable provider
  reporting the game offline.

Preview the node registry v1 manifest from the pinned checkout on POSIX.

```sh
python3 provider_manifest.py --revision "$(git rev-parse HEAD)" --executable "$PWD/gway-tabletop-windows"
```

The renderer prints JSON only. An authorized installation would publish it as
root-owned /etc/gway-mcp-providers/tabletop.json on the chosen node. Neither
tests nor this command install files, create SSH access or alter Watchtower.

Run `PYTHONPATH=.:/path/to/gway-remote python tests/gway_contract.py` as a
non-root user on Linux. CI pins the GWay Remote checkout in test.yml.
The contract test uses real discovery, routing and stdio with simulated game
responses. Live Windows SSH, OAuth admission and TTS acceptance are separate.
