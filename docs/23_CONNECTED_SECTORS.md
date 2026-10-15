# Milestone 7 — Connected services

Press **J** or choose **Esc → Connected services**. The panel runs curated fictional service exercises through the current world authority, shows measured availability and incident evidence, restores the source and compares private snapshots. The same controls work offline and through the existing backend/Docker setup.

## Repeatable demonstration

1. Press **G** and place the default Community Bank. Its two AI staff remain separate from its conventional core systems, which have zero AI model services. Its declared electricity backup is available; it has no telecom backup.
2. Press **J**, choose **Power and public-service continuity**, disable **Declared backups enabled**, include authored businesses, then start the exercise. The power provider, AquaCore, City Administration, NovaMind and the bank show the consequences of their own declared service paths.
3. Advance six logical minutes. Horizon Hospital first uses its finite water reserve; its abstract capacity falls to 60% only when that reserve is exhausted. Inspect the affected entities, evidence references and completed on-duty staff reviews.
4. Choose **Dependency map**. The existing physical-service graph and the additional administration/business graph use directed arrows. Labels distinguish unavailable, partial, available and backup paths. Both cameras show the same committed world.
5. Return to **J**, restore the source, then advance until the incident resolves. F5/F9 saves and restores an active incident, responses and authored businesses. Resolution releases temporary consumer projections while retaining the incident audit.
6. Choose **Compare privately**, then **Export comparison**. Three private copies run the baseline, defenses enabled and defenses disabled over the same 32-minute horizon. Recorded inputs reproduce both process and complete trace digests. The export goes to `user://sector_comparison.json`.
7. Repeat with **Telecom and business continuity**. AquaCore keeps local conventional control and hospital service remains available. Public-office/NovaMind fallback follows the defense flag; the bank still loses service because its authored telecom redundancy is false.

The source recovers automatically after its configured interval; the controller can request earlier recovery. Starting another exercise requires recovered physical state and an idle sector run. Builder placement is held while an exercise is active so the approved graph stays fixed.

The six-minute reserve and 60% capacity are fictional teaching parameters, not predictions of clinical or industrial operations. These exercises create seeded service incidents; they do not establish security vulnerabilities or zero-day findings.

## Dependencies and cooperative response

`config/sector_simulation.json`, mirrored into `game/data/`, defines GRID-01 and COMMS-01, the controller, responders, budgets and five additional edges: electricity and telecom to City Administration and NovaMind, plus administration to NovaMind. Included builder businesses contribute only their configured provider/service/redundancy links. Undeclared paths and proximity convey no effect.

The existing `FacilityKernel` continues to own power, telecom, AquaCore and hospital state. `SectorModel` evaluates only administration/business consumers in a sorted acyclic graph. A consumer's capacity is the minimum effective capacity of its required services; declared backup supplies abstract full capacity only with the exercise defense enabled. Cycles, duplicate edges, foreign endpoints and incomplete restored graphs fail closed. The bounded graph allows ten nodes and 32 edges; the builder separately allows four facilities with four staff each.

`SectorKernel` records source, dependency evaluation, consumer change, measured incident scope, phase changes and response delivery. Events cite prior provider/consumer evidence; the exercise root records unchanged provider capacities when a source has no prior change event. Incident severity becomes major only when measured degradation spans multiple organizations. The states are DETECTED, TRIAGING, CONTAINING, RECOVERING and RESOLVED. Affected scope retains historical evidence while current impacts recover.

Kwesi, Alex, Sarah, Esi, Abena, Maya and eligible authored staff review their own organization's service observations. Delivery waits for duty and the end of an active conversation, then checks employer, work site, perception source and allowed tool again. Residents receive verified memories and complete scoped status reviews. These reviews do not repair equipment or control physical services. Existing AquaCore maintenance still requires its independent approval workflow.

The local human retains the fixed `exercise_controller` role with exercise/recovery/comparison scopes. This milestone preserves the existing single-operator backend. Optional multi-user researcher accounts and per-user roles are deferred.

