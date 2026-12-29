# Private native art deck

Offline Python 3.11+ with Pillow >=10.1,<14. Use a local private directory outside Git, sync clients and Workshop. No downloads, scripting, rules or overlays. Generate on the eventual host because the files use absolute local file URIs. Keep each output at its original path. Local artwork will not be available to other computers.

## Curator handoff

CSV UTF-8 with a header, one row per stable slot. Extra columns are ignored. ZIP members are read directly by exact filename without extraction. Example rows are schematic, not assignments.

```csv
card_id,short_name,power,power_status,art_status,filename,sha256,source,ability
001,Example,0,approved,authorized,example.png,<64 lowercase hex>,synthetic,
002,,,absent,placeholder,,,,
```

* Use text IDs 001 through 108 exactly once, independent of row order. Keep slots fixed across revisions. For other collections use --count 2 through 216.
* short_name is the approved concise display string. Leave it blank only on a placeholder. No inference from artist, order, zodiac, earlier rulebooks or filenames. Check spelling, glyph coverage and fit in all proofs on the host.
* power is a signed or unsigned integer string (up to four digits, optional minus). Zero is visible. Use approved, provisional (printed PODER PROV.) or absent (empty field, printed dash). Only explicit curator values are rendered. Neither absent nor provisional is accepted outside --preview.
* authorized requires provenance in source, the exact archive filename and SHA-256 of the original bytes. Confirm rights and identity privately before marking authorized. Checksums cannot establish rights. Static PNG, JPEG and WebP up to 32 MB and 40 megapixels. No remote requests. Mark unresolved works placeholder in --preview. The importer skips their files entirely. A broken authorized reference fails closed. No automatic substitution.
* Optional ability is already-approved plain text in the local inspection.json sidecar only. Leave it blank pending decisions. The sidecar also holds slot, initial GUID, CardID, name, Power, statuses and provenance. It is private, never embedded in TTS. Inspect by slot alongside proofs. No hidden-card access control is implied by a local file.

## Generate and review

```powershell
py -3 art_deck.py C:\Private\review1 C:\Private\works.zip C:\Private\manifest.csv --preview
```

Check all proofs, placeholder count, exact mappings and typography. Remove --preview only after all inputs are approved and use another new folder. The folder must not exist. Discard incomplete output after any failure. A successful build writes Scene.json last. Deck.json is the standalone saved object. Scene.json is an independent Table_Round save containing that object. Use one or the other in an isolated table after host approval. Never insert duplicate editions together. A real TTS load, native ALT legibility, deck order, hidden faces and separate-client availability have not been verified.

The shared native builder in custom_game.py keeps the existing rulebook path unchanged. The atlas numbering and GUID pattern follow the [earlier preview](https://github.com/arthexis/gway-tabletop/blob/5617709a31a4d3ec16dc2ac84639b7e38185d247/masters_preview.py), without its panels, hard-coded picks, sample powers or opening order. Slot i (zero-based) maps to sheet 810 + floor(i/54), cell i mod 54, CardID 100 × sheet + cell, initial GUID af plus four lowercase hex digits. Deck GUID feed08. Two 9 × 7 sheets cover 108 faces at 448 × 576. All unused cells including the last are the common back. BackIsHidden is enabled. Proofs are 896 × 1152, aspect contained without cropping. [Custom Deck](https://kb.tabletopsimulator.com/custom-content/custom-deck/) allows combined sheets and a hidden final cell. 4032 × 4032 follows the [4096 guidance](https://kb.tabletopsimulator.com/custom-content/asset-creation/), which is a recommendation. Actual display resolution depends on engine and client settings.

## Revise an existing edition

```powershell
py -3 art_deck.py C:\Private\review2 C:\Private\works2.zip C:\Private\manifest2.csv --preview --previous C:\Private\review1
```

Pass the previous original export folder, not the current played save. Compare both private indexes slot by slot and verify the intended changes. Use the [checkpoint procedure](SAVE_UPGRADE.md#existing-games-with-active-state-or-custom-scripts) on the actual trusted save with --keep-script and --assets C:\Private\review2\update.json. Preview before writing a new slot. Require only deck_definitions, then verify the original plan, backup and copy. Do not retry uncertain writes. Retain the old PNGs for rollback. No change is made to GUIDs, dealt cards, poses, order, serialized state or scripts. All references to the old URLs are replaced, so use only a dedicated scene without shared URLs or remapped sheets. If TTS rewrites paths or a sheet is missing, stop. Never transplant a regenerated deck over an active one. The scripted halo prototype is outside this migration path. Use the independent scene instead.

Run `python -m unittest discover -s tests -p test_art_deck.py` for synthetic coverage.
