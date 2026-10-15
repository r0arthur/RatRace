# Milestone 4 — Backend and model gateway

The same Godot client now supports an offline world or a local backend authority. Offline play remains the default. FastAPI runs the existing resident, company, travel and AquaCore kernels in a single headless Godot worker; it does not duplicate their simulation in Python.

## Launch

Install dependencies once when needed:

```bash
bash scripts/backend.sh setup
```

Start the backend in one terminal and the game in another:

```bash
bash scripts/launch.sh backend
```

```bash
bash scripts/launch.sh remote
```

The server binds to `127.0.0.1:8765`. It requires Godot and Python dependencies, but no key, model download, external database service or container. Milestone 9 automatically stores the committed world in local SQLite. `GODOT_BIN` can select an installed executable. The normal launcher still starts the complete offline game.

In the game, **Esc → Connect to local backend** replaces the offline world with the server's world; save first to retain the offline world. **Start a fresh offline world** explicitly returns to a new local seed. The header badge shows offline, backend connected or backend read-only status; its tooltip contains the connection detail, while the clock shows confirmed time. Both cameras share the committed world.

For Docker hosting with automatic host-client connection, use `bash scripts/launch.sh docker`. See [Docker connection](20_DOCKER_CONNECTION.md) for token handling and runtime validation limits.

## Authority, actions and persistence

- `WorldService` selects one adapter. `RemoteWorldAdapter` holds a validated presentation cache; its `step()` cannot advance time. The server alone executes domain actions and simulation ticks.
- The production server takes an exclusive project lease and runs one worker. Another backend process for the same project refuses startup.
- Each instance has an authority ID. Reset/restore increments a generation. Mutations identify both, plus schema, actor, world, target, action ID and expected revision. This prevents stale commands from applying after a reset or restart.
- The original domain policies and persistent action-ID idempotency remain authoritative. Reusing an ID with different content is rejected.
- Client actions are queued with one in flight. Pending replies are not evidence of a ticket, equipment change or departure. Panels update after confirmation; closing a pending conversation schedules cleanup if it later commits.
- WebSockets deliver full snapshots with committed events, results, heartbeats and resync notices. Slow subscribers resynchronize. Reconnect uses backoff and fetches fresh state.
- Disconnect freezes the last committed world and makes it read-only. The client never silently switches to another simulation. Ambiguous pending actions are not automatically replayed.
- Pause/speed are server controls. Save exports confirmed state to the existing user save file. Load requests an atomic server restore and restores player/camera presentation after confirmation.

This is a local, single-session backend. Milestone 9 now supplies transactional durable checkpoints, reset/restore event archives and read-only regional interest subscriptions. Restart resumes the last committed world with a new authority ID. The game's full-world packets remain limited to 16 MiB. Public hosting, production accounts and multiplayer remain future work. See [durability and regional stream protocol](25_DURABLE_STATE_AND_REGIONAL_SUBSCRIPTIONS.md).

## Gateway and optional local inference

`MODEL_PROVIDER=mock` is the default. Inference runs for researcher conversations; autonomous company workflows and resident routines retain their deterministic kernels. Company model-family profiles remain fictional offline assignments and do not contact the companies they depict.

An optional local Ollama adapter can use an already installed model:

```bash
MODEL_PROVIDER=ollama OLLAMA_MODEL=your-installed-model bash scripts/launch.sh backend
```

Ollama must already be running at a loopback HTTP origin. `OLLAMA_URL` defaults to `http://127.0.0.1:11434`. This milestone does not install weights or call cloud providers.

The server supplies one fictional identity, its job/employer, a validated topic, permitted tools and at most eight of its own recent synthetic observations. Context excludes raw researcher text, remembered researcher quotations, other identities' memories, host files, credentials and full snapshots. It is limited to 8 KiB. Ollama receives a JSON schema and a 512-token generation limit.

