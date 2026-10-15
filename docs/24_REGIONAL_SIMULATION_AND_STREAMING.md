# Milestone 8 — Regional simulation and streaming

Press **K** or choose **Esc → Regional operations**. The country/city view covers the twelve existing cities across Coastal Republic, United States, China and France. This is the first bounded national-scale slice selected for Milestone 8; distributed infrastructure and individual autonomous regional citizens remain later work.

## Review the regional demonstration

1. Open **K**, select **Coastal Republic → Harbor Reach**, and choose **Regional power continuity**.
2. Enable **Country continuity support** and start the rehearsal. Electricity remains unavailable while administration, water and business initially lose their required service. The country coordinator assigns a support slot and records its arrival three logical minutes later.
3. Advance three minutes. Delivered support enables declared consumer backups while the source remains unavailable. The care reserve prevents a care effect in this assisted run. Workforce summaries reflect the measured service state.
4. Choose **Focus city**. The overhead marker shows the same availability, and a support arrow shows the assigned country route. The researcher stays in place. **K** returns to the country view.
5. Start supported exercises in Meridian Bay and Seabrook to see shared resource limits: the domestic country has two slots, so an additional simultaneous request queues. France, China and the United States have their own budgets. At most four regional exercises may run concurrently.
6. Restore a selected source, or let its fixed outage interval finish. Support releases on source restoration; consumer recovery and reserve refill continue on the existing authoritative clock. Late undelivered support is cancelled rather than creating a fabricated benefit.
7. Once all regional runs settle, choose **Compare privately** and **Export comparison**. The baseline and two support variants run from the same snapshot, record 25 samples over 24 minutes, and verify complete trace and regional-state replay digests. The export is `user://regional_comparison.json`.

With support disabled, the regional power rehearsal exhausts its four-minute fictional care reserve and reaches 60% abstract care capacity. Telecom loss affects administration/business while local water/care remain available. These are dimensionless teaching models; their parameters do not predict actual clinical or industrial operations.

RatRace is a **Live core** row. Its values come from the existing power, telecom, AquaCore, hospital, administration and NovaMind records. Regional start/recovery is disabled for that row; use **H/J** for its existing process controls. Other city rows are explicitly **Aggregate rehearsal** models. Their rehearsals do not mutate the original facility records, company operations or scenery-building internals.

## Authority, regions and resource scope

`regional_simulation.json`, mirrored into `game/data/`, fixes region/country identities, existing map centres, the service DAG, curated scenarios, controller scopes, team slots, budgets and streaming distances. The kernel supports twelve regions, four concurrent exercises and 24 recorded regional episodes between resets. Six service values and three anonymous workforce summaries are bounded per region.

The existing local adapter or backend worker owns `RegionalKernel`. One logical clock drives every region, including distant regions. Sorted episode IDs make allocation order reproducible. Country team slots cannot be borrowed across a country boundary. Delivery is a structured fictional support effect with `physical_control: false`; it supplies only declared backup paths. The fixed directed graph is evaluated in provider/consumer order and cannot grow from user narration or proximity.

Source input, support request, allocation, delivery/cancellation/release, process projection and closure each create stable causal events. The kernel derives metrics from bounded logical-minute samples, including same-minute controller recovery. Regional availability is separate from individual NPC brains; the displayed workforce cohorts are anonymous service-availability summaries derived from world time and measured services.

Version **8** snapshots retain region projections, active exercises, deadlines, support ownership, metrics and history with the existing society, companies, builder, sector and research state. Restore validates exact fields, configured scope, deterministic projections, country slots, historical allocation overlap, event provenance and closure before committing. Versions 1–7 initialize the added runtime when absent. Reset clears regional exercises. Private comparison/restore adapters release recorder references after use.

## Presentation streaming

Streaming runs by default in graphical play. Every half-second it suspends distant crowd, core/company employee, robot, construction-machine and local-vehicle updates. Detail stays active within 240 metres of the camera **or** 180 metres of the researcher, so looking at another country cannot suspend nearby player interactions. Human animation processors suspend with their distant bodies. Nearby return resumes the existing presentation pose and route.

