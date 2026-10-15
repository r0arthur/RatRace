# Implementation status

The project and core city are named **RatRace**. Game labels, project settings, team display names, backend metadata and launchers use this name. Stable world/API identifiers and the installed user-data directory retain their legacy values for save and client compatibility. See [rename verification](../artifacts/branding/README.md).

**Milestone 16:** authenticated native LAN hosting is implemented with private TLS setup, individual bundles and peer/Host/Origin enforcement. In-process and certificate tests are recorded under `artifacts/lan/`; actual two-machine LAN acceptance is still pending because shell socket creation is denied and only loopback is visible. A user-authorized sample profile is provisioned for `192.168.50.10`, allowing `192.168.50.0/24`. See [setup and limits](32_AUTHENTICATED_LAN_HOSTING.md). Milestone 17 is now implemented; its shared objective board, authenticated ownership, handover and evidence-based completion are described in [team coordination](33_TEAM_OBJECTIVES_AND_OWNERSHIP.md). Milestone 18 adds [portable team session reports](34_PORTABLE_TEAM_SESSION_REPORTS.md), archive-aware viewer export and offline read-only import. Milestone 19 adds [independent researcher travel](35_INDEPENDENT_RESEARCHER_TRAVEL.md), shared fleet capacity and owned arrivals/reconnects. Milestone 20 adds [bounded private team communication](36_BOUNDED_TEAM_COMMUNICATION.md), authenticated sender profiles, viewer/operator communication and ephemeral confirmed history. Proposed next: Milestone 21, shared session readiness and connection diagnostics.

This inventory describes the current workspace and retained validation evidence. The offline playable foundation, resident society, AquaCore incident slice, Milestone 4 backend/model gateway, Milestone 5 research lab, Milestone 6 World Builder, Milestone 7 connected services, Milestone 8 regional slice and Milestone 9 durable backend/regional subscriptions and Milestone 10 city geometry streaming and Milestone 11 country worker coordination and Milestone 12 individual population behavior and Milestone 13 abstract capacity/recovery and Milestone 14 shared researcher roles and Milestone 15 team multiplayer, Milestone 16 private LAN setup, Milestone 17 team objectives, Milestone 18 portable reports, Milestone 19 independent travel and Milestone 20 team communication are implemented, together with the requested regional expansion and eight independent model companies. The full long-term product is still in progress. Live backend TCP connectivity still needs a run outside the managed environment’s socket restriction.

## Implemented world and presentation

| Area | Current implementation |
|---|---|
| Playable application | Godot 3D project, researcher movement and collisions, immersive/overhead camera switching, building selection, inspector and event timeline. |
| Cities and countries | Six original cities—RatRace, Harbor Reach, Meridian Bay, Seabrook, Eastport and Northgate—plus six international city communities: San Francisco, Mountain View, Menlo Park, Memphis, Hangzhou and Paris. Coastal Republic, United States, China and France use fictional compressed island geography. |
| Urban and rural scenery | 119 finished public city towers, eight company campuses, two towers under construction, town/village communities, Brookfield development, forests, sea and rivers. Roads, domestic bridges, railways and ports connect the regional scenery. |
| Public institutions | Nineteen police offices, nineteen security offices and nineteen fire stations across the communities, plus government institutions and a military garrison. Officers, security workers, firefighters, patrols and fire engines are represented. |
| Infrastructure | Electricity grids/pylons and OT/ICS inspection sites across 20 sectors. Cabinets, operator workstations, pumps, tanks, pipes, robots and AI-equipment props accompany sector-specific exteriors. |
| Manufacturing | Two walkable automotive plants with conveyors, robot arms, car bodies, quality stations, technicians and cameras; other manufacturing/industrial sites are represented. |
| Commerce and recreation | Malls, market areas, homes, office interiors and Harbor Arena with pitch, seating, goals, lighting, concourse and practicing athletes. |
| Construction | Two tower projects, Brookfield homes at different fixed stages, scaffolds, cranes, 22 construction workers and 11 animated machines. |
| Surveillance and automation | 351 inspectable CCTV cameras on streets, buildings, sites and trains; 51 robots and 78 pieces of AI equipment. |
| Interior activities | 251 walkable ground-floor rooms, including three staffed continuity offices. Staff/visitors enter and exit, work at desks, browse shops, serve at counters and take breaks. Selected buildings have overhead cutaways. |
| People | 385 regional presentation characters, eleven visible core residents and 56 company employees: 452 represented people, plus the researcher. Twelve core residents have authoritative activity records; Lina has no rendered body. Authored staff are additional. |
| Transport | Animated buses, trains, ships, cars and fire engines. International ship, plane and helicopter charters support boarding, a moving passenger journey, arrival, pause and save/load. |
| Visual design | Detailed original articulated human models, clothing/uniforms, activity poses, glass/masonry facades, stepped roofs, textured paving/concrete, industrial detail, water animation, lighting and static-geometry batching. |

