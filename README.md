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

## Automated checks

Run `python -m unittest discover -s tests -v` and `lua tests/global.lua`
from the repository root. These use a simulated TCP peer and a stub for
sendExternalMessage. Live game acceptance is separate.

P0 handles ping only. P1 will default to 54 cards including JOKER_RED and
JOKER_BLACK. Set include_jokers=false before play to set both aside for
a standard 52-card game. MCP federation is scheduled for P3.
