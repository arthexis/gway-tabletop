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
Copy one JSON file into the game's Mods/Saved Objects directory and keep its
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
card is silently regenerated. The external bridge still accepts only ping.

### Live acceptance checklist

1. Verify both generated variants, including red and black joker faces,
   orientation, common backs, and reload with images present.
2. Toggle 54 → 52 → 52 → 54 twice. Verify reserve locks, counts and no clones.
3. Begin a hand, save and reload. Verify setup is blocked. Split the deck,
   leave a single card, regroup and end the hand. Check setup works again.

## Automated checks

With Pillow installed, run `python -m unittest discover -s tests -v`,
`lua tests/global.lua` and `lua tests/poker.lua` from the repository root.
These use a simulated TCP peer and Lua test doubles for the game engine.
