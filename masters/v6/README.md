# Masters V6 • isolated rules candidate

No runtime registration. Keep this out of production and all existing saves. No
card faces, private catalogue, artist assignment, session data or deck here.
The offline compiler reads exact V5 bytes and emits a mechanics projection in
ID order. Join by three-digit id with the original private artwork manifest.
Never display V5 effect_text for a changed rule. No updated editorial text ships here.

From this directory, run

    python3 test.py lua5.2
    python3 test.py lua5.2 /private/Tetrada-V5-lab.json
    python3 compile.py /private/Tetrada-V5-lab.json > /private/rules-v6.json

Projection SHA256 345c2ba7ecced55f68c7e08f15d3eee36a699ab33c39732f42be88bfded53fd1.
This digest excludes art and wording. Compare normalized effects and event outcomes
with the lab before accepting. It is not a final catalogue digest.

## Host boundary

Bind C.pin to the verified projection hash after private JSON decode. Pass C and
M.new(seed,C.pin) only to trusted host code. Bind each commit to an authenticated
seat outside the engine, with expected revision, unique action id and a dense
array of chosen integer IDs. Commit returns new state, private trace and status.
Queue first choices privately. Only M.public may be shown across seats. The
client must not receive a seed, trace, supply order, save, private scripts or
the other seat's choice. No claim of secrecy from hosts inspecting save data.

Persist state and A.queue(trace) together before effects, including revision,
pin, action ledger, pending GUID and cursor. On resume check version, pin,
M.check, physical ownership and zones against the private snapshot. Freeze on
mismatch. For a pending move call A.reconcile and persist confirmation before
advancing. Never issue the same uncertain transfer again. No gameplay mutation
during animation. Five dedicated finite containers (bowl1/2, central, tray1/2)
and a verified GUID-to-seat map are required. A.step animates one physical token
at a time, using takeObject and putObject. Wait for container entry and check
inventory after physics settles. Stop on timeout. Scripted weighted draws use the
host seed. No bag reset or independent second randomization.

## Review assumptions

* Both choose one of nine and receive four more. A nonempty hand commits at
  least one card. Reveal as one batch. Resolve in ID then clause order with
  per-event eligibility snapshots. Shared counts include duplicate symbols.
* Re-entry after recovery pays once per actual entry. Unextracted tokens carry.
  Strict overflow wounds. Extracted tokens return to bowls. Printed circles
  clear per challenge, temporary modifiers persist across challenges of that
  turn and expire before turn triggers. A real reduction is clamped to available
  defense at resolution. At zero no replacement fires. A -2 effect pays +2 once
  with Duncanson, versus +4 if per unit. Two separate reductions can pay +4.
* First eligible replacement wins, including competing modifiers. Terminal
  excess is a distinct Ma Yuan check. Zero reserve is live until excess.
  Exhausted deck gives no further draws. Runaway resolution aborts the copy,
  never declares a result. Confirm these assumptions with the author.

## Acceptance still required

Synthetic CI checks isolated entries, seeded rounds, callback duplication,
expiry, replacement and conservation. Private tests exercise the real projection
locally. These are not independent semantic oracles for every clause. Compare
lab traces by turn/challenge, seat, event kind, amount and source in a private
fixture with identical choices and random draws. Resolve simultaneous conflicts,
terminal ordering and target redirects before release. Host persistence,
private seat UI, physical card/Archive sync, real bowl geometry, reload fault
injection and two ordinary independent clients remain integration work. Never
load this candidate into a live game. Existing MCP and art generator are unchanged.
