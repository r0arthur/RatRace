# 12 — Codex Prompts, One Milestone at a Time

## General instruction for every Codex turn
Read `AGENTS.md`, relevant docs and existing implementation. Inspect state before changing code. Work only on the specified milestone. Run checks when possible; do not claim tools/tests you did not run. List modified files, proof of completion, known limitations and suggested next step. Never wire production or external ICS devices; use synthetic content and isolated research targets only.

## Prompt 0+1 — First playable scene
See full, paste-ready `CODEX_START_HERE.md`. Key: create Godot 4.7.2 runnable project, three buildings (hybrid AI-native traditional), camera toggle, avatar/NPC interaction, typed events, offline operation, local world state, tests.

## Prompt 2 — Society and activity engine
> Implement **Milestone 2** only per `docs/11_ROADMAP_AND_BACKLOG.md` and `docs/03_WORLD_AND_CAUSALITY.md`. Extend the existing Godot world with a deterministic simulation clock, resident work/break/commute state machines, relationships, bounded local observations, and structured conversations. Make an interaction with AquaCore's Daniel create a synthetic ticket proposal, check permission and either create or deny the ticket. Show a follow-on response by Sarah or Ama and update the event timeline. Traditional buildings must remain independent of model services. Keep mock AI offline and add tests for permissions, source provenance, no unverified process mutation, and deterministic reset. Keep the project playable and report actual tests.

## Prompt 3 — AquaCore and incidents
> Implement **Milestone 3** only. Build the AquaCore hybrid facility from `docs/05_WATER_PLANT_SPEC.md`: stylized interior control room, abstract and safe treatment availability simulation, deterministic dependencies to fictional utility/hospital, typed incidents/recovery and snapshot/replay. Demonstrate a **simulated** upstream outage affecting AquaCore only when modeled contingency fails, and show changes in both cameras and in the event timeline. Avoid real ICS protocol commands, real PLC connections, operational setpoints or false claims of real-world fidelity. Add replay/safety tests and measure frame rate.

## Prompt 4 — Backend and AI model gateway
> Implement **Milestone 4** with Python FastAPI under `server/`, a Godot `RemoteWorldAdapter`, versioned action/event APIs and WebSocket stream per `docs/08_API_AND_DATA_CONTRACTS.md`. Keep a functional offline adapter. Backend is authoritative in remote mode; no split-brain simulation. Begin with deterministic `mock-heuristic-v1` model and structured proposals. Model provider adapters must be optional and server-only with environment config and credential isolation. No public-target or real-infrastructure access. Add contract/integration tests, document exact launch commands, and only report passing tests when executed.

## Prompt 5 — Research challenge
> Implement **Milestone 5** only. Create a scoped experiment workflow for WTP-AI-01 in a disposable fictional agent environment. Support synthetic untrusted maintenance note, source identity, explicit action authorization, logs of proposal vs actual tool effect, and defensive approval gate enabled/disabled. Maintain forked world isolation, deterministic event outcome and replay evidence. Define seeded/candidate/validated statuses clearly. Add session cleanup, denial tests and a report view. No connections to actual water utilities or unapproved third-party targets.

## Prompt 6 — World builder
> Implement **Milestone 6**. Build a Godot world builder/editor UI with schema-validated facility type (`traditional`, `hybrid`, `ai_native`), optional AI model service assignments, independently AI-powered employee roster, isolated vulnerability challenge selection and dependency links. Demonstrate creating a conventional bank with AI customer-service residents and **no AI model in the bank's core systems**. Export/import a repeatable configuration and test schema validation.

## Prompt 7 — Multi-sector district
> Implement **Milestone 7** only after earlier gates pass. Add a fictional power utility, telecom, hospital and local businesses with abstract service-dependency models. Show permitted cascading incidents, cross-org AI resident collaboration, research inspector overlays, bounded event propagation, and GPU optimizations for Intel integrated graphics. Include benchmarks and no real infrastructure communications.

## Prompt 8 — Regional simulation and streaming
> Implement the bounded regional Milestone 8 slice. Cover the existing twelve cities with a country/city operations view, shared-clock deterministic aggregate rehearsals, country-owned support teams and limited concurrent workloads. Project RatRace from its existing live kernels; do not create another process authority. Suspend distant presentation without changing simulation outcomes, retain physical interaction near the researcher, and measure actual graphical/headless performance. Add compact country projections and preserve offline/backend parity, atomic snapshots, scoped resource audit and private replay. Distributed workers, full city unloading and multi-user identities remain later work.