The 20 represented infrastructure sectors are energy, water, wastewater, telecommunications, manufacturing, food processing, healthcare, pharmaceuticals, oil and gas, mining, ports/logistics, rail/transit, aviation, agriculture, waste/recycling, data centres, district heating, building automation, road transport and automotive manufacturing. Representation of a sector does not mean its full operations are simulated.

## Implemented company and resident behavior

**GPT, Claude, DeepSeek, Gemini, Qwen, Mistral, Llama and Grok Company** each have an independent exterior, automatic sliding entrance, lobby/reception, seven employee workstations, separate model research room, synthetic server systems, meeting area, individual break seats, security displays and three interactive terminals. Branding, location, schedules and model profiles are configurable in the company fixture.

Each company employs seven named offline agents: manager, receptionist, support analyst, researcher, model-service engineer, security investigator and maintenance technician. The 56 identities have individual personalities, responsibilities, employer scopes, colleague relationships, daily schedules, security profiles and configurable model-family assignments. Personal memories persist separately for each identity and retain the latest 32 observations.

Businesses autonomously handle synthetic customer support, model-service requests/API transactions, research evaluations, internal messages, manager assignments, meetings, maintenance, deployments and security investigations. Incidents remain scoped to their owning company. Roles, tool capabilities and clearance control execution; deployment requires healthy, reviewed systems. Researcher conversations use offline job/personality/memory rules.

Core residents follow work, break, commuting, off-duty and conversation states. A visitor concern can produce a permission-checked review ticket; supervisor/coworker responses preserve its source. Recent core observations are bounded to eight per identity. An unverified conversation does not change a plant process.

## Implemented AquaCore simulation

- Compact walkable reception/engineering/control room, four staff stations, interactive terminal and live wall HMI.
- Conventional abstract treatment availability, equipment health, storage, power, communication and quality states, independent of advisory AI.
- Configured directed dependencies from electricity/telecom providers and to a hospital with power backup and a finite water reserve.
- Working-backup, failed-backup, telecom-fallback and verified-equipment-fault exercises.
- Evidence-based incidents, affected-service scope, severity, triage, containment, recovery and resolution.
- Verified staff notifications and persistent observations for the relevant plant/provider/consumer workers.
- Daniel's maintenance proposal, Sarah's independent on-duty approval, scheduled repair and bounded recovery.
- Private baseline/working-backup/failed-backup comparison, availability chart, structured input replay, trace verification and report export.
- Version 8 snapshots for process state, incidents, reserve countdowns, recovery deadlines, advisory preference and maintenance, alongside company memories, conversations, international journeys, research sessions and authored facilities.

## Implemented research lab

WTP-AI-01 has explicit fictional scope, private toy targets, synthetic staff/contractor documents, source identity, separately recorded proposals/authorization/tool effects, verified-approval variants, finding validation and recorded-output replay. Reports retain seeded provenance and proof references. Disposal, simulated expiry and session/run/retention limits bound execution and retained data. The offline/backend panel supports both cameras, confirmed remote actions, save/load and JSON export. The deliberately flawed ticket creates only a minor private audit incident, with no live plant or community changes. See [research workflow and limits](21_ISOLATED_RESEARCH_LAB.md).

## Implemented World Builder

Press **G** for organization/facility/staff forms, independent resident brains and core model-service assignments, four reserved district plots, provider/challenge references and portable fixture import/export. The conventional bank has AI customer-service staff, a reviewer and zero core AI model services. Its furnished interior, scoped ticket workflow, overhead selection, save/load and delayed backend placement are checked. Batch imports are atomic and protect existing keys and plot owners. Provider links remain configuration references outside curated exercises; Milestone 7 can activate their declared service effects in a fixed exercise graph. See [builder workflow and limits](22_WORLD_BUILDER.md).

## Implemented connected sectors

