# AquaCore milestone acceptance

Milestone 3 adds a live compact control room, conventional availability engine, configured service dependencies, measured incidents, independent maintenance approval and private snapshot comparison/replay. All values are fictional and offline.

- Facility process, permissions, incident scope, staff observations, recovery, corrupted-save rejection and deterministic replay: **60 checks, zero failures** (`facility_tests.log`).
- Shared 2D/3D HMIs, physical terminal access, directed map, pause, saved incidents, report export/replay and H keyboard access: **20 checks, zero failures** (`scene_tests.log`).
- Existing world, society, regional infrastructure, interiors and camera integration: **328 checks, zero failures** (`integration.log`).
- Company businesses and policy: **159 checks, zero failures** (`company_tests.log`).
- Physical company access, conversations, saved poses and ship/plane/helicopter journeys: **49 checks, zero failures** (`company_scene_tests.log`).
- Combined automated total: **616 checks, zero failures**.
- Configuration/schema/copy validation, historical/current society traces, company trace and AquaCore comparison evidence passed (`validation.log`). Historical society traces receive missing normal process defaults in the validator without rewriting their original evidence.
- Editor import and a 120-frame main-scene headless smoke run completed. Import logs contain the sandbox's local debug-socket errors; there are no project parse/script failures. The graphical log has one existing `landmark_site.gd` identifier warning.
- Six actual graphical captures are `../city/aquacore_*.png`. Final two-second active samples measured **56.8–60.0 FPS** at **1280×800**, using Compatibility rendering on Mesa Intel Graphics (MTL). `../city/performance_aquacore.json` retains all samples. These are brief samples, rather than sustained profiling.

`comparison.json` includes a common initial snapshot, three private cases, input tapes, process projections, metrics, complete causal events and whole-trace replay digests. Baseline has no service degradation. Working backup preserves plant/hospital availability and resolves the provider incident by minute 12. Failed backup gives minimum plant 0% and hospital 60%, with 14 degraded plant minutes and 8 hospital minutes; full service/storage/reserve recovery completes by minute 21. These are toy normalized rules.

`active_snapshot.json` retains an outage before hospital reserve exhaustion. `maintenance_snapshot.json` retains the completed two-person maintenance workflow and its incident evidence. Version 4 snapshots preserve these records alongside company agents and travel; earlier saves migrate normal process fields.

Run `bash scripts/launch.sh test-aquacore`, `test-aquacore-scenes`, `test-companies`, `test-company-scenes`, `test`, and `review-aquacore`. See `../../docs/17_AQUACORE_PROCESS_AND_REPLAY.md` for controls and assumptions. The control-room model combines reception, engineering and operations. Provider/hospital service monitors represent abstract state rather than full sector interiors. Separate laboratory and emergency-room interiors remain future work.

The next roadmap milestone is Milestone 4 — backend and model gateway, beginning with a mock gateway. The user's offline preference remains active.

## Changed paths

- `game/scripts/facilities/`: new process/incident kernel, replay/comparison helper, control-room HMI, provider/consumer monitors and directed dependency overlay; live updates in `facility_view.gd`.
- `game/scripts/ui/facility_panel.gd`, `facility_plot.gd`, `hud.gd`: operations, staff evidence, maintenance, comparison chart, export and keyboard access.
- `game/scripts/core/local_world_adapter.gd`, `world_service.gd`, `resident_society.gd`, `main.gd`: single-authority stepping, facility actions/signals, verified staff observations, version 4 snapshots and interactions.
- `game/scripts/companies/company_kernel.gd`: consistent dictionary iteration across JSON save/load for deterministic autonomous company traces.
- `game/scenes/facilities/FacilityNetwork.tscn`, `game/scenes/core/Main.tscn`, `game/project.godot`: scene composition and the H input action.
- `config/facility_simulation.json`, AquaCore/world fixtures and their `game/data/` copies; simulation/world schemas and config, society and AquaCore validators.
- `game/tests/Facility*.tscn` and their scripts: process acceptance, full-scene acceptance and actual graphical capture; `scripts/launch.sh` adds their launch modes.
- Project README, company/roadmap documentation, `docs/17_AQUACORE_PROCESS_AND_REPLAY.md` and this evidence directory.