## Prompt 9 — Durable backend and regional subscriptions
> Implement durable backend checkpoints and archived synthetic events across reset/restore. Validate stored state with the existing Godot authority, retain action/control idempotency and fail closed on ambiguous or failed persistence. Add a read-only selected-city WebSocket stream with atomic baselines, consecutive deltas, bounded queues and resynchronization. Wire the K panel to a confirmed country projection while preserving the full-world client and offline default. Verify restart, abrupt exit, storage failure/corruption, interest changes and actual UI handling. City unloading and distributed workers remain later work.

## Prompt 10 — City geometry loading and unloading
> Implement actual per-city static-detail scene loading and resource release, preserving the shared authoritative simulation, local researcher interactions, room cutaways, inspection identities and travel arrival. Retain a lightweight skyline/world shell, use bounded background loading and distance hysteresis, expose controls in K, and keep legacy headless physical checks fully resident. Verify repeated reloads, save/load, cache failures and unchanged world state. Measure real allocated/render memory and graphical performance, with clear limits. Distributed simulation and deeper individual population behavior remain later work.

## Prompt 11 — Country worker coordination
> Implement a bounded distributed region-worker slice under the existing backend authority. Partition aggregate service samples by country into local processes; preserve one shared clock, scoped budgets, stable causal events and SQLite commit-before-acknowledgment. Stage the complete tick before exposing state, fence jobs, verify samples, restart a failed pure worker once, and stop safely on repeated or ambiguous failure. Show confirmed worker status in K and test exact local/distributed parity, restart, timeout, stale replies, late-frame failure and unchanged durable state. Preserve offline defaults. Multi-host networking, autonomous shard authorities and performance claims require separate evidence.

## Prompt 12 — Individual population behavior
> Promote a bounded set of existing regional characters into named persistent individuals across the twelve cities. Give them daily goals, energy/social needs, autonomous personal decisions, bounded memories and city-scoped colleague messages. React only to confirmed local service evidence; personal requests cannot operate equipment or repair services. Reuse existing bodies/offices and accessible controls. Preserve offline/backend/country-worker parity, staged commits, disconnected read-only behavior, atomic snapshot restore and older-save migration. Verify suspended presentation, nearby interactions and actual UI. Broader population coverage, model weights and full economic simulation remain later work.

## Prompt 13 — Abstract capacity and recovery
> Extend the regional exercise model with a fixed fictional capacity-pressure scenario. Model partial supply, bounded recovery rates, a finite care buffer and office work queues using illustrative units. Resolve only after full service, replenished stock and empty queues. Keep existing country support, personal service evidence, one authoritative clock and atomic durable publication. Add bounded history and private comparisons to K; verify stock/work conservation, provenance, exact replay, restart, country-worker parity and read-only UI. Preserve earlier scenarios and saves. No real device protocols, operational setpoints or physical calibration.

## Prompt 14 — Shared researcher permissions
> Add a bounded shared-researcher slice under the existing backend authority, with distinct local researcher identities and explicit viewer/operator role permissions. Apply authorization at every mutation boundary; preserve single-clock commits, idempotency ownership, scoped subscriptions, archived provenance and disconnected read-only behavior. Demonstrate two clients observing the same confirmed exercise and enforce denied actions without partial state changes. Preserve offline play. Public hosting, external identity providers and multi-host world authority remain separate work.

## Prompt 15 — Researcher presence and avatars
> Add bounded authenticated researcher presence and independently positioned player avatars to shared backend sessions. Keep one authoritative simulation clock and existing viewer/operator permissions; position updates cannot grant domain actions. Show arrivals, departures and separate camera/player identity without leaking credentials or treating configured accounts as online presence. Verify reconnect, stale positions, disconnect cleanup and two-client consistency. Preserve offline play and read-only domain observation for viewers. Public hosting and multi-host authority remain later work.

## Prompt 16 — Authenticated LAN team hosting
> Extend the existing shared team to an explicitly configured private LAN listen address and host allowlist. Preserve individual credentials, bounded presence, viewer/operator domain permissions, one authority, archived provenance and offline defaults. Keep loopback as the default and public exposure excluded. Document credential delivery and transport protection; demonstrate two real network clients, reconnects and refusal of unexpected hosts/origins. Do not claim LAN execution without actually testing it.

## Prompt 17 — Team research coordination
> Add bounded shared team objectives and explicit exercise ownership to the existing authority. Keep operator/viewer permissions, immutable command provenance and reconnect-safe state. Objectives may reference confirmed fictional exercise evidence; they cannot independently operate equipment or treat presence as authorization. Preserve offline play and existing saves, and verify two-client consistency and denied transitions. Complete outstanding live LAN acceptance before claiming network deployment readiness.

