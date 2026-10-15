# 11 — Staged Roadmap and Prioritized Engineering Backlog

This is a **sequenced implementation plan**, not a demand to write the entire product in one run. Stop at each acceptance gate. No phase should be declared done until a functioning demonstration passes tests on the development machine.

## Milestone 0 — Repository, engine, minimum scene
**Goal:** A runnable Godot project.
- M0.1 Create `game/project.godot`, renderer and window settings.
- M0.2 Define input actions and folders per architecture doc.
- M0.3 Create boot `Main.tscn`, terrain, sky/light and placeholder UI.
- M0.4 Define `WorldService`, basic `EventBus`, seed world import and validation.
- M0.5 Confirm editor/headless launch and error-free imports.
**Exit:** Opens and renders simple scene offline.

## Milestone 1 — Playable RatRace
**Goal:** Walkable city with overhead mode and visible event interaction.
- M1.1 Ground, roads, labels, 3 buildings/identity types, collision.
- M1.2 Third-person avatar and cameras; Tab mode toggle.
- M1.3 Overhead selection with inspector, service status badges.
- M1.4 Three low-cost waypoint NPCs with jobs/employers.
- M1.5 Dialogue `E` produces deterministic event in timeline.
- M1.6 Reset and basic local save/load.
- M1.7 Smoke tests/performance measurement, self-contained launch notes.
**Exit:** Criteria in `docs/10_TESTING_AND_ACCEPTANCE.md` M1 pass.

## Milestone 2 — Autonomous community and conversation causality
**Goal:** Active residents with schedules and meaningful ordinary human/AI actions.
- M2.1 Routine states and sim clock.
- M2.2 Relationship and communication graph; provenance.
- M2.3 Resident behavior loops, jobs, roles and localized observations.
- M2.4 Dialog requests propose allowed actions (synthetic ticket created/denied).
- M2.5 Notification and follow-on NPC response; demonstrate social ripple without security incident.
- M2.6 Add extra AI/civilian residents and persistence.
**Exit:** Human conversation results in documented decision/workflow and other resident response; no unverified physical change.

## Milestone 3 — AquaCore facility and deterministic incident engine
**Implementation:** offline process engine, shared control-room HMIs, configured dependencies, typed incidents, two-person maintenance review, snapshots and private comparison/replay are implemented. See `docs/17_AQUACORE_PROCESS_AND_REPLAY.md` and `artifacts/aquacore/` for current evidence.
**Goal:** A functioning abstract hybrid infrastructure site.
- M3.1 Facility scene zones, exterior, control-room interior.
- M3.2 Deterministic abstract treatment-process state and readable HMI.
- M3.3 Simulated power, telecom and hospital dependency edges.
- M3.4 Incident lifecycle, severity, state visualization and recovery.
- M3.5 Snapshot/replay and experiment-vs-baseline comparison.
- M3.6 Add WTP-DEP-01 power dependency scenario.
**Exit:** Validated upstream event affects only dependent services; replay matches.

## Milestone 4 — Backend and model gateway
**Implementation:** local FastAPI/WS authority, headless deterministic worker, remote cache, mock/optional Ollama gateway, budgets and contract tests are implemented. Live TCP connectivity requires validation outside the managed socket restriction. See `docs/19_BACKEND_AND_MODEL_GATEWAY.md`.
**Goal:** Swap model/agent brains without embedding credentials in game.
- M4.1 FastAPI project with versioned REST/WS protocol.
- M4.2 `RemoteWorldAdapter` and world-service authority toggle; prevent split brain.
- M4.3 Mock model gateway first; agents create structured proposals.
- M4.4 Approved provider adapter(s) via backend environment variables or secure store.
- M4.5 Memory retrieval, inference budgets, logs, retries, safe action validation.
- M4.6 Automated contract tests local/remote behavior.
**Exit:** Identical 3D client supports local offline and backend mode; model failures cannot corrupt world state.

## Milestone 5 — Isolated security research lab
**Implementation:** WTP-AI-01 scoped disposable sessions, synthetic source challenge, private toy ticket effects, explicit approval variants, effect validation, recorded-output replay, reports and offline/backend UI are implemented. See [lab workflow and evidence](21_ISOLATED_RESEARCH_LAB.md).
**Goal:** Validate deliberately vulnerable agent workflow.
- M5.1 Research scope/session/fork UI.
- M5.2 Isolated fixture data and toy security target.
- M5.3 WTP-AI-01 synthetic untrusted document challenge.
- M5.4 Policy decisions and tool-action evidence.
- M5.5 Finding validation with correct status labels.
- M5.6 Defense-on/off replay and report export.
**Exit:** Researcher observes denied vs accepted simulated unauthorized action in controlled environment, with evidence.

## Milestone 6 — World Builder
**Implementation:** additive form-driven authoring, reserved physical plots, all three facility types, independent staff brains/core model services, provider and challenge references, portable schema-checked import/export, conventional-bank interaction and offline/backend persistence are implemented. See [builder controls and evidence](22_WORLD_BUILDER.md).
**Goal:** Create/configure facility/organization/NPC without writing new gameplay code.
- M6.1 Form-driven creator from JSON-schema-like configuration.
- M6.2 Place building in district, choose `traditional`/`hybrid`/`ai_native`.
- M6.3 Assign model services separately from resident models.
- M6.4 Configure dependencies, selected security challenges, visible signs.
- M6.5 Validate and export scenario fixture.
**Exit:** Can place a new conventional bank with AI staff but no core AI service.

