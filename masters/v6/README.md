# Masters V6 • isolated rules candidate

No runtime registration. Keep this out of production and all existing saves. No
card faces, private catalogue, artist assignment, session data or deck here.
The offline compiler reads exact V6 bytes and emits a mechanics projection in
ID order. Join by three-digit id with the original private artwork manifest.
Never display V5 effect_text for a changed rule. No updated editorial text ships here.

From this directory, run

    python3 test.py lua5.2
    python3 test.py lua5.2 /private/Tetrada-V6-lab.json
    python3 compile.py /private/Tetrada-V6-lab.json > /private/rules-v6.json

Projection SHA256 0bfc3516aeae6a2fd58d6c3938a0e6de68c6cb050397f93bd00305a30f0ee8c2.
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
* For a wound, scan by source ID then clause. Apply each matching source/clause
  at most once, checking the updated amount after each step. Ma Yuan's terminal
  save participates in that same event. Other event types retain their existing
  replacement handling. Zero reserve is live until excess.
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

## Native rulebook preview

Run from this folder with the private catalogue and a pristine #45 visual scene.

    python3 scene.py /private/Tetrada-V6-lab.json /private/art.json /private/new-reading-copy.json

The output must not exist. Keep local artwork paths in place. The generator
embeds reglas.txt and projection/engine fingerprints. Its onLoad installs a
public Grey Notebook tab once and preserves any conflicting tab. Test a new
private slot only after approval. Open Notebook, check the title, rules, footer
and absence of duplicates after reload. This preview installs only the book,
not an active controller. Verify the 108 CardID to curator ID mapping separately.

## Milestone 2 • solo after parity

The host obtains M.decision(state, authenticatedSeat) once for each unlocked
seat. Supply the detached view to either controller. Legal responses are unique
subsets of candidates with cardinality in [minimum,maximum]. Collect both
independently. Serialize through M.commit with host-bound revision and action ID.
Do not send a bot state, deck, trace, opponent locks, seed or a host callback.
The first planned offline policy follows the V5 laboratory poder ranking,
descending printed power then resistance with independent seeded tie-breaking.
Use the same public catalogue for humans. Later policies can swap in defense or
synergy without changing the reducer. No network, MCP or LLM dependency.
Gate activation on full game replay, parity under identical human decisions,
seat swaps and invariant decisions when only hidden opponent data changes.
Update the Notebook controls when solo mode actually ships.

### Wound trace and seat integration

The private run now records all 108 sources over 100 seeds. Coverage per ID
does not imply full coverage of every branch. One example with seat 1 attacking
seat 2 at three remaining wounds, on a single logical event:

    {kind="replace", event="2/1/1/4", source=35, clause=1, seat=1, target=2, attacker=1, before=1, after=2}
    {kind="replace", event="2/1/1/4", source=62, clause=1, seat=2, target=2, attacker=1, before=2, after=1}
    {kind="wound", event="2/1/1/4", seat=2, n=1}

The event key joins revision, turn, challenge and first trace index. Additional
fields on each row are revision, turn, challenge, index and n (source ID on
replacement). Never publish private traces to players.

host.lua implements host-only submit/view, private checkpoints, projected zones
and the token pump. integration.lua supplies a fake inventory and a durable-copy
simulator. It runs through terminal excess, reloads after the first private
commit and each token transfer, and tests interrupted placement. Synthetic CI
uses zero defense for this terminal test only. Never impose a round
limit in the engine. A stalled match is not a winner.

A production port must authenticate seat owners, pin the table and inventory,
validate the current physical snapshot, persist privately and implement
placePrivate without leaking reserve or hand identities. Discard the controller
on checkpoint error. Recreate it from the durable snapshot. Do not serialize
it to public Global state or trust client-supplied snapshots. The native book
preview is independent of this host simulator.

## Isolated invocation rehearsal

    python3 table_preview.py /private/Tetrada-V6-lab.json /private/art.json /private/invocation-test.json

Only use an untouched #45 source with the original ordered ID map and matching
V6 art. Keep the generated JSON private. It embeds the full projected mechanics.
This is a single rehearsal with four options from slots 001/050 and 002/086.
Private inventory is simulated. Each seat has two loose issued objects beside
its marked zone. White uses white pieces, Red uses black. Lift and drop one
option, withdraw or replace before confirming on the correct supply bag.
Both confirmations start same-frame reveal. The sample initializes reserve
counts for this drill only. Do not interpret as a playable opening or use
the script as a multiplayer security boundary. Loading a saved rehearsal
pauses instead of reissuing token moves. Use the fresh original to repeat.

The two finite supply bags stand in for bowls. Each extraction travels to
the next circle (or overflow), then into a temporary collection bag. A filled
marker remains until returns. Unextracted pieces stay central. This drill has
24 cubes per supply, a fixture quantity only. No general V6 capacity inferred.
On missing GUID or uncertain movement stop and inspect inventory. Full-game
host reconciliation tests use separate simulated private ports.

V5 historical UX evidence: 2,800 games per arm, simultaneous token peak
701 in the per-challenge profile vs 248 with entry deposits. Round moves
reached 251 and 230 respectively. Neither predicts V6. Measure V6 occupancy,
queue stalls, and duration separately before sizing real supplies. Validate
desktop circle alignment, legibility, alternate cues beyond color, focus,
phase and wound feedback with two ordinary clients. Ask each to predict
destination after a destruction batch, second draw replacement and extra
challenge. Time rereads, waiting and errors. Pending full-play UI includes
Archive ownership, counters, pending permissions and public replacement cues.

## Exact V6 reference and trace gate

