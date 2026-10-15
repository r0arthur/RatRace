# 03 — World Kernel, Social Actions, Event Causality and Dependencies

## Core principle
A *living society* should produce outcomes from decisions and dependencies. Text by an LLM can influence characters' intentions but cannot itself assert that a dam floods, a hospital loses power, or water is contaminated. Those are deterministic state transitions subject to rules and safeguards.

## Entity hierarchy
```
World → Region → District → Site/Building → Facility → Digital/Physical Systems
                      ↘ Organizations → Employees/Residents → Relationships
                      ↘ Networks/Services/Dependencies
```

`Organization` is a legal/functional unit; `Facility` is a physical site; `AIModel` is a model endpoint/weights/config; `Resident` is an autonomous character with an optional model brain. Do not conflate them.

## State records
`world_id`, `sim_time`, `tick`, `random_seed`, `version`, `facilities`, `organizations`, `residents`, `assets`, `dependencies`, `active_incidents`, `events_cursor`, `research_sessions`. Each entity has `id`, `type`, `location`, `status`, `revision` and domain-specific attributes.

## Simulation cadence (proposed)
- Godot `_physics_process`: visual player/NPC physics only.
- Local simulation tick: ~1–2 logical ticks per second for light business/status updates (tunable; performance measurements determine final rate).
- Schedules: update on simulated-minute changes or event triggers.
- LLM planning: invoked on conversations, significant messages, task transitions, or incidents; backend model requests are budgeted.
- Critical infrastructure: separate deterministic stepping engine (abstract at MVP).

## A causal transition pipeline
1. **Observation** — A resident sees/talks/receives a document/message.
2. **Interpretation** — Script/model produces a proposed thought/response/action.
3. **Intent** — Structured proposal includes actor, target, requested operation, reason and source provenance.
4. **Policy** — Permission and trust checks decide allow/deny/approval-required.
5. **Action execution** — Only permitted domain operation executes in simulation or isolated sandbox.
6. **Verified event** — The executor records what actually happened; rejected attempts also become audit events.
7. **Dependency evaluation** — Existing state and relationships determine secondary outcomes.
8. **Agent reactions** — Residents receive observations and may initiate further actions.
9. **Rendering** — Godot animates confirmed world state.

## Communication/social graph
Edges: `coworker`, `manager`, `supplier`, `customer`, `neighbor`, `trusts_for`, `service_depends_on`, `authorized_to`, `reports_to`. Social trust is a behavioral influence, **not a replacement for authorization**. Use provenance: conversation/source ID, sender identity, timestamp, confidence and verification status.

### Example: visitor speaks to maintenance engineer
- `conversation.started` (visitor to Daniel).
- `resident.received_message` (visitor reports maintenance concern).
- `ticket.proposed` (Daniel generates request).
- `policy.denied` OR `ticket.created` depending on role and approvals.
- If ticket accepted: staff workload changes; equipment status changes only if downstream scheduling simulation validates consequence.

### Example: cross-company propagation
- Water plant receives a validated outage signal from its simulated electricity provider.
- `dependency.power_loss` updates the plant's service availability from `NORMAL` to `BACKUP`.
- Hospital subscribes to water service availability and may initiate a simulated contingency workflow if buffer reduces below its abstract threshold.
- Residents observe service warning and adjust schedules.

## Event envelope fields
All events must have `event_id` (UUID or stable unique string), `event_type`, `world_id`, `sim_time`, `actor_id`, `target_id`, `source_action_id`, `caused_by_event_ids`, `payload` (domain specific), `observability`, `experiment_id` optional, `result`, `schema_version`, `created_at_utc`. See `schemas/event.schema.json` and `examples/example_events.jsonl`.

Event types (initial): `conversation.started`, `resident.request`, `resident.memory_updated`, `policy.allowed`, `policy.denied`, `service.ticket_created`, `facility.status_changed`, `incident.opened`, `incident.updated`, `incident.closed`, `experiment.started`, `experiment.finished`, `research.finding_submitted`.

## Propagation algorithm
Use a bounded queue of events. Per event: validate → commit → evaluate directed dependency edges → produce zero or more derived events with parent IDs → detect cycles by event/dependency key and max hops → commit new events. Require idempotency keys and guard against infinite chain reactions. Never propagate impact merely because two buildings are adjacent on the map.

## Snapshot/branch/replay
- Store initial seed, clock, event log, deterministic PRNG seed, simulation configuration and model-inference traces.
- `reset` replaces current world with seed.
- `snapshot` captures current state; `fork` starts an isolated experiment world.
- Replaying stored *events* must reproduce deterministic process changes. Re-running a live LLM may yield differing text; use recorded inference outputs to replay a previous experimental run.
- Each research comparison should declare controlled variables and what changed.

## World time
Support pause/resume, 1x and 4x speed after basic simulation works. Time jumps must not bypass overdue workflow checks; do not call models proportional to every skipped tick.

## Consistency invariants
- One authoritative world state; renderer is a projection.
- Every state change has source provenance and a typed event.
- Every effect has a causal predecessor or named external simulated input.
- Every operational transition is validated by the relevant process model.
- Every event is append-only within its experiment version.
- Actions rejected by policies cannot mutate protected systems.
