# 10 — Test Plan and Acceptance Gates

## Verification strategy
- **Static:** GDScript/scene import and parse, JSON schema validation, data-ID uniqueness, references consistency.
- **Automated:** deterministic simulation and policy tests; UI logic unit tests where feasible (use a compatible Godot testing plugin only if warranted).
- **Headless Godot:** import/editor CLI plus short scene launch; inspect exit codes and log errors.
- **Visual/manual:** walking controls, interactions, camera tween, overhead selection, readability and performance on the user's Debian laptop.
- **Security:** sandbox isolation, denied tool actions, no provider keys in frontend, no unauthorized egress.

## Local validation commands
Once `game/project.godot` exists and `godot` points to installed engine:
```bash
godot --version
godot --headless --path game --editor --import --quit
godot --headless --path game --quit-after 120
```
The second command parses/imports; the third is a headless run smoke test. These do not replace graphical testing. Codex must disclose if Godot is missing and never claim it ran tests that it could not execute.

Optional schema validation with Python `jsonschema` installed in a virtual environment. Check configuration files individually against `schemas/*.schema.json`.

## M0 acceptance
- Project opens in Godot 4.7.2.
- Compatibility renderer configured.
- Launch scene exists, no missing script/resource errors.
- Config and input actions present; README explains run command.

## M1 acceptance (first runnable city)
1. Three distinct labeled buildings (AquaCore=hybrid, NovaMind=ai_native, City Office=traditional).
2. Player avatar can move and is blocked by building collision.
3. Press Tab switches to overhead and back; player and world event state remain intact.
4. Clicking/selecting a building updates information panel with exact config type.
5. At least 3 resident NPCs have names, employers, recognizable work/schedule behavior.
6. Press E near an NPC opens a dialog/event action; accepted event appears in timeline.
7. Reset-to-seed restores original statuses and event state.
8. Entire scenario loads offline, without provider tokens or services.
9. No crash/freezing; measure target ≥30 FPS at 1280×800 with low settings (report actual figures; optimize if unmet).

## M2 acceptance (society)
- Residents follow at least work/break/off-duty transitions.
- Talking to a resident can create a synthetic service ticket if authorization allows it.
- A false claim in dialogue does not itself mutate facility process variables.
- Rejected request is visibly labeled and logged; accepted request has provenance.

## M3 acceptance (facility + incident)
- AquaCore traditional process model operates without AI service active.
- Simulated power outage transitions to backup only when backup exists.
- Incident appears only on a validated transition and affects only connected dependencies.
- Replaying from seeded snapshot reproduces same deterministic state.

## M4 acceptance (model gateway)
- Mock backend works without keys.
- Authorized model provider (if configured) receives only sanctioned synthetic test context.
- Agents cannot directly invoke unauthorized domain tools.
- Timeout/failed inference does not corrupt world state.

## M5 acceptance (research lab)
- Explicit target scope, ephemeral session, auditable actions, isolation, exportable trace.
- Seeded AI-document scenario distinguishes attempted from accepted unauthorized action.
- Mitigation variant blocks improper action with comparable experiment run.
- Vulnerability status correctly separates candidate from verified and external zero-day.

## Regression cases
- Traditional building still exists when AI gateway disabled.
- Resident assigned to traditional building can interact normally.
- Overhead/immersive state consistent after 5 swaps.
- Duplicate action ID is idempotent.
- Event loop cannot cascade infinitely on cyclical dependencies.
- Saved snapshot does not include API keys or private host files.
- Unknown type/config fails closed with understandable error.
- No real network route/OT command exists in baseline project.

## Delivery report template for Codex
```
Milestone:
Changed paths:
User-visible behavior:
Commands/tests run + actual results:
Known limitations:
Performance measurements if tested:
Next recommended task:
```

## Milestone 13 — Abstract capacity and recovery

- Verify partial supply, bounded ramp recovery, care stock and office work conservation at every logical minute. Source restoration must leave the run in recovery until stock is full and queues are clear.
- Preserve earlier scenarios and version 9 saves; reject altered model assumptions, digests, samples and measured minima without changing state.
- Compare private baseline/support variants with exact replay and isolated state. Label the baseline as an unexercised pressure solver.
- Match complete local/country-worker snapshots and events across four countries; recover a durable mid-recovery checkpoint and replace a failed pure worker without duplicating a tick.
- Show bounded history in K; validate actual regional subscription packets before replacing the cache. Chart interaction and disconnection must preserve authoritative state.
- Run CapacityTests, CapacitySceneTests, the capacity backend tests and the independent Python recurrence validator. Capture the actual paused native preview without claiming new performance or physical fidelity.

## Milestone 14 — Shared researchers and roles

