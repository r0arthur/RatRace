# Milestone 7 acceptance evidence

The completed regression passed **938 Godot checks** and **101 backend tests**, including **57 sector kernel checks**, **31 sector scene checks** and **17 new backend tests**. Seven independent validators, editor import and a 120-frame headless smoke run passed.

| Suite | Passed |
|---|---:|
| integration | 331 |
| companies | 159 |
| company-scenes | 49 |
| aquacore | 60 |
| aquacore-scenes | 20 |
| remote | 23 |
| backend-scenes | 24 |
| research | 64 |
| research-scenes | 21 |
| builder | 69 |
| builder-scenes | 30 |
| sectors | 57 |
| sector-scenes | 31 |
| Python backend | 101 |

`regression.json` records Godot suite exit codes, summary counts, timing and errors. `checks.json` records backend/import/smoke/validator exit codes. Their matching `.log` files retain actual output. Full-scene runs use `--max-fps 60`; kernel/scene tests have outer deadlines. The editor import contains managed debugger-socket errors, with no script or parse errors. The final targeted runs include the canonical multi-business graph, malformed response records, missing active-run rejection and temporary-adapter cleanup.

`comparison.json` is the actual offline bank report; `backend_comparison.json` and `backend_telecom_comparison.json` come from real HTTP calls through a real Godot worker. Each includes its initial snapshot, recorded input tape, 33 availability samples, measured metrics, causal events, final projection and replay digests. `backend_snapshot.json` retains a running incident with exhausted hospital reserve and scoped staff review evidence. These are synthetic seeded demonstrations, not real-world findings.

`validate_sectors.log` independently recomputes metrics and checks event schemas/parents, approved graph at creation time, provider/consumer capacity proofs, declared redundancy, incident evidence/severity and resident employer/tool scopes. Backend tests also verify comparisons after prior exercise history and additional business creation. Local/remote parity uses actual ASGI WebSocket handlers and independent Godot workers; client scene confirmation uses a controlled in-process adapter relay.

The scene suite checks all new office station routes with floors and human capsule clearance, existing worker assignments, distance-based detail/physics suspension without authoritative state changes, J/menu UI, measured bank/administration/hospital effects, directed graph colors/labels, active save/load, recovery, export, remote pending confirmation, one clock and disconnected read-only controls. The world regression checks neighboring regional doors and activity routes as well.

## Headless benchmark

`benchmark.json` records the actual engine, renderer, scenario timings, event counts, static engine memory and repeated private-comparison readings. Seed comparisons use three variants and their replays, with a 32-minute horizon per run. Event counts include the existing company/society workload.

| Workload | Compare + replay wall time |
|---|---:|
| GRID-01 / seed world | 289.821 ms |
| COMMS-01 / seed world | 339.544 ms |
| GRID-01 / four authored businesses, sixteen staff, ten service nodes | 411.629 ms |

Five readings after releasing repeated seed comparison reports ranged from **45,008,556 to 45,008,708 bytes**, a **152-byte** span. All maximum-classroom replays matched. These are local headless observations, not process RSS, sustained profiling or graphical FPS.

Graphical review was attempted but X11/Wayland initialization failed; see `visual-attempt.log`. No new screenshot or rendered-FPS result is claimed. Docker daemon access and live TCP retain the earlier documented managed-session restriction. The Docker image copies the new kernel, mirrored data and API with the existing backend; native graphical and live Docker validation remain external checks.

Implementation: [Connected-service controls, architecture and limits](../../docs/23_CONNECTED_SECTORS.md). Next: **Milestone 8+ — National scale and advanced research**, subject to profiling and scope gates. Optional multi-user researcher identities remain deferred.
