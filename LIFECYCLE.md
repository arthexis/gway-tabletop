# TTS owner-assisted lifecycle · #29

## What the API can prove

The [External Editor API](https://api.tabletopsimulator.com/externaleditorapi/) uses loopback 39999 → 39998. Request 0 returns scriptStates in callback 1 even when the custom Lua bridge is absent. Callback 1 can also be unsolicited. A response is evidence of editor traffic only. The provider discards all scripts and XML from the probe. Use the existing status ping separately for a correlated Lua observation. table_status applies only to the opt-in Utility Global.

Game Saved (6) is a notification from TTS. There is no documented request to save the table to a fresh slot. [onSave](https://api.tabletopsimulator.com/events/#onsave) serializes script state and [rewind](https://api.tabletopsimulator.com/base/#storerewindstate) is not a disk save. Save & Play (1) reloads the active save and discards unsaved state. The owner console sends an empty scriptStates array so it supplies no scripts or XML. This particular empty-list behavior still needs physical validation. Message 3 for arbitrary execution is never sent. No engine start, stop, arbitrary load, navigation or silent restoration is offered.

## Contract

The five new tools require execute admission, including private observations. Use only with a trusted local account, no competing external editor and an unlocked desktop. The native Windows package also checks session state before and after calls. The provider accepts no path, slot, title, source, code, target PID or port. Never post tickets, saves or backups publicly.

| MCP tool | Required parameters | Output |
|---|---|---|
| editor_probe | none | editor responded and lua unknown, or editor_offline, editor_unavailable or unexpected_callback |
| save_prepare | ticket, request_id | requests the local console to start observing a manual save |
| save_verify | ticket | last recorded state, plus opaque copy_id once verified |
| reload_preview | ticket, copy_id | eligibility, local confirmation requirement and unsaved-state warning |
| reload_request | ticket, copy_id, new request_id | requests one local confirmation, without claiming reload success |

Use independent 32-character lowercase hex request IDs. The console issues a random ticket bound to one local operation, an empty slot and an in-memory editor snapshot. Only give it to the intended authorized operator. The 240-second window starts with the console operation. The two request records are exclusive per ticket. Repeating an identical ID within its window returns the previous acknowledgement without a second action. Different IDs conflict. Remote may itself refuse repeated writes. Reconcile with save_verify after a lost response. Never retry a write automatically.

## Manual acceptance on a disposable table only

1. Stop play and close other editor clients. Verify the foreground table locally. In an approved checkout with Python 3.11+ and Git, use the next unused slot in Documents/My Games/Tabletop Simulator/Saves. The console cannot choose which slot TTS creates. Never select overwrite. Prefer Windows Python 3.13+ for private directory creation. If the ACL check fails, stop.
2. Before arming, run editor_probe and status separately. The local console holds port 39998 while watching. Do not call any other editor tools during this window. From a local interactive terminal run the following, replacing 91 with the intended unused number.

```powershell
py -3 lifecycle.py --slot 91
```

3. Use the printed ticket in save_prepare. Wait for the console prompt, then **create a new save** in the native TTS UI with the exact one-time title. Do not modify the table. A wrong file, missing event, different name, unstable file, changed scripts or unexpected traffic prevents reload. A matching event alone is insufficient. The console requires a nonempty Global and checks script and XML equality with reviewed final-LF and inert-comment exceptions. The ticket never receives private table contents.
4. Read save_verify. The path through armed, save_prepare and verified represents observed events. A verified receipt is historical and does not guarantee the file still exists. Copy-only is the default. A failed check can leave a user-created file on disk. No cleanup of table saves is attempted.
5. To test recovery, begin a **new** session and fresh slot, adding `--allow-reload` at startup. Only the reviewed Poker/Tomo targets in tabletop.py and the pinned Utility Global qualify. No scripted objects (including nested states and containers) or substantive XML. Other rulebooks may verify a copy but cannot reload. A missing pin blocks approval. Use reload_preview and then reload_request with that operation's copy_id. Verify the active slot and title in TTS yourself. The API cannot prove active slot, dirty state or object positions. Never confirm with pending changes. Type the exact local phrase only when the fresh copy is active and losing unsaved changes is acceptable.
6. The console backs up the fresh file, rechecks disk and live scripts and consumes the one-shot intent before sending a single message 1. save_verify may report reload_request, cancelled, mismatch, expired, outcome_unknown or reload_observed. The latter means callback and independent message-0 readback matched, not proof of a functioning game or successful Lua startup. After the console exits, verify the table visually and re-probe status if supported. A missing callback, script error or interrupted send is uncertain. Inspect locally and never replay. If necessary, restore the private backup manually to another unused slot.

Ticket records live in a private GWay Tabletop Approvals directory under local application data on Windows or the user's home on POSIX. A reload backup is backup.json inside the ticket directory. Treat it as sensitive. The local owner may archive or remove the directory after reconciliation. No server-side persistence, new job service, extra socket or credentials are required. The installed zipapp serves MCP. The approving console runs from the matching source checkout on the same user account.

Hosted tests cover the real provider stdio process, simulated TTS sockets, synthetic JSON copies, failure before dispatch, callback loss, replay and Windows/Linux native package discovery. Physical validation and authenticated node acceptance remain separate.

## Reproducible disposable-table acceptance

Run `python -m unittest discover -s tests -p test_lifecycle.py -v` first. TTS_SIM timings include local stdio process startup and synthetic owner responses. They are not real game latency. The missing-callback fixture shortens the waiting interval to 200 ms.

1. Use a fresh solo table with only the reviewed Utility.lua at 04a05be8b68489c2953cc7dddb69cda8cac73638. Clear placeholder XML only in this new fixture. Add a single unmodified native pawn. Never load an existing game additively. Leave the utility grant off.
2. Capture the TTS version and initial editor_probe, status and table_status results. Verify connected and disabled independently. Use an unused local slot and the copy-only steps above. Inspect the new title, pawn and disabled state locally. Expect verified and refusal of reload_preview.
3. In a second fresh slot repeat with --allow-reload. Cancel at the local prompt first. Expect cancelled and no game reload. Then use a third fresh slot for the positive test. Check the backup matches the new file and the pawn remains. Confirm only the active disposable copy reloaded, then repeat both probes and verify the utility grant is still off.
4. Record receipt states and elapsed times only. If no callback arrives or the game does not visibly reload, stop and retain the backup. Never infer a restart from identical scripts. Treat an unchanged editor projection without physical confirmation as inconclusive.
