# Milestone 8 regional acceptance evidence

The regional slice passed **1015 Godot checks**, **116 backend tests**, eight independent validators, editor import and a 120-frame headless smoke run. New coverage includes **49 regional kernel checks**, **28 regional scene checks** and **15 backend regional tests**.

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
| regional | 49 |
| regional-scenes | 28 |
| Python backend | 116 |

`regression.json` records actual Godot suite outcomes; `checks.json` records import, smoke and validator exits. Matching logs retain stdout/stderr. Retested suites have no wall-time entry, rather than reusing the earlier failed-run timing. The walking animation regression now arranges a clear physical workstation aisle because previous indoor checks may leave Sarah seated; production movement/animation code is unchanged. Editor import has managed debugger-socket messages and no script/parse errors.

`comparison.json`, `backend_comparison.json` and `backend_telecom_comparison.json` retain actual initial snapshots, input tapes, 25 samples, metrics, causal events, final projections and replay digests. `backend_snapshot.json` retains an active unassisted care-reserve exercise. `validate_regions.log` independently recomputes the model and metrics and verifies country ownership, resource capacity/turnover, team identities, event schemas/parents and replay matches. Regional power support reduced business-degraded samples from eleven to two and kept abstract care at 100%; the unassisted minimum was 60%. Telecom support reduced business-degraded samples from seven to two while care stayed at 100%.

Backend tests use real Godot workers with actual ASGI HTTP/WS handlers. They cover compact country projections, generic region entity routes, strict inputs, idempotency, same-minute recovery, snapshots, forged evidence, country resource budgets, private comparison, stale authority/generation and failed-worker read-only behavior. Scene tests explicitly enable streaming and verify body/animation/furniture suspension, player and camera proximity, restoration of processors, unchanged authority, map markers, K UI, viewport bounds, source recovery, save/load/export, pending backend confirmation and one clock.

## Actual graphical captures and samples

The native Godot connector rendered the current game on Mesa Intel(R) Graphics (MTL), Compatibility, at 1280×800. `operations_outage.png`, `regional_map.png` and `regional_comparison.png` are actual engine screenshots. Captures exposed small map captions and a clipped shared header; label scale and header spacing/font size were adjusted and recaptured.

`baseline_graphics.json` is the pre-milestone active-world sample. `baseline_current_graphics.json` records the current-build streaming-disabled comparison, and `optimized_graphics.json` records the enabled configuration. `exploratory_graphics.json` is excluded because that exploratory pass overlapped headless scene checks. Samples are three seconds per viewpoint, not sustained profiling; processor/GPU clocks and background activity limit comparisons across runs.

| View | Pre-milestone FPS | Current streaming disabled | Streaming enabled FPS | Enabled p95 frame ms | Suspended actors |
|---|---:|---:|---:|---:|---:|
| district | 55.8 | 6.4 | 41.6 | 34.9 | 473/555 |
| coastal | 59.1 | 9.8 | 54.3 | 27.6 | 498/555 |
| international | 60.2 | 9.5 | 60.3 | 19.5 | 441/555 |

The enabled samples meet the 30 FPS average target. They do not establish an improvement over the retained pre-milestone measurements; the current-build toggle comparison measures the cost of keeping distant presentation active. Full geometry remains resident. Engine static-memory observations do not measure process RSS.

The headless three-variant comparison plus replay took **520.163 ms**. Four concurrent regional exercises over 24 logical steps took **23.734 ms**, including the existing company/society workload, and all resolved. See `benchmark.json` for events, per-variant timing and memory observations.

The existing Docker image includes the new router, scripts and mirrored data. Actual daemon/live TCP validation retain the previously documented managed-session restriction. Whole-city unloading, incremental WebSocket subscriptions, durable event storage, distributed workers, individual autonomous regional citizens and multi-user identities remain future work.

[Regional controls and architecture](../../docs/24_REGIONAL_SIMULATION_AND_STREAMING.md). Use `preview-regions` for an interactive paused world with the K panel already open, `demo-regions` for the automatic visual demonstration, and `review-regions` for active-world performance samples.
