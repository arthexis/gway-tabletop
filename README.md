# gway-tabletop

[Build a private art-only deck from a curator manifest](ART_DECK.md) with a script-free scene, standalone object and copy-only revisions.

Local Python and Lua bridge for Tabletop Simulator and GWay MCP.
[Roadmap and acceptance criteria](https://github.com/arthexis/gway-tabletop/issues/1).

## Existing saved tables

[Preview a reviewed upgrade, create a copy, verify or roll back](SAVE_UPGRADE.md) with `save_upgrade.py`. TTS can stay open. Load the verified copy manually. The original slot remains untouched.

## Local Global updater (Windows, Python 3.11+ and Git)

Use a trusted checkout after review. Save a separate **local JSON** copy of
the live table first. Finish any hand. Close the in-game editor after saving
all edits, external editor plug-ins and bridge clients. Keep the copy open.
Do not move objects or change tables during the check. Save & Play reloads
the last save and discards unsaved changes.

From a clean full clone in PowerShell, use the merged sources on main.

```powershell
git switch main
git pull --ff-only origin main
$save = Read-Host 'Full path of your local TS_Save_#.json copy (without quotes)'
py -3 tabletop.py update-global --save "$save" --to tomo --dry-run
```

Verify the table name, save path, commit and SHA-256 against the reviewed
[manifest](tabletop.py). The default is dry-run. To update, use the following.

```powershell
py -3 tabletop.py update-global --save "$save" --to tomo --apply
```

1. At the NOW prompt, use TTS Save Game to overwrite that same copy within
   120 seconds. Wait for the private script backup under
   `$HOME\.gway-tabletop\backups`. It includes object scripts and XML and
   should stay private. Keep your original game save separately.
2. Recheck the table and confirm no pending edits. Type the exact
   `SAVED CLEAN ...` phrase shown in the local terminal, or cancel.
3. Wait for verified readback. Check the TTS console and table before saving
   the updated copy. If reload is unverified, inspect TTS and the original
   save before retrying. No automatic retry or restore occurs.

If the manual save check stopped, first inspect the selected file and
keep the previous copy. To observe a deliberate save of the separate local
copy without requesting Save & Play, use this diagnostic instead of --apply.

```powershell
py -3 tabletop.py update-global --save "$save" --to tomo --check-save
```

At NOW, manually save the same local copy in TTS. The command sends only
editor read requests. It waits up to ten seconds after event 6 for a stable,
changed modification time. Identical bytes with a new timestamp are fine.
The title and every saved Lua/XML pair must match exactly between files.
Editor-only omissions cannot authorize changes on disk. On failure, check
the timestamp, title or GUID/field diagnostic before any further attempt.
Never touch timestamps or clear XML to get past a check.

Use `--to poker` for the pinned Poker update. The tool accepts only known
Poker or Tomo source digests, with CRLF normalized for source identification.
The editor may omit exactly the last LF of an otherwise byte-identical,
known Global Lua file. If the editor omits Global UI or sends an empty
string, only XML 1.0 whitespace and well-formed comments can be absent.
The dry run identifies these cases. It still stops for elements, CDATA,
text, entities, malformed comments or any object difference. Never clear
the XML or force Save & Play. After a successful dry run, use the same
PowerShell --apply command above and follow the save and confirmation prompts.
The backup includes both raw editor entries and the exact saved Global.
The updater sends the original saved XML alongside the new Lua. Subsequent
editor reads must match their respective preflight and reload snapshots.
An omitted UI cannot prove byte-for-byte retention by TTS. Keep the original
save and verify the XML in a separate updated save before replacing it.
It rejects customized Lua, pending differences in scripts or XML, active
Poker saves, and Tomo-to-Poker conversion. It checks the saved
[top-level objects](https://kb.tabletopsimulator.com/custom-content/save-file-format/)
against the complete live script list. Unusual scripted containers can
therefore stop the update. It never writes the save file directly.

The [External Editor API](https://api.tabletopsimulator.com/externaleditorapi/)
uses loopback 39999 and callback 39998, shared with the bridge. Only requests
0 and 1 are sent. Save & Play lists only Global with its unchanged XML.
The callback and a fresh read must both match the complete expected snapshot.
TTS supplies no authenticated session ID, editor dirty flag, unique table
ID, correlated request ID or atomic compare-and-swap. An observed save event
plus a changed selected file helps identify the table but cannot disambiguate
identical sessions or invisible editor buffers. Stop on doubt. Keep both
ports private on a trusted machine. Never forward them or publish this
command as an MCP tool. A future integration could offer read-only version
comparison and leave explicit confirmation and reload on the host.

### Remember one trusted local save

Use a separate private local copy with a unique save name. Bind only a known
Global of the selected rulebook, after saving scripts and closing editors.
A one-time binding verifies a deliberate save to that slot. Check the displayed
path and title, save over the same slot at NOW, then type YES. No reload occurs.

```powershell
py -3 tabletop.py bind-global --save "$save" --to tomo
```

For later updates from a trusted reviewed checkout on main, stop play and
close editors and bridge clients before running these commands.

```powershell
git pull --ff-only origin main
py -3 tabletop.py update-bound
```

**Running update-bound authorizes Save & Play for the bound copy.** At NOW,
save over that exact slot once in TTS and wait without interacting. A verified
save triggers backup and reload without another phrase. Already current exits
without a reload. After checking the console and table, save the updated slot
in TTS to persist the new version. Keep your independent backup.

The [External Editor API](https://api.tabletopsimulator.com/externaleditorapi/)
reports a save through message 6. It provides no documented command to save
current play, no slot ID in that notification and no way to certify unsent
editor buffers. The tool also requires a stable file rewrite, matching editor
scripts/XML and an unchanged binding before sending message 1. Do not proceed
with unsaved editor buffers, concurrent writers or indistinguishable copies.

The local record at `$HOME\.gway-tabletop\bound-save.json` stores the resolved
path, rulebook, script digest, status and a fingerprint of title, scripts, XML
and sorted native card GUIDs including contained cards. This is a conservative
update check, separate from persistent gameplay identity. Order and positions
may change. At least one card with a distinct GUID is required. Changed card
population, reset, folder, title, scripts or XML requires inspection and a
fresh explicit bind. Never search for a substitute save. If reload fails or
is interrupted, inspect the console and saved version before binding again.
Keep the record private. Use update-global for manual migrations.

## P5.1 · Use the built-in poker deck (experimental)

No Python, image downloads or custom textures are needed to create this
deck. Install [Global.lua](lua/Global.lua) as described below. Use a blank
solo save with the bridge disabled. The existing [custom deck generator](#p1-local-poker-deck)
remains available as an alternative.

1. Place a standard built-in 52- or 54-card poker deck eight units left
   of the table center. Leave the center and right side clear.
2. Select just that deck without holding it. Type `!adopt` in TTS chat as
   host. Alternatively choose **Poker: adopt native copy** in the table
   menu with the source still selected.
3. A face-down **GWay Native Poker** copy appears eight units to the right.
   The original remains unmodified and unmanaged. Put it away before play.
   Only one managed set is supported per save. Do not combine both decks.
4. Check the copy as described below, regroup all cards, then choose
   **Poker: 52 cards** to park the jokers or **Poker: 54 cards** to restore
   them. Save and reload before enabling the bridge.
5. For MCP use, run the Python provider as usual. Adoption is host-local.
   It resets bridge access and does not add any remote spawn tool.

### Native identity check on Windows

The [community CardID mapping](https://steamcommunity.com/app/286160/discussions/0/3763356482606132089/)
is provisional. Passing automated tests verifies a complete permutation, not
the artwork rendered by your TTS build. With controls disabled and no hand
in progress, turn one loose card from the managed copy face up outside all zones.
Let it settle. As host, drag a selection box from empty table space around
only that card and release. Hovering or holding it does not select it.
Keep the selection while opening chat. Only the host receives the result
or the first blocking reason.
Type `!face` for the expected rank, suit and engine CardID. Check all faces
before relying on automatic scoring. Start with KC (0), KD (5), 3C (21),
AS (38) and 8H (41). If a face differs, record the visible face, reported
ID and game version. Use the custom deck until the mapping is corrected.

A 52-card source gets two copies of native joker 52. The two jokers may
look identical. JOKER_RED and JOKER_BLACK are logical game identities.
Existing joker IDs 52 and 53 are preserved on a compatible 54-card source.
Both jokers must match the rest of the deck from the back. Check that
52 → 54 → 52 preserves counts and that adoption cannot repeat on reload.
Unsupported layouts, duplicate suited IDs, scripts, existing GM Notes and
custom sheets are rejected. The copy contains only standard native card
records with game identities. No source object is deleted.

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
saves. P4 reconciles manual changes while the bridge is enabled.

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
`lua tests/global.lua`, `lua tests/poker.lua`, `lua tests/operations.lua`, `lua tests/ranking.lua` and `lua tests/native.lua` from the repository root.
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
Every write requires `--revision` from a fresh read. Refresh loose card handles after every revision. Choose clear coordinates on the table.

| Action | Additional arguments | Effect |
| --- | --- | --- |
| list | | Table deck GUIDs and counts |
| snapshot | | Active count, reserves, table decks, loose cards, hand counts and hand lock |
| inspect | --deck GUID | Count and orientation only |
| hand | --player White | Host seat by default. Other seats require referee or developer view |
| shuffle | --deck GUID | Verify changed order |
| cut | --deck GUID --count 10 | Split into two piles, at least two cards each |
| draw | --deck GUID --x -6 --z 1 | Draw one top card to the table |
| deal | --deck GUID --count 2 --player White | Deal to one valid hand zone |
| move | --card HANDLE --x -9 --z 2 | Move one loose table card |
| flip | --card HANDLE | Turn over one loose table card |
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

See [the isolated action lab](LAB.md) for table_plan, table_commit and events_since (all require execute).

See [generic table tools and capability audit](UTILITY.md) for the standalone utility adapter, host consent and limitations.

See [owner-assisted save verification and Lua lifecycle](LIFECYCLE.md) for the five generic editor tools. Saving a new file remains a local TTS gesture.

The provider speaks newline-delimited MCP JSON-RPC over stdio (2025-03-26).
It uses only Python 3.11+ and the standard library. The existing GWay gateway
authenticates the caller, adds and consumes the routing argument `node`, and
enforces OAuth before dispatch. Restrict direct stdio access to the trusted
operator. A local caller can otherwise invoke every declared tool.

| GWay scope | Federated names (prefix each with `tabletop__`) |
| --- | --- |
| gway:read | table_status, table_inventory, notebook_read, status, deck_list, snapshot, deck_inspect, events, game_state |
| gway:execute for private reads | object_inspect, editor_probe, save_verify, reload_preview, hand_inspect, deck_order, diagnostics, poker_state, game_hand |
| gway:execute for mutations | object_highlight, save_prepare, reload_request, chat_announce, notebook_write, deck_shuffle, deck_cut, deck_draw, deck_deal, card_move, card_flip, deck_collect, poker_exchange, game_play |

The read projection drops order even if local order inspection is enabled.
A snapshot includes visible loose card faces, table handles, counts and
revision. Lua enforces the locally selected view for private reads. Use a trusted solo test save.
Status pings Global and can succeed while table controls are disabled.

### Offline Windows smoke test

From the checkout, run the following in PowerShell. It lists all 35 local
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

For the proposed native Windows node, see [per-user package and registration](WINDOWS_PROVIDER.md). The SSH relay above is a separate POSIX option.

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

## P4 events, reconciliation and privacy

Install the matching Global.lua, bridge.py and provider together. Each enable
starts a fresh session in **player** view. Only the host can select **Poker:
view player**, **Poker: view referee** or **Poker: view developer** from the
table menu. This is a shared local controller, with one active seat and one
view for all trusted execute callers. Use a dedicated test save and restrict
access to local stdio and the TTS editor. The view cannot be selected by MCP.

| View | Hand access | Ordered deck IDs | Diagnostics |
| --- | --- | --- | --- |
| Player | Enabling host only | No | No |
| Referee | Any seat | Yes | No |
| Developer | Any seat | Yes | Active count, receipt count and sequence |

Use `py -3 bridge.py order --deck GUID` or `tabletop__deck_order` for explicit
order inspection. Ordinary deck inspection stays public in all views.
`py -3 bridge.py diagnostics` maps to `tabletop__diagnostics`. Both tools
require execute scope through GWay. Developer view never accepts code.
Only the manual hand lock persists. Load or rewind that reloads Global resets
access, previous receipts, temporary handles and history. Enable again and
read a fresh snapshot. Use **Poker: resync** after manual corrections.

### Reading changes

Use `py -3 bridge.py events` or `tabletop__events` to fetch the last 32
reconciled changes. Records contain only a sequence number and a category.
No disk journal or idle polling is required. Lua coalesces drop, randomize,
container, zone and object lifecycle callbacks. It retries briefly while
objects settle. Every fresh request scans again, including for manual flips
or moves without callbacks. The feed describes observed changes and can
combine several physical actions. It cannot reconstruct intermediate moves
between scans.

1. Start from a snapshot and remember its revision (session prefix and sequence).
2. Read events. Discard entries already seen in this session. On prefix change
   or a gap before the oldest retained entry, discard cached state.
3. Refresh the snapshot before acting. Loose card keys are temporary handles
   scoped to that revision. Never substitute a physical card GUID. Deck GUIDs
   remain usable while the deck object exists.

Snapshots expose public face-up loose cards on an ordinary poker table.
Face-down or non-scripting-zone loose cards are masked. Hand zones return
counts only. Custom invisibility scripts and nonstandard hidden zones need
separate acceptance before use. The feed never returns faces, handles, player
names, command arguments or request IDs.

### Live test

Try both deck sizes on a disposable table. Drop a card, flip it, move it to
a hand and regroup. Verify fresh handles, stale revision rejection and
conservation of 54 physical cards. Check that player view rejects another
seat and order inspection. Switch views, then save and rewind. Confirm the
bridge is disabled and that enabling restores player view with a fresh epoch.

## P5 · Five-card draw against ChatGPT

Use a private, single-player test table with one face-down managed deck
and standard White and Blue hand zones. Sit at White and leave Blue empty
with its hand hidden from White. Keep the area six units left of the deck
clear for discards. Use the same release of Global.lua, bridge and provider.
This is a no-betting showdown with one draw each. No API key or model is
embedded. ChatGPT chooses its own discards through MCP when connected.

1. Choose 52 or 54 cards before play. Enable the local bridge and select
   **Poker: play ChatGPT** from the table menu. The game shuffles, deals five
   to White and five to Blue, and prints numbered cards privately to White.
2. Use the printed slot numbers, independent of physical hand order. Type
   `!draw 13` in TTS chat to replace slots 1 and 3 or `!draw keep` to stand
   pat. Use ascending, distinct digits 1–5. The handler suppresses the command.
   Leave cards in their zones and wait for the ChatGPT turn message.
3. Tell ChatGPT to play its turn on the registered node. It calls
   `tabletop__poker_state`, chooses from its five cards in returned order
   and calls `tabletop__poker_exchange` once with node, slots, the current
   revision and a new 32-character lowercase hex request_id. It should keep
   its hand and choice private until showdown. After confirmation, read
   poker_state again for both final hands, categories and winner.
4. TTS announces the result in chat. Select **Poker: collect or abort** to
   regroup active cards, preserve locked jokers and reset the session.
   A new game always requires a local start. No background agent polls.

For a local test without MCP, use a second operator at the Windows terminal.
The terminal sees Blue's private cards. The example keeps all five.

```powershell
$s = py -3 bridge.py poker | ConvertFrom-Json
if ($s.result.phase -eq "assistant") {
    $s.result.assistant
    $id = [guid]::NewGuid().ToString("N")
    py -3 bridge.py exchange --slots keep --revision $s.revision --request-id $id
    py -3 bridge.py poker
}
```

### Rules and recovery

Each side can replace zero to five cards from the remaining stock. Discards
stay out until collection. Both jokers are fully wild in 54-card mode.
Five of a kind beats a straight flush. The highest legal rank wins, then
kickers. Aces can be low in A-2-3-4-5. Suits never break ties. Natural and
wild hands with identical ranks tie.

Both poker tools require execute scope. Before showdown only Blue's hand is
returned, and only during its turn. Generic tools, including the host hand,
deck order and raw table operations, are blocked for the duration. The host
still controls TTS itself. Use a trusted solo table. Do not stream the private
terminal or tool transcript to an opponent.

Changing hand membership or stock order between turns invalidates play.
Reloading an active hand requires local collection rather than resuming it.
After a timeout check state before retrying with the original arguments and
ID. On an interrupted game re-enable the bridge and collect or abort.
If cards are missing, restore the full managed set before collecting.
Verify live that Blue stays hidden, White's prompts are private, the discard
pile forms face down, and collection restores 52 or 54 cards as configured.

## P6 · Custom games and Masters of the Art

Use a separate, blank test save. The generated Global script is a standalone
alternative to poker. With Python 3.11+ and Pillow installed, run in PowerShell:

```powershell
py -3 custom_game.py games/masters.json .\masters
Get-Content .\masters\Global.lua -Raw -Encoding UTF8 | Set-Clipboard
```

Paste into **Scripting → Lua Editor → Global** and use **Save & Play**.
Keep the output directory in place. The two 9×7 sheets each hold 54 unique
faces plus a hidden row. Local file URLs are for testing on one machine.
For a freeform, unscripted deck only, copy Deck.json into
`Saves\Saved Objects`. Do not also spawn it in the scripted game.

The scripted version keeps the Codex, hands, Burial, Gold, Wounds and bag
in Lua. Only summoned Masters are projected as locked table cards. Tapped
cards rotate. The script controls play, including discards and removals.
Manual movement of the generated objects is unsupported. A large field
may require a larger table. Start with an empty table centered at the origin.

### Play the two-seat prototype

White acts first. Use White and Blue locally, or sit at White and type
`!bridge Blue` as host with Blue empty. That assigns Blue to the local
provider. Disable with `!bridge off`. Load and seat changes revoke access.

| Chat command | Rule |
| --- | --- |
| !hand / !state | Private IDs with Power/Effect, or public state. An asterisk marks tapped cards. |
| !choose 3 | Choose one of nine personal Wounds, White then Blue. Each also receives four Masters. |
| !draw | Take the top card once this turn. |
| !summon ARI1 | Summon one Master from hand for free each turn. Substitute an ID in your hand. |
| !gold ARI1 / !power ARI1 | Tap for one Gold or add printed Power in your color to the hidden bag. |
| !challenge ARI1 TAU2 | Tap one or more ready Masters and add their Power. |
| !respond GEM1 / !respond | Defender may tap ready Masters or pass. Draw until a color repeats. That color wins. Without a pair the initiator loses. |
| !bury ARI1 / !destroy ARI1 | Move your hand card or field card to the shared Burial. |
| !end | Pass the turn. The incoming player gains one Gold per ready Master before untapping. |

No per-turn challenge limit. Drawn counters are consumed and others persist.
The loser receives a random remaining Wound. The ninth brings Enlightenment
and removes that player. The other player wins. Wounds count toward the hand
but stay separate from the 108 Masters and cannot be buried in this prototype.

The local CLI equivalents are `bridge.py game_state`, `bridge.py game_hand`
and `bridge.py game_play --command "choose 3" --revision REV --request-id ID`.
Use the same command text without the exclamation point for MCP.
Only tabletop__game_state is public. tabletop__game_hand and
tabletop__game_play require execute scope. No tool can inspect bag contents,
Codex order or the replay. Keep saves private: they contain the initial seed
and actions. Loading replays accepted moves against the same definition
fingerprint and rebuilds the public field. The deterministic shuffle is for
reproducible testing with a trusted host.

### Define another fixture

Copy [games/masters.json](games/masters.json). Set a unique lowercase game ID,
title, opening draw count, Wound limit and 2–216 cards with unique uppercase
IDs, names, palette groups 1–4 and Power/Effect 0–3. The masters profile
requires Power + Effect = 3. The sandbox profile skips initial Wound selection
and passive income and permits repeated draws and summons. Both share the
two-seat action vocabulary. The definition contains data only.

This fixture uses provisional sign/slot labels and rotating Power values,
nine cards per zodiac sign and 27 per season (Spring through Winter).
Artist identities, individual effects, bonus triggers and seasonal abilities
are not assigned. Effect is displayed as a budget only. Gold is tracked
without a spending rule. P6 tests gameplay infrastructure and replay, not
final card balance.

## El Tomo del Poder

Use a dedicated copy of the adopted save with no active hand or bridge. Keep
the original. Use the local Global updater above with `--to tomo` to install
[Tomo.lua](lua/Tomo.lua) in the copy. This standalone mode has no Poker, Masters or MCP handler.

1. Place 1–4 loose face-up Ofrendas in a connected chain outside zones.
   Use a common heading with optional quarter turns (+90°). The contact
   test uses rotated collider rectangles, height and a 0.02 unit tolerance.
2. As host, drop one face-down card touching or overlapping the chain.
   When it settles, an Amarre forms automatically without selection.
   Only the dropped card turns face up as an Ofrenda if it cannot form
   an Amarre on the public table. Hands, zones, piles and cards being
   manipulated are excluded. Check private chat for Poder.
3. Right-click a Material for **Consultar Poder**, **Cruzar** (+90° once,
   leave one aligned), **Alinear** (all at once) or **Mover amarre**.
   For a move, ping empty table space with Tab at the destination of that
   member. Leave room for the entire group outside zones. Cancel with
   `!cancelar`. This translates locked cards together without pickup or snapping.
4. On the face-down Material use **Revelar Misterio** to dissolve the
   Amarre into visible Ofrendas or **Devolver Misterio a la mano** to send
   only that Material face down to the host's first hand zone. The others
   remain visible Ofrendas. Check your hand-zone settings before play.
   Revealed Ofrendas and visible Materiales cannot flip back or enter hands.
   They can return to a Tomo pile through the explicit return actions.

The script blocks ordinary player flip actions and rotation requests, turns
off hand capture for revealed cards, and reconciles native turns and zone
entry against the last public position. This relies on TTS events. It cannot
prevent a host editing a save, running other scripts or overriding physics.
It never pulls a private card onto the table without a public return point.
Use **Liberar Amarre inválido** only for recovery after a manual disruption.

♠ Daga, ♣ Hilo, ♥ Copa, ♦ Velo. Poker AS displays as AD (As de Daga)
and Poker AD as AV (As de Velo). Poder follows Blackjack for upright visible
Materiales. Count 2–10 at face value, J/Q/K at 10 and jokers at zero.
Start all aces at 1 and promote one to 11 if doing so keeps the sum at
or below 21. Every Amarre counts all aligned visible Materiales. If the minimum
sum exceeds 21, Poder is `21 - (sum - 21) = 42 - sum`. In a five-card Amarre,
10 + 10 + 5 + 4 gives 13 and A + 10 + 5 + 4 gives 20. Crossing a Material
recalculates both ace values and the penalty from scratch. Four tens give Poder 2. A Misterio contributes no numeric value. Physical Windows checks remain pending.

### Poder polarizado

An Amarre starts aligned with a label such as `[20]` or `Espejo [20]`.
Crossing a visible Material removes its numeric contribution. Recompute
the entire Blackjack total and any excess penalty from the upright visible
cards. Crossing the 9♥ alongside an ace gives `[11♥]`. Crossing the 5♠
in a four-card Amarre with two tens changes `[17]` to `[20♠]`.

A crossed visible suited card contributes one suit symbol, or two for
J/Q/K. Each crossed Joker or Misterio contributes exactly one ★. The
Misterio's role alone determines its symbol. Symbols follow saved Material
order (Misterio first), regardless of crossing order. Keep at least one
Material aligned. **Alinear** resets all polarities at once.

**Estado del Tomo** and the read-only Lua `tomoSnapshot().groups` derive
state from live orientations. Pasivo means all three flags are false.
At the first crossing, even a Misterio or Joker, both `active` and
`crossed` become true. With exactly one aligned Material, `fully_crossed`
is also true (Totalmente Cruzado). For a two-card Amarre this happens on
its first crossing. **Cruzar** disappears on crossed cards and on the
last aligned Material. **Alinear** remains available on every
Material while any card is crossed. Alignment returns to Pasivo. No MCP endpoint is added.

### Pases y Suertes

A Pase is a rule-recognized movement of a card or another game component.
**Apuntar** moves a Máscara pawn to a valid new target. Free dragging
alone does not qualify. A Suerte combines several Pases. Wait
for the final settled destination before publishing a single receipt.

- **Hacer una Ofrenda** is a play from the actor's own hand to a new public face-up Ofrenda.
- **Tentar el Velo** takes the top card directly from the Mazo to a new public face-up Ofrenda.
- **Jalar la Palanca** is a Suerte. With prior Ofrendas on the table, place the top card directly from the Mazo face down as the Misterio of a valid Amarre of 2–5 Materiales. A hand-origin Misterio can form an Amarre without triggering this Suerte. The receipt omits the hidden face and never repeats earlier Pases.
- **Forjar un Pacto** is a Pase from the actor's own hand directly to another player's hand. The message identifies the two characters only. Custody does not change original ownership or ink.

Native draws require a previously observed top GUID matching the departing
card. Unknown origins, bottom draws, stale seat bindings, repositioning and
reload stay silent. Validate native pickup, zone and drop callback order
in a separate TTS save. Review any conflicting older Tomo text separately.

Use **Nombre del personaje** to set your public character name. Clear it
to use your public Steam name. If neither is available, the seat color is
used. Only a publicly face-up card contributes a face to the message.
For example, `Aristóteles Palimpsesto III: Hacer una Ofrenda → Ocho de Hilos`.
Aces keep the established singular suit, as in As de Daga.

### Nombrar Amarre

Right-click any Material and choose **Nombrar Amarre** as host. The
[dialog](https://api.tabletopsimulator.com/player/instance/#showinputdialog)
starts with the current name. Enter up to 32 letters (including Spanish
accents), digits, spaces or simple punctuation. Leave it blank to remove
the name while keeping the Poder label. The five literal UTF-8 symbols **♠ ♣ ♥ ♦ ★** are also
accepted, one character each. Symbols typed into a name never affect scoring. The saved
name is passed unchanged to the [label and tooltip](https://api.tabletopsimulator.com/object/#createbutton).
TTS does not guarantee glyph coverage or hover behavior on a zero-size
button. Check both on Windows after reload. If a symbol is missing, use
Daga, Hilo, Copa, Velo or Estrella in the name instead. The label follows the group along its outer edge, clear of the
pawn, and disappears on dissolution. It never changes card names or ink.

### Máscara

A three-card Amarre is a Máscara. A seated host dropping its Misterio
creates a native [PlayerPawn](https://api.tabletopsimulator.com/built-in-object/)
above it, tinted with the creator's seat color. No seat means no inferred
owner. Each Máscara gets its own pawn, even for the same seat. Drag that
pawn onto a visible Ofrenda or a Material of another valid Amarre to
**Apuntar**. The chat shows the public face of an Ofrenda or the group type,
current Poder and optional public name. For example,
`Aristóteles Palimpsesto III: Apuntar → Amarre de Poder 17 (Espejo)`. No mechanical effect is applied. Drop on the origin
to clear the target. Invalid or ambiguous drops leave the link alone.

The pawn follows its target until the target disappears, then returns
home. Reload restores the original creator, mask ID, target type and ID
and checks the saved pawn GUID and private marker. Dissolution removes
only the origin's generated pawn wherever it is. Verify pickup permission,
tint, height, drop targeting and save/reload in TTS before live play.

### Señales de transición

A brief ring of native BlockSquare particles contracts as an Amarre forms
and expands when it dissolves. TTS [spawn sounds](https://api.tabletopsimulator.com/base/#spawnobject)
provide one pulse for formation and two for dissolution. No audio download
or music is involved. Set `particles` or `sounds` to false in Tomo.lua
to disable either. Check timing, height and audibility in the client.

### Escritura y dibujo

On a visible, stationary adopted card outside hands and zones, hold TTS
Scripting Button 1 and trace with the pointer. Release between strokes.
Button 2 undoes one stroke. Up to 64 strokes of 256 samples per card.
This uses [object vector lines](https://api.tabletopsimulator.com/object/#setvectorlines)
and local coordinates, separate from the built-in table pencil. The script
stores strokes under the managed identity, removes its display on pickup,
rotation, concealment or container entry and repaints settled visible cards.
Use a trusted solo save. The save itself contains the drawing data. Never
write secrets. Native line rendering and transition timing need live checks.

### Materiales, Ofrendas y mazos

**Estado del Tomo** classifies loose adopted table cards as Ofrendas unless
they belong to a valid Amarre. Its cards are Materiales, including exactly
one hidden Material (Misterio). Contact alone never creates an Amarre.
Decks, hands and zones are excluded. Hidden Ofrendas show no rank or suit.

In a **separate saved copy**, sit at a player color and box-select one
resting, face-down, adopted standard deck. In the table menu choose **Armar
el Mazo**. This initial Suerte registers the existing Deck in place. The first use binds
verified native CardIDs and original card slots to a seated Steam account.
Keep a clean save. Unverifiable templates and identities are rejected.

**Repeat Armar el Mazo** without selecting a replacement. Type REINICIAR in
the private dialog to retire the registered generation, including the original
adopted cards on the first reset, and create a clean face-down native Deck.
Blank input cancels. Leave space five units left or right of the original
position. The template and stroke keys survive. Physical GUIDs are replaced.
Each slot is distinct, including identical faces and the two Joker identities.
The template contains native CardIDs and logical identities only. A reset
never copies scripts, arbitrary assets or live card artwork.

The script checks the account, current generation, card order, poses, zones,
group ownership, hand and stroke revisions before staging and before retirement.
It refuses mixed groups, foreign hands, missing cards, unknown additions and
older registrations without a verified template. Resolve these safely first.
Do not interact or save during reset. A failed stage leaves the prior generation
intact. TTS has no atomic batch deletion. An interrupted retirement blocks
another generation. Reload the last clean save to recover. Keep saves private.

- Each player has an independent face-down **Mazo** (the narrator's
  **Tomo**). Draw, move and shuffle it with native controls. There is one
  face-up **Pozo** for the entire table. It stays where placed when a Mazo
  moves. The first visible deposit establishes its location. A single
  card represents one remaining entry. Picking up that last card empties
  the Pozo. No empty object is spawned.
- **Limpiar la Mesa** is host-only. It gathers free, settled, face-up
  Ofrendas into the common Pozo. Hands, zones, decks, held cards, locked
  cards, unverified identities and active groups stay out. No ownership
  transfer takes place. Batch order follows table enumeration. This is a
  presentation choice, not a game rule.
- Host: use **Devolver amarre** on a Material, enter e.g. `!orden 312`
  for three cards and ping the corresponding face-down Mazo with Tab.
  Alternatively, after specifying the order, hold scripting button 3 over
  a Material and release it over your Mazo. A mismatched registered
  Misterio blocks the return. Only the Misterio goes to the Mazo. The
  visible Materiales go to the top of the shared Pozo in the given relative
  order. For a selected visible single use **Insertar Ofrenda** and ping
  the Pozo or a registered Mazo. Hidden identities stay private.
- Reset removes only the confirmed generation's cards from the Pozo.
  A mixed container is never destroyed wholesale. GUID and survivor order
  are checked during extraction. Older experimental saves with multiple
  private piles require recovery from the earlier clean copy.
- Legacy locked pile: save a separate backup first. Resolve a pending
  temporary reveal with the old extraction menu. Select only the top and
  choose **Armar el Mazo**. This registers the original slots.
  Keep the area clear and wait for the announcement before saving or
  interacting. Conversion reuses originals with putObject and checks actual
  member order. If interrupted, stop without saving and reload the backup.
  Old controls apply only to unconverted saves.
- Physical checks pending: try two seated accounts, native drag, shuffle,
  deal, hand privacy, insertion order, independent Mazo movement, shared Pozo cleanup and selective reset,
  single-card remainder GUIDs, migration of ink and save/reload. The engine
  can override scripts and saved games are trusted. Use a test copy.

### Tomo notebook and private reading

The [Notes API](https://api.tabletopsimulator.com/notes/) assigns a tab to a
color. A [private page](https://kb.tabletopsimulator.com/player-guides/notebook/)
can outlive its reader, and the color-change callback runs after a switch.
The four native **Tomo · Glosario**, **Tomo · Reglas**, **Tomo · Pases** and
**Tomo · Suertes** tabs therefore contain only safe tutorial prompts. Open
the corresponding table context menu to read the current entries in a
[personal dialog](https://api.tabletopsimulator.com/player/instance/#showinfodialog).
Reopen after changes. An already displayed dialog cannot be recalled.

Only seated players with distinct Steam IDs qualify. Grey and Black get no
generated tabs. The GM can see notebook tabs and a trusted host can inspect
scripts, saves and grants. Never use this as protection against them.
On load and seat events, existing same-color titles are reserved, including
human edits. A title collision skips that prompt. Renaming a prompt leaves
the renamed page untouched and frees its original title. No tab is edited,
removed or copied. Avoid writing secrets in the color-bound notebook.

**Armar el Mazo** is the initial Suerte for every verified reader.
The entry describes the repeatable native workflow in #18, private reset
confirmation and stroke retention. One face-up Pozo is shared by the
whole table. Player Mazos remain independent. Reset retires only the
confirmed owner's cards from the Pozo. Limpiar la Mesa is a rule only.
Other entries start locked. Retire the old palanca key so earlier grants cannot unlock a different action. A seated host chooses **Administrar Tomo** and
enters a SteamID64, a space and a signed key, for example
`76561198000000001 +mano` or `76561198000000001 -mano`.
Use the player's actual account ID. Grants persist by account on save.
No automatic progression, chat announcements or remote grant interface.

| Page | Keys |
| --- | --- |
| Glosario | ofrenda, amarre, mascara, palos, pase, poder, pozo |
| Reglas | formar, disolver, suma, polaridad, mazo, limpiar |
| Pases | mano, velo, pacto, apuntar, cruzar, alinear |
| Suertes | armar (initial), jalar, suerte, ejemplo |

The ordered Lua registry supplies the text, action labels and optional
availability predicates. The mazo entry requires a legacy pile or registered native Mazo.
The Suertes example grants no game action. Verify menu visibility, private
dialogs, seat swaps and reload in a separate physical TTS save before use.
