# RatRace

RatRace is a walkable 3D simulation of AI residents, organizations and fictional city services, with isolated cybersecurity research labs. Explore in third person or through an overhead control center, run deterministic exercises, and collaborate through authenticated team multiplayer.

The Godot game runs offline by default. An optional Python backend provides a shared simulation authority, durable saves, team permissions and independent player travel. Research scenarios use synthetic data and intentionally bounded models.

**Project:** RatRace  
**Core city:** RatRace  
**Facility 001:** AquaCore Water Treatment Plant  
**Prepared:** 2026-10-12  
**Engine:** Godot 4.7.2 stable, GDScript, Compatibility renderer (default)  
**Host:** Debian 13; Lenovo ThinkPad T14 Gen 5; Intel Core Ultra 7 165U; ~32 GB RAM; Intel integrated graphics; ~75 GB free disk.

## Start here

The project and core city are named **RatRace**. Existing world IDs, API routes and local save storage retain their legacy identifiers for compatibility with saved worlds and configured clients.

For the complete current feature inventory and remaining work, see [implementation status](docs/18_IMPLEMENTATION_STATUS.md).

The offline prototype under `game/` now contains a coastal region with **six cities**: RatRace, Harbor Reach, Meridian Bay, Seabrook, Eastport, and Northgate. There are **119 finished city towers, eight independent AI-company campuses and two towers under construction**, a country town, two villages, the developing Brookfield community, forests, ports, road and rail bridges, animated sea and river surfaces, and **452 represented people**, plus the researcher. The core community now has daily routines, permission-checked service tickets and staff responses; AquaCore, NovaMind and City Office retain the same overhead camera and local snapshots.

Every city and rural community, including Brookfield, has a police office, a security office and a fire station: **nineteen of each across the original region and international communities**, with officers, security staff, firefighters and fire engines. Other inspectable sites include ICS power, water and communications sites, government institutions, a military garrison, manufacturing companies, malls and a market. There are **251 walkable ground-floor rooms** across towers, offices, malls, service buildings and homes. People enter through open doorways, work at desks, browse shops, serve at counters and take seated breaks; core staff leave the office for their scheduled breaks. People also trade, commute, make deliveries and patrol. Buses, trains, ships, cars and fire engines follow repeatable visual routes, stop with the simulation pause and reset with the world.

The region also has **351 inspectable CCTV cameras**: 74 street cameras, 271 cameras on buildings, industrial sites, landmarks and station platforms, and six carriage cameras on the two trains. Walk up to a camera and press **E**, or click its hardware in overhead view, to inspect its mounting category. Train cameras move with their carriages. These are simulated camera props and inspection records; recording and remote video feeds are not implemented.

**51 robots** perform plant inspection routes, industrial arm movements and building service demonstrations. **78 pieces of AI equipment** include edge compute cabinets, operator workstations and machine vision quality stations. Every regional OT / ICS campus has a robot and equipment. Six selected tower lobbies and the NovaMind foyer are open for walking and inspection. Computing hardware does not change a traditional building into an AI-native organization; the original facility categories remain authoritative.

**Seabrook Motor Works** and **Eastport Electric Vehicle Plant** have walkable assembly halls with two conveyors each, six robot arms each, quality stations, technicians and CCTV. Twelve car bodies circulate along the assembly lines. Use the overhead destination dropdown's **Seabrook / Car plant** or **Eastport / Car plant** entry to focus them. The factories are connected to their cities by industrial roads.

**Harbor Arena** has a marked football pitch, goals, terraced seating, floodlights, a scoreboard, ticket huts, a public concourse and practicing athletes. The **RatRace Tower Project** and **Meridian Bay Tower Project** have exposed structural frames, scaffolds and cranes. **Brookfield Community Project** has eight homes at foundation, frame and wall stages, roads, a utility trench and material supplies. **22 construction workers** and **11 animated machines** demonstrate lifting, digging, hauling and grading. Use these named destinations in the overhead dropdown, or approach their entrances and machinery to inspect them.

The visual upgrade adds stepped tower rooflines, glass and masonry facades, rooftop equipment, textured concrete and paving, and detailed control cabinets, pumps, pipelines, tank rails and transformer fins. Original articulated human models replace the capsule figures, with faces, clothing, worker safety gear, security uniforms, walking motions and carrying poses. Close views use detailed models; distant views use a simpler silhouette. Lighting, water and edge smoothing have also been updated. These are more detailed prototype assets; the region remains a simplified fictional environment.

**Milestone 16** implements explicit private LAN hosting with trusted TLS, individual client bundles, peer/Host/Origin checks and the same team avatars and roles. Real two-machine LAN acceptance remains pending. See [LAN setup and verification limits](docs/32_AUTHENTICATED_LAN_HOSTING.md).

**Milestone 17** adds shared recovery objectives, authenticated exercise ownership, operator handover and completion from confirmed closure evidence. Open **Menu → Team multiplayer / researchers**. See [team coordination controls and persistence](docs/33_TEAM_OBJECTIVES_AND_OWNERSHIP.md).

**Milestone 18** adds portable read-only team reports: objective ownership, handover receipts, exercise evidence, archive export and offline import. Reports are labeled unsigned synthetic records. See [report controls and integrity limits](docs/34_PORTABLE_TEAM_SESSION_REPORTS.md).