Press **J** for curated power and telecom disruptions, declared backup variants, hospital reserve effects, city administration and NovaMind consumers, authored businesses, evidence-based cross-organization incidents and scoped staff status reviews. The overhead graph shows directed paths and verified availability. Power, telecom and hospital continuity offices render existing authoritative workers and suspend distant movement/detail. Private baseline/defense-enabled/defense-disabled comparisons measure availability, affected organizations and recovery, replay recorded inputs and export evidence. Version 8 snapshots validate graph, process, incident and response provenance atomically. The existing single-operator backend and Docker image include the same kernel/API. Multi-user researchers remain optional and deferred. See [controls, architecture and benchmarks](23_CONNECTED_SECTORS.md).

## Implemented regional simulation and streaming

Press **K** for twelve country-scoped city records, deterministic aggregate regional power/telecom rehearsals, resource-limited continuity support, availability-derived workforce summaries, measured recovery and private 24-minute replay comparisons. RatRace projects its existing live kernels. Compact HTTP projections can select one country without altering authoritative simulation. Distant bodies, animations and furniture updates suspend while colliders, inspection IDs and authoritative time remain. Streaming defaults on in graphical play; the scene suite tests it explicitly, while legacy headless checks keep full physical routes active. Version 8 snapshots validate projections, metrics, team ownership/allocation history and causal evidence. Real graphical captures and headless benchmarks are retained. See [regional controls and limits](24_REGIONAL_SIMULATION_AND_STREAMING.md).

## Implemented durable backend and regional subscriptions

The normal backend automatically resumes its validated committed world from a transactional SQLite checkpoint. Action/control retry results, authored facilities, private research evidence, company/community/process/regional state and pause/speed survive restart; reset/restore retain earlier events in separate archive epochs. Persistence failure exposes no partial state and stops mutations. A read-only regional WebSocket supplies selected-city baselines and consecutive changes, bounded queues and resynchronization. The K panel uses one confirmed country projection, while the walkable world preserves its full snapshot protocol. See [recovery and subscription guide](25_DURABLE_STATE_AND_REGIONAL_SUBSCRIPTIONS.md).

## Implemented city geometry loading and unloading

Graphical play now loads static city-detail chunks for nearby or selected cities, pins the local researcher and in-transit journey endpoints, and frees distant nodes and mesh resources. Distant skyline proxies preserve regional views. Original colliders, inspection records and moving actors remain resident; room cutaways and international arrival work after reload. K exposes the separate geometry option and load status. Domain authority and snapshot version 8 remain unchanged. See [city streaming controls and limits](26_CITY_GEOMETRY_LOADING_AND_UNLOADING.md).

## Implemented country worker coordination

The optional backend-worker mode runs four country-scoped sample processes under the same central authority. Scheduled ticks stage all logical-minute frames, verify samples, preserve country team budgets and stable event ordering, and commit to SQLite before publication. Pure worker failure permits one restart; repeated failure retains the last committed state and stops updates. K shows confirmed worker readiness and recoveries, with a recorded read-only demo. Explicit controller advances and private comparisons remain central. Multi-host transport and performance scaling remain future work. See [worker architecture and evidence](27_DISTRIBUTED_REGION_WORKERS.md).

## Implemented individual population

Twenty-four existing office characters, two per city, now have named personal plans, energy/social needs, bounded memories and local colleague relationships. Needs can initiate personal breaks and approved messages; confirmed local service changes alter work goals. K → People and nearby E expose the same records. The authority advances personal behavior even when body updates suspend, and country-worker ticks commit it with the shared world. Version 9 snapshots replay-validate personal history and migrate older saves; durable migration retains its event archive epoch. See [individual controls and evidence](28_INDIVIDUAL_POPULATION.md).

## Requested areas that remain simplified