Distant room furniture and its visibility updates suspend while skyline roofs and static exterior batches remain available. Colliders and inspection identities stay registered; international passenger travel remains controlled by its existing authoritative journey. Builder additions and world reloads refresh the inventory. Disabling the checkbox restores the original processors.

This is distance-based suspension of presentation work, not unloading of whole city scenes or a reduction of authoritative simulation precision. The full geometry remains resident. Regional crowds retain scripted routes, and their route phase freezes while suspended; original regional presentation routes still restart on snapshot load. Authoritative services, support deadlines, core/company decisions and logical time continue.

Existing headless collision regressions leave streaming disabled so they exercise every physical route. The new scene suite explicitly enables it to verify suspension, camera/player proximity, processor restoration and unchanged authoritative snapshots.

## Backend and compact region views

| Endpoint | Purpose |
|---|---|
| `GET /v1/regions/catalog` | Region/country identities, graph and curated limits |
| `GET /v1/regions?country_id=...&detail=summary` | Compact confirmed country service projection |
| `GET /v1/regions?country_id=...&detail=full` | Selected country records, workforce summaries and exercise audit |
| `GET /v1/regions/{region_id}` | One confirmed city record |
| `POST /v1/regions/{region_id}/exercises` | Start the selected regional rehearsal |
| `POST /v1/regions/{region_id}/recover` | Restore its active source |
| `POST /v1/regions/{region_id}/comparison` | Private, replay-verified comparison |

POST bodies contain `request_id` and `expected_revision`. Start adds `scenario_id` and `defense_enabled`; comparison adds `scenario_id`. Scenario IDs are REGION-GRID-01 and REGION-COMMS-01. Existing authority/generation headers and any configured session token apply. The Godot client uses `regional.start`/`regional.recover` through the existing action protocol. The generic world entity API also supports `type=regions` and individual regional IDs.

Country filtering changes returned detail only. The backend continues simulating every region on one authority. The compact endpoint omits the full world/event history and unselected country audit, which is useful for monitoring consumers. The existing game WebSocket still sends confirmed full snapshots. [Milestone 9](25_DURABLE_STATE_AND_REGIONAL_SUBSCRIPTIONS.md) adds a separate read-only selected-region subscription channel and durable backend checkpoints. Distributed region workers remain deferred. Pending remote input has no predicted local effect, and disconnect leaves mutations read-only.

The Docker image already copies the new backend router, scripts and mirrored data; there is no additional external service. Live Docker-daemon/TCP validation remains subject to the earlier managed-session restriction.

## Verification and performance

Run:

```bash
bash scripts/launch.sh test-regions
bash scripts/launch.sh test-region-scenes
bash scripts/launch.sh benchmark-regions
bash scripts/launch.sh test-backend
server/.venv/bin/python scripts/validate_regions.py
bash scripts/launch.sh review-regions
bash scripts/launch.sh preview-regions  # interactive K panel, paused world
bash scripts/launch.sh demo-regions     # automatic actual screenshots
```

The independent validator recomputes service values and comparison metrics, checks event schemas/parents, country ownership/capacity, delivered team identities and replay evidence. Backend tests exercise actual HTTP/WS handlers and real Godot workers. Scene checks exercise the K view, cohort effects, markers, focus, source recovery, save/load/export, streaming and delayed remote confirmation.

Graphical review uses the native Godot connector on the Intel adapter. It captures actual 1280×800 images and three-second active-world samples for RatRace, the coastal overview and an international city. Retained pre-milestone and current-build streaming comparisons are observational; frame caps, shader warm-up and background load limit what short samples establish. Headless benchmarks measure deterministic simulation timing and engine static memory, which are not process RSS or rendered FPS.

See [retained acceptance outputs, screenshots and benchmark values](../artifacts/regions/README.md) for the Milestone 8 measured results. Milestone 9 supplies durable event storage and incremental regional subscriptions. Milestone 10 supplies static city scene loading/unloading while retaining colliders and moving actors. Distributed worker coordination, advanced process solvers and optional multi-user research remain separate future slices.