**Milestone 19** adds independent operator travel bookings, shared fleet capacity and owner-specific arrival/reconnect behavior. Open **F → Travel**. See [travel controls and migration](docs/35_INDEPENDENT_RESEARCHER_TRAVEL.md).

**Milestone 20** adds private team chat for authenticated viewers and operators, confirmed delivery, bounded history and reconnect handling. Open **Menu → Team multiplayer / researchers → Private team chat**. Chat is ephemeral display text and is excluded from simulation evidence, saves and reports. See [chat controls and retention](docs/36_BOUNDED_TEAM_COMMUNICATION.md).

**Milestone 21** adds a four-channel session status view, independent recovery controls, a public status copy, local LAN bundle preflight and a guided two-machine check procedure. See [session readiness](docs/37_SHARED_SESSION_READINESS.md).

**Milestone 22** adds an explicitly invoked private LAN acceptance runner with four-channel probes, reconnect/refusal checks, sanitized client reports and paired review. See [runner usage and verification limits](docs/38_PRIVATE_LAN_ACCEPTANCE_RUNNER.md).

**Milestone 23** adds offline read-only review of acceptance reports in the team panel. Open one client report, or select a pair and both sources together; corrupt imports preserve the current review. Transport provenance and pending physical-network checks remain explicit. See [acceptance review controls](docs/39_IN_GAME_ACCEPTANCE_REVIEW.md). Proposed next: Milestone 24, reproducible desktop packaging and release checks.

## Independent companies and international travel

**GPT, Claude, DeepSeek, Gemini, Qwen, Mistral, Llama and Grok Company** each have an independent building, a unique exterior, automatic sliding doors, furnished reception/lobby, employee workspaces, model research room, synthetic servers, security displays and three interactive terminals. **56 named AI employees** have individual personalities, jobs, employer scopes, colleague relationships, model assignments, staggered breaks and persistent personal memories.

The user selected **offline AI simulation**: local goal/memory/policy agents run these businesses, with no live model calls or downloaded model weights. Companies process support cases, model-service requests and synthetic API transactions, research, manager assignments, colleague communications, meetings, maintenance, deployments and incident investigations. Company scope, tools and clearance control execution; deployments require healthy reviewed systems. Memories retain the latest 32 observations per identity and survive snapshot loading. Company workflows keep their own service state; they do not mutate AquaCore or unrelated traditional facilities.

**United States, China and France** are separate country islands, with **six additional cities**: San Francisco, Mountain View, Menlo Park, Memphis, Hangzhou and Paris, plus residential communities, office skylines and public services. They use fictional compressed geography. Press **F / Companies and Travel** for the directory, business controls, employee profiles and transport. Approach an employee or terminal and press **E**. Walk to a departure dock or air terminal and board a **ship, plane or helicopter** to reach another country; the researcher rides the vehicle until its arrival event. Pause and save/load also cover journeys in progress. Camera map previews leave the researcher in place.

See [company architecture, controls, limitations and location sources](docs/16_COMPANIES_AND_INTERNATIONAL_TRAVEL.md). The company configuration is `config/company_civilization.json`, copied into `game/data/`. The companies are invented exhibits associated with public provider locations; their buildings, employees and operations do not represent actual corporate internals.

## AquaCore process and incidents

**Milestone 3** adds live conventional treatment control, fictional power/telecom dependencies, hospital reserves, evidence-based incident phases and bounded recovery. AquaCore's walkable control room has an interactive visitor terminal and wall HMI. Press **H** for operations, staff responses, continuity exercises and replay. The dependency map shows the four directed service links in the same world.

Working backup keeps treatment available; failed backup allows the configured hospital reserve to run out before a measured service effect. Verified equipment repairs require Daniel's proposal and Sarah's independent on-duty approval. Advisory AI can be disabled while conventional control continues. Compare a baseline, working backup and failed backup in private snapshot copies, inspect the availability chart and export a replayable report. These are abstract synthetic availability rules. See [AquaCore controls, architecture and replay](docs/17_AQUACORE_PROCESS_AND_REPLAY.md).

## Backend and model gateway

**Milestone 4** adds a local FastAPI backend that owns the same deterministic world, plus a scoped mock model gateway and optional local Ollama inference. The client receives confirmed snapshots/events; disconnect leaves a read-only world. Offline play remains the default. See [setup, controls, API and validation limits](docs/19_BACKEND_AND_MODEL_GATEWAY.md).

**Milestone 5** adds the isolated WTP-AI-01 research lab. Press **B**, confirm the fixed fictional scope, and run the synthetic contractor note with verified approval enabled or disabled. Inspect proposals, decisions and actual private ticket effects; validate/replay, compare defenses and export a report. Session disposal and expiry preserve bounded evidence while leaving the live plant unchanged. See [lab controls and evidence](docs/21_ISOLATED_RESEARCH_LAB.md).

**Milestone 6** adds the World Builder. Press **G** to create organizations, facilities and AI staff on reserved plots, choose building type, assign core services separately from employee brains, configure provider/challenge references and export/import a portable fixture. Its conventional-bank example has AI customer-service staff and zero core AI model services. See [builder controls and evidence](docs/22_WORLD_BUILDER.md).

**Milestone 7** adds connected service exercises. Press **J** for fictional power/telecom disruptions, hospital reserves, city administration and authored businesses, directed causal overlays, scoped staff reviews, recovery and three-way private replay comparisons. Power, telecom and hospital staff have walkable continuity offices with distance-based presentation updates. See [connected-service controls, benchmarks and limits](docs/23_CONNECTED_SECTORS.md).