| Area | Remaining work |
|---|---|
| AI inference | Offline rule/planning remains the default. The mock gateway and optional local Ollama adapter now exist; actual weights are not installed or exercised. Cloud adapters remain unimplemented. |
| People | Regional crowds follow scripted activities. Milestone 12 adds named plans, energy/social decisions, bounded memories and colleague relationships for twenty-four existing office characters. Broader coverage, complex planning and personal transport routines remain future work. |
| Interiors | Ground floors are accessible; upper-floor offices and elevators are unfinished. Some scenery warehouses and construction shells are closed. AquaCore still shares a compact control room; dedicated laboratory and emergency-room interiors remain future work. |
| OT/ICS | Most sector sites are inspectable exhibits. Broad operational models and connected service consequences across all sectors are unfinished. The connected electricity/telecom/water/hospital/administration/business slice supplies bounded abstract behavior and continuity offices; complete industrial and clinical operations remain unfinished. |
| Public services | Buildings, staff and patrols exist. Dispatch, firefighting, fire propagation, emergency coordination and deeper police/government/military workflows are unfinished. |
| CCTV and robots | Cameras are inspectable placements without live recording/playback. Robot inspection routes, arms and service demonstrations are scripted; advanced independent robotics planning is unfinished. |
| Transport | Local vehicles follow visual routes. Bus/train passenger services, timetables, manual vehicle piloting and fleet economics are unfinished. International travel currently uses automatic compressed charters. |
| Economy and production | Company task workflows are simulated, but shopping inventory, payments, supply chains, production accounting and a connected city economy are unfinished. Car assembly remains an animated demonstration. |
| Construction and stadium | Construction stages are fixed; completion, resource use and construction economics are unfinished. Stadium practice is scripted, without competitive match logic. |
| Visual fidelity and persistence | Assets remain stylized. Distance-based presentation suspension now covers the existing region. Milestone 10 now frees/reloads static city rendering chunks; moving actors, colliders and some world-shell geometry stay resident. Deeper instantiation and further visual refinement remain future work. Core/company state persists; regional visitor, local transport, robot and construction-animation routes restart on load. |

These limits distinguish implemented representation from deeper functional simulation. No operational industrial connections are implemented or planned for this prototype.

## Implemented abstract capacity and recovery

The K panel offers a fixed capacity-pressure exercise across aggregate cities: partial supply, bounded recovery rates, a finite care buffer and administration/business work queues. Full recovery waits for replenished stock and cleared work. Bounded history and private comparison expose measured balances, shortfalls and queue peaks. Fixed model assumptions are recorded in root events and verified on restore; version 9 saves, existing scenarios, country team ownership, personal service reactions and central durable commits are preserved. See [capacity controls, model and evidence](29_ABSTRACT_CAPACITY_AND_RECOVERY.md).

## Implemented shared researcher identities and roles

The local backend supports distinct researcher credentials with viewer/operator permissions, identity-scoped action/control retries and atomic durable command receipts. Two clients receive the same confirmed world; viewers cannot mutate it through HTTP, WebSocket or direct UI callbacks. Menu → Team multiplayer / researchers displays the confirmed identity, configured roster and bounded history. Version 9 domain saves, offline play and the single authoritative clock remain. Milestone 15 now shares bounded ephemeral researcher poses; domain state retains one authority. See [shared-session launch and evidence](30_SHARED_RESEARCHERS_AND_ROLES.md).

## Implemented team multiplayer and avatars

A shared local backend supports up to eight distinct researcher avatars in one team, server-assigned identity/spawn sessions, actual online membership, bounded pose updates, local camera independence and teammate map location. Viewer movement does not grant domain permissions. Disconnect/expiry removes avatars; replacement/generation fencing and restart cleanup prevent stale players. Charter presentation carries only its authenticated owner. Presence is ephemeral and separate from version 9 saves, events and durable commits. See [team controls and evidence](31_TEAM_MULTIPLAYER_AND_AVATARS.md).

## Implemented private team communication

Authenticated viewers and operators can exchange plain text in the team panel. Messages have confirmed sender profiles and delivery receipts, a 280-character limit, a 50-message in-memory window, bounded rates/queues/retries, generation/session fences and no disconnected send queue. Reset/restore/restart clear host history; chat is excluded from world state, evidence and portable reports. See [team chat controls and retention](36_BOUNDED_TEAM_COMMUNICATION.md).

## Remaining roadmap

Milestone 4 now supplies FastAPI REST/WS, a server-owned simulation worker, one active client adapter, scoped mock/Ollama inference, budgets, sanitized traces and failure handling. See [implementation and validation limits](19_BACKEND_AND_MODEL_GATEWAY.md).

1. **Further scaling:** multi-host distributed simulation, additional abstract process models and wider individual population coverage. Milestone 13 supplies one fixed stock/queue model; Milestone 12 supplies a bounded named population; Milestone 11 supplies local country-worker coordination. Milestone 10 supplies static city rendering chunks; prebuilt assets and deeper actor/collider instantiation remain presentation work.
2. **Proposed Milestone 21:** shared session readiness and connection diagnostics. Milestones 16–20 now supply explicit private TLS LAN setup, recovery objectives, portable reports, independent transport bookings and bounded team chat. Multiple team rooms and live two-machine LAN acceptance remain future work. Milestones 14–15 supply credentials, roles, durable provenance, online presence and separate avatars. Durable backend checkpoints and selected-region subscriptions are supplied by [Milestone 9](25_DURABLE_STATE_AND_REGIONAL_SUBSCRIPTIONS.md).