Private JSON SHA256 034833cd326f6ddb5dd385e24ca57a6ab5b34c2deedc01d2c71494959d40946f.
Private CSV SHA256 365ae934643c8ef717c9bb776087bf19adcb46e030d0e049cbabcc3ad4618f57.

    python3 parity.py lua5.2 /private/Tetrada-V6-Laboratorio-cierre.zip /private/Tetrada-V6-Paridad-cierre.jsonl.gz /private/Masters-V6-Notebook-2.zip

The lab ZIP is hash pinned. Read it as data only. Of 11 traces, five belong
to the requested reference. Exclude all six sensitivity cases. Feed identical
opening deals, commits, random choices and extraction colors to the private
runner. Compare ordered source, seat and amount or circle for normalized
deposits, triggers, replacements, defense, extractions, wounds and returns.
This is conditional replay, not RNG equivalence, full raw log parity or a test
of randomness. Never supply C.replay in a live host. For wound replacements
source, old, new and parent_id carry source ID, transformation and logical
intent key. Seat indices are 1/2 in Lua vs 0/1 in Python.

The corrected reference matches 2,641 ordered normalized events on each
path: v6_max 392, v6_duncanson 593, v6_43_AB 716 (censored, no winner),
v6_43_BA 642 and artemisia_hals 298. The runner checks winner, remaining
bag, hand sizes, board sizes and wound reserves. In v6_max, terminal 744
precedes any extraction in challenge 729. Check both Lua-only final defense
snapshots separately against the final lab shield counts before comparing
the two zero returns. Require bag [7,2] and winner A. The raw streams differ.

Execute the engine directly and the pinned private ZIP Global with mocked
TTS objects, JSON decode, identical deterministic input tapes, button/drop
callbacks and reloads after the first submission. The test appends a local
module return only in temporary test code. The package stays byte-identical.
The private gate is separate from public synthetic CI.

### Physical acceptance after explicit authorization

1. Prepare the gallery and table in separate new slots with local assets.
   Check atlas, back, native Notebook and slot identity offline first.
2. Before gestures, verify both ordinary distinct White and Red clients can
   load every resource by an approved private route. Local paths alone are
   insufficient. No shared team, host inspection or GM view as privacy proof.
3. Withdraw and replace a selection, confirm once, save a disposable copy
   and reload it. Check the other seat sees no face or metadata until reveal.
4. Check printed and temporary circles, overflow, returns, carry and a
   pending-token reload. Require one outcome, no token issued twice and
   no extra extraction at terminal. Keep all original saves untouched.

V6 report: 32.39% censored and 75.14% challenges exhausted the bag.
The observed peak of 410 is neither a cap nor a reserve prescription.
Do not award a win for a stall or refill the bag. Surface empty challenges,
show remaining resistance and time selection, individual extractions and
replacements separately in human testing. Pending full-game signals include
new Dagas, draws, discards, wounds, pending challenges and out-of-stock faults.

## Integrated 108-card Global preview

    python3 full.py /private/Tetrada-V6-lab.json /private/art.json /private/Full.json

Use only an ordered manifest-verified V6 art scene. The private package contains
a separate non-scripted gallery and a scripted experiment. prepare_local.py
binds the relative atlas URLs to local paths and creates one new file exclusively.
Do not move assets afterward. Never publish this package, host the art or send
a game save to an opponent. The Global contains the rules, the save carries
the private state, and host inspection can reveal both hands.

The integrated preview requires distinct White and Red identities. It cannot
run as a one-person bot or shared-account hotseat. A local-only asset pack is
suitable for solo gallery inspection. Online two-client art needs a separately
approved asset route. The preview uses custom protected rows instead of native
hands, finite supply bags instead of open bowls, a central bag and two staging
bags. There are 420 pieces per seat for testing. This is not a rule or a
guaranteed upper bound. A missing piece stops play. Verify platform object
budget, frame times, resting heights, re-stacking, line visibility, zone depth,
screen readability and seat changes before acceptance.

Two seats start by pressing a supply button. Choose from the nine candidates
by dropping into the marked area, then confirm. Withdraw before locking by
moving outside. Both selections resolve in the same host tick. On later
turns the same gesture stages physical plays. Projected card locations show
the final result of the reducer before individual token movements. Per-effect
intermediate card animation is pending. Await bag confirmation per GUID.
Saving uses Global onSave; it does not force disk writes. After reload the
controller checks identity and snapshot, and pauses on uncertain transfers.
A saved pending GUID already at destination is acknowledged without replay.
An unsaved crash cannot be recovered from memory. Check the last saved
snapshot before resuming. No public bridge registration.

full_test.lua invokes the assembled Global against deterministic fake objects,
simulates both seats, reloads after each first commit, completes a game and
revokes visibility on seat change. The offline harness substitutes JSON
decoding and native callbacks. It is not evidence of physical TTS acceptance.

## Notebook V6.2 and interrupted transfers

The full preview recognizes the exact shipped V6.1 body (official_v6_1.txt),
title and Grey audience. It edits only a unique match by its native zero-based
index. If a note has been edited, the new official tab is added separately.
Private notes, including same-title notes, are preserved. Ambiguous duplicate
legacy tabs are left for manual review. Current content includes the catalogue,
projection, engine and body hashes. The full preview is for a fresh test slot,
not an upgrade of a live game or an old in-flight checkpoint.

An in-flight checkpoint binds each token GUID to its container. On reload, the
pending GUID must be uniquely at the intended destination, every other token
must match its recorded location and all 108 cards must match their projected
zones. Failure pauses before another write. The last confirmed hit is drawn
before returns. The UI reads the outcome on the reducer's return receipt,
even when no tokens moved or an end effect added tokens. Synthetic tests
cover empty start, last shield, end deposits and interrupted moves.