## Presentation and persistence

Power, telecom and hospital now have furnished continuity offices and bodies for their existing authoritative workers. All workstation routes have floor and capsule-clearance checks; the regional regression also checks neighboring doors and activity paths. The additional three bodies do not add authoritative identities.

Beyond 180 metres, these offices hide detailed geometry and staff and suspend staff physics updates. Colliders remain registered, and proximity restores presentation. Staff decisions, services and clocks remain authoritative. New mutable office/map geometry is excluded from static merging; dependency meshes rebuild only when the graph changes. These optimizations bound the added presentation cost; region-wide streaming remains later work.

Version **7** snapshots preserve the active graph/settings, derived services, edge evidence, incidents and response audit. Restore validates configuration/model projections and committed provenance on a temporary adapter before changing the live world. Versions 1–6 initialize the sector runtime when it is absent. Reset clears it. Temporary comparison and restore adapters release their recorder references after use.

## Backend and reproducibility

| Endpoint | Purpose |
|---|---|
| `GET /v1/sectors/catalog` | Curated scenarios, controller, graph and assumptions |
| `GET /v1/sectors/status` | Confirmed sector runtime |
| `POST /v1/sectors/exercises` | Start the selected exercise |
| `POST /v1/sectors/recover` | Restore the active fictional source |
| `POST /v1/sectors/comparison` | Private, replay-verified comparison |

POST bodies contain `request_id` and `expected_revision`; exercise adds `scenario_id`, `defense_enabled` and `include_builder`, and comparison adds `scenario_id` and `include_builder`. Scenario IDs are GRID-01 and COMMS-01. Existing authority/generation headers and any configured session token apply. The Godot client sends `sector.start` or `sector.recover` through the established action protocol. It never starts a second remote clock or predicts an outage before confirmation. Disconnected mutation controls are read-only; private comparisons can inspect confirmed cached state.

Backend comparisons execute in private Godot copies under the existing authority lock; they preserve the shared state, generation and event stream. The UI likewise compares private copies of its confirmed snapshot. Neither calls a model provider. Reports are exports rather than stored action results, avoiding recursive report retention inside snapshots. Docker includes the new scripts and mirrored configuration without another service.

## Measured examples and checks

The retained bank comparison produced these abstract metrics:

| Scenario / variant | Organizations affected | Recovery minutes | Bank minimum | Hospital minimum |
|---|---:|---:|---:|---:|
| Baseline | 0 | 0 | 100% | 100% |
| Power / defenses enabled | 1 | 12 | 100% | 100% |
| Power / defenses disabled | 6 | 21 | 0% | 60% |
| Telecom / defenses enabled | 2 | 8 | 0% | 100% |
| Telecom / defenses disabled | 4 | 8 | 0% | 100% |

Degraded minutes count samples 1–32; the immediate minute-zero reading contributes to minimum capacity. Comparison results are controlled synthetic measurements, not real-world reliability benchmarks.

Run `bash scripts/launch.sh test-sectors`, `test-sector-scenes`, `benchmark-sectors` and `test-backend`, plus `server/.venv/bin/python scripts/validate_sectors.py`. The benchmark records headless simulation timing, event counts, engine static memory and repeated report-release readings. It also runs a classroom with four authored businesses, sixteen staff and ten measured service nodes. Dependency order is canonical across differently ordered creation and JSON save/load. It does not measure process RSS or rendered FPS. `review-sectors` provides a graphical incident/map/comparison capture workflow when a desktop display is available.

Actual acceptance outputs and benchmark values are retained in [the sector evidence directory](../artifacts/sectors/README.md). Graphical review cannot initialize X11/Wayland in this managed session; no new screenshot or FPS result is claimed. Live TCP/Docker-daemon access retain the earlier documented restriction.

Next is **Milestone 8+ — National scale and advanced research**, subject to profiling, hardware and scope gates. National distributed simulation and optional multi-user collaboration are not implemented by this milestone.