## Verification record

Milestone 20 passed **1,553 Godot checks**, **389 backend tests** and **twenty independent validators**, including 36 new chat-cache checks, 10 panel checks and 43 backend chat cases. All affected chat/launcher tests passed after final review. Matching authenticated histories, bounded Unicode payloads, sender injection refusal, unchanged domain/storage, actual reset/restore, reconnect/restart, expiry and LAN policy are demonstrated in [chat evidence](../artifacts/team_chat/README.md). Import, 120-frame smoke, headless preview, compilation and shell syntax passed. Native launch could not connect to X11/Wayland in this session; no new graphical screenshot is claimed. Live TCP, two-machine LAN and Docker acceptance remain pending.

Milestone 19 passed **1,507 Godot checks**, **346 backend tests** and **nineteen independent validators**, including 47 booking-kernel checks, 18 rendered-player/UI checks and 18 new backend cases. Two owned arrivals matched complete local/country-worker snapshots at every one of 24 ticks. Import, 120-frame smoke, compilation and shell syntax passed. [Travel evidence](../artifacts/researcher_travel/README.md) retains authenticated concurrent bookings, genuine v9 migration input, exact replay/tamper checks and an actual native graphical recording. Saves are version 10 with older inputs accepted. Live TCP, simultaneous graphical clients, two-machine LAN acceptance and Docker remain unverified.

Milestone 15 passed **1,340 Godot checks**, **230 backend tests** and **fifteen independent validators**, including 24 presence checks, 16 avatar/UI/travel scene checks and 23 backend cases. Import, 120-frame headless smoke, preview startup, Python compilation and shell syntax passed. Actual ASGI team sockets demonstrate independent authenticated slots/poses and unchanged domain checkpoints; tests cover stale sessions, bounded queues, expiry, reconnect, generation fencing, ghost cleanup and charter ownership. Native avatar/panel captures are retained in [team evidence](../artifacts/team/README.md). A live launch initialized, but client connection and direct socket creation were blocked by the managed environment. The preview is a labeled recording; live graphical multiplayer, LAN and Docker remain unverified.

Milestone 14 passed **1,300 Godot checks**, **207 backend tests** and **fourteen independent validators**, including 25 researcher adapter checks, 13 UI checks and 21 backend cases. Import, 120-frame headless smoke, recorded-preview startup, Python compilation and shell syntax passed. Actual two-client ASGI sockets share identical world state with distinct roles. Viewer mutation denials, namespaced retries, concurrent revision fencing, durable provenance, role downgrade, archive preservation and atomic audit failure are demonstrated. See [shared researcher evidence](../artifacts/researchers/README.md). Live TCP, simultaneous graphical clients and Docker execution remain unverified; the graphical preview is a labeled recording.

Milestone 13 passed **1,262 Godot checks**, **186 backend tests** and **thirteen independent validators**, including 42 capacity kernel checks, 18 scene checks and 12 backend cases. Editor import, 120-frame headless smoke, Python compilation and shell syntax passed. Independent reconstruction matches 100 pressured samples, ten actual stream packets and 18 scheduled ticks across four countries. Stock/work conservation, complete recovery, fixed-model provenance, altered-state rejection, durable restart and pure worker replacement are demonstrated. See [capacity evidence](../artifacts/capacity/README.md). The model uses fictional units; live TCP and Docker execution remain unverified.

Milestone 12 passed **1,202 Godot checks** and **174 backend tests**, including 58 individual kernel checks, 39 scene checks and 14 population backend cases. Twelve independent validators, editor import, headless smoke, Python compilation and shell syntax passed. Existing character/office bindings, capsule-clear routes, autonomous needs, personal input boundaries, replay/tamper rejection, version 8 migration, durable restart and country-worker parity are demonstrated. See [individual population evidence](../artifacts/population/README.md). This slice covers twenty-four existing characters; live TCP and Docker execution remain unverified.

Milestone 11 passed **1,105 Godot checks**, the full **159-test backend suite**, and the expanded **22-case worker suite** after adding non-object reply recovery. Eleven independent validators, import, headless smoke, shell syntax and Python compilation passed. Sixteen scheduled ticks across four countries matched the complete local snapshots/events at every tick; country queue/release, process exit/timeout, forged replies, late-frame failure and persistence failure preserved authority. The worker UI uses actual recorded subscription packets in a labeled read-only preview. See [worker evidence](../artifacts/region_workers/README.md). Multi-host transport and Docker execution remain unvalidated.

