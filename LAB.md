# Disposable lab / protocol 1

Three additional execute-only calls. Remote remains responsible for admission and node routing. This provider never accepts an asserted user identity. Direct stdio and loopback require a trusted machine and a single trusted operator. The current contract carries no authenticated Steam principal. Do not expose legacy hand/referee tools or this fixture as a shared multi-user service.

* Use events_since with a poker snapshot revision. It projects the existing filtered 32-event window. An epoch change, future sequence or missing interval yields refresh=true and no partial history. Take another snapshot. The original events API is unchanged.
* Install lua/Lab.lua as the sole Global on a new blank local test table only. Never overwrite Utility, Poker, Masters or Tomo. Use only a disposable lab without custom UI. Only the offline copy updater supports a reviewed standalone Lab upgrade. No editor reload permission for Lab. Use a seated host with a valid Steam ID. Only unscripted cards, decks, figures, native dice, counters, clocks, blocks, hand zones and at most one GWayPublic Scripting zone are supported. No hiding scripts or external hiders. Verify visibility locally because the engine lacks a complete invisibility getter.
* Select one or two stationary face-up, unlocked, interactable GWayPublic objects with hands disabled. Type !lab inspect. Use table_plan without arguments within 30 seconds. The revision identifies exactly one host choice and expires with selection, zone or pose changes detected on validation. Counts describe the allowed zone members by type, with a policy limit of 16. No identities, faces, raw positions or hand data. The session epoch is a stale-state check, never a credential.
* For a separate test, select two public cards or one deck followed by one card outside zones. Type !lab join and confirm locally. Inspect table_plan first. table_commit takes its revision and a fresh 32-hex request_id. Host consent authorizes the selected operation for the trusted provider, never a caller-selected target. The first object must precede the second in the resulting deck. Native group and putObject are different paths. Verify exact ordered GUIDs internally, consumption of source objects and two stationary samples. A mismatch may already have changed the scene. No automatic rollback or retry.
* A timeout, interruption or outcome_unknown requires local inspection. The last receipt is scoped to this session. A pending/uncertain request never starts a second mutation. After reconciliation use !lab off to clear state. A seat change, disconnect, join or load revokes access. Never resume via a new ID after a lost reply.

## Review gates

Run python -m unittest discover -s tests, lua5.2 tests/utility.lua, lua5.2 tests/operations.lua and the pinned CI federation and Windows fixtures. Keep the poker source commit 6291bd2 in history when merging because the local updater resolves that exact commit. The old source is retained for migration. No Tomo or Masters release pin changes.

Physical checks remain pending. On an authorized disposable fixture test two seats, hidden zones, consent expiry, drift, occupied destinations, replay and lost callbacks. Compare Card + Card and Deck + Card order separately. Check actual group timing, tag retention and GUID replacement. Stop on any ambiguity. This lab does not fix or replace the Tomo migration in #25.

## Second review increment

The same two lab calls expose a filtered catalog and preview for the current local choice. Inspection returns no executable actions. For any other choice there is at most one legal operation per revision. The host selects and confirms before the plan is visible. Recheck the preview and revision before committing. No cost or random draw is attributed to these gestures. Old lab_v1 responses stay readable. Install matching files together.

Command after !lab | Local requirements and effect
---|---
move | Public figurine to the center of the default flat test table. No scripting zone.
rotate | One public figurine, +90 degrees of yaw in place.
deposit | One public figurine to the center of the only empty tagged scripting zone.
extract | First card from a public test deck of 3–54 cards to center, no zone. Require a public face-up tagged result, hands disabled, and verify the ordered remainder. Use a synthetic public source with no hidden contents.
play | Explicit exception to the hands-disabled fixture. Host selects their own face-up synthetic GWayPlayable and GWayPublic card in a hand. XML Reveal or Cancel is seated-host only. Confirm slot and object again, disable its hand use and reveal it at center. No hidden face, slot or Steam identifier goes to MCP. No zone. Test separately from the public lab.
notify | Submit a fixed private message to the consenting host color. No arbitrary text, destination or public fallback.
focus | Display the first selected public type and yaw in a temporary host-only XML inspector. Close on loss of focus, expiry, manual close or seat change. XML contains no private data.
cruzar | Optional Tomo fixture only. Cross one unlocked visible Material by 90 degrees, leaving at least one aligned. No other Tomo gestures are admitted.

Movement is restricted to a small flat test surface. Check bounds, nearby objects, hand transforms, rest, destination and zone membership. Do not assume path planning or rollback. Private notification and display receipts verify submission, never rendering or delivery. Test native dialogs and hand selection on the target engine. The lab saves only a versioned count and interruption flag. It can migrate a v1 count. Unknown formats or in-flight operations require inspection and local reset. Never serialize grants or resume a pending action.

### Optional Tomo bundle

On a disposable offline copy only, combine the exact sources in one Lua chunk, with a newline between files, in this order: lua/Tomo.lua, lua/TomoLab.lua, lua/Lab.lua. The extension depends on local Tomo definitions. Do not load separate scripts or mix with #25 before a fresh review. Do not use the updater for this bundle. The default Tomo source stays unchanged.

