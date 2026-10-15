# Milestone 9 acceptance evidence

Durable backend state and read-only regional subscriptions are implemented. The normal backend stores its checkpoint/event archive in `server/.state/world.sqlite3`; the existing Docker bind mount retains it across container restarts. Offline play remains the default.

## Executed acceptance

| Check | Actual result |
|---|---|
| Complete Godot regression | **1,059 checks, zero failures**, across 17 suites; affected backend/regional scenes rerun after the final header change |
| Complete backend regression | **138 passed**, including 22 durability/subscription cases |
| Independent validators | **Nine passed**: config, society, companies, AquaCore, research, builder, sectors, regions and durability |
| Editor import | Exit 0; no GDScript parse errors |
| 120-frame headless smoke | Exit 0 |
| Shell syntax / Python compilation | Passed |
| Native graphical preview | Actual 1280×800 capture of recorded backend packets, through the real K panel/cache; three incremental updates |

The editor reports its existing socket-listener restriction in this managed environment. The graphical run uses the native Godot connector and Intel Compatibility renderer. Existing GDScript warnings remain nonfatal. No live TCP or Docker-daemon connection is claimed.

## Recovery and transaction evidence

[Backend acceptance log](backend-tests.log) exercises exact recovery of an active delivered support team, authored bank, validated private research report, domain action results, clock and pause/speed. It also covers a subprocess exiting without cleanup, a real SQLite trigger aborting a transaction, persisted reset/control retry IDs, generation-scoped archives, corrupt/missing checkpoints, wrong storage versions and an exclusive storage lease.

[Restart result](restart.json) records exact snapshot recovery and matching action retry results. [SQLite acceptance backup](acceptance.sqlite3) contains real transactions across initial state, reset and restore. The independent [durability validator output](validate-durability.log) verifies four checkpoint commits and eight archived event rows across those epochs, plus six-city reconstruction from four actual stream packets. Checksums verify consistency; they do not authenticate a modified database.

## Incremental projection evidence

[Recorded packets](stream_fixture.json) come from the actual ASGI regional WebSocket and real Godot authority. Selected rows and run audit update together; an unrelated country advances the revision without leaking its records. The fixture also retains country replacement, reset and an authoritative full snapshot for independent reconstruction checks. The latter is a test comparison artifact, not a field on the regional wire channel.

The actual [payload sizes](payload_sizes.json) are:

| Packet | Bytes |
|---|---:|
| Full-world snapshot | 93,767 |
| Initial one-city baseline | 1,271 |
| One-city outage delta | 2,164 |
| Unrelated-country revision delta | 326 |

The full snapshot and unrelated delta share the same revision. The baseline and outage delta are earlier packets in the same trace. These figures describe selected-monitor payloads, not total traffic saved by the walkable game, which still receives full snapshots.

[Graphical preview](regional_stream_preview.png) displays the recorded country view, three incremental updates and the recorded/read-only label. It does not claim a live backend connection. Start the same review with `bash scripts/launch.sh preview-region-stream`.

## Bounded timing sample

[Benchmark](benchmark.json) ran one regional rehearsal and twelve ticks with actual Godot execution and SQLite commits, then closed/restarted the authority and verified exact recovery:

| Measurement | Result |
|---|---:|
| Start action including commit | 16.5 ms |
| Tick including commit, median | 24.6 ms |
| Tick including commit, maximum | 31.5 ms |
| Worker startup and validated restore | 853.6 ms |
| Closed database size | 417,792 bytes |
| Snapshot JSON size | 165,316 bytes |

This short sample is specific to this machine and workload. It establishes neither sustained throughput nor rendered FPS. The latest full checkpoint and complete current event history remain resident; archive retention/compaction, city geometry unloading and distributed workers remain future work.

## Retained files

- [Suite manifest](regression.json), individual suite logs and [backend log](backend-tests.log).
- [Checks](checks.json), [validator manifest](validators.json), import/smoke logs and validator outputs.
- `acceptance.sqlite3`, `restart.json`, `stream_fixture.json`, `payload_sizes.json`, `benchmark.json` and the actual graphical screenshot/log.

See [implementation, recovery and protocol guide](../../docs/25_DURABLE_STATE_AND_REGIONAL_SUBSCRIPTIONS.md). The next proposed milestone is city loading/unloading with memory and interaction profiling.
