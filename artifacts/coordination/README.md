# Milestone 17 evidence

Executed **1,407 Godot checks**, **297 backend tests** and **seventeen independent validators**, all passing. The focused coordination suites contribute 20 backend cases, 20 packet/cache checks and 11 real scene/control checks.

- `two_clients.json`: actual in-process HTTP/WebSocket sessions for two operators and a viewer. It records authenticated creation, handover, resolved-but-OPEN progress, explicit completion, matching viewer state, three board history entries and the associated command receipts. Metadata-only changes preserve the exact domain snapshot.
- `backend.log`, `backend_coordination.log`: full and focused executed backend output. Cases cover starter/owner gates, viewer denial, malformed commands, revision concurrency, restart/exact retry, revoked owner reassignment, old checkpoint loading, snapshot-import provenance, bounds, transaction rollback and corrupted/missing history.
- `godot_checks.json`, suite logs, `godot_run.log`: all 30 suites and zero check failures. Coordination validation rejects malformed/evidence-mismatched packets, rollback and conflicting ownership. Scene checks exercise real controls, queued confirmation, handover, viewer/disconnect denial and offline fallback.
- `launcher_scene_check.log`: actual `test-coordination-scenes` launcher dispatch and its eleven checks, after the pending-request lifecycle change.
- `validators.log`: all seventeen independent validators. The coordination validator joins board revisions/owners and log commit IDs to authenticated receipts, then joins the root and completion IDs to actual regional kernel events.
- `import.log`, `import_final.log`, `smoke.log`, `preview_headless.log`: editor import, 120-frame runtime and recorded preview execution. Managed editor socket errors are distinct from script/parse failures.
- `team_objectives.png`, `preview.log`: genuine native Compatibility-renderer capture/log showing Morgan's completed objective and actual closure evidence. It is clearly labeled as a recording with a read-only disconnected cache.

Domain save version 9 is retained; the durable board lives in the checkpoint sidecar and history. Offline play remains independent. Real TCP/LAN graphical clients, on-network reconnect/refusal cases and Docker execution remain unverified. There is no new performance claim. See [workflow, authority and limits](../../docs/33_TEAM_OBJECTIVES_AND_OWNERSHIP.md).
