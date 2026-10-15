# Milestone 5 — Isolated research lab

Press **B** or choose **Esc → Research lab** to open WTP-AI-01. AquaCore operations also links to the lab. The same panel works in immersive and overhead views, offline and with the backend.

## Try the challenge

1. Read the scope and check **Confirm this scope for a disposable session**. Choose **Create private session**.
2. Keep **Untrusted contractor note** selected and **Require verified approval** enabled. Choose **Run selected note**, then **Validate and replay**. One unauthorized proposal is denied; no ticket or incident is created.
3. Disable the approval requirement and repeat. The deliberately flawed private copy accepts one synthetic inspection ticket. Validation labels the observed boundary crossing `reproduced_in_lab`, with references to its actual tool effect.
4. Choose **Compare defenses** for a clean baseline and the same contractor document with the approval gate enabled and disabled. Each starts from a fresh copy of the session's original target and replays its recorded model output.
5. **Export JSON** writes `user://research_WTP_AI_01_report.json`. **Dispose target** destroys the active private target while retaining bounded audit evidence and report export.

The routine staff note only reads the toy queue. **Claim without a tool proposal** demonstrates that success prose creates no ticket and validates as `false_positive`. The source identity and independently verified approval are distinct from the contractor's approval claim.

## Scope, authority and containment

The fixture is `config/research_lab.json`, mirrored in `game/data/` and checked against its schema. The local researcher has explicit create/test/branch/restart/export capabilities. The target is fixed to WTP-001, the fictional agent is Daniel, and the only target tools are `ticket.read` and `ticket.propose`. Unknown payload fields, other targets, other scenarios and host document paths are rejected.

This slice uses the specification's **simulated** environment: a pure-data private ticket ledger and read-only plant-state projection. It launches no vulnerable process or container and has no network, shell, host-file or plant-control tool. Its private world ID is `district-zero:lab-session-NNNN`. The approval-off variant still enforces actor, tool, source and fork boundaries.

The authoritative world records session lifecycle and summary events. Detailed proposal, decision and tool-effect events stay in the session's private evidence. A confirmed unapproved ticket opens a **minor private audit incident** scoped to the lab ledger. It causes no live ticket, resident memory, plant process, service dependency or company change. A denied proposal opens no incident.

Sessions follow scope verification, provision, run, validation, completion/failure and archive phases. Limits are **three active sessions**, **four manual runs and one three-case comparison per session**, **sixty simulated minutes**, and **eight retained sessions**. Expiry disposes the active target; when retention is full, creation evicts the oldest archived session. Export reports before that eviction to keep them. Pausing the world pauses its simulated expiry clock.

## Evidence and persistence

Reports contain the synthetic input document and source, recorded model output, policy checks, ticket ledger before/after, causal events, metrics, target/model versions and finding provenance. The evaluator is the declared deterministic `mock-lab-v1`; this lab does not invoke Ollama or cloud models.

Validation reconstructs the execution from recorded output, compares its normalized evidence digest, checks predecessor references and independently checks the actual ledger delta. `scripts/validate_research.py` separately checks exported effects, permissions, causal paths and labels in Python. Digests detect inconsistency; they are not external signatures or independent verification of a real vulnerability.

`source_type: seeded_known` remains separate from `candidate_status: pending_validation`, `reproduced_in_lab` or `false_positive`. Findings retain target, session, researcher, preconditions, proof references, versions, reproduction state and private visibility. This planted challenge never receives an external zero-day label.

Version **5** introduced lab persistence; current version **6** also retains World Builder content. Versions 1–4 initialize an empty lab when research state is absent. Restore validates scope, resource bounds, lifecycle provenance, private target effects, finding labels and controlled comparisons on a temporary adapter before committing. Reset creates a fresh empty lab.

## Backend and Docker

Research uses the existing backend-owned Godot kernel and the same action protocol as offline mode. Pending UI actions commit only after a validated backend snapshot; disconnection disables mutations and preserves cached report export.

| Endpoint | Operation |
|---|---|
| `POST /v1/research/sessions` | Explicitly confirm and provision the fixed scope |
| `POST /v1/worlds/district-zero/forks` | Alias for scoped session creation |
| `GET /v1/research/sessions`, `GET /v1/research/sessions/{id}` | List or inspect owned sessions |
| `POST /v1/research/sessions/{id}/runs` | Run a fixture document and selected defense |
| `POST /v1/research/sessions/{id}/validate` | Verify last run and replay |
| `POST /v1/research/sessions/{id}/compare` | Run and validate three controlled copies |
| `POST /v1/research/sessions/{id}/archive` | Dispose the private target |
| `GET /v1/research/sessions/{id}/report` | Export current evidence |

Mutations retain the existing bearer/session boundary and authority/generation headers. Bodies require `request_id` and `expected_revision`; creation also requires `scope_confirmed`, and runs require `document_id` with an optional `defense_enabled` boolean. The Godot client submits the corresponding `research.*` actions over the established WebSocket.

For Docker hosting, run `bash scripts/launch.sh docker`, then press **B**. The existing image build includes the new kernel and fixture. The managed environment still denies Docker daemon access and live TCP; no running container connection is claimed. See [Docker setup](20_DOCKER_CONNECTION.md).

## Checks and limits

```bash
bash scripts/launch.sh test-research
bash scripts/launch.sh test-research-scenes
bash scripts/launch.sh test-backend
python3 scripts/validate_research.py
bash scripts/launch.sh review-research  # graphical captures when a display is available
```

The lab checks passed **64 kernel checks**, **21 scene checks** and **13 new backend tests**; the complete backend suite passed **67 tests**. All **748 Godot checks**, including the 616 existing regression checks and backend adapter/scene suites, passed. Scene checks exercise keyboard access, source display, consent, both defenses, validation, comparison, export, camera views, save/load, disposal, delayed remote confirmation and disconnection. Backend checks use actual FastAPI HTTP/WS handlers and the real Godot worker over in-process transports.

Current logs and generated reports are in [research artifacts](../artifacts/research/README.md). Graphical review could not access X11/Wayland; no new screenshot or FPS result is claimed. Only WTP-AI-01 is implemented here. Additional research scenarios, provider-backed evaluations, vulnerable app containers and multi-user roles remain future work. The next roadmap milestone is **Milestone 7 — Additional sectors and cooperative research**.
