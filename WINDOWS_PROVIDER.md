# Native Windows provider handoff · #32

This implements the [proposed #1270 contract](https://github.com/arthexis/gway-remote/issues/1270), not enrollment or an independent gateway. The old POSIX v1 manifest and optional SSH relay are unchanged. Do not register both transports for the same source on a node.

## Approval and prerequisites

Use a reviewed Git checkout at the exact approved SHA, Git and a trusted 64-bit CPython 3.11+ for the interactive Windows user. No Pillow, pip, service, administrator rights or new credentials. The installer reads committed blobs only. Review the installer itself and use a clean checkout. Remote must first provision the private local profile directory `%LOCALAPPDATA%\GWay Remote`. No directory creation, permission repair or discovery of unrelated data by this installer. Windows rejects redirection outside the canonical profile, reparse points, unexpected owners, foreign allow entries and linked files. The current token's default Administrators owner is accepted on elevated runners. The allow list covers the user, OWNER RIGHTS, SYSTEM and Administrators. Remote must independently verify its own ACL and digest policy.

From that checkout, preview without installing. Compare the printed revision with the approved SHA.

```powershell
$rev = git rev-parse --verify HEAD
py -3 -I -S .\install_provider.py --revision $rev
```

**Only after explicit installation approval**, with Remote discovery paused or inactive and no sessions in flight, run the same command with `--install`. This publishes two files and may immediately make the source discoverable. The installer never calls Remote.

1. Write the standard-library-only `tabletop.pyz` to a private staging directory and rename on the same volume. It contains the native entry point, provider, editor bridge and [lifecycle helpers](LIFECYCLE.md).
2. Publish UTF-8 `tabletop.json` last. Its only keys are revision (40 lowercase Git hex characters) and sha256 (64 lowercase hex characters of the exact archive). No paths, secrets, commands, identity or tool arguments.
3. Repeating the same install verifies existing bytes. An interrupted archive-only install can resume. Mismatches fail without replacing data. Use the original approved revision and matching interpreter to uninstall via `--uninstall` before changing versions. Uninstall verifies both files, removes the manifest first, then the payload, and leaves the Remote root and all other files alone. Repeat after a partial uninstall. Keep the previous reviewed checkout for rollback. No parallel installer or custom global lock.

## Execution, admission and recovery

Remote validates the pinned digest and starts its trusted Python with the fixed argv array `[python, "-I", "-S", absolute_tabletop_pyz]`, clean environment and piped stdio. No shell. MCP JSON lines 2025-03-26. Initialize, send notifications/initialized, list live tools, enforce authenticated scope, then call. Source ID tabletop. No node arguments pass through to the provider. Listing does not require TTS. The registered process exits at EOF. Remote owns cancellation and the proposed 10 s, 512 MiB, 8-process and 256 KiB session limits. The provider accepts up to 32 KiB per input line and uses a 6 s editor timeout. No resident worker.

Only status may ping during a locked or unverified session. It takes no arguments and returns connected plus the observed Windows session state. A pong does not authorize play. The native package checks the current Win64 WTS session before and after other calls. Locked, unavailable or unknown states block them. A change after dispatch suppresses private output and reports outcome_unknown for writes. Checks are samples, not a guarantee against a transition mid-call. A sleeping or unreachable node cannot answer. Remote must report its own transport availability and reconnect with fresh discovery. Never retry an ambiguous write with a new ID. A refused TTS connection returns connected=false. Missing callback or port conflict reports provider_unavailable. Do not infer the engine stopped or attempt to start it.

The editor uses only 127.0.0.1 ports 39999 and 39998, message 2 and a correlated message 4. No firewall rule, inbound network listener, Lua evaluation or forwarding. Other local processes are trusted. Keep the editor callback port exclusive during a request. Host view, role and rulebook checks remain in the selected Lua Global. The archive includes all 30 tools, including #28. The five utility operations require the separate [utility Global](UTILITY.md) and writes require host consent. No saves change during installation.

## Acceptance still required

Hosted Windows and Linux tests use a disposable profile and simulated editor. Linux also runs the pinned POSIX Remote catalog and read/execute gate against the packaged provider. Linux staging is a fixture under HOME, not a POSIX registration mechanism. The native tests pin Remote after #1273 and #1277 at 0b438a8b40cb4b514e4f6626fb3a76784e0cf647 for manifest validation, catalog discovery, read-scope rejection and an actual status call to the simulated editor. Authenticated outbound transport, production Job Object limits and enrollment remain Remote dependencies. No real Watchtower, device, editor or sleep test is implied.

After separate operator approval, verify Remote ownership and enrollment, install under a profile with spaces and Unicode, verify digest, discover tabletop and deny deck_deal to a read-only principal. Invoke only status without TTS, then with an approved blank test Global answering ping. Lock and resume Windows, disconnect and reconnect transport, check callback cleanup and live rediscovery. Confirm no secret or private hands in output. Stop discovery, uninstall and confirm the source disappears while the existing saves and Remote identity remain intact.
