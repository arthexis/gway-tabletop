# Masters V6.2 · local solo preview

Build with the private pinned inputs in this directory using
`python full.py --solo catalog.json Galeria.json Solo.json`.
Include Solo.json in the private SHA256.json manifest (hex SHA-256 by filename).
Run `py -3 prepare_local.py solo PATH_TO_NEW_SAVE.json` in the extracted package.
Use an unused slot and keep the local assets in place. Do not share saves,
which include both hands. No Workshop or online assets are required.

Choose White, leave Red vacant and click Iniciar exhibición below the central bag.
Drop one of nine reserve candidates in a marked slot or click +. Use − to withdraw before confirming. Subsequent
decisions come from the hand. Wait for the challenge, impacts and returns.
The native Notebook describes controls. A seat identity change pauses play.
Solo and two-seat snapshots have separate table IDs. The saved second-seat
commitment survives reload without a second decision.

## Rule inventory

The pinned V6 reference contains 108 sources and 144 clauses, with 35
multi-clause cards. Counts below are clauses, not activation frequencies.

* Events — cause 7, destroy_replace 1, destroyed 3, discard_replace 4,
  discarded 2, draw_cross 3, draw_replace 4, end 16, entry 4, fixed 3,
  hurt 23, resistance_replace 1, reveal 7, seen 3, start 24, target_replace 4,
  turn 23, turn_end 2, wound_replace 9, zero 1.
* Actions — destroy 23, discard 9, draw 14, extra 9, play 3, power 24,
  set 10, slot 11, sweep 2, temp_shield 17. Single occurrences of beers,
  cancel_power, caravaggio, dahl, destroy_both, discard_larger,
  discard_shield, draw_both, draw_to_destroy, instead_extra, instead_hurt,
  instead_power, recover, redirect_destroy, redirect_draw, refresh,
  save_last, self_wound, shield_destroy_draw, vermeer, wen and whistler.

No missing decision type identified in the reference. The only player input
is choosing legal IDs at opening and selection. The engine resolves random
targets. Reuse effects via ev, when, act, n, target, scope and selector.
For example, Fragonard combines turn power with conditional temporary
shields. Validate combinations against existing dispatch before repinning
an approved catalog. No alternate balance values or new rules here.

## Verification

Run `python test.py texlua`, then privately repeat with the catalog path
as the final argument. The policy ranks only its legal candidates by power,
printed shields and ascending ID. It fills available slots without touching
game RNG. The Global submits this selection before enabling human input.
Tests compare both commit orders, both seats and receipt equality. The
generated Global fixture checks hidden bot cards, seat changes, full game,
reload and no duplicate commits. Source receipts do not establish exhaustive
coverage of every possible interaction.

Physical acceptance remains separate. In a disposable save inspect the
Notebook, simultaneous reveal, last impact and bowl returns. Save mid-transfer
to another free slot and check inventory on reload. Privacy of two human
seats needs independent ordinary clients and approved shared assets.

## Tabletop Simulator 20.0.8 rehearsal

The native Table_Hexagon loaded the same script and inventory that failed
with Table_Rectangle. Use a new slot. Earlier prototypes have different
layout IDs. Keep the old save if you need its state.

ab0000 is the shared challenge bag. ab0001 and ab0002 are white and red
reserves. The hidden ac0001 and ac0002 trays hold extracted pieces by
color until the return operation verifies their GUIDs. There are 420 pieces
per seat, no 50-piece rule. This is still a finite fixture. An Infinite bag
would need an issuance and retirement ledger for newly cloned identities,
including recovery during a pending transfer. Never substitute it in place.

Each player's slot count follows their effective capacity before selection.
Native hand capture is off for these cards. Color masks protect the opening
row, hand and locked remaining wounds. The computer has no UI or human
candidate list. The hover inspector uses the seat's own XML panel above
default chat, only while the face and logical zone agree. Do not share saves
or claim secrecy against host access. Inspect ordinary clients independently,
including seat loss, changed chat size and reload. Board cards are 13% larger
for symbol legibility. The source atlas remains untouched.