**Milestone 8** adds regional simulation and streaming across the twelve existing cities. Press **K** for country/city services, fictional aggregate power/telecom rehearsals, country-owned support teams, workforce availability, recovery and private replay comparison. Distant presentation updates suspend while authoritative simulation continues. RatRace reports its existing live process state. See [regional controls and measured evidence](docs/24_REGIONAL_SIMULATION_AND_STREAMING.md).

**Milestone 9** adds durable backend restart recovery, archived events across reset/restore and selected-city incremental WebSocket subscriptions. The backend's K panel uses a confirmed country projection while the walkable world keeps its full authoritative cache. See [restart, subscriptions and validation](docs/25_DURABLE_STATE_AND_REGIONAL_SUBSCRIPTIONS.md).

**Milestone 10** adds actual loading/unloading of static city-detail scene chunks, simple distant skylines, protected local interaction, journey prewarming and measured memory/reload behavior. **K → Load nearby city detail** controls it independently of moving-presentation suspension. See [city geometry streaming and evidence](docs/26_CITY_GEOMETRY_LOADING_AND_UNLOADING.md).

**Milestone 11** adds optional country worker processes, atomic scheduled ticks, verified service samples and bounded process recovery. **K** shows confirmed worker status. Start with `bash scripts/launch.sh backend-workers`; see [worker coordination, evidence and limits](docs/27_DISTRIBUTED_REGION_WORKERS.md).

**Milestone 12** adds twenty-four named individuals across the existing cities, autonomous daily goals and needs, bounded personal memories, scoped colleague messages and reactions to confirmed local services. Open **K → People** or approach a named individual and press **E**. Version 9 snapshots preserve personal history and migrate older saves. See [individual population controls and evidence](docs/28_INDIVIDUAL_POPULATION.md).

**Milestone 13** adds a fixed capacity-pressure exercise with partial supply, gradual recovery, a finite care buffer and office work queues. Select **K → Capacity pressure and backlog recovery** to inspect measured history and compare support variants. Recovery includes refilling stock and clearing queues. See [capacity controls, model and evidence](docs/29_ABSTRACT_CAPACITY_AND_RECOVERY.md).

**Milestone 14** adds distinct local researcher credentials, viewer/operator roles, shared confirmed world observation, identity-scoped retries and durable command provenance. Open **Menu → Team multiplayer / researchers**. See [shared-session launch and evidence](docs/30_SHARED_RESEARCHERS_AND_ROLES.md).

**Milestone 15** adds local team multiplayer with up to eight named avatars, actual online presence, independent movement/cameras, teammate location and reconnect cleanup. Open **Menu → Team multiplayer / researchers**. See [team launch, controls and limits](docs/31_TEAM_MULTIPLAYER_AND_AVATARS.md).

Run `bash scripts/launch.sh backend` in one terminal and `bash scripts/launch.sh remote` in another. The current environment’s backend dependencies are installed; fresh environments use `bash scripts/backend.sh setup`. The managed environment blocks live TCP validation, so retained evidence covers in-process protocol and headless client checks.

To run the backend in Docker and connect the host game, use `bash scripts/launch.sh docker`. It prepares a local session token, waits for readiness, verifies the connection and opens the game. See [Docker setup and current daemon-access limit](docs/20_DOCKER_CONNECTION.md).

## Open and play

From this folder, run:

```bash
bash scripts/launch.sh         # play RatRace
bash scripts/launch.sh docker  # start Docker backend, verify connection and open game
bash scripts/launch.sh backend # local backend authority, mock gateway by default
bash scripts/launch.sh backend-workers # backend with four country worker processes
bash scripts/launch.sh preview-region-workers # recorded read-only worker recovery view
bash scripts/launch.sh preview-population # interactive offline individual behavior demo
bash scripts/launch.sh test-population # individual decisions, memories and replay
bash scripts/launch.sh test-population-scenes # existing bodies, personal UI and backend confirmation
bash scripts/launch.sh preview-capacity # paused offline capacity and recovery demo
bash scripts/launch.sh test-capacity # stock/queue balances, authority and replay
bash scripts/launch.sh test-capacity-scenes # history chart and confirmed backend projections
bash scripts/launch.sh test-acceptance-reports # bounded acceptance parser and Python comparison parity
bash scripts/launch.sh test-acceptance-report-scenes # actual file import, atomic failure and session isolation
bash scripts/launch.sh preview-acceptance-reports # recorded ASGI, failed and corrupt report review
bash scripts/launch.sh test-team-reports # portable report integrity and viewer permissions
bash scripts/launch.sh test-team-report-scenes # export, file round trip and offline isolation
bash scripts/launch.sh preview-team-reports # recorded portable team report
bash scripts/launch.sh test-coordination # ownership, evidence and cache ordering
bash scripts/launch.sh test-coordination-scenes # real objective controls
bash scripts/launch.sh preview-coordination # recorded shared recovery objective
bash scripts/launch.sh preview-lan # recorded LAN configuration/team preview
bash scripts/launch.sh test-lan # private endpoints, trusted TLS and read-only reconnects
bash scripts/launch.sh shared-setup # prepare private local researcher credentials
bash scripts/launch.sh backend-shared # one authority with researcher roles
bash scripts/launch.sh remote-shared researcher-lee # operator client
bash scripts/launch.sh remote-shared researcher-sam # viewer client
bash scripts/launch.sh preview-researchers # read-only recording of two-client verification
bash scripts/launch.sh test-researchers # confirmed roles, cache and command boundaries
bash scripts/launch.sh test-researcher-scenes # roster, provenance and viewer controls
bash scripts/launch.sh remote-shared researcher-morgan # second operator / independent avatar
bash scripts/launch.sh test-team # presence boundaries, ordering and disconnects
bash scripts/launch.sh test-team-scenes # separate avatars, teammate location and travel ownership
bash scripts/launch.sh preview-team # native rendering of recorded two-player co-op
bash scripts/launch.sh remote  # connect game to local backend
bash scripts/launch.sh test-backend # backend/protocol/provider checks
bash scripts/launch.sh test-remote # server packet, cache and authority checks
bash scripts/launch.sh test-backend-scenes # delayed confirmations in the full scene
bash scripts/launch.sh editor  # open the project in Godot
bash scripts/launch.sh review  # automated screenshots and short FPS samples
bash scripts/launch.sh review-cctv  # camera closeups and active region sample
bash scripts/launch.sh review-automation  # robots, equipment, assembly bays and region
bash scripts/launch.sh review-development  # stadium, towers and Brookfield construction
bash scripts/launch.sh review-design  # architecture, people, OT detail and final region
bash scripts/launch.sh review-society  # tickets, staff responses, denials and routines
bash scripts/launch.sh review-companies  # company buildings, labs, employees and travel
bash scripts/launch.sh test-companies  # deterministic business and policy checks
bash scripts/launch.sh test-company-scenes  # physical company access and transport
bash scripts/launch.sh test-aquacore  # deterministic process, policy and replay checks
bash scripts/launch.sh test-aquacore-scenes  # shared HMIs, dependency map and saved incidents
bash scripts/launch.sh review-aquacore  # actual control-room, incident and comparison captures
bash scripts/launch.sh test-sectors    # deterministic service scope, incidents and replay
bash scripts/launch.sh test-sector-scenes # offices, streaming, UI and confirmed backend state
bash scripts/launch.sh benchmark-sectors # headless comparison timing and memory evidence
bash scripts/launch.sh review-sectors # graphical incident/map/comparison capture attempt
bash scripts/launch.sh test-regions   # regional authority, resources and replay
bash scripts/launch.sh test-region-scenes # country UI, streaming and confirmed remote state
bash scripts/launch.sh test-region-stream # read-only incremental regional cache
bash scripts/launch.sh test-region-stream-scenes # selected-country stream in the K panel
bash scripts/launch.sh test-city-streaming # geometry/resource release, reload, interaction and travel
bash scripts/launch.sh benchmark-city-streaming # residency memory and repeated reloads
bash scripts/launch.sh review-city-streaming # actual graphical residency/performance captures
bash scripts/launch.sh benchmark-regions # bounded concurrent simulation timings
bash scripts/launch.sh review-regions # real graphical performance samples and captures
```

The launcher detects `godot`, `godot4`, or `~/.local/bin/godot` and works from any working directory. On the current workstation, the `RatRace.desktop` file also points to the launcher. A file manager may ask you to allow launching that shortcut. If the folder moves, use the shell launcher.

In Godot, press **F5** to run the project. To see source updates, stop the running game and press **F5** again; accept a changed-file reload prompt if one appears. When running from a terminal, use **Ctrl+C** to stop it and run the launcher again.

Controls:

| Key | Action |
|---|---|
| WASD / arrows | Walk; pan in overhead view |
| Mouse | Look around in immersive view |
| Shift | Sprint |
| E | Inspect an entrance or talk to a nearby resident |
| Tab | Switch between immersive and overhead views |
| Left click | Select a building (reticle in immersive view) |
| Q | Select next building with the keyboard |
| Wheel / + / − | Zoom in overhead view |
| I / L | Toggle inspector / expand timeline |
| C / N | Open community activities / advance to the next daily transition |
| F | Company businesses, employees, model profiles and international travel |
| H | AquaCore operations, incidents, maintenance and comparison/replay |
| B | Scoped research lab, defenses, finding validation and report export |
| G | World Builder: facilities, organizations, staff and portable configurations |
| J | Connected services: curated exercises, incidents, dependency map and comparison |
| K | Regional operations: countries, cities, continuity support, streaming and comparison |
| P / R | Pause simulation / reset to seed |
| F5 / F9 | Save / load a snapshot while the game window is focused |
| Esc | Menu / close conversation / release pointer |

The first-visit checklist guides building inspection, a resident conversation, and an overhead visit. Approach Daniel or another labeled core resident and press E. Conversation choices create synthetic events and review workflows in the same world shown by both cameras. Saves go to Godot's `user://district_zero.json` location.

Press **Tab**, then use **Coastal region overview** to see the whole map. The city dropdown focuses any of the six cities; **Pinehaven / Countryside** focuses the town and villages. Zoom with the mouse wheel or +/−, and pan with WASD. Walk across the raised bridges to reach other cities, or follow the northern road to the countryside and Northgate. Click a regional building or approach its sign and press **E** to inspect it. Regional personnel can also be inspected. Falling into the water returns the researcher to the last solid ground.

## Resident routines and service tickets

