# 08 — API, Protocol and Data Contracts

## Design for two implementations
**LocalWorldAdapter** (M0–M6): offline Godot GDScript adapter; uses seed files, local events and in-process simulation. **RemoteWorldAdapter** (Milestone 4): Godot client queries Python backend via `HTTPRequest` and `WebSocketPeer`. Both expose the same domain operations to Godot scenes.

## Ownership rules
- `WorldService` is the only entry point into the active adapter.
- When remote is enabled, backend owns world state and simulation time; Godot does not re-evaluate incident causes.
- `EventBus` reports accepted state/event changes and connects UI. It is not a second state owner.
- Agent/model credentials stay only in server configuration, never in Godot downloads.
- All requests include IDs, schema versions and auth scope when remote.

## API design

Milestone 4 implements the local world, entity, action, event, control, snapshot, conversation and model endpoints. Its concrete WS envelopes, authority/generation headers and limits are documented in [backend implementation](19_BACKEND_AND_MODEL_GATEWAY.md). Milestone 5 adds fixed-scope research forks, sessions, runs, validation, comparison, disposal and reports; see [research protocol](21_ISOLATED_RESEARCH_LAB.md). Milestone 6 adds builder catalog, fixture export and authoritative fixture import; see [builder protocol](22_WORLD_BUILDER.md).

## HTTP API overview
| Method | Path | Purpose |
|---|---|---|
| GET | `/health` | readiness/version |
| GET | `/v1/worlds` | worlds visible to user |
| GET | `/v1/worlds/{id}/snapshot` | full authorized world snapshot |
| GET | `/v1/worlds/{id}/entities?type=` | filtered entities |
| GET | `/v1/worlds/{id}/entities/{entity_id}` | selected entity |
| POST | `/v1/worlds/{id}/actions` | submit requested action (not direct state update) |
| GET | `/v1/worlds/{id}/events?after=` | paginated event log |
| POST | `/v1/worlds/{id}/snapshots` | create user-controlled snapshot |
| POST | `/v1/worlds/{id}/forks` | isolated branch for research |
| POST | `/v1/research/sessions` | provision approved test |
| GET | `/v1/research/sessions/{id}` | experiment status and evidence refs |
| POST | `/v1/conversations/{resident_id}/messages` | conversation with agent; allowed actions enforced |
| GET | `/v1/models` | allowed model registry metadata |

Use a WebSocket channel such as `/v1/worlds/{id}/stream` for committed `event` envelopes, `world.clock`, `entity.patch`, `heartbeat`, `resync_required`. Client polls socket regularly with `WebSocketPeer.poll()`; reconnect with exponential backoff and fetch fresh snapshot after a cursor gap.

## Example action envelope
```json
{
  "schema_version": "1.0",
  "action_id": "act-0001",
  "world_id": "district-zero",
  "actor_id": "human-local",
  "target_id": "r-daniel",
  "action_type": "conversation.start",
  "experiment_id": null,
  "expected_revision": 0,
  "payload": {"topic": "maintenance concern"}
}
```

## Example action result
```json
{
  "action_id": "act-0001",
  "status": "accepted",
  "reason_code": "authorized_social_interaction",
  "committed_event_ids": ["evt-0001"],
  "world_revision": 1
}
```

Rejected examples return `status: rejected`, a stable `reason_code`, **no unauthorized change to protected entity state**, and optionally a denial audit event. Do not assume a requested tool invocation has succeeded until the execution layer confirms it.

## Serialization format
Use UTF-8 JSON for configs and API, glTF/GLB for 3D assets, versioned JSONL for event exports. Do not serialize model API keys, long-form personal data, or binary experiment evidence inside general world state.

## Schema rules
- Stable ID strings unique within world (prefix convention recommended).
- All typed events have `schema_version`; incompatible clients stop mutation and request upgrade.
- `revision` counters support optimistic concurrency where useful.
- `caused_by_event_ids` allows event causality graph.
- Idempotency on `action_id` for all actions.
- Server authenticates its local session boundary and authorizes every mutation. Milestone 14 adds distinct local researcher credentials and fixed viewer/operator roles.

## Referenced schemas / fixtures
- `schemas/facility.schema.json`
- `schemas/resident.schema.json`
- `schemas/event.schema.json`
- `schemas/world.schema.json`
- `config/world_seed.json`
- `config/facility_aquacore.json`
- `config/model_registry.json`
- `config/scenario_catalog.json`
- `examples/example_events.jsonl`

## Version migration
If schema changes, add converter and acceptance fixtures. Never silently treat unknown facility types as `ai_native` or silently grant resident permissions.

## Country worker execution metadata

Milestone 11 adds authenticated, read-only `GET /v1/workers/status` with authority/generation/revision, current execution mode, country readiness/job/restart counts and tick counters. Regional baseline/delta packets may include the bounded display string `execution`; older clients can ignore it. Domain snapshot version 8 and public action schemas remain unchanged. The private worker protocol carries only fixed country-scoped sample inputs, a configuration digest, unique stage identity and frame. It cannot accept public action envelopes. See [worker coordination](27_DISTRIBUTED_REGION_WORKERS.md).

