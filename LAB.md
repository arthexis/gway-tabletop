# Disposable lab / protocol 1

Three additional execute-only calls. Remote remains responsible for admission and node routing. This provider never accepts an asserted user identity. Direct stdio and loopback require a trusted machine and a single trusted operator. The current contract carries no authenticated Steam principal. Do not expose legacy hand/referee tools or this fixture as a shared multi-user service.

* Use events_since with a poker snapshot revision. It projects the existing filtered 32-event window. An epoch change, future sequence or missing interval yields refresh=true and no partial history. Take another snapshot. The original events API is unchanged.
* Install lua/Lab.lua as the sole Global on a new blank local test table only. Never overwrite Utility, Poker, Masters or Tomo. No updater, installer or reload permission for Lab. Use a seated host with a valid Steam ID. Only unscripted cards, decks, figures, hand zones and at most one GWayPublic Scripting zone are supported. No hiding scripts or external hiders. Verify visibility locally because the engine lacks a complete invisibility getter.
* Select one or two stationary face-up, unlocked, interactable GWayPublic objects with hands disabled. Type !lab inspect. Use table_plan without arguments within 30 seconds. The revision identifies exactly one host choice and expires with selection, zone or pose changes detected on validation. Counts describe the allowed zone members by type, with a policy limit of 16. No identities, faces, raw positions or hand data. The session epoch is a stale-state check, never a credential.
* For a separate test, select two public cards or one deck followed by one card outside zones. Type !lab join. Inspect table_plan first. table_commit takes its revision and a fresh 32-hex request_id. Host consent authorizes the selected operation for the trusted provider, never a caller-selected target. The first object must precede the second in the resulting deck. Native group and putObject are different paths. Verify exact ordered GUIDs internally, consumption of source objects and two stationary samples. A mismatch may already have changed the scene. No automatic rollback or retry.
* A timeout, interruption or outcome_unknown requires local inspection. The last receipt is scoped to this session. A pending/uncertain request never starts a second mutation. After reconciliation use !lab off to clear state. A seat change, disconnect, join or load revokes access. Never resume via a new ID after a lost reply.

## Review gates

Run python -m unittest discover -s tests, lua5.2 tests/utility.lua, lua5.2 tests/operations.lua and the pinned CI federation and Windows fixtures. Keep the poker source commit 6291bd2 in history when merging because the local updater resolves that exact commit. The old source is retained for migration. No Tomo or Masters release pin changes.

Physical checks remain pending. On an authorized disposable fixture test two seats, hidden zones, consent expiry, drift, occupied destinations, replay and lost callbacks. Compare Card + Card and Deck + Card order separately. Check actual group timing, tag retention and GUID replacement. Stop on any ambiguity. This lab does not fix or replace the Tomo migration in #25.

See [matrix](COVERAGE.md).