**Twelve configured residents** follow deterministic work, break, commuting and off-duty routines. Eleven have bodies in the research district: Sarah, Daniel, Ama, Maya, Abena, Michael, Owen, Jamal, Kwesi, Alex and Esi. Lina retains an activity record in the community panel. The other regional people continue their visual shopping, construction, work and patrol routes.

Press **C** or click **Community** to see resident activities, tickets and the latest denied request. Its **Clock 1x / Clock 4x** buttons change the clock rate; at 1x, one real second advances one simulated minute. **N / Next routine** processes every intermediate minute up to the next resident transition, including pending staff responses. Residents then walk to their activity stops. Jamal's later schedule means the first transition is his commute at 09:45; staff break begins at 12:30. Pause stops automatic time and movement; the Next routine button still permits a deliberate time advance.

Approach **Daniel near AquaCore**, press **E**, and choose **Report a service concern / request a review ticket**. His `ticket.propose` permission creates an **OPEN** synthetic ticket with a conversation source. Sarah and Ama receive notifications through their work relationships. When on duty and available, Sarah acknowledges it for verification and Ama responds; both briefly enter **responding to event** before returning to work. The dialogue's ticket status updates, and **C** shows the reviewer and source event IDs. Resume the simulation if it is paused to receive the response.

Choose **Request a restricted equipment change** to see a denial with a recorded policy reason. A resident without ticket permission also refuses ticket creation. Reports and acknowledgements leave all facility process variables unchanged; a reported concern remains unverified. Role permissions determine the result, independently of social trust and building model services.

New snapshots preserve the clock rate, routines, role-scoped recent observations, open conversations, tickets and pending responses. Loading an open conversation resumes its panel and original source instead of adding a duplicate event. Older snapshots retain their existing trace and resume routines from their saved clock. Reset clears tickets and staff responses as well as the event timeline.

## Industrial sectors

The dedicated OT / ICS sites cover 20 sectors: energy, water, wastewater, telecommunications, manufacturing, food processing, healthcare, pharmaceuticals, oil and gas, mining, ports and logistics, rail and transit, aviation, agriculture, waste and recycling, data centres, district heating, building automation, road transport, and automotive manufacturing. Facilities have appropriate exteriors, control cabinets and local technicians, with visible inspection robots and AI equipment. They are fictional inspection sites; process emulation and industrial protocols remain future work.

## Verify the prototype

```bash
python3 scripts/validate_config.py
godot --headless --path game --editor --import --quit
godot --headless --path game --quit-after 120
bash scripts/launch.sh test
python3 scripts/validate_society.py  # validates traces exported by tests/review
bash scripts/launch.sh test-aquacore
bash scripts/launch.sh test-aquacore-scenes
python3 scripts/validate_aquacore.py
```

Schema validation requires Python `jsonschema`. The integration suite currently runs **328 checks**, covering scene loading, collision, camera switching, conversations, permissions, snapshots, regional selection, services in all ten communities, road support under bus routes, shipping clearances, moving traffic, personnel activities, CCTV coverage and selection, carriage camera movement, robot/equipment coverage, walkable lobbies and factory halls, robot joint and conveyor movement, stadium access and practice, construction work and destinations, imported human colors and joints, walking animation, pause/conversation poses and reset. Society checks additionally cover schedules, authorized tickets and denials, bounded observations and response chains, work-scoped notifications, tampered snapshot rejection, deterministic replay, active conversation restoration and the C/N controls. Interior acceptance additionally checks open doors, floors, full capsule clearance, actual entry and exit, desk and mall activities, routine departures, indoor save/load and scoped cutaways. Tests preserve any pre-existing local save.

The AquaCore suite adds **60 process/policy/replay checks** and **20 scene checks** for the live terminal, shared HMIs, directed dependency map, pause, saved incidents and exported reports. Its baseline, working-backup and failed-backup traces are validated independently by `scripts/validate_aquacore.py`. Company suites retain their **159 business checks** and **49 physical access/travel checks**. All **616 automated checks** passed for this milestone. Six final active graphical samples measured **56.8–60.0 FPS** at 1280×800 on the Intel adapter; these are brief two-second measurements. Full logs and comparison evidence are in [AquaCore acceptance artifacts](artifacts/aquacore/README.md).

`game/data/*.json` are version-controlled copies of `config/*.json`. After editing a configuration, copy the corresponding file into `game/data/` and run validation. Both sets must match. The authoritative seed loads six facility records and twelve residents; the research district renders the three original buildings, three provider/consumer monitors with staffed continuity offices, and eleven residents. Regional sites, tower interiors and crowd members have separate read-only presentation records; inspecting them does not submit an operational action to the world service.

If the engine reports **X11 Display is not available** or cannot connect to Wayland, run the graphical launcher in a terminal on the desktop session. A headless run checks behavior but cannot measure rendered FPS. Graphical runs and actual screenshots are now available through the Godot connector.

