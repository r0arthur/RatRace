# Milestone 14 evidence

Passed **1,300 Godot checks**, **207 backend tests** and **fourteen independent validators**. The focused suites contribute 25 Godot adapter/permission checks, 13 scene/UI checks and 21 backend cases. Editor import, 120-frame headless smoke, recorded-preview startup, Python compilation and shell syntax also passed. Import includes the managed environment's blocked editor socket-listener errors, with no script errors.

- `two_clients.json`: actual operator and viewer WebSocket snapshots from distinct authenticated ASGI connections, with the same committed world and different permissions.
- `regional_packet.json`: actual viewer subscription containing only its selected city.
- `audit.json`: full authenticated command receipts for the shared capacity exercise and clock advance.
- `acceptance.sqlite3`: committed checkpoint, action/result cache, causal event archive and receipt transaction from that run. No credentials are included.
- `backend.log`, `godot_checks.json` and scene logs: executed regression results.
- `validators.log`, `import.log`, `smoke.log`, `preview_headless.log`: independent reconstruction and runtime checks.
- `researcher_preview.png` and `preview.log`: actual native graphical view of the recorded two-client verification, explicitly read-only.

`python3 scripts/validate_researchers.py` independently checks SQLite integrity/digests, joins receipts to namespaced actions/results and causal events, confirms identical two-client snapshots and distinct roles, and verifies bounded history and selected-city scope. Focused tests also cover every HTTP mutation route, WebSocket viewer denials, same-ID operators, durable retries, role downgrade on restart, reset/restore archive provenance, malformed permission packets and an audit-insert failure that cannot publish state.

Live TCP, simultaneous graphical clients and Docker execution remain unverified. The graphical preview consumes recorded backend packets; it is not presented as a live connection. See [launch, authority and limitations](../../docs/30_SHARED_RESEARCHERS_AND_ROLES.md).
