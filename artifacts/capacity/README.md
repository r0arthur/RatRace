# Milestone 13 evidence

Passed **1,262 Godot checks**, **186 backend tests** and **thirteen independent validators**. The focused capacity suites contribute 42 Godot kernel checks, 18 scene checks and 12 backend cases. Editor import, 120-frame headless smoke, Python compilation and shell syntax checks also passed. The managed environment blocks the editor's socket listener; import logs include those socket errors without script errors.

- `snapshot.json`: completed offline exercise, with fixed-model root provenance and version 9 state.
- `comparison.json` and `backend_comparison.json`: private baseline/support-enabled/support-disabled replay reports, measured stocks, queues and complete recovery.
- `backend_snapshot.json`: confirmed state recovered after a durable mid-recovery restart and replacement of a failed pure country worker.
- `worker_parity.json`: 18 scheduled ticks across four countries with identical full local/worker snapshots and event sequences.
- `stream_fixture.json`: actual ASGI WebSocket packets with a bounded selected-city process history.
- `backend.log`, `godot_checks.json`, suite logs and `integration.log`: executed regression output.
- `validators.log`, `import.log`, `smoke.log`: independent evidence/configuration validation, editor import and headless runtime smoke.
- `capacity_preview.png` and `preview.log`: actual native graphical capture of the paused offline recovery preview.

Run `python3 scripts/validate_capacity.py` after the capacity kernel/backend suites to independently reconstruct 100 pressured samples, check stock/work conservation, recovery closure, ten stream packets and four-country parity. Baseline reports explicitly record that no capacity-pressure solver was exercised.

These are fixed fictional service units. They do not establish real infrastructure fidelity, live TCP connectivity, Docker execution or a new performance result. See [controls, model and limits](../../docs/29_ABSTRACT_CAPACITY_AND_RECOVERY.md).