Known limits: simplified prototype geometry, offline rule-based residents and company agents, and scripted regional crowds. Local buses, trains and cars remain visual routes; international ships, planes and helicopters support boarding and automatic charter journeys, with no manual piloting. Core schedules use same-day shifts, a thirty-minute break and fifteen-minute commute windows; bodies use local walking routes rather than a complete home-to-office transport simulation. Social tickets coordinate review and acknowledgement. AquaCore now has measured process incidents, dependencies and separately approved synthetic maintenance. Ground floors have reusable office, mall and home layouts; upper floors and elevators are not modeled. Some scenery warehouses and construction shells remain closed. Vehicle assembly halls and the stadium concourse are also walkable. Shopping and desk work are animated demonstrations, without inventory, payments or production accounting. Construction stages stay fixed, workers demonstrate activities, and machinery follows repeatable work cycles; building completion and construction economics are not simulated. Stadium practice is scripted rather than a competitive match. Robots use scripted movement. Regional equipment displays are mocked; AquaCore has live HMIs. Conveyors demonstrate assembly without production accounting, AI inference or operational control. Fire engines perform local service routes; there is no fire propagation or emergency dispatch system. Regional ICS, military and government sites provide inspection, not operational emulation. Version 10 snapshots retain independent researcher bookings, individual population behavior and regional exercises, support budgets and country/city projections alongside connected service graphs, incidents and scoped response audit alongside authored facilities, staff, research sessions and evidence as well as AquaCore process incidents, provider recovery deadlines, hospital reserves, advisory settings, pending staff notifications and maintenance approvals, alongside researcher/core/company poses, memories, workflows, conversations and travel. Earlier snapshots initialize the added companies from their seed. Regional indoor visitors, local visual transport, robots, construction machines and assembly routes restart on load. Milestone 9 adds durable backend checkpoints/event archives and selected-city incremental subscriptions. Milestone 10 unloads static city rendering while retaining collisions and moving actors. Distributed workers and deeper actor/collider instantiation remain further scaling; offline simulation remains the default.

### Latest implementation and validation