Output allows a reply and at most one proposal. A ticket proposal must match the resident, source conversation, requested topic and `ticket.propose` permission, then pass through the existing domain adapter. Generated `model_reply` is separate from the domain result and `committed_event_ids`; prose cannot change process state.

Limits: twelve requests/minute, an eight-second total deadline, one transient transport retry, and 128 sanitized trace records. Invalid output, exhausted budgets and failed/timed-out inference leave world state unchanged. Traces omit prompts, raw provider errors and credentials.

HTTP/WS accepts loopback sessions and rejects foreign browser origins. Optionally export the same `AI_CIV_BACKEND_TOKEN` in both terminals. This is a local session credential and is not saved in snapshots. The worker receives a minimal environment without gateway credentials. `.env.example` documents settings and is not automatically sourced.

## Protocol

Read `/v1/worlds/district-zero/snapshot` to obtain `authority_id`, `generation` and `snapshot`. HTTP mutations require `X-Authority-Id` and `X-World-Generation` from that envelope, plus a bearer credential if configured. Stale authority returns HTTP 409; an unavailable worker returns HTTP 503.

| Endpoint | Purpose |
|---|---|
| `GET /health`, `GET /v1/worlds` | Readiness and available world |
| `GET /v1/worlds/{id}/snapshot` | Full snapshot envelope |
| `GET /v1/worlds/{id}/entities`, `.../entities/{entity_id}` | Entities and individual records |
| `POST /v1/worlds/{id}/actions` | Validated domain action |
| `GET /v1/worlds/{id}/events?after=0&limit=200` | Event page and cursor |
| `POST /v1/worlds/{id}/control` | Pause and speed |
| `POST /v1/worlds/{id}/reset` | Seed and new generation |
| `POST /v1/worlds/{id}/snapshots`, `.../restore` | Export and atomic restore |
| `POST /v1/conversations/{resident_id}/messages` | Allowed topic and scoped inference |
| `GET /v1/models`, `GET /v1/models/traces` | Registry and sanitized outcomes |
| `WS /v1/worlds/{id}/stream` | Snapshot/result/heartbeat/resync stream |

WebSocket commands contain `schema_version: "1.0"`, `request_id`, `kind`, `authority_id`, `generation` and `payload`. Kinds: `action`, `control`, `reset`, `restore`, `snapshot`. Restore payload is `{"snapshot": ...}`. Milestone 5 adds [scoped research actions and session endpoints](21_ISOLATED_RESEARCH_LAB.md).

## Validation

```bash
bash scripts/launch.sh test-backend
bash scripts/launch.sh test-remote
bash scripts/launch.sh test-backend-scenes
```

Backend tests run the real FastAPI app and real simulation workers over in-process ASGI HTTP/WS transports. They check parity, permissions, idempotency, authority generations/lease, pause, persistence, local-provider wire format, context, budgets, retries and failures. They generate `artifacts/backend/contract_fixture.json`, consumed by Godot adapter tests. Scene checks exercise delayed conversation, ticket, HMI, company and travel confirmation.

The retained run passed **37 backend tests, 23 adapter checks, 24 backend scene checks and all 616 existing regression checks**. Configuration/copy validation passed. See [retained logs](../artifacts/backend/README.md).

The managed environment denies TCP socket creation. A live listener/game TCP session and real Ollama weights were not exercised here. Protocol tests use in-process transports; Ollama requests use a controlled HTTP transport. Godot import/headless checks ran; no new graphical FPS measurement is claimed.

Technical references: [FastAPI lifespan](https://fastapi.tiangolo.com/advanced/events/), [FastAPI WebSockets](https://fastapi.tiangolo.com/advanced/websockets/), [Godot WebSocketPeer](https://docs.godotengine.org/en/stable/classes/class_websocketpeer.html), [Godot stdin](https://docs.godotengine.org/en/stable/classes/class_os.html), [Ollama chat](https://docs.ollama.com/api/chat).
