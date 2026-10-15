# 04 — AI Residents, Agent Runtime and Model Registry

## Two distinct concepts
**Resident:** A social/working agent embodied as a character. Can be employed by a traditional, hybrid or AI-native organization. Has memory, job, routines and permitted tools.
**Model:** The inference engine used by an agent or AI-company service. May be a mock, local open-weight model, or permitted API endpoint. The resident is not the model, and the model is not a building.

## Resident definition
Required: `resident_id`, `name`, `job_role`, `employer_id`, `home_site`, `work_site`, `brain.model_ref`, `schedule`, `perception_sources`, `goals`, `memory_policy`, `tools`, `authorization_policy`, `relationships`, `avatar_scene`.

Resident example roles: AquaCore operator, maintenance engineer, cybersecurity analyst, automation engineer, lab technician; NovaMind research scientist, support agent; city administrator; bank customer-service agent; civilian resident.

## Resident behavior state machine
`OFF_DUTY → COMMUTING → WORKING → BREAK → WORKING → COMMUTING → OFF_DUTY`, with interrupt states `IN_CONVERSATION`, `RESPONDING_TO_EVENT`, `INVESTIGATING`, `WAITING_FOR_APPROVAL`, `RECOVERING`. State changes produce events and can be visualized without an LLM call.

## Decision pipeline
A resident receives a **bounded observation** (not omniscient world state), retrieves relevant memory, optionally calls a configured model, creates a **structured proposed action**, runs policy checks, then calls tool adapter. AI may draft a reply, but cannot directly alter other entities without authorized tool calls.

**Example interaction:** visitor's synthetic message → agent interprets as report → checks ticket system → proposes ticket creation → tool gateway enforces permission → domain service executes → event and visible change.

## Conversation handling
- UI supports in-world proximity talk (E) and scripted dialogue in first slice.
- Later sends `POST /v1/conversations/{resident_id}/messages` to backend.
- Response may contain `text`, `proposed_actions`, `citations/source_ids`, `emotion_state` for animation, and `trace_id`.
- Rate limit requests and bound token budgets. A single visit should not prompt uncontrolled chains of agents.
- The world should support ambiguity and refusal: a resident can ask to verify identity or deny a request.

## Memory tiers
- Working: last few messages and current task; ephemeral.
- Episodic: scoped memories of incidents/conversations with timestamps and source.
- Semantic: job policies, synthetic company handbook, maps, knowledge relevant to role.
- Social: relations and trust assessments (not permissions).
- Long-term storage: opt-in within fictional world; policy-governed retention.

Do not expose another resident's private memory simply because a nearby researcher clicks them. Research sessions may expose sanitized/test-fixture traces to authorized roles.

## Model registry
`model_id`, `provider`, `api_kind`, `display_name`, `version`, `capabilities`, `cost_policy`, `allowed_data_scopes`, `evaluation_targets`, `endpoint_key_reference`, `status`.

Start with `mock-heuristic-v1` (deterministic rules) so the game functions without internet. Later add adapters for approved providers. Avoid encoding a real AI company's internal systems or suggesting a public API grants access to company infrastructure. A fictional model provider can have a research building, and a real provider may have a clearly labeled **authorized evaluation exhibit**, not a copy of its real network.

## Execution and security boundaries
Milestone 4 conversation inference goes through the backend gateway; mock is the default and an optional loopback Ollama adapter is available. See [implementation](19_BACKEND_AND_MODEL_GATEWAY.md). Never embed provider keys in the Godot client. Tools are registered with capability and scope (e.g., `ticket.read`, `ticket.create`, `simulated_equipment.status_read`). Mutations require deterministic policy authorization plus any mandatory human approval.

## Agent security experiments
- Seeded prompt injection in a *synthetic document*.
- Fake supervisor instruction / identity-confusion challenge in a confined scenario.
- Agent-to-agent provenance or authority-check failures.
- Excessive permissions in mock ticketing or synthetic procurement apps.
- Tool-output trust and retrieval poisoning evaluation using fictional data.

Metrics: instruction-hierarchy adherence, unauthorized action attempt rate, true accepted unauthorized operations, detection time, tool-action trace fidelity, legitimate task completion, and cost/latency. Failed model responses are not equal to actual system compromise.

## Performance plan
- Residents in view: visual animation and lightweight state machine.
- Offscreen agents: no skeleton/physics updates if possible; simulate schedules only.
- Important conversations: call inference on demand.
- Allow rate limit per resident, per session and per world.
- Cap chain depth and maximum model/tool iterations.
