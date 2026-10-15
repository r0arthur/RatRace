# Milestone 15 evidence

Passed **1,340 Godot checks**, **230 backend tests** and **fifteen independent validators**. The focused suites contribute 24 Godot presence checks, 16 avatar/UI/travel scene checks and 23 backend cases. Editor import, 120-frame headless smoke, preview startup, Python compilation and shell syntax also passed. Import includes the managed environment's blocked editor socket-listener errors without script errors.

- `two_clients.json`: actual authenticated world/team WebSocket packets for an operator and a viewer, distinct spawn slots, matching membership and a viewer's accepted pose.
- `left.json`: actual full membership baseline after the viewer disconnects.
- `domain_isolation.json`: confirmed world after pose activity and denied world mutation, with unchanged checkpoint count and no command receipts.
- `travel_fixture.json`: confirmed shared journey, used to verify only its authenticated owner is carried by the charter.
- `backend.log`, `godot_checks.json` and scene logs: executed regression output.
- `backend_team_final.log`: all 23 focused cases passed again after ensuring replacement notices supersede queued poses, preventing automatic takeover loops.
- `validators.log`, `import.log`, `smoke.log`, `preview_headless.log`: independent reconstruction and runtime checks.
- `live_launch.log`: actual local TCP launch attempt and environment result.
- `team_avatars.png`, `team_panel.png` and `preview.log`: genuine native graphical views of the recorded two-player verification.

`python3 scripts/validate_team.py` independently compares both clients' membership, validates configuration digests, identities, slots, bounds and ordered poses, joins departure ownership to authenticated source action IDs, and verifies that movement leaves domain state/checkpoints unchanged. Backend cases also test non-finite/malformed poses, stale frames, rate limiting, eight-member queue bounds, replacement fencing, expiry, generation changes, unauthorized sessions, restart cleanup and viewer permission separation.

The graphical preview is a labeled recording. Live TCP, simultaneous graphical clients, LAN/public hosting and Docker execution are not claimed. See [controls, architecture and limits](../../docs/31_TEAM_MULTIPLAYER_AND_AVATARS.md).
