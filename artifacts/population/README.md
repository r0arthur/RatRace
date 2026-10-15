# Milestone 12 evidence

Passed 1,202 Godot checks, 174 backend tests and twelve independent validators. The population suites contribute 58 kernel checks, 39 scene checks and 14 backend cases.

- `legacy_v8.json`: retained pre-population snapshot, used for real migration checks.
- `snapshot.json`: offline personal conversation, bounded memory, colleague relationship and service-reaction evidence.
- `backend_snapshot.json`: confirmed backend state after a pending message/break survived durable restart.
- `backend.log`: full backend regression output.
- `godot_checks.json` and suite logs: actual Godot regression results, including population kernel and scene checks.
- `validators.log`, `import.log`, `smoke.log`: independent data/evidence validators, editor import and headless smoke. The managed environment blocks the editor's socket listener; import logs can include those socket errors.
- `individual_preview.png` and `preview.log`: actual native graphical preview of an interactive, paused offline world.

Run `python3 scripts/validate_population.py` to validate the configuration and independently reconstruct relationships, deadlines, memory provenance and personal service evidence. Live TCP and Docker execution remain outside the demonstrated environment. See [controls and limits](../../docs/28_INDIVIDUAL_POPULATION.md).
