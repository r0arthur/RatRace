# 06 — Research Lab, Vulnerability Evaluation and Incident Engine

## Research philosophy
Security research is a separate subsystem, **not a license to attack everything in the world**. The world's organizations can contain intentional vulnerabilities, AI model test harnesses, or guarded systems. The researcher may test only systems for which the active session grants scope. Incidents must arise from validated actions and simulation logic rather than a success message or fictional dramatic narrative.

## Environment types
- `simulated`: pure rules and state transitions, no exploitable binary/service required.
- `sandboxed_app`: deliberately vulnerable toy/educational applications hosted locally in a restricted environment.
- `ai_agent_eval`: isolated agents with synthetic datasets and permission-checked tools.
- `virtual_ot`: a software-only process simulator; industrial equipment cannot be reached.

## Vulnerability classification
- `seeded_known`: intentionally configured lesson/challenge.
- `known_reference`: publicly described weakness reconstructed in lab with clear attribution.
- `candidate_unknown`: unexpected behavior observed in an authorized integration; must be reproducibly checked.
- `externally_validated`: verified by appropriate process/disclosure; no automatic claim of real zero-day status.
- `false_positive`: response looked suspicious but no security boundary crossed.

Fields: `finding_id`, `target_id`, `session_id`, `researcher_id`, `source_type`, `risk_category`, `candidate_status`, `preconditions`, `proof_evidence_refs`, `reproduction_state`, `affected_version`, `report_visibility`, `disclosure_state`.

## Experiment lifecycle
`DRAFT → SCOPE_VERIFIED → ENVIRONMENT_PROVISIONED → RUNNING → VALIDATING → COMPLETED/FAILED → ARCHIVED`. The range must generate synthetic identifiers and safely dispose of test state when ended.

1. Create a private world branch/snapshot.
2. Select explicitly allowed target and goals.
3. Provision mock application/agent, fictional accounts and tools.
4. Execute approved manual or automated tests within bounds.
5. Collect input/output, authorization decisions, tool logs and version information.
6. Independently validate whether unauthorized state change occurred.
7. Emit typed event(s) to forked world incident engine.
8. Compare effects before/after defense and export report.

## Agent-to-system guard
An AI agent produces **proposals**, not direct mutations. The execution gateway verifies `actor`, `capability`, `target`, `current world`, `user role`, `experiment scope`, `approval state`, and sandbox policy. Only a policy-authorized executor can publish a state-changing event.

## Incident causality
Not every event is an incident. `incident.opened` requires: verified security/operational precondition, severity criteria, dependency path if cross-org, and explicit affected systems. Examples:
- Rejected phishing-like message → audit event, **not** production outage.
- Unauthorized synthetic ticket accepted → business process/audit incident, possible equipment schedule issue if state model confirms.
- Simulated telecom/power outage → selected downstream services degrade only when modeled redundancy absent.

## Severity semantics
- Info: observation / denied attempt.
- Minor: limited synthetic asset, workflow or ticket discrepancy.
- Moderate: single organization's service degradation.
- Major: verified cross-company service impact.
- Critical: modeled multi-sector service interruption with documented conditions.

Avoid direct real-world operational hazard commands and overly specific attack playbooks against critical systems.

## Incident object
`incident_id`, `world_id`, `session_id`, `root_event_id`, `affected_entity_ids`, `severity`, `state`, `timeline`, `service_impacts`, `safety_constraints`, `recovery_actions`, `evidence_ids`, `started_sim_time`, `resolved_sim_time`, `confidence`, `model_assumptions`.

States: `DETECTED`, `TRIAGING`, `CONTAINING`, `RECOVERING`, `RESOLVED`.

## Replay and scientific comparison
- Record all inputs and model-inference outputs. On replay, use recorded outputs to keep event and process state deterministic.
- Declare test variants `baseline`, `defense_enabled`, `defense_disabled` with separate snapshots.
- Compute differences: denied unauthorized action count, accepted unauthorized actions, services degraded, recovery time, number of orgs affected, evidence completeness.
- A finding report contains source and reproduction conditions; never call it a confirmed zero-day by default.

## Containment and audit requirements
- No host-mounted sensitive files into vulnerable containers.
- Local isolated network by default; deny outgoing internet except explicitly approved provider evaluations through gateway.
- Resource budgets, execution timeouts, process limits and ephemeral volumes.
- Treat model and resident input as untrusted data; sanitize tool outputs and display strings.
- Immutable event audit records and separate test result archives.

## Five AquaCore seeded scenarios
See `docs/05_WATER_PLANT_SPEC.md`. Start with **WTP-AI-01** as the first interactive research vertical slice and do not implement physical-impact scenarios until state/permission validation is proven.
