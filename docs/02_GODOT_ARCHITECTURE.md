# 02 — Godot Technical Architecture

## Version and development setup
- Target Godot **4.7.2 stable**, standard Linux build, **typed GDScript**.
- Use **Compatibility** renderer by default; Intel iGPU; no heavy volumetric GI or advanced screen-space effects.
- Development OS: Debian 13. Use Blender and `.glb` for future modeled structures; built-in meshes in the first scene.
- Store the engine version in project docs. Do not silently adopt a Godot prerelease.

## Layers
1. **Presentation**: Godot scenes, character movement, UI, camera, animation, audio.
2. **World model**: facility/resident/service instances, position, metadata and status.
3. **State & event service**: authoritative updates, permission checks, event emission, serialization, snapshots.
4. **Simulation systems**: schedule, relationship, business, dependencies, incident progression.
5. **Research harness**: isolated experimental fork, evidence and report (later).
6. **Backend/AI gateway**: optional remote authority and model inference (later).

In early offline builds, the simulation is local. In production backend modes, the backend becomes **single authoritative state owner**, and Godot is a subscriber/view/controller. Do **not** run independent authoritative facility processes in both backend and Godot.

## Scene tree (proposed)
```
Main (Node)
├── WorldRoot (Node3D)
│   ├── RatRace (Node3D)
│   │   ├── Terrain (StaticBody3D)
│   │   ├── Roads (Node3D)
│   │   ├── Buildings (Node3D)  # reusable FacilityView scenes
│   │   ├── NPCs (Node3D)      # ResidentView scenes
│   │   └── NavigationRegion3D
│   ├── Player (CharacterBody3D)
│   └── Cameras (Node3D)
│       ├── FollowCameraRig (Node3D -> Camera3D)
│       └── OverheadCameraRig (Node3D -> Camera3D)
└── UI (CanvasLayer)
    ├── HUD (Control)
    ├── DialoguePanel (Control)
    ├── EntityInspector (Control)
    ├── ControlCenter (Control)
    ├── EventFeed (Control)
    └── ModalLayer (Control)
```

Separate re-usable `FacilityView.tscn`, `ResidentView.tscn`, `ResearchTerminal.tscn`; scriptable data drives instances.

## Autoloads/services
- `AppConfig` — local/network mode flags, graphics config, seed path (no secrets).
- `WorldService` — interface into current local or remote world store; emits `world_loaded`, `entity_changed`, `event_created`, `scenario_changed` signals.
- `EventBus` — typed local signals/dispatch; emit after accepted state mutations.
- `SceneCoordinator` — maintain references, mode transitions, selected entity, UI overlay state.
- `SaveService` — serialize user state to `user://` in versioned format.
- `ResearchSessionService` — later: controls experiment forks and artifact references.

Avoid relying on `get_node` with fragile long hardcoded absolute paths. Prefer signals, dependency injection, local references and groups with validation.

## Camera behaviors
`ModeController.gd` state machine: `IMMERSIVE`, `OVERHEAD`, `DIALOGUE`, optionally `RESEARCH_TERMINAL` as overlay. Tab toggles main two modes; camera animates using interpolation/Tween and retains selected entity. In immersive, mouse captured; overhead, mouse pointer visible. Overhead: orbit or pan with WASD/arrows and scroll-to-zoom, bounded within district. Mouse click selects building via raycast.

Only one input context active at a time; block player movement while UI/dialogue has keyboard focus. The world continues ticking unless paused via explicit control.

## Player & resident movement
- Player: `CharacterBody3D`, collision shape, gravity, move-and-slide, sensible step height, camera-relative movement.
- Residents: `NavigationAgent3D` using baked navigation, simple schedule waypoints and distance-based LOD; pathfinding and movement must be independent of model inference.
- Far-away residents: simulation state only; spawn visual representations near the camera.
- Residents never need to make an LLM request per frame.

## Data-driven world creation
`WorldFactory.gd` loads `config/world_seed.json` and facility/resident records from project-compatible configuration copies. Validate stable IDs and type enum. Instantiate `FacilityView` per metadata, populate names, status and interaction points. Later separate visual model paths and simulation config.

Codex may copy `config/*.json` into `game/data/` as versioned assets. Document synchronization process, do not read raw file paths outside Godot's allowed `res://`/`user://` without reason.

## Events and state
State transitions go through `WorldService.submit_action(action_envelope)`. World service validates actor/session scope + action schema + policy, then adds an event to the event store. View components observe state and animate on committed events.

Never accept `incident=true` merely because an LLM responded with that phrase. Incident processor consumes validated events and authoritative dependency/state data.

## Offline → backend strategy
Create a stable `WorldAdapter` API with operations:
- `load_world(seed) -> WorldSnapshot`
- `get_entity(id) -> Entity`
- `list_entities(filter) -> Array`
- `submit_action(ActionEnvelope) -> ActionResult`
- `subscribe_events(cursor) -> stream`
- `snapshot() -> SnapshotID`
- `reset(seed) -> WorldSnapshot`

Milestones 0–3: `LocalWorldAdapter` works fully offline. Later `RemoteWorldAdapter` calls FastAPI/WS. Only **one** adapter is active. Keep event schema identical between adapters.

## Error and connectivity handling
- Data load errors produce clear in-editor diagnostics and fallback world creation rather than silent null failures.
- Remote service errors show a disconnected badge and read-only last-known snapshot; resync on reconnect.
- Validate packet type, size, version and permissions.
- Do not make rendering dependent on network round trip.

## Architecture test gates
- Changing view modes preserves world tick/selected entity/resident position.
- Creating NPC conversation events changes the event feed without directly modifying critical-facility process state.
- Reset restores deterministic initial state.
- Traditional buildings render and function without model configuration.
- Invalid action is rejected, event store remains unchanged.

## Owned travel runtime (Milestone 19)

`CompanyKernel` hosts the deterministic `ResearcherTravel` kernel. Authenticated namespaced action IDs select owners; closed booking payloads cannot supply identities. Capacity, per-owner countries, departures and arrivals remain in the existing LocalWorldAdapter/backend clock and commit. WorldService selects the local owner for TravelController, HUD, panel and streaming interest; presence cannot override confirmed travel placement. Version 10 restores replay new travel events/actions on a temporary adapter before publishing. [Details](35_INDEPENDENT_RESEARCHER_TRAVEL.md).
