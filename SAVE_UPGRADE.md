# Updating a saved table without replacing its slot

Use a trusted full Git checkout and Python 3.11+. The local CLI reads a **saved JSON snapshot**. It never connects to TTS or Steam. You can leave TTS running. Pause play, finish any active poker hand, save the current position manually and wait for the write to finish. Use an ordinary local folder with hard links and no competing editor or sync client. Keep the source and all backups private.

## Updating a table already in play

1. Before pulling, finish or reconcile any earlier update using its original checkout. Save the latest position in a separate slot. Keep that file and the old images. A Git pull alone does not edit a save.
2. For a checkpoint or local art refresh, use the first recipe below. For a reviewed Global change, use the second. Work from a clean full checkout of main. Check `git status --short --branch` and record `git rev-parse HEAD` after pulling. Keep the checkout, inputs, plan and backup ID private and unchanged until verification.
3. Inspect `planned_changes` before applying. An empty list means no field edits relative to the input. Expect only scripts for a Global upgrade or deck_definitions and/or image_definitions for art. For rollback the input is the backup. Confirm the source and target script hashes. A newer repository commit can have the same target script.
4. Check `state_migration`. This release preserves serialized state or restores an exact backup. It never translates a data schema. Only use compatible saves listed below. If a future script needs a different schema, retain the old script until a versioned converter, validation and rollback fixture exist. A checkpoint alone cannot make incompatible data safe.
5. Apply once. Verify the original plan before loading. If the reply disappears, go directly to verification. Keep playing on the original only after resolving which slot is authoritative.

## Existing games with active state or custom scripts

Use **--keep-script** for a checkpoint or art-only revision of a trusted save. The default script migration restrictions still apply without this option. This mode works without Git history. It accepts the supported named JSON structure, including active hands, groups, nested decks and custom Lua. It never evaluates Lua or replaces serialized state. Untrusted saves can still run code when opened in TTS. Only load your own trusted copies.

```powershell
$src = Read-Host 'Original local JSON save'
$dst = Read-Host 'New unused JSON slot'
$job = @('--save', $src, '--output', $dst, '--keep-script')
# Optional before preview: $job += @('--assets', 'C:\local-art\revision.json')
$preview = py -3 save_upgrade.py @job | ConvertFrom-Json
$preview
# After reviewing the plan
if ($preview.status -ne "preview") { throw "Review preview status first." }
py -3 save_upgrade.py @job --apply $preview.plan
py -3 save_upgrade.py @job --verify-plan $preview.plan
if ($LASTEXITCODE -ne 0) { throw "Stop and reconcile both files." }
py -3 save_upgrade.py --save $src --output $dst --compare
```

A checkpoint is byte-identical. Art-only changes use the image manifest below. The existing rollback command can recover either type of backup into a new slot. Restoring a JSON snapshot cannot recreate unsaved changes or replace missing external files. Loading an active save still depends on the original game's own save/load logic.

**--compare** reads two JSON files without writing. It reports only fixed categories of differences, never arbitrary keys, paths, card faces or GUIDs. For an art change expect only deck_definitions or image_definitions. For a Global-only upgrade expect scripts. A category change exits 2, including expected changes. Use --verify-plan with the original token for exact verification. A formatting-only difference is equivalent with byte_identical=false. Array order matters. Compare the verified candidate with a separate save after loading to detect any unexpected onLoad changes. Stop and inspect if poses, hands, turns, scripts, containers or other fields drift.

## Preview a reviewed change

From the repository root in PowerShell, choose an existing local copy and a fresh slot in the same TTS Saves folder. Do not reuse an autosave, Workshop file or active slot.

```powershell
git pull --ff-only
$src = Read-Host 'Existing local TS_Save_#.json'
$dst = Read-Host 'Unused local TS_Save_#.json'
$job = @('--save', $src, '--output', $dst)
$preview = py -3 save_upgrade.py @job --dry-run | ConvertFrom-Json
$preview
```

