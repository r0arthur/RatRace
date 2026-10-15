# Milestone 10 acceptance evidence

Static city-detail scene chunks now load/unload across the twelve existing cities. Distant rendering nodes and mesh resources are actually freed. The local player, camera, selection and international journey endpoints determine detail interest; skylines, world-shell geometry, colliders, inspection records and moving actors remain available.

## Verification

The [suite manifest](regression.json) and individual logs retain **1,098 Godot checks** across eighteen suites. The 39 new city-streaming checks cover real node/resource release, matching reloads, resource-cache avoidance, cutaways, collision/inspection, local-player protection, overview/selection, distant rehearsals, travel prewarming/arrival, disable/save/load, corrupt-cache isolation and disposal.

[Backend checks](backend-tests.log) retain **138 passing tests**. [Ten validators](validators.json), editor import, 120-frame headless smoke and launcher syntax are retained alongside the suite outputs. The managed editor still reports its unavailable socket listener; no GDScript parse errors are accepted. Live TCP/Docker validation remains restricted.

## Real graphical comparison

Both current-build modes prepare the same cache and release duplicate primitive resources. The resident mode then keeps all twelve detail chunks loaded; streamed mode uses three chunks for District Zero/coastal overview and six for the international focus. Each view samples four active-world seconds after two warmup seconds on Intel Compatibility at 1280×800.

| View | Resident FPS | Streamed FPS | Engine allocation, resident → streamed | Renderer memory, resident → streamed |
|---|---:|---:|---:|---:|
| District Zero | 60.0 | 60.0 | 372.2 → 354.8 MB | 95.9 → 81.3 MB |
| Coastal overview | 60.0 | 59.9 | 372.9 → 355.5 MB | 95.9 → 81.3 MB |
| International focus | 60.0 | 60.0 | 373.9 → 357.9 MB | 96.1 → 83.2 MB |

MB means decimal megabytes. These are separate engine-allocation and renderer-reported measures; process RSS was unavailable (`rss_bytes: -1`). Frame caps and brief samples limit what FPS establishes. All sampled averages exceed the 30 FPS target; no sustained FPS improvement is claimed.

[Resident results](resident_graphics.json) and [streamed results](streamed_graphics.json) are the completed current-build comparison. The streamed run released 18,199 original primitive meshes and kept 845/2,120 detail renderer nodes in the local/overview views, or 946/2,120 in the international view. Its completed background load latency reached 43.7 ms, including polling/instantiation; cache preparation took about 2.1 seconds. Initial construction still precedes streaming, so startup peak memory is not removed.

[Original pre-change baseline](baseline_graphics.json) retains approximately 436–438 MB engine allocation and 114 MB renderer memory. That comparison also includes removal of duplicate primitive resources. `exploratory_resident_graphics.json` predates the final hierarchy restoration and is excluded from acceptance.

Actual captures: [coastal skyline/detail view](streamed_coastal.png), [District Zero](streamed_district.png), [international district](streamed_international.png), and [interactive K controls](operations_preview.png). Native logs retain the renderer and completed samples. The preview is an actual offline scene, with functioning rehearsal controls.

## Repeated loading

[Headless benchmark](benchmark.json) measures engine allocation and actual residency. All twelve chunks allocated 353.1 MB; three nearby chunks allocated 331.8 MB. Twelve additional Paris round trips left allocation only 3,352 bytes above the warmed comparison and preserved the exact authoritative snapshot. The retained cache contains about 4.3 MB of compressed presentation scenes.

Headless loads are staged on frames using the main thread because concurrent loading exposed a dummy-renderer allocator race. Native graphical play uses the threaded resource loader. Headless results are not graphical FPS, process RSS or proof about every larger workload.

## Scope and remaining work

The scene cache retains paths, checksums/counts and renderer IDs, rather than live PackedScenes or mesh/vertex copies. Geometry reload restores its original room/roof hierarchy. Cache failure cannot alter authority or remove physical collisions. Normal disposal deletes only its generated cache directory; abrupt termination may leave unused directories.

This milestone unloads static rendering. Physics/inspection skeletons, moving characters, water, forests, large world-shell surfaces and authored builder additions remain resident. Prebuilt chunks, deeper actor/collider instantiation and distributed workers remain future work. Backend domain snapshots/protocols remain unchanged.

Changed implementation paths include `world_visual_batcher.gd`, `city_geometry_streaming.gd`, `Main.tscn`, the K panel, mirrored/schema-checked streaming configuration, checks/review scripts and launch helpers. See [controls and architecture](../../docs/26_CITY_GEOMETRY_LOADING_AND_UNLOADING.md).