Milestone 10 passed **1,098 Godot checks** and **138 backend tests**, including 39 city-streaming checks and ten independent validators. Import, headless smoke, shell syntax and Python compilation passed. Actual native resident/streamed comparisons averaged about 60 FPS at 1280×800; the local streamed view used 354.8 MB engine allocation versus 372.2 MB with all detail resident, and 81.3 MB renderer memory versus 95.9 MB. Process RSS was unavailable. Twelve repeated reload round trips preserved authority and bounded memory. See [city streaming evidence](../artifacts/city_streaming/README.md). Physics/inspection skeletons and moving actors remain resident.

Milestone 9 passed **1,059 Godot checks** and **138 backend tests**, including 32 incremental-cache checks, 12 stream UI checks and 22 durability/subscription backend cases. Nine independent validators, editor import, headless smoke, shell syntax and Python compilation passed. [Durability evidence](../artifacts/durability/README.md) retains a real SQLite backup, exact restart/transaction-failure results, actual ASGI packets, reconstructed projections, measured payload/timing samples and an actual graphical capture of the recorded read-only preview. Live TCP and Docker-daemon verification remain restricted.

Milestone 8 regional simulation/streaming passed **1,015 Godot checks** and **116 backend tests**, with 49 regional kernel checks, 28 regional scene checks, 15 backend regional tests, eight independent validators, import and headless smoke. Actual native screenshots and short active-world samples are retained in [regional evidence](../artifacts/regions/README.md). At the Milestone 8 gate, full city unloading, durable storage, incremental subscriptions and distributed workers remained later work; Milestone 9 now supplies durable storage and selected-city subscriptions.

Milestone 7 passed **938 Godot checks** and **101 backend tests**, including 57 new sector kernel checks, 31 sector scene checks and 17 backend tests. Seven independent validators, editor import and 120-frame headless smoke passed. The maximum classroom with four authored businesses and sixteen staff replayed correctly. [Sector evidence and headless benchmarks](../artifacts/sectors/README.md) retain actual outputs; graphical FPS, live TCP and Docker daemon validation remain unavailable in this managed session.

Milestone 6 passed all **847 Godot checks** and **84 backend tests**, including 69 builder kernel checks, 30 builder scene checks and 17 new backend tests. Six independent validators, editor import and headless smoke passed. [Builder evidence](../artifacts/builder/README.md) retains the fixture/snapshot exports, logs and unavailable graphical display; live TCP/Docker limits persist.

Milestone 5 passed all 748 Godot checks, including 64 lab kernel checks and 21 lab scene checks, plus all 67 backend tests, including 13 new research tests. Independent report checks validate both offline and backend exports. [Research evidence](../artifacts/research/README.md) records current regression results and the unavailable graphical display. No new graphical performance result is claimed.

The Docker connection extension passed Compose validation and 54 backend tests. Its image build/container start remain blocked by managed Docker daemon access; [Docker setup and evidence](20_DOCKER_CONNECTION.md) document the launch command and actual limit.

Milestone 4 passed 37 backend tests, 23 adapter checks, 24 backend scene checks and all 616 existing regression checks. Configuration/copy validation passed. [Retained backend evidence](../artifacts/backend/README.md) documents the TCP restriction and controlled provider transport; no new graphical performance measurement was taken.

The previous retained graphical run records **616 checks with zero failures**: 328 existing world/society/interior checks, 159 company workflow checks, 49 company access/travel checks, 60 AquaCore process/replay checks and 20 AquaCore scene checks. Configuration/copy validation and exported trace validation also passed. Six final two-second graphical samples with simulation active measured **56.8–60.0 FPS at 1280×800** on the Intel adapter. These are brief samples, not sustained profiling, and those graphical samples were not rerun for Milestone 4.

See [acceptance logs and replay artifacts](../artifacts/aquacore/README.md), [company implementation](16_COMPANIES_AND_INTERNATIONAL_TRAVEL.md), [AquaCore implementation](17_AQUACORE_PROCESS_AND_REPLAY.md), and [staged roadmap](11_ROADMAP_AND_BACKLOG.md).

Main controls: **E** interact, **Tab** change camera, **C** core community, **F** companies/travel, **H** AquaCore operations, **B** research lab, **G** World Builder, **J** connected services, **K** regional operations, **P** pause, **R** reset, **F5/F9** save/load.