Use a seated host with the existing Notebook cruzar unlock and an eligible visible Material under the pointer. Type !lab cruzar and confirm. The choice keeps the original object and group. Recheck ownership, gesture availability, account, exact positions, orientation and membership. The operation uses Tomo's turn and labelGroup helpers. No hidden face, group composition or score is exported. The original Tomo save schema and menu callbacks remain in place. Validate pointer behavior around chat and modal focus before accepting. No background execution.

### Independent future physical acceptance records

Use only separately authorized disposable fixtures. Attach exact revision, adapter, role configuration, request ID, sanitized projection, observed effect and outcome to each record. Both rows are pending. Never copy real hands, names or Steam IDs into evidence.

1. **Public Lab.** Seat two ordinary colors, using the host as one participant. Disable hand use for all test pieces. Confirm a valid action and record the visible effect from both seats. Check refusal after revocation and against an ineligible target, with no effect. Compare the receipt to the actual table. A rejected hand target proves only refusal. It gives no credit for own-hand access or privacy.
2. **Native hand privacy.** Use a separate hand-enabled fixture with normal hiding and two ordinary players on different teams or no teams. Use an opaque synthetic private marker. Check the owner can see it and the other participant cannot. Inspect the authorized private projection separately. Verify that public provider replies, errors, events and snapshots omit the marker, including after reconnection, seat change and a denied request. Do not deliberately reveal the marker in this test. Record both independent views and a redacted pass/fail trace. A host-only or GM-only view cannot establish this result. The Black GM can see hidden zones, hands and Notebook pages. Neither record authenticates a remote Steam principal.

References: [Player roles](https://kb.tabletopsimulator.com/getting-started/player-roles/), [Player hands](https://kb.tabletopsimulator.com/host-guides/player-hands/), [Player dialogs](https://api.tabletopsimulator.com/player/instance/), [Object](https://api.tabletopsimulator.com/object/), [matrix](COVERAGE.md).

## Generic lab tools

Use the same execute-only table_plan and table_commit calls. The host types !lab followed by the command and confirms locally. New operations use lab_v3. Older plans still report their original adapter. Use no scripting zones for these operations. Unless specified otherwise select one stationary GWayPublic item with hands disabled. Only the local host chooses targets. Remote permissions, timeout handling and the 30-second plan window apply unchanged.

| Matrix | Commands | Scope and refusal conditions |
|---|---|---|
| D8 | lock, unlock | One public figurine. Unlock requires the same lab owner, pose and object. Deselect everything if the locked piece cannot be selected. |
| D9 | roll | Native Die_6 in a clear area. Require observable motion, settled pose and two matching unambiguous 1–6 readings. A timeout never triggers another roll. |
| E6 | handup, handdown | No selection. Empty fixture and one empty host hand. Raise its first zone one unit or restore the original position if geometry is unchanged. |
| E7–E8 | ping, camera | Public point with five-second ping limit. Camera targets the consenting host only. Use normal local controls to leave the view. Receipt means submitted. |
| E9 | nextturn | No selection. Pass only the active host turn to the same seated next occupant. No game-specific turn mutation. |
| F5 | note | No selection. Create or refresh a host-color GWay Lab tab with a fixed count. Never adopt prior tabs or overwrite human edits. Color is temporary and GM can read it. No secrets. |
| F8 | score | Display a snapshot of a selected public Counter for up to ten seconds. The panel contains only the confirmed number. |
| F9 | mark, erase | Add one red line to a blank drawing layer. Erase with no selection only if the layer still matches the session's line. |
| G9 | guard | Reject native Delete and Cut on the selected public figurine for 30 seconds. Other actions remain local. This is a convenience guard, never an access-control boundary. |
| H1–H2 | spawn, remove | Empty table with no selection for one built-in BlockSquare. Removal requires selecting the unchanged transient cube from this session. |
| H3 | increment, decrement | Change a public Counter by one within 0–999 with drift detection and verified readback. |
| H4 | start, pause, resume | An idle GWayStopwatch-tagged Clock at zero, then only the session-owned stopwatch. Read back seconds and pause state. |

Simulation tests exercise [player methods](https://api.tabletopsimulator.com/player/instance/), [objects](https://api.tabletopsimulator.com/object/), [turns](https://api.tabletopsimulator.com/turns/), [actions](https://api.tabletopsimulator.com/events/#onplayeraction), [notes](https://api.tabletopsimulator.com/notes/), [counter](https://api.tabletopsimulator.com/behavior/counter/) and [clock](https://api.tabletopsimulator.com/behavior/clock/). Confirm native serialization, units, tag retention, selection of locked pieces, display and delivery separately. No runtime acceptance is implied.

Clear temporary changes before saving a lab. Revocation, reconnect and load forget ownership. They never delete surviving objects, unlock pieces, clear user drawings or reset a clock automatically. Inspect leftovers locally. Any native effect that cannot be verified remains uncertain.