## Prompt 18 — Team session reports
> Add a bounded portable team session report that joins objective ownership/handover/completion, authenticated command receipts and actual fictional exercise start/closure evidence. Preserve synthetic provenance and distinguish recorded/in-process verification from live networking. Export only validated public session evidence with no credentials or server private material; importing a report is read-only and cannot grant ownership or mutate the world. Verify corruption, missing evidence, reset/archive epochs and viewer export permissions.

## Prompt 19 — Independent researcher travel (implemented)
> Replace the single shared charter slot with bounded per-researcher bookings under the same authority. Preserve authenticated ownership, viewer/operator permissions, transport capacity, pause/arrival, deterministic saves and disconnected read-only behavior. Separate local presentation from verified journey state so one player cannot board or move another. Verify concurrent bookings, arrival/reconnect, reset/restore, older saves and offline travel. Keep live LAN acceptance limits explicit.

## Prompt 20 — Bounded team communication (implemented)
> Add bounded authenticated team communication to the existing shared session. Keep message ownership tied to the authenticated identity, explicit viewer/operator communication permissions, private team scope and reconnect/disconnect handling. Treat all text as display data; messages cannot submit domain actions, change roles or alter simulation evidence. Use finite message/history/rate/queue bounds, accessible controls and honest retention labels. Verify two-client consistency, forged identity rejection, stale generation fencing and disconnected behavior. Preserve offline play and the single world authority. Public rooms, external messaging services and multi-host authority remain separate work.

## Prompt 21 — Shared session readiness and connection diagnostics (implemented)
> Add a bounded shared-session status view for world authority, region subscriptions, team presence and private chat. Show actual channel readiness, identity/role and cached versus connected state. Provide actionable local connection failures without exposing credentials. Preserve independent channel recovery, trusted LAN boundaries, viewer permissions and offline play. Add a guided two-machine LAN acceptance procedure and retain honest pending labels until that live test is actually performed. Do not add public hosting, external messaging or multi-host authority.

## Prompt 22 — Bounded private LAN acceptance runner (implemented)
> Build an explicitly invoked, bounded acceptance harness for one configured private LAN endpoint using the existing trusted individual bundles. Collect sanitized observations for two actual clients, four channels, identity/generation consistency, reconnect and permission/refusal cases. Label local, in-process, synthetic and real-network results separately, and leave unexecuted checks pending. Never export credentials or private material, auto-discover targets, weaken TLS/allowlists, replay uncertain domain actions or create another authority. Keep offline play intact.

## Prompt 23 — Read-only acceptance report review in the game (implemented)
> Add bounded read-only import and review of the Milestone 22 client and paired acceptance reports in the existing team panel. Validate closed shapes, sizes, checksums, result inventories and scope joins before replacing the displayed record. Keep local/ASGI/synthetic/real-network provenance and manual pending checks explicit; unsigned imports cannot certify deployment, grant roles, reconnect channels, restore state or replay operations. Preserve offline play and existing report/clipboard controls. Demonstrate real UI behavior for valid, failed, incomplete and corrupt imports.

## Proposed prompt 24 — Reproducible desktop packaging and release checks
> Add an explicit local Linux desktop build workflow for RatRace with a versioned manifest, required runtime data and offline launch checks. Detect matching export-template availability and report actual build limits; do not download executables or claim a packaged launch without running it. Exclude credentials, private bundles, server state, test fixtures and development artifacts from distribution. Preserve save compatibility, Compatibility rendering, source launch, optional backend configuration and honest LAN acceptance labels. Verify a real packaged offline session and report import where the environment permits. Publishing a release remains a separate action.

## Repair prompt
> The previous build failed. Do not add new features. Read the failure log, reproduce the issue, fix only the root cause, run the relevant headless/import/runtime checks, and summarize proof. Preserve saved data and interfaces.

## Performance prompt
> Profile and optimize the current Godot 3D district on Intel integrated graphics using Compatibility renderer. Reduce draw calls, materials, active NPC updates and lighting cost without breaking camera switching or authoritative event behavior. Capture before/after FPS, frame time and memory if a graphical test environment is available. Do not invent performance numbers.

## Code review prompt
> Inspect the latest milestone for requirements drift, unauthorized world mutations, incorrect `traditional`/`hybrid`/`ai_native` classification, unstable IDs, secrets in frontend, unsupported Godot 4.7.2 APIs, invalid event causality and evidence gaps. Report findings by severity, fix regressions, then rerun tests.
