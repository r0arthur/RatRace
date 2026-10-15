# Milestone 14 — Shared researcher identities and roles

Multiple local clients can now observe the same backend world under distinct authenticated researcher identities. **Operators** can request existing world actions and clock controls. **Viewers** can inspect confirmed state, export snapshots and run read-only comparisons, but cannot change the world. Offline play remains the existing independent local world.

## Launch on the local workstation

From the project folder:

```bash
bash scripts/launch.sh shared-setup
bash scripts/launch.sh backend-shared
```

Keep the backend running. In separate terminals:

```bash
bash scripts/launch.sh remote-shared researcher-lee  # operator
bash scripts/launch.sh remote-shared researcher-sam # viewer
```

Setup creates Lee and Morgan as operators and Sam as a viewer. Repeating setup preserves existing credentials. `remote-shared` defaults to Sam. Each client receives only its selected credential through the process environment, with no token in command-line arguments or console output. The normal `backend`, `remote` and offline launch commands continue to work.

Open **Menu → Team multiplayer / researchers** to see your confirmed identity, permissions, configured roster and the latest twelve command receipts. The HUD identifies shared viewer/operator sessions. The roster lists configured users; it does not claim they are currently online. Regional, research, builder, population, sector and facility mutation controls respect viewer permissions. Direct action/clock/reset/restore callbacks are also denied by the remote adapter and backend.

An operator can start a capacity exercise in **K** and advance the clock. Both clients receive the same committed world. A viewer can inspect the buffer, queues, people and causal events, with a history receipt naming the operator who started or advanced the exercise. Each regional subscription retains its own selected city interest. The walkable researcher and camera remain local presentation; this milestone does not synchronize player bodies or positions.

```bash
bash scripts/launch.sh test-researchers
bash scripts/launch.sh test-researcher-scenes
server/.venv/bin/python -m pytest server/tests/test_researchers.py -q
python3 scripts/validate_researchers.py
bash scripts/launch.sh preview-researchers
```

The preview displays actual recorded packets from the two-client ASGI acceptance test. It is explicitly read-only and does not establish a live TCP connection. The retained tests exercise actual HTTP/WebSocket application routes without TCP; live two-window TCP and Docker execution remain unverified in the managed environment.

## Credentials and authorization

`AI_CIV_RESEARCHERS_FILE` selects a private server-side JSON file. The launcher defaults to `server/.state/researchers.json`; it is excluded from source and Docker build context. The file contains one to eight unique `researcher-*` IDs, bounded display names, fixed `viewer`/`operator` roles and separate random bearer credentials. It must have owner-only permissions and include at least one operator. Invalid or missing configured files stop startup. Edit roles/credentials locally and restart the backend to apply changes; established sockets close with that backend.

Shared mode accepts only a configured individual credential. Anonymous local access and the older global backend token cannot bypass that requirement. Existing host, origin, loopback/private-container and authority/generation checks still apply. A body/header claiming another identity or a stronger role cannot change authentication. Credentials never enter domain snapshots, public session metadata, audit receipts or provider prompts.

With no researcher file configured, the established local single-operator boundary remains available. This is an explicit compatibility mode, not a fallback after failed shared authentication. These are local session credentials, not operating-system account isolation: the workstation owner who can read the credential file can select any configured identity. Public hosting, OAuth, registration, dynamic role administration and identity providers are outside this slice.

## One authority, separate request ownership

The backend authorizes each HTTP mutation and each WebSocket command before execution. The authority also checks the researcher role before idempotency or inference. Background ticks remain under the existing central clock, country-worker staging and SQLite commit rules. Viewer denials neither advance the world nor create partial domain state.

Shared action IDs are transformed into a bounded deterministic execution ID containing the authenticated researcher ID and a hash of the original request ID. Two operators may independently use the same external request ID; one cannot retrieve or overwrite the other's retry result. Replies preserve the caller's original action ID. Same-identity retries return the exact stored result without another commit, while changed content conflicts. Optimistic revision checks prevent two requests from advancing the same observed revision twice.

WebSocket controls use their existing request ID. Shared HTTP control/reset/restore requests require an `X-Request-Id` header of one to one hundred characters. Control cache keys are also namespaced by identity, persist across restart and remain behind current authority/generation fencing. All operators currently share the existing simulation permissions; finer per-sector roles are future work.

Domain snapshot version **9** and existing replay rules remain unchanged. The kernels retain their established `human-local` execution actor. The authenticated human identity is represented by the namespaced source action ID and its backend receipt. This separation preserves deterministic saves and replay; a receipt is the evidence of authenticated submission. Importing a snapshot validates its domain history, but does not manufacture historical authentication receipts for imported actions.

## Durable provenance and client confirmation

Each executed shared action or control adds a receipt to SQLite `command_audit` in the same transaction as its checkpoint, command result and event archive. It records the public researcher identity and role, original/execution IDs, operation, target, result, committed event references, generation, epoch, revision and logical time. Failed audit writes roll back the entire transaction, stop mutations and publish no advanced world. Startup detects altered or missing retained receipts. Reset/restore create new archive epochs while retaining earlier receipts.

`GET /v1/session` returns the authenticated public session. `GET /v1/researchers` supplies the configured roster. `GET /v1/researchers/audit?after=0&limit=100` pages full receipts using commit IDs, with a maximum page size of two hundred. These records are shared synthetic exercise evidence: authorized viewers/operators can inspect the same world, experiments and receipts. Private replay forks isolate state changes; they are not confidential per-user tenants.

Snapshot packets add per-client `session` metadata and a shared `collaboration` projection. The latter contains at most eight roster entries and twelve recent receipts, each projecting at most thirty-two event references plus the full count. The game validates closed shapes, roles, identities, request namespaces, bounds and generation/revision confirmation before replacing its cache. Histories remain visible after disconnect, with a read-only connection label. Charts and researcher panels cannot mutate the authority.

[Retained evidence](../artifacts/researchers/README.md) joins both client snapshots, command receipts, stored actions/results and archived causal events independently. This milestone makes no new performance claim and adds no live infrastructure or provider connections. [Milestone 15](31_TEAM_MULTIPLAYER_AND_AVATARS.md) adds online presence and separate player avatars under the same backend authority.