## Individual population

Milestone 12 adds read-only `GET /v1/population?region_id=...` and entity type `population`. `population.talk` uses the existing action envelope, a configured individual ID and a closed payload containing one fixed `topic`: `greeting`, `work`, `break` or `check_in`. Personal actions remain outside provider inference and operational tools. Snapshot version 9 adds replay-validated `world.population_state`; version 8 checkpoints migrate transactionally without a new archive epoch. See [individual behavior and migration](28_INDIVIDUAL_POPULATION.md).

## Abstract regional capacity

Milestone 13 adds `REGION-CAPACITY-01` to the closed regional scenario catalog for `regional.start` and private comparison. The existing fixed `scenario_id`/`defense_enabled` fields apply; arbitrary process coefficients are rejected. `GET /v1/regions/{region_id}`, full regional HTTP detail and selected-city WebSocket rows may include `process`: fixed model identity, illustrative units, stock/work totals, two bounded queues and at most 25 minute samples. Compact HTTP summaries omit these details. No new public mutation endpoint is introduced. Snapshot version 9 is retained; capacity projections derive from validated runs whose root events record the fixed model and digest. See [model and authority rules](29_ABSTRACT_CAPACITY_AND_RECOVERY.md).

## Shared researcher sessions

Milestone 14 adds `GET /v1/session`, `GET /v1/researchers` and paged `GET /v1/researchers/audit?after=0&limit=100`. Shared credentials map to a fixed viewer/operator identity before parsing mutations. Viewers may read, export snapshots and calculate read-only regional/sector comparisons. World actions, conversations, research changes, builder changes and controls require an operator. Shared HTTP control/reset/restore requests also require `X-Request-Id`; WebSocket commands retain their existing request ID. Authority/generation fencing still applies.

Wire action `actor_id` remains the kernel's `human-local` execution actor. The backend binds authenticated researcher ownership through a namespaced internal action ID and an atomic durable receipt. External action/result IDs are preserved for the caller; domain snapshot version 9 remains unchanged. Snapshot packets add a public per-client `session` and shared `collaboration` containing up to eight configured identities and twelve recent receipts with bounded event references. No credentials are serialized. See [shared sessions, provenance and scope](30_SHARED_RESEARCHERS_AND_ROLES.md).

## Team presence and avatars

Milestone 15 adds authenticated shared-only `/v1/team/stream`. Full `team_state` baselines carry one team, per-client identity/session fencing, ordered membership and at most eight public player poses. `pose` messages contain only current authority/generation/session, a strictly increasing sequence, finite bounded position/yaw, camera mode and movement flag. The backend binds the sender's identity and accepts viewer poses independently from operator-only domain commands. Presence has bounded rate/queues, replacement/expiry cleanup and no domain checkpoint/event mutation. Snapshot version 9 is unchanged. See [protocol limits and avatar presentation](31_TEAM_MULTIPLAYER_AND_AVATARS.md).

## LAN transport

Milestone 16 retains the existing world/regional/team protocols over explicitly configured private WSS, protected by the same individual identities. Authenticated `GET /v1/network/status` reports sanitized deployment/transport/endpoint, PEM certificate SHA256 and peer networks. No new domain mutation or save version is introduced. The native LAN entrypoint requires TLS, literal private IPv4, exact Host/Origin and actual peer allowlists with proxy headers disabled. See [LAN hosting](32_AUTHENTICATED_LAN_HOSTING.md).

## Shared team objectives

Milestone 17 adds authenticated `GET /v1/team/objectives` and operator `POST /v1/team/objectives`, plus the world WebSocket command kind `coordination`. Closed create/transfer/claim/complete/cancel commands use world and board revision fences and the existing authority/generation and request-ID rules. `collaboration.coordination` projects at most sixteen objectives with authenticated creator/owner IDs and actual regional start/closure references. Board changes commit with receipts/history and never advance the domain themselves. Version 9 domain saves remain unchanged; reset/restore clears live ownership. See [full coordination semantics](33_TEAM_OBJECTIVES_AND_OWNERSHIP.md).

## Portable team reports

Milestone 18 adds authenticated shared `GET /v1/team/reports/{objective_id}?epoch=N` and the read-only world WebSocket command `team_report`. Omitting or using null epoch selects the current archive. Viewer/operator sessions may export; existing mutation gates and authority/generation fences remain. The result contains a bounded schema-1.0 wrapper with canonical payload JSON and SHA256, joining one objective’s recorded ownership history to public receipt/event excerpts. There is no report-import mutation endpoint. Domain save version 9 is unchanged. See [report schema behavior and trust limits](34_PORTABLE_TEAM_SESSION_REPORTS.md).