Standalone Lab has a separate [offline-only manifest](#standalone-lab-migration) and uses the same commands. The following restrictions describe the shared editor release manifest for game scripts.

Check mode, changes and both Global hashes. A new repository commit only changes a table if it changes a reviewed release pin in [tabletop.py](tabletop.py). The script digest uses LF. The optional source_commit is a matching local Git revision, never proof of when or where a save was created. It can be null for limited history. The target commit and its exact script digest are verified from local Git before writing. Unknown custom scripts, missing target blobs, malformed JSON, duplicate keys or object GUIDs, and incompatible state stop the operation.

For script replacement the supported scope is same-mode poker setup and simple Tomo v1 saves without active groups, piles, revealed anchors, player decks or a populated Pozo. Existing active Tomo structures need a separate semantic migration. Utility, combined Lab bundles, custom Masters, halo builds and arbitrary Lua are outside this release manifest. Use their original save unchanged. The optional #25 reconciliation is independent.

## Create and reconcile

Only proceed when status is preview and the change matches your intent. No need to close the application. The plan binds the exact source bytes, destination, target and optional image versions. A changed plan requires a fresh preview.

```powershell
if ($preview.status -ne "preview") { throw "Review preview status first." }
py -3 save_upgrade.py @job --apply $preview.plan
py -3 save_upgrade.py @job --verify-plan $preview.plan
if ($LASTEXITCODE -ne 0) { throw "Stop and reconcile both files." }
```

* **already_current** means the reviewed script is already present and no image change was requested. No copy or reload is needed.
* **created** or **already_verified** means the candidate bytes were verified on disk. The original slot remains intact. An exact backup lives under `~/.gway-tabletop/save-history/<backup_id>.bak`. Keep the backup ID and original resources locally.
* **verified** from --verify-plan means the original plan still matches the current inputs and both the destination and backup match the expected bytes. The older --check checks only the destination against a fresh computation. It cannot establish backup integrity. Neither command writes. Keep external assets separately.
* **unconfirmed** exits 2. Inspect destination and backup independently. If either is absent or different, stop. Preserve any existing files. If the plan changed, use the checkout and inputs from the original preview to investigate. Never substitute a fresh token as evidence for an old write.
* After successful verification, load that copy through Games > Save & Load. Inspect the actual table before continuing play or saving again. Manual loading runs onLoad, which can change objects. No automatic gameplay verification is implied.
* **absent**, **different** or **occupied** exits with status 2. A refused operation exits with status 1. After any lost response stop and check both slots with the same version of the checkout and original inputs. Never automatically repeat an uncertain write. An interrupted backup can exist even when the destination is absent.

The utility substitutes only the top-level LuaScript and explicitly requested image string tokens. Other saved bytes are retained, including BOM, numeric spelling, Global and object LuaScriptState, object scripts and XML, hands, hidden zones, tokens, transforms, deck order, nested objects, custom data, notes and turn settings. It validates a second JSON parse. Each file is staged, flushed and linked without replacing an existing name. The backup and destination are separate steps. This is not a transaction across files, a guarantee against power loss or a lock against another process. Keep drafts, saves and receipts away from public logs.

## Physical round trip and hand position drift

**Partial physical evidence, outside MCP.** A single-view operator test on TTS 20.0.8 at [986d66d](https://github.com/arthexis/gway-tabletop/commit/986d66d5a90fb67c43cbb6cc78b377a439ed09b4) reported a successful standalone P1 to P2 copy, manual load, second save and loaded rollback. The original was byte-identical. Before loading, only Global Lua changed. After saving again the P2 script hash matched and the operator confirmed piece identities and poses, deck order, turn, counter and Lua state. Six hand zones retained their reported identities and colors but changed coordinates. One reported Y difference was +1.369. Full geometry preservation remains open. This is a sanitized operator report. The regression fixture is synthetic.

The [save schema](https://kb.tabletopsimulator.com/custom-content/save-file-format/) distinguishes Hands.HandTransforms from ordinary object transforms and the per-object Hands flag. The [player API](https://api.tabletopsimulator.com/player/instance/#gethandtransform) exposes position, rotation and scale by color and index. Neither establishes a permissible displacement here. The [standalone Lab load and save handlers](https://github.com/arthexis/gway-tabletop/blob/986d66d5a90fb67c43cbb6cc78b377a439ed09b4/lua/Lab.lua#L40-L41) do not call [the hand setter](https://github.com/arthexis/gway-tabletop/blob/986d66d5a90fb67c43cbb6cc78b377a439ed09b4/lua/Lab.lua#L323). The observation localizes drift to the load/save interval. Engine adjustment, script effects and serialization remain distinct hypotheses.

Use the following read-only comparison on trusted local files. Never include private saves or raw diffs in reports.

```powershell
py -3 save_upgrade.py --save $src --output $dst --compare --geometry
py -3 save_upgrade.py --save $dst --output $resaved --compare --geometry
```

Set $resaved to the separate post-load JSON. The first comparison should show only scripts for a Global-only replacement. Exit 2 still means different, even for expected changes. The optional position_diagnostics list flags axes, never values. It pairs Hands.HandTransforms by array slot with matching Color and matching GUID when present, and top-level objects by GUID. It checks Transform.posX/Y/Z and the fixture's Position.x/y/z hand layout. An object flag alone does not identify a seat. Unresolved pairs need local review. The strict comparison still covers order, rotations, scale, settings and unrecognized fields. An empty diagnostic list cannot certify geometry. No tolerance, corrective write or automatic retry is applied.

**Next authorized control.** Use two fresh synthetic copies from the same starting save. Keep one on unchanged P1, upgrade only the other to P2. Fix TTS build, table, hands settings and seats. Avoid hand operations. For each arm compare before load, immediately after load using local read-only getHandTransform if available, after manual save to a fresh slot and after a second unchanged cycle. Check correspondence locally before comparing runtime and serialized coordinates. Record only axes affected, pairing confidence and whether drift recurs. Shared drift suggests a common load/save path. P2-only drift needs script isolation. A stable runtime with divergent saved values warrants a serializer check. Stop on unexplained drift and retain originals. Never compensate by moving a hand.

## Later acceptance in TTS

Use a disposable synthetic table. Record the original turn, poses, deck order, zones, counters and expected script version privately. Load the verified copy manually, inspect those invariants, save to a third slot and compare that file with the verified copy. Inspect every changed category locally, including any onLoad rewrites. Rehearse restoring into a fourth slot. Keep the test separate from a live game.

For public Lab use two ordinary seats with hands off and record an allowed effect and a refusal. Separately enable hands with normal hiding, use two ordinary non-teammate views and check a synthetic private marker with its owner. It must be absent from the other view and all public replies and events. Never publish marker values. Host or Black/GM inspection alone cannot establish privacy. Neither test authenticates a remote Steam caller.

## Restore the exact prior JSON

Choose another empty slot. Restoring never runs the new script or overwrites subsequent play.

```powershell
$restored = Read-Host 'Another unused JSON slot'
$undo = @('--rollback', $preview.backup_id, '--output', $restored)
$restore = py -3 save_upgrade.py @undo | ConvertFrom-Json
$restore
if ($restore.status -ne "preview") { throw "Review rollback status first." }
py -3 save_upgrade.py @undo --apply $restore.plan
py -3 save_upgrade.py @undo --verify-plan $restore.plan
if ($LASTEXITCODE -ne 0) { throw "Stop and inspect the recovery slot." }
```

Load the restored slot manually. It references the original assets. The backup does not contain external files, later edits or unsaved moves.

## Optional local art revision

Install Pillow as for the deck generator. Add `--assets <manifest.json>` to the job before preview, apply and check. Keep each reviewed PNG under a new permanent filename next to the manifest. Each entry maps one exact old URL to a sibling PNG and its lowercase SHA-256. Example schema, with placeholder values to replace locally:

```json
[{"old":"file:///previous.png","file":"edition2.png","sha256":"<64 lowercase hex digits>"}]
```

Only CustomDeck FaceURL and BackURL and CustomImage ImageURL in object records and their children are eligible. All matching occurrences change together. Confirm the sheet dimensions, slot order and face/back mapping manually. Geometry, IDs and deck definitions are unchanged. No download, upload, Workshop update or asset-bundle change occurs. Local file URLs may reveal a local path inside the private JSON and will not serve online guests. Do not distribute the save.

## Why a manual load?

The official [External Editor API](https://api.tabletopsimulator.com/externaleditorapi/) reloads the save during Save & Play. It can discard pending edits. Event 6 reports a save. It cannot create a new slot on request. The existing interactive update-global flow remains available separately. See [Save & Load](https://kb.tabletopsimulator.com/getting-started/games-save-load/), [file format](https://kb.tabletopsimulator.com/custom-content/save-file-format/) and [onLoad and onSave](https://api.tabletopsimulator.com/events/).

Run `python -m unittest discover -s tests -p test_save_upgrade.py` with the synthetic fixture. No physical acceptance credit is earned by the file checks. The [two separate lab and hand-privacy gates](LAB.md) remain open.

## Standalone Lab migration

The copy-only updater recognizes the exact P1 Lab Global and upgrades it to the generic P2 version pinned in save_upgrade.py. Retain source commit 57ac3af7c36ec95edc5ed76690201738168405de in Git history. Use the ordinary preview, apply, check and restore flow above. Only an empty initial state or a completed version-2 lab snapshot is eligible. Reconcile an interrupted save locally before changing scripts. Verify the saved action count, untouched objects and hand zones after loading. Grants and temporary ownership must be issued again. The optional combined Tomo bundle is excluded. The editor and Remote reload allowlists are unchanged.