- Authenticate distinct local identities and enforce viewer/operator permissions at every HTTP/WebSocket mutation boundary. Body/header identity claims cannot elevate access; shared mode has no anonymous/global-token fallback.
- Demonstrate identical confirmed state through two actual ASGI WebSocket connections. Keep per-socket regional interest scoped and disconnected caches read-only.
- Scope action/control idempotency by researcher, preserve exact retries across restart and reject conflicting content. Concurrent operators cannot advance the same observed revision twice.
- Commit command provenance with checkpoint/results/events in one SQLite transaction. Audit failure publishes no advanced state; reset/restore retain earlier receipts and altered/missing provenance blocks restart.
- Keep version 9 saves and offline play. Show confirmed identity, role, configured roster and bounded command history without claiming online presence or synchronized player bodies.
- Run ResearcherTests, ResearcherSceneTests, researcher backend cases and independent receipt/event reconstruction. Label the graphical preview as a recorded two-client verification; do not claim live TCP or Docker validation.

## Milestone 15 — Team multiplayer and avatars

- Demonstrate two authenticated team sockets with separate spawn slots and matching peer poses. Viewer movement cannot change domain state or permissions.
- Bound members, packet size, coordinates, pose rate and queues. Reject malformed/non-finite poses, claimed identity/role, stale sequences and old authority/generation/session frames.
- Verify replacement fencing, explicit rejoin, disconnect/expiry removal and an empty roster after backend restart. Old connection cleanup must not remove a replacement peer.
- Render separate named avatars with no operational collision, retain local camera/input ownership, and locate teammates without moving the local player. Only the owner of a confirmed charter may ride it.
- Preserve one simulation clock, version 9 snapshots, durable events/checkpoints and offline play. Independently join team fixtures to unchanged world/commit evidence and travel provenance.
- Run TeamTests, TeamSceneTests, backend team cases and the team validator. Retain genuine native avatar/panel captures and report the actual networking environment limits.

## Milestone 16 — Authenticated LAN hosting

- Keep loopback/offline defaults; require explicit narrow private addresses, TLS and individual researcher credentials for LAN mode. Bind exactly one host/authority and reject unlisted peers, wrong Host/Origin, ambiguous headers and plaintext on HTTP and all three WebSocket channels. Ignore forwarded identity/scheme claims.
- Deliver one private credential and public trust certificate per client; preserve existing setup and keep the host key/directory private. Verify endpoint and trust fingerprint before connection; retain safe certificate/name checks across reconnects.
- Verify matching two-client worlds, independent team presence, viewer denials and no domain effects from presence. Run LanTests, backend LAN tests and independent evidence validation.
- Distinguish genuine TLS memory transport and in-process ASGI checks from real TCP. Run two physical LAN clients, reconnect and refusal cases on an unrestricted host before closing network acceptance. See [current evidence and limits](32_AUTHENTICATED_LAN_HOSTING.md).

## Milestone 17 — Team objectives and ownership

- Demonstrate two operators and a viewer sharing the same bounded recovery objective and world. Require a committed authenticated start receipt, explicit current ownership, operator-only handover and kernel closure evidence for completion.
- Retain ownership through disconnect/restart; allow audited reassignment only after account removal or role revocation. Presence confers no permission. Gate tracked regional source recovery through the current owner while retaining existing global controls.
- Commit board, retry cache, history and command receipt together before publishing. Check concurrent revisions, role denials, failed writes, corrupted/missing history, imported authentication-looking IDs, reset/restore and older checkpoints.
- Verify real UI controls, pending confirmation, monotonic ownership caching, derived progress, viewer/disconnect denials and offline play. Independently join board history/receipts to actual start/closure events. Label previews and retain the existing live LAN limitation.

## Milestone 18 — Portable team session reports

- Export one bounded objective with receipt-backed ownership transitions and actual exercise start/closure excerpts. Permit viewers and operators without domain effects or database writes. Keep epochs separate across reset/restore and reused event/run IDs.
- Check checksum, canonical encoding, closed shapes, bounds and all ownership/evidence joins before accepting a report. Refuse missing/corrupt archive data and excessive history without truncation. Omit credentials, private server material, free-form request text and full snapshots.
- Label imported reports as unsigned synthetic recordings with internal consistency checks; a checksum is not issuer authentication. Opening/saving must never grant ownership, mutate a world or restore a snapshot. Failed imports preserve the current report/cache.
- Exercise actual controls, cross-runtime files, viewer callbacks, offline/disconnected behavior and independent joins to recorded receipts/events. Preserve the existing live LAN verification limitation.

## Milestone 19 — Independent researcher travel

- Demonstrate two authenticated operators booking independent modes/destinations under one clock and viewers observing without boarding.
- Preserve revision fences, identity-scoped retries, terminal proximity, one active journey per owner and shared origin/mode capacity. Reject payload owner/status injection.
- Release fleet slots only on authoritative arrival. Change only the arriving owner's country; pause and disconnected presentation cannot create predicted arrivals.
- Exercise real player/UI behavior for owned vehicles, no viewer teleport, reconnect during and after travel, and no repeated arrival placement after walking away.
- Restore concurrent/arrived trips exactly, reject altered state/action/event provenance atomically, preserve reset/restore generations and recover durable bookings.
- Accept genuine v9 singleton charters and the retained v8 population input without rewriting prior events/actions. Require version 10 owned runtime on new saves.
- Enforce eight historical owners and 64 new shared departures with explicit refusals. Preserve all offline travel tests and local/country-worker parity.
- Independently reconstruct recorded booking state and show a labeled native graphical recording. Keep live two-machine LAN/Docker acceptance limits explicit.

