# Milestone 11 evidence

These artifacts come from actual local Godot subprocesses. No live TCP or Docker container execution is claimed.

- `parity.json`: exact full-snapshot/event equality across sixteen scheduled ticks and four active countries, per-country job counts, and observed durations. The country-process case also uses SQLite; these timings are not a speedup benchmark.
- `stream_fixture.json`: five consecutive country subscription packets including a real killed-worker recovery, the confirmed world envelope and worker status.
- `acceptance.sqlite3`: backup of the corresponding durable checkpoint and event archive.
- `failure_repeated_exit.json` and `failure_forged_values.json`: failed-tick records showing unchanged exposed/central snapshots, durable commit IDs and subscriber queues.
- `backend.log`: full suite, 159 passed. `workers.log`: expanded worker suite, 22 passed after adding non-object reply recovery. These runs overlap; they cover 160 distinct backend cases.
- `godot_checks.json` and suite logs: 1,105 checks, zero failures. `scene.log`, `import.log`, `smoke.log`, `validators.log`: executed scene/import/smoke and eleven independent validators. Editor import logs also show the managed environment's blocked editor socket.
- `operations_preview.png`: native graphical capture of the recorded, read-only country-worker recovery view.

Run `python3 scripts/validate_region_workers.py` to independently reconstruct the subscription and inspect checkpoint/event integrity. See [implementation and run instructions](../../docs/27_DISTRIBUTED_REGION_WORKERS.md).
