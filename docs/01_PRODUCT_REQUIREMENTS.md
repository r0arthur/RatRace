# 01 — Product Requirements Document (PRD)

## Executive vision
RatRace is a persistent, explorable **3D artificial community** and **authorized cybersecurity research lab**. Some companies are AI-native, others use conventional IT, some are hybrid IT/OT/AI. Most resident characters are AI-powered agents regardless of their employer's technology. Human researchers can walk, talk, inspect authorized systems, perform sandboxed experiments, watch companies and communities respond, and switch seamlessly to an overhead research control center.

**North-star outcome:** A researcher can interact with an AI resident at a simulated facility, find a controlled trust-boundary weakness, validate it in an isolated experiment, see a causally justified incident affect the same world, apply a defense, replay, and compare evidence.

## Scope and world ontology
- `World` contains `Regions`, `Districts`, `Buildings/Facilities`, `Organizations`, `Networks`, `Services`, `Residents`, `HumanPlayers`, `Dependencies`, `Experiments`, and `Events`.
- Organizations may own multiple physical buildings. Buildings may host multiple technology services. A visual building **is not necessarily a model**.
- Three facility technology types:
  - `traditional`: conventional IT / simulated OT, **no AI model required in business systems**.
  - `ai_native`: one or more AI models/agent systems form the core business service.
  - `hybrid`: conventional IT/OT plus chosen AI-powered workflows.
- AI residents are independently configurable and may work anywhere. Not all visible figures must use full-time LLM inference; use low-cost scripted behavior until a meaningful decision.
- A researcher's embodied avatar is human-controlled. Only specially designated actors can run approved research actions.

## Target users
1. Independent security researchers: discover and reproduce weaknesses in contained targets.
2. AI security researchers: model/agent trust-boundary evaluation and comparisons.
3. OT/ICS researchers: study simulated dependencies, defense and resilience.
4. Educators/students: guided exercises and repeatable lessons.
5. Incident responders/enterprise teams (future): red/blue tabletop and preparedness exercises.
6. World builders: author synthetic businesses, characters, relationships, vulnerabilities and incidents.

## Modes
### Immersive mode
Third-person walkable streets and accessible buildings; proximity interaction, dialogs, terminals, observable consequences, investigative research UI.
### Control mode
Overhead 3D camera, selected-building panels, dependency links, agent relationships, event timeline, incident status, test-session launch/replay. Same scene and authoritative world state as immersive mode.

## Functional requirements and priorities
| ID | Priority | Requirement | Acceptance outline |
|---|---|---|---|
| F-001 | P0 | Launchable Godot project | Runs from editor and executable on Debian |
| F-002 | P0 | Walkable city block | Controls, collision, 3 buildings and at least 3 actors |
| F-003 | P0 | Dual camera modes | Tab toggles without resetting world state |
| F-004 | P0 | Selectable buildings with type/status | Correct `traditional`/`hybrid`/`ai_native` metadata |
| F-005 | P0 | Local deterministic world events | Conversation creates visible typed event |
| F-006 | P0 | No secrets/no live targets | Offline prototype works and no outbound requests |
| F-007 | P1 | AquaCore hybrid facility | Traditional IT/OT and two scoped AI services represented |
| F-008 | P1 | AI agent life loop | Routines, location, job, memory summary, goal, permissions |
| F-009 | P1 | Conversational workflow | NPC response and allowed action create evidence chain |
| F-010 | P1 | Causal incident simulation | Failed guard causes seeded incident when dependencies match |
| F-011 | P1 | Snapshot/replay | Reset, deterministic seed, trace artifacts |
| F-012 | P2 | Backend+provider gateway | Replaceable model adapters, backend-only API secrets |
| F-013 | P2 | Sandboxed security challenges | Approved local targets, reproducible result validation |
| F-014 | P2 | World builder | Create/configure facility/NPC/scenario using schema |
| F-015 | P3 | Other sectors/multiplayer | Expand after first vertical slice validated |

## Main user journeys
**Journey A — Discover:** Login/local researcher → enter RatRace → walk to AquaCore → speak to maintenance engineer → inspect permitted synthetic ticket → open research session → test agent trust policy → record finding.

**Journey B — Observe:** Incident accepted by simulation kernel → event bus updates operations and resident schedules → user switches to overhead → sees incident path and status → inspects timeline → exports report.

**Journey C — Mitigate/replay:** Researcher creates snapshot → applies approval control in isolated fork → reruns identical test → compares whether inappropriate action was prevented.

**Journey D — Social-only event:** Human visitor reports quality concern → AI resident opens service ticket → other agents investigate → if telemetry confirms concern, schedule maintenance; without evidence, no invented plant failure.

**Journey E — Conventional vulnerability:** Researcher tests planted authorization bug in sandboxed IT application → resulting synthetic data modification produces audit incident; AI employees investigate though application is not AI-native.

## Simulation behaviors
Daily routines: residents commute/work/visit; companies manage services; communication is local and directed; incoming customer complaints can alter workload. Simulated utilities produce service availability. Security incidents are one possible result of actions, never an automatic result of any conversation.

## Safety and product boundaries
- Fictional entities and synthetic records. Real provider/model APIs allowed only through explicitly configured legitimate evaluation interfaces.
- No arbitrary access to real company infrastructure, live industrial targets, public IP targets, or unauthorized services.
- No device control recipes, operational setpoints, or real-world exploitation paths to dangerous equipment.
- Zero-day = separately validated external research claim, not a label for a planted sandbox bug.

## Nonfunctional requirements
- Runs on Debian 13 and the user's 32 GB laptop; target smooth interaction at reduced resolution/low settings on integrated Intel GPU.
- Target **30 FPS or better** for Milestone 1 at 1280×800 on the target laptop (goal; measure rather than assume).
- No mandatory cloud API or Docker for first launch.
- Reproducible seeds, event IDs, audit trail, reportable software/model versions.
- Minimize data collection; no real personal/health records.
- Modular extensibility: new facilities from data files, no code rewrite to add organizations.

## Explicitly out of MVP
Full national map, physical water chemistry, production-grade PLC emulation, live infrastructure connectivity, real money economy, photorealistic GTA-style assets, massive multiplayer, 1000 active model calls, unrestricted autonomous attack agents.

## Release definition
**MVP success** means a person can move in both modes, converse with AI/simulated residents, inspect a traditional and AI-native organization, execute one isolated seeded test, observe a deterministic community consequence (or its prevention), and replay with evidence. All core flows have tests and pass safety review.