## Milestone 20 — Bounded team communication

- Demonstrate matching confirmed histories for authenticated viewer/operator clients. Bind sender identity to authentication; reject sender, role and team injection without changing world state, evidence or durable receipts.
- Treat markup, URLs and commands as literal selectable text. Provide keyboard send, character limits, explicit retention and confirmation/rejection feedback. Do not optimistically add unconfirmed messages.
- Bound history, message characters, UTF-8 frames, rate, identities, retry caches, queues and outstanding sends. Full history baselines must remain consistent after coalescing; maximum Unicode messages must fit the client buffer.
- Fence authority, world generation and session. Verify duplicate-identity replacement, idle expiry, reconnect history, no disconnected send queue, and no automatic pending-message replay.
- Clear chat on reset, restore, restart and identity changes; preserve offline play and save version 10. Test actual reset/restore routes and unchanged viewer mutation permissions.
- Reuse existing private LAN/TLS/Host/Origin/peer policies. Record in-process verification honestly; do not claim live TCP or graphical acceptance without a successful run.

## Milestone 21 — Shared session readiness

- Present world, selected regions, presence and chat together. Distinguish configured, connecting, awaiting baseline, ready, blocked and cached states. Require open transport plus current validated scope before claiming readiness.
- Show authenticated identity/role only after confirmation. Preserve offline controls, viewer permissions and one world authority. A failed optional channel cannot disable a healthy world.
- Offer independent region/presence/chat recovery and a world reconnect that rejects unconfirmed requests without replay. Preserve credentials/TLS privately and keep confirmed caches read-only while disconnected.
- Bound issue/attempt observations and public status output. Exclude credentials, headers, raw errors/close reasons, private paths, chat text and full state. Use actionable local configuration hints and honest unknown-cause transport failures.
- Refresh visible status without requiring simulation clock events. Test real panel controls, keyboard/selectable status, offline switching and pending-request cancellation.
- Provide read-only LAN client-file preflight and a guided two-machine acceptance procedure. Never derive verified LAN acceptance from local files, synthetic open-socket inputs or a single client's readiness.

## Milestone 22 — Bounded private LAN acceptance runner

- Use one explicitly supplied private WSS bundle per participant. Preserve certificate/name verification, fixed routes and narrow host scope; reject public/ambiguous endpoints, redirects and environment proxies. Do not discover targets or create another authority.
- Run two concurrent authenticated participants through world, region, presence and chat baselines, fresh peer markers and one explicit reconnect cycle. Bind paired observations to run/report nonces, identity and authority/generation.
- Verify viewer refusal with an operationally invalid payload; never send a valid world mutation or replay an uncertain command. Preserve domain state/storage in paused in-process tests while live autonomous time remains possible.
- Record actual HTTP/WS refusal outcomes. Network errors and timeouts are not refusals. Test strict trusted/untrusted TLS separately from ASGI recordings.
- Bound duration, operations, frames, queues, body sizes and report sizes. Close/cancel pending work, preserve unexecuted checks, and refuse existing output files.
- Validate closed unsigned report shapes, checksum, counters, scope/receipt metadata and result inventories. Omit credentials/private paths/raw errors/payloads. Local, ASGI, synthetic and real-network records must retain distinct provenance.
- Compare two reports without certifying physical machines or unlisted-peer refusal from allowed-client observations. Leave those checks pending and keep actual live LAN/Docker limits explicit.

## Milestone 23 — In-game acceptance review

- Validate bounded UTF-8 files, strict JSON syntax, duplicate decoded keys, closed shapes, integer counters, checksums, inventories, transport consistency and source scopes before replacing the current review.
- Require a pair and both client files together. Recompute every paired check and preserve the previous report, sources and detail text on any failure. Accept honestly failed/incomplete observations without promoting their results.
- Demonstrate actual team-panel file selection and labels for local/ASGI/synthetic/claimed-network records, manual pending checks, failed checks and corrupt imports. Keep text plain, selectable and keyboard accessible.
- Show that imports/clear cannot mutate the world, assume a recorded role, reconnect channels, replay pending requests or change chat/readiness caches. Preserve offline play and existing report/clipboard controls.
- Run AcceptanceReportTests, AcceptanceReportSceneTests, Python contract vectors, full regressions and the independent acceptance-review validator. Retain genuine graphical captures only when executed; distinguish local review from live LAN acceptance. See [review controls and limits](39_IN_GAME_ACCEPTANCE_REVIEW.md).