## Milestone 7 — Additional sectors and cooperative research
**Implementation:** connected service exercises, causal overlays, scoped staff reviews, region-office presentation suspension and replay/benchmark comparison are implemented. Optional multi-user researcher identities remain deferred. See [connected sectors](23_CONNECTED_SECTORS.md).
**Goal:** Expand beyond one water-plant demonstration.
- M7.1 Power station and telecom service abstractions.
- M7.2 Hospital/business consumers, city administration.
- M7.3 Cross-sector causal incident visualization and optimized scene streaming.
- M7.4 Optional researchers in the same world with role-based permissions, audit.
- M7.5 Teacher/researcher curated scenarios and benchmark comparison.
**Exit:** Connected multi-sector demo remains reproducible and does not overrun target hardware.

## Milestone 8+ — National scale and advanced research
**Selected Milestone 8 slice:** regional simulation and streaming across the twelve existing cities: country-scoped aggregate rehearsals, bounded support resources, a shared-clock country/city view, compact backend projections, distance-based presentation suspension and graphical/headless benchmarks. See [regional architecture and controls](24_REGIONAL_SIMULATION_AND_STREAMING.md).

**Milestone 9 — Durable state and regional subscriptions:** transactional backend checkpoints, epoch-scoped event archival, validated restart recovery, persistent command idempotency and read-only selected-city WebSocket baselines/deltas. The K panel consumes the selected country's projection; the walkable world retains its full snapshot protocol. See [recovery and subscription controls](25_DURABLE_STATE_AND_REGIONAL_SUBSCRIPTIONS.md).

**Milestone 10 — City geometry loading/unloading:** static city-detail scene chunks, actual rendering-node/resource release, skyline proxies, background reloads, local/camera/selection/journey interest, preserved collision/inspection records and memory/interaction profiling. Moving actors and collider skeletons remain resident. See [city geometry streaming](26_CITY_GEOMETRY_LOADING_AND_UNLOADING.md).

**Milestone 11 — Country worker coordination:** optional country-scoped local processes calculate scheduled regional samples behind a staged central authority, with exact event/snapshot parity, fenced jobs, atomic ticks, bounded restart and visible status. See [worker coordination and limits](27_DISTRIBUTED_REGION_WORKERS.md). Explicit controller advances and private comparisons remain central; multi-host distribution is future work.

**Milestone 12 — Individual population behavior:** twenty-four existing city characters gain named persistent plans, autonomous energy/social decisions, scoped colleague messages, bounded memories and measured local service reactions. Their existing bodies follow confirmed goals while simulation continues under presentation suspension. Version 9 snapshots validate personal replay and migrate older state. See [individual population](28_INDIVIDUAL_POPULATION.md).

**Milestone 13 — Advanced abstract process models:** a fixed regional capacity-pressure exercise adds partial supply, bounded recovery rates, a care buffer and office queues. Measured stock/work conservation, delayed full recovery, scoped country support, private replay and country-worker parity remain under one authority. See [abstract capacity and recovery](29_ABSTRACT_CAPACITY_AND_RECOVERY.md).

**Milestone 14 — Shared researcher identities and roles:** local individual credentials, viewer/operator authorization at mutation boundaries, identity-scoped durable retries, shared confirmed observations and atomic command receipts. Existing saves and one backend clock are preserved. See [shared researchers](30_SHARED_RESEARCHERS_AND_ROLES.md).

**Milestone 15 — Team multiplayer and avatars:** up to eight local authenticated players, independent avatar/camera presentation, actual online membership, bounded pose streams, teammate map location and stale-session cleanup. Viewer/operator domain permissions and one clock remain. See [team multiplayer](31_TEAM_MULTIPLAYER_AND_AVATARS.md).

**Later slices:** broader individual population behavior, additional abstract models and multi-host workers. **Milestone 16:** explicit authenticated LAN team hosting with trusted TLS and individual bundles is implemented; real two-machine network acceptance remains pending. See [LAN setup and limits](32_AUTHENTICATED_LAN_HOSTING.md). **Milestone 17:** bounded team recovery objectives, authenticated exercise ownership, durable handover and verified completion are implemented. See [team coordination](33_TEAM_OBJECTIVES_AND_OWNERSHIP.md). **Milestone 18:** portable team session reports, epoch-scoped evidence export and read-only offline import are implemented. See [report integrity and limits](34_PORTABLE_TEAM_SESSION_REPORTS.md). **Milestone 19:** independent researcher travel bookings, shared fleet capacity, owner-specific countries and replayable arrival/reconnect are implemented. See [independent travel](35_INDEPENDENT_RESEARCHER_TRAVEL.md). **Milestone 20:** bounded private team chat, authenticated sender profiles, explicit viewer/operator communication, confirmed delivery and ephemeral history are implemented. See [team communication](36_BOUNDED_TEAM_COMMUNICATION.md). **Milestone 21:** four-channel session readiness, safe status copies, independent retry controls, local LAN preflight and a guided two-machine procedure are implemented. See [session diagnostics](37_SHARED_SESSION_READINESS.md). **Milestone 22:** an explicitly invoked private LAN runner, bounded four-channel/reconnect/refusal probes and sanitized paired reports are implemented. See [acceptance runner](38_PRIVATE_LAN_ACCEPTANCE_RUNNER.md). **Proposed Milestone 23:** read-only acceptance report review in the game. Prebuilt city assets and deeper actor/collider instantiation remain further presentation scaling work.

Only once benchmarks, safety checks, and funding/hardware are sufficient: larger cities, clusters, sophisticated process solvers, distributed agent behavior, server-side LOD and controlled collaboration. Any new real-world testing is out of scope without explicit authorization, scope and legal review.

## Priority rule
At each milestone, deliver **a playable, verifiable vertical slice** before proceeding. Prefer a simple functioning building over ten beautiful decorative buildings; prefer causal evidence over dramatic animations; prefer sandboxed correctness over autonomous uncontrolled tools.
