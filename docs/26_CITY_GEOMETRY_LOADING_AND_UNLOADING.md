# Milestone 10 — City geometry loading and unloading

The twelve existing cities now have separate static-detail scene chunks. Graphical play frees distant chunk nodes and mesh resources and loads them back as the researcher or camera approaches. Simple skyline proxies preserve distant city silhouettes. The same authoritative simulation continues throughout.

## Review and controls

Open **K** and use **Load nearby city detail**. The status line reports resident cities and pending loads. Turn the option off to reload all twelve chunks; turn it on to release distant detail again. The earlier **Suspend distant presentation updates** option separately controls moving-character and room-update suspension.

Use **Focus city** to inspect another country. The local researcher's city stays loaded. A selected city pins its detail during a regional overview. International journeys prewarm their origin/destination landing areas and preserve physical arrival. Both immersive and overhead modes share these chunks and the same simulation.

```bash
bash scripts/launch.sh test-city-streaming
bash scripts/launch.sh benchmark-city-streaming
bash scripts/launch.sh review-city-streaming
bash scripts/launch.sh preview-regions
```

The graphical review records four-second active-world samples after a two-second warmup in RatRace, the coastal overview and the international company district. The interactive regional preview remains available for manual review.

## What is loaded and what remains resident

`WorldVisualBatcher` now separates static mesh batches by configured city as well as material, spatial cell and interior scope. `CityGeometryStreaming` combines each city's batches and facade MultiMeshes into a generated `PackedScene`, saves it to a per-scene cache directory under `user://city_geometry_cache/`, and releases the duplicate primitive meshes used during initial construction.

Distant detail is actually freed. The cache holds filenames, checksums, counts and runtime renderer IDs, rather than retaining a `PackedScene`, mesh or vertex-array copy. Background resource requests use `CACHE_MODE_IGNORE`; completed scenes are instantiated on the main thread. At most two loads are pending. Scoped renderers return to their original room/roof hierarchy so cutaways work after reloading, and unloading explicitly frees those renderers as well as the chunk root.

The world shell retains land, long road/rail surfaces, forests, water, labels, colliders and inspection identities. Moving actors, vehicles, robot/plant animations, authored builder additions and domain controls stay in their original systems. The earlier distance-based suspension still handles moving presentation. Static mesh placeholders remain in the construction hierarchy with their original primitive resources cleared. This milestone unloads static city rendering; it does not delete whole city simulation records, collider skeletons or all dynamic characters.

`city_streaming.json`, mirrored under `game/data/` and schema checked, fixes the settings. Player/camera interest uses horizontal positions, separate load/unload distances and a six-region detail budget. The nearest player city is always pinned. At wide overview height, distant cities use skyline proxies. Explicit selection and in-transit journey endpoints receive priority. Hysteresis reduces repeated loads near a boundary.

Headless legacy checks leave streaming disabled to exercise all physical routes. New checks opt in. Headless resource loads are staged on frames using the main thread because the dummy renderer produced mesh allocator errors during concurrent background loads; real graphical play uses the threaded resource loader. No graphical performance is inferred from headless timing.

## Cache lifetime and authority

Each Main scene creates its own process/instance-specific cache. A normal scene exit removes only its generated files and directory. Interrupted termination can leave unused cache directories; a later scene creates a new cache and does not reuse their runtime scope IDs.

Cache creation failure leaves all geometry resident and disables streaming for that scene. A damaged chunk fails its checksum check, keeps its skyline substitute and reports a cache error. The current world, collisions and inspection records remain available. Restart regenerates the presentation cache.

Geometry interest never submits a domain action, advances a clock, allocates a regional support team or changes an event. The existing offline adapter or backend worker remains authoritative. Domain snapshots remain version **8**; backend storage and regional subscription protocols are unchanged. Save/load/reset restore domain and presentation poses independently of geometry residency.

The initial world is still constructed before the cache is prepared, so startup peak memory is not eliminated. Prebuilt/exported chunks, dynamic-actor instantiation, collider unloading and distributed simulation remain separate future work. Releasing colliders would need additional travel, navigation and inspection guarantees.

## Acceptance and measured limits

The new scene suite verifies real node/resource release, matching reloaded geometry/transforms, resource-cache avoidance, scoped cutaways, preserved collision/inspection records, local-player protection while looking overseas, overview/selection, live distant support deadlines, international boarding/prewarming/arrival, all-city restoration, save/load, corrupt-cache isolation and cache cleanup.

The repeated headless benchmark records all-city residency, nearby residency and twelve round trips while confirming an unchanged authoritative snapshot. The independent validator checks the residency budget, pending-load limits, reload stability and actual graphical artifacts. [Retained results](../artifacts/city_streaming/README.md) separate engine allocation, renderer-reported memory and FPS. Process RSS could not be read by the graphical probe and is marked unavailable.

All sampled graphical views meet the existing 30 FPS average target. Short samples run near the frame cap; they establish lower allocated/render memory and functioning streaming, not improved sustained FPS. Reload latency includes background work, polling and instantiation; it is not a pure disk or CPU measurement.

Milestone 11 now supplies [bounded country-worker coordination](27_DISTRIBUTED_REGION_WORKERS.md). Richer individual citizens, multi-host simulation, advanced abstract process models and shared researcher roles remain separate future work.

Implementation references: [Godot background resource loading and cache modes](https://docs.godotengine.org/en/stable/classes/class_resourceloader.html), [PackedScene serialization](https://docs.godotengine.org/en/stable/classes/class_packedscene.html).