- Reusable city towers and batched facade geometry replace the small skyline. NovaMind and City Office now have taller silhouettes; AquaCore retains an industrial exterior.
- `CoastalRegion.tscn`, `Countryside.tscn`, `RegionalActivities.tscn` and `CommunityServices.tscn` compose the region. Separate scripts handle buildings, read-only inspection records, personnel and transport routes. `OTSectors.tscn` adds industrial campuses and field control equipment across 19 sectors.
- `SurveillanceNetwork.tscn` batches the static camera bodies, lenses, brackets and street poles into four mesh submissions. Carriage cameras have local meshes that follow their train. Camera inspection uses the same read-only regional catalog.
- `AutomotivePlants.tscn` adds two open assembly halls and industrial access roads. `AutomationSystems.tscn` places reusable robots and equipment in plants, OT campuses and selected building interiors. Nearby hardware, personnel and assembly car detail uses visibility ranges to reduce distant rendering work. Robots and conveyors follow the simulation pause and world reset.
- `RegionalDevelopments.tscn` composes Harbor Arena, two tower projects, Brookfield, machinery and construction crews. New physical land and roads support the landmarks; community services and surveillance also cover Brookfield. Machinery has stable inspection IDs and moving joints, and follows simulation pause and reset.
- `HumanAvatar.tscn` uses original `.glb` assets generated by `scripts/asset_pipeline/build_people.py`. Articulated limbs, six clothing styles, carrying poses and a distant mesh are shared by residents, regional people and the researcher. `assets/models/people/manifest.json` records asset provenance.
- `urban_materials.gd` shares concrete, masonry, glass, metal, road and ground materials. `industrial_details.gd` adds local cabinets and sector-specific mechanical details. `WorldVisualBatcher.tscn` consolidates static geometry into geographic cells using vertex colors, retaining original colliders, IDs and live selection highlights. Interior furniture and upper floors use separate visibility scopes so cutaways preserve collision and inspection. The interior-only milestone merged **12,747 static meshes into 832 batches**. Company geometry uses the same renderer and scoped batching; distant validated ground-floor routes advance without collider queries, while nearby employees use normal physical movement. Headless acceptance exercises full collision movement.
- `walkable_interior.gd` creates open doors, physical walls and floors, desks, computers, shop counters, shelves, cafe seating and home furniture. `interior_activities.gd` assigns workplaces and repeatable visits to existing people and adds building staff. The shared human models animate typing, browsing, serving and seated breaks. Selecting a building overhead lifts its roof; pause and reset cover indoor activities.
- `interior_test.gd` checks every doorway and full human capsule clearance along activity paths, walks the researcher into and out of representative building types, observes real indoor work and shopping, and verifies saved indoor positions and routine exits.
- `resident_society.gd` is owned by `LocalWorldAdapter` and updates its authoritative resident records. Schedules, conversations, permission decisions, tickets, notifications and responses produce typed causal events. Recent observations are limited to eight per resident, tickets to 32 and pending work to 64 notifications. A response does not propagate another unbounded social request.
- `CommunityPanel.tscn` adds activities, clock controls, ticket review status and denial explanations. `ResidentView` consumes committed states to select local work, commute and rest routes. Michael, Owen and Jamal add embodied engineer, support and civilian roles. The existing traditional building classifications and facility process records remain intact.
- `society_test.gd` exercises the deterministic workflow and UI; `service_ticket.schema.json` and `validate_society.py` validate actual exported tickets and event provenance. Test traces are saved to `artifacts/society/trace.json`; graphical demonstrations also export `graphical_trace.json`.
- `city_layout.gd` shares geographic bounds with camera panning and snapshot restoration. Road approaches have physical slopes and guardrails; the northern rail branch is offset from the road bridge.
- **Milestone 2: 272 integration checks passed with zero failures**. Configuration/schema/copy validation and exported society trace validation passed. The headless main scene launched successfully. Editor import completed with sandbox socket-listener errors; no script or resource parsing errors were reported. The society integration output is retained in `artifacts/society/integration.log`.
- `bash scripts/launch.sh review` captures representative graphical views and writes PNG files plus `performance.json` under `artifacts/city/`. Its input is temporarily locked so each sample retains the intended viewpoint. It exits after capture; use the regular launcher to play afterward.
- `review-cctv`, `review-automation` and `review-development` write their own performance JSON files and closeup PNGs in the same folder. The shared `region_active.png` comes from the last review that captures that viewpoint. Earlier reports predate the latest design and construction changes.
- `review-design` writes nine `design_*.png` views and `performance_design.json`, including architecture, human models, local control cabinets, AquaCore, car assembly, stadium, construction and the full region. Each FPS sample lasts about two seconds at 1280×800 on the Intel adapter. The human portrait is paused; other views run the simulation. These are brief samples rather than sustained gameplay profiling.
- The final design review measured **59.7–60.2 FPS**, including **60.0 FPS** in the active whole-region view. The initial construction review measured 15.2 FPS in its active whole-region view before static consolidation. The final graphical material check also passed: original and batched rendered colors matched. The integration output is retained in `artifacts/city/integration_design.log`.
- `game/tests/MaterialColorReview.tscn` graphically compares rendered uniform and batched material colors and writes `material_colors.json`. It checks that combining static geometry preserves the original palette on the active renderer.
- Window panes, road markings, forest trees and grid wires use [Godot MultiMesh instancing](https://docs.godotengine.org/en/stable/classes/class_multimesh.html). Facade detail uses [visibility ranges](https://docs.godotengine.org/en/stable/tutorials/3d/visibility_ranges.html) to reduce distant rendering work.
- Static consolidation uses [SurfaceTool](https://docs.godotengine.org/en/stable/classes/class_surfacetool.html); seamless surface variation uses [NoiseTexture2D](https://docs.godotengine.org/en/stable/classes/class_noisetexture2d.html). See `docs/09_ASSETS_AND_PERFORMANCE.md` for the reproducible human asset workflow.
- `review-society` captures ticket acknowledgement, a denied request, the community panel, break activity, overhead inspection and the full region. Its final short samples at 1280×800 measured **60.0–60.1 FPS** on the Intel adapter; the overhead and region samples run the simulation, while the dialogue and activity closeups are paused for review. These remain short measurements rather than sustained profiling.

- **314 integration checks passed with zero failures** for the interior update. The final headless main-scene smoke run exited successfully; configuration and society trace validation passed. Logs are retained under `artifacts/interiors/`. The additional `InteriorActivityAudit.tscn` run observed **all 214 assigned regional people reaching an indoor activity stop**, with no stalled actors, over 48 seconds of accelerated game time using the normal physics step size. Its per-person report is `artifacts/interiors/activity_audit.json`.
- `bash scripts/launch.sh review-interiors` captures nine entry, indoor activity, tower/mall cutaway and active-region views, writing PNG files and `performance_interiors.json` under `artifacts/city/`. The final short samples measured **46.0–60.1 FPS**, including **50.9 FPS** for the active whole-region view, at 1280×800 on the Intel adapter. These are brief measurements, not sustained profiling.

## Company acceptance

`bash scripts/launch.sh test` passed **328 checks**; `test-companies` passed **159 checks**; `test-company-scenes` passed **49 checks**, each with zero failures. Configuration/copy/schema checks and the exported company trace validate independently. The company scene checks demonstrate all eight doorways, all 56 employee bodies reaching work areas, in-world terminal/dialogue controls, paused-door access, restored conversations/desk poses and boarding, ride, pause, snapshot resumption and arrival for all three transport modes. Records are retained under `artifacts/companies/`.

`review-companies` captures 17 actual graphical views: eight independent exteriors, lobby, research/server rooms, business incidents, employee profiles, cutaway, country overview, travel controls and a helicopter journey. It writes `performance_companies.json` under `artifacts/city/`. The final active samples at 1280×800 measured **49.7–60.1 FPS**, including **52.1 FPS** in the full-country overview and **49.7 FPS** with travel controls visible. Distant ground-floor projections avoid collider queries; the physical scene tests exercise every employee route headlessly. These are brief two-second samples, not sustained gameplay profiling.

## Development sequence

1. Read `AGENTS.md` (standing instructions), `CODEX_START_HERE.md` (first implementation request), and `docs/01_PRODUCT_REQUIREMENTS.md`.
2. Build **Milestone 0–1 only** before moving to later phases: a runnable Godot project and a walkable block with camera-mode switching, interactable buildings, simple AI resident placeholders, and a small world-control UI.
3. Use the JSON seed data in `config/`, the contracts in `schemas/`, and the staged task prompts in `docs/12_CODEX_MILESTONE_PROMPTS.md`.
4. Commit after each passing milestone. Tests and acceptance criteria are in `docs/10_TESTING_AND_ACCEPTANCE.md`.

## What the world is

A **living 3D simulated community** containing:
- Traditional companies and services, some with exploitable **sandboxed/seeded application bugs**;
- Critical-infrastructure facilities (water, electricity, telecom, hospital, oil/gas later) with **simulated** IT/OT/ICS;
- **Selected** AI-model companies or hybrid facilities, but **not every building is an AI model**;
- AI-powered residents who work, walk, converse, remember, make decisions, and can be researched within explicit permissions;
- Human researchers who can walk in the world **and** switch to an overhead control-center view;
- Causal events arising from conversations, business activities, cyber experiments, infrastructure dependencies, and recovery;
- A research-lab layer for isolated vulnerability testing and reproducible evidence.

## Non-negotiable product rules

1. **Hybrid world, selective AI:** traditional entities, AI-native organizations, and hybrid organizations coexist.
2. **AI residents are separate from building technology:** a traditional company may employ AI residents without running an AI model as its central infrastructure.
3. **Two interfaces, one state:** walkable 3D mode and overhead world view show the same authoritative state.
4. **Talk/actions may change the world:** conversation → knowledge/decision → permitted workflow → verified event → possible incident; not every conversation creates a security incident.
5. **Consequences follow validated dependencies:** language-model claims are not simulation facts.
6. **All research environments are isolated:** synthetic identities and process data; no unsolicited or live ICS/OT access.
7. **Discoveries require verification:** simulated planted bug ≠ real-world zero-day; label findings accurately.

## Document map

- `docs/00_LOCAL_SETUP.md` — install/check Godot and validate input contracts on Debian.
- `AGENTS.md` — mandatory coding-agent instructions.
- `CODEX_START_HERE.md` — the first task to paste into Codex.
- `docs/01_PRODUCT_REQUIREMENTS.md` — scope, personas, journeys, acceptance.
- `docs/02_GODOT_ARCHITECTURE.md` — scenes, scripts, autoloads, service boundaries.
- `docs/03_WORLD_AND_CAUSALITY.md` — authoritative simulation, relationships, events, propagation.
- `docs/04_AI_RESIDENTS_AND_MODELS.md` — simulated lives, model registry, permissions, memory.
- `docs/05_WATER_PLANT_SPEC.md` — the first hybrid critical-infrastructure building.
- `docs/06_RESEARCH_LAB_AND_INCIDENTS.md` — research sessions, vulnerabilities, incident outcomes.
- `docs/07_UX_AND_CONTROLS.md` — immersive and overhead UX.
- `docs/08_API_AND_DATA_CONTRACTS.md` — current/future local/remote interfaces.
- `docs/09_ASSETS_AND_PERFORMANCE.md` — visuals, Blender pipeline, integrated GPU budget.
- `docs/10_TESTING_AND_ACCEPTANCE.md` — measurable gates and test scenarios.
- `docs/11_ROADMAP_AND_BACKLOG.md` — sequencing, milestones, exit criteria.
- `docs/12_CODEX_MILESTONE_PROMPTS.md` — prompts to assign one milestone at a time.
- `docs/13_SECURITY_BOUNDARIES.md` — sandbox and model/data boundaries.
- `docs/14_DECISIONS_AND_OPEN_QUESTIONS.md` — design decisions and deferred choices.
- `docs/15_SOURCES.md` — primary technical references.
- `docs/16_COMPANIES_AND_INTERNATIONAL_TRAVEL.md` — independent companies and country travel.
- `docs/17_AQUACORE_PROCESS_AND_REPLAY.md` — live facility process, incidents, comparison and replay.
- `docs/21_ISOLATED_RESEARCH_LAB.md` — WTP-AI-01 sessions, containment, validation and reports.
- `docs/22_WORLD_BUILDER.md` — schema-checked authoring, conventional-bank example and import/export.
- `docs/29_ABSTRACT_CAPACITY_AND_RECOVERY.md` — fixed service-unit model, buffers, queues, recovery and evidence.
- `docs/30_SHARED_RESEARCHERS_AND_ROLES.md` — local credentials, viewer/operator permissions and shared command provenance.
- `docs/31_TEAM_MULTIPLAYER_AND_AVATARS.md` — online team presence, independently controlled avatars and teammate location.
- `schemas/` — JSON schema contracts, validated examples in `config/`.
- `examples/` — representative events and session data.

## Stack

- **Godot** 4.7.2 stable, **typed GDScript**, 3D Compatibility renderer; no C#/.NET dependency at first.
- **Blender** for assets; prefer glTF 2.0 `.glb` models.
- **Phase 1 simulation:** Godot in-process deterministic simulation adapter, mock AI and offline play.
- **Later simulation:** Python 3 + FastAPI + WebSockets + PostgreSQL; authority migrates to the backend behind the same world-service contract.
- **Model inference:** backend-only model gateway, with mock implementation first; cloud or local providers only after explicit setup.
- **Lab runtime:** the M5 pure-data fictional target runs through the active world authority; isolated app containers/VMs remain future work.

## Local project organization Codex should create

The generated Godot project goes under `game/`, Python backend under `server/`. Documentation stays at repository root.

## Suggested Codex launch

```bash
cd /path/to/ai_security_civilization_godot_codex
codex
```

Then paste the instructions from `CODEX_START_HERE.md`. Codex should detect the installed Godot binary and report what verification actually ran.

## Practical limits

On the specified ThinkPad, target one stylized city block with 3–6 buildings and 6–12 visible NPCs in the first scene. Later target 5–10 buildings and 10–20 nearby NPCs, with distant residents represented only in the simulation. Keep textures and geometry modest, disable heavy global illumination, and prefer no network/API dependency during the first playable slice.
