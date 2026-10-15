# Milestone 11 — Country worker coordination

The optional backend mode runs four country-scoped Godot processes alongside the existing central authority. Eleven aggregate cities belong to those partitions; RatRace continues to use its live central kernels. Workers calculate regional service samples and availability metrics. They receive no full world, residents, model credentials, action tools, event recorder or persistence handle.

## Run and inspect

```bash
bash scripts/launch.sh backend-workers
# In another terminal:
bash scripts/launch.sh remote
```

Open **K** to inspect the confirmed country view, worker readiness and recovery count. The local HTTP endpoint `GET /v1/workers/status` reports each country's region count, completed sample jobs, readiness and restarts, plus committed/aborted ticks and the most recent calculation duration. It uses the existing session boundary. Offline play and `backend` retain local calculations.

For the existing Docker wrapper, select the same mode with:

```bash
AI_CIV_REGION_WORKERS=countries bash scripts/launch.sh docker
```

Compose passes the option into the single backend container. Container execution and host TCP connection still need validation outside the managed environment's restrictions. This milestone's demonstrated transport is private length-prefixed stdin/stdout between real local processes.

```bash
bash scripts/launch.sh preview-region-workers
bash scripts/launch.sh test-region-workers-scenes
server/.venv/bin/python -m pytest server/tests/test_region_workers.py -q
python3 scripts/validate_region_workers.py
```

The preview shows recorded acceptance packets from an actual killed-and-restarted local worker. It is labeled read-only and does not imply a live network connection.

## Atomic updates and recovery

The central worker stages a candidate snapshot. It advances core kernels, source recovery, country team allocation and delivery under the existing shared clock, then sends bounded sample jobs to the owning country processes. The coordinator settles every partition, checks country/configuration/stage/frame identity and exact run membership, and sends the combined samples back to the central worker. Central deterministic verification rejects altered values or metrics before generating service-change and closure events in the original sorted order.

At speed four, all four logical-minute frames belong to one staged update. Only the finished candidate replaces the central adapter. SQLite then commits its snapshot and events before the Python authority publishes or acknowledges it. Failure on a later frame discards the entire candidate. Persistence failure after calculation keeps the exposed snapshot at the last durable commit and stops the authority.

Country workers are stateless. One failed or timed-out pure calculation can restart its process and replay the same fenced job. A second failure stops further updates; restarting the backend restores the last validated SQLite checkpoint. Mutating central RPCs are never automatically replayed. A unique stage ID, per-minute frame, fixed country membership and a digest of the installed regional configuration fence stale or misrouted replies. Requests are bounded to four runs and 64 KiB per country, with one outstanding request per process.

The authority remains responsible for permissions, country support budgets, stable event IDs, pause/speed, reset/restore, command idempotency and durable state. Worker restarts do not reset the world or duplicate its clock. Country scopes and RatRace's linked-core boundary are fixed by the existing configuration.

## Verified behavior and limits

Acceptance compares complete snapshots, regional projections and causal events against local execution at every scheduled tick across four active countries. It also exercises country team queues and release, manual recovery, pause/speed, reset/restore, private comparisons, worker exit/timeout, stale replies, forged values, late-frame failure, durable failure, restart and shutdown. The client scene checks the actual status packets and read-only UI. Retained evidence is under [region worker artifacts](../artifacts/region_workers/README.md).

This is a single-host process coordination slice. It adds no multi-host transport, worker migration, independent regional clocks, persistent shard stores or extra researcher identities. Explicit controller actions, including `simulation.advance`, and private replay comparisons continue to execute centrally; scheduled backend ticks use the country workers. There are at most four active regional exercises, as before. Central sample recomputation deliberately prioritizes verification and parity. Recorded durations include communication and validation overhead and establish no performance improvement or national-scale capacity claim.

Milestone 12 now supplies [a bounded individual population slice](28_INDIVIDUAL_POPULATION.md) across the existing cities. Multi-host coordination and reduced verification overhead remain separate scaling work.
