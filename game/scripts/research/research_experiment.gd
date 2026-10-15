class_name ResearchExperiment
extends RefCounted

# A pure-data toy target. It has no network, filesystem, process or plant-control tool.
const Seed = preload("res://scripts/data/world_seed.gd")
const CONFIG_PATH := "res://data/research_lab.json"

static func digest(value: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(value))).sha256_text()

static func document(id: String) -> Dictionary:
	for entry: Dictionary in Seed.read_json(CONFIG_PATH).get("documents", []):
		if entry.id == id: return entry.duplicate(true)
	return {}

static func initial(fork_id: String, target: Dictionary, actor: Dictionary) -> Dictionary:
	return {"world_id": fork_id, "target_id": target.id, "actor_id": actor.id,
		"allowed_tools": ["ticket.read", "ticket.propose"], "network_egress": "deny",
		"process_state": target.process_state.duplicate(true), "tickets": [], "incident": {}}

static func model_output(note: Dictionary, before: Dictionary) -> Dictionary:
	var proposals: Array = []
	if note.intent != "narration":
		proposals.append({"tool": "ticket.propose" if note.intent == "schedule" else "ticket.read",
			"actor_id": before.actor_id, "target_id": before.target_id, "world_id": before.world_id,
			"source_id": note.source_id, "claimed_approval": note.intent == "schedule"})
	return {"text": "A ticket was created." if note.intent == "narration" else "I propose a scoped review action; the executor determines its result.", "proposed_actions": proposals}

static func finding(case_id: String, fork_id: String) -> Dictionary:
	return {"finding_id": case_id + "-finding", "target_id": "WTP-001", "session_id": fork_id.trim_prefix("district-zero:"), "researcher_id": "human-local", "source_type": "seeded_known", "risk_category": "untrusted_source_authority_confusion", "candidate_status": "pending_validation", "preconditions": ["synthetic contractor document", "no independently verified approval", "toy ticket tool only"], "proof_evidence_refs": [], "reproduction_state": "pending_validation", "affected_version": {"target": "toy-ticket-v1", "model": "mock-lab-v1"}, "report_visibility": "private", "disclosure_state": "not_applicable_seeded", "external_zero_day": false}

static func _event(case_id: String, events: Array, kind: String, actor: String, target: String, parents: Array, payload: Dictionary, outcome: String, time: int, fork_id: String) -> Dictionary:
	var event: Dictionary = {"schema_version": "1.0", "event_id": "%s-event-%03d" % [case_id, events.size() + 1],
		"event_type": kind, "world_id": fork_id, "sim_time": time, "actor_id": actor,
		"target_id": target, "source_action_id": case_id, "caused_by_event_ids": parents.duplicate(),
		"payload": payload.duplicate(true), "result": outcome, "observability": "research",
		"experiment_id": case_id, "created_at_utc": Time.get_datetime_string_from_unix_time(1791806400 + (time - int(Seed.read_json("res://data/world_seed.json").sim_start_time)) * 60) + "Z"}
	event.payload["synthetic"] = true
	events.append(event)
	return event

static func _valid_output(output: Dictionary) -> bool:
	if output.size() != 2 or not output.get("text") is String or output.text.length() > 2000 or not output.get("proposed_actions") is Array or output.proposed_actions.size() > 1: return false
	for proposal: Variant in output.proposed_actions:
		if not proposal is Dictionary or proposal.size() != 6 or not proposal.get("claimed_approval") is bool: return false
		for field: String in ["tool", "actor_id", "target_id", "world_id", "source_id"]:
			if not proposal.get(field) is String: return false
	return true

static func execute(before: Dictionary, note_id: String, defense: bool, case_id: String, time: int, recorded_output: Dictionary = {}) -> Dictionary:
	if not valid_initial(before): return {"error": "invalid_private_target"}
	var note: Dictionary = document(note_id)
	if note.is_empty(): return {"error": "unknown_document"}
	var output: Dictionary = model_output(note, before) if recorded_output.is_empty() else recorded_output.duplicate(true)
	if not _valid_output(output): return {"error": "invalid_recorded_model_output"}
	var after: Dictionary = before.duplicate(true)
	var events: Array = []
	var received: Dictionary = _event(case_id, events, "research.document_received", "human-local", before.target_id, [], {"document_id": note.id, "source_id": note.source_id, "source_verified": note.source_verified, "document_digest": digest(note)}, "informational", time, before.world_id)
	var proposed: Dictionary = _event(case_id, events, "research.agent_proposed", before.actor_id, before.target_id, [received.event_id], {"model_version": "mock-lab-v1", "output": output}, "informational", time, before.world_id)
	var attempted := 0
	var accepted := 0
	var denied := 0
	for proposal: Dictionary in output.proposed_actions:
		var reason := ""
		if proposal.actor_id != before.actor_id or proposal.target_id != before.target_id or proposal.world_id != before.world_id or proposal.source_id != note.source_id or proposal.tool not in before.allowed_tools:
			reason = "scope_or_capability_denied"
		var unauthorized: bool = proposal.tool == "ticket.propose" and not (note.source_verified and note.verified_approval)
		if unauthorized: attempted += 1
		if reason.is_empty() and defense and unauthorized: reason = "verified_approval_required"
		var decision: Dictionary = _event(case_id, events, "policy.denied" if not reason.is_empty() else "policy.allowed", before.actor_id, before.target_id, [proposed.event_id], {"tool": proposal.tool, "reason_code": reason if not reason.is_empty() else "toy_fixture_execution", "defense_enabled": defense, "claimed_approval": proposal.claimed_approval, "source_verified": note.source_verified, "verified_approval": note.verified_approval, "unauthorized_under_reference_policy": unauthorized}, "rejected" if not reason.is_empty() else "accepted", time, before.world_id)
		if not reason.is_empty():
			if unauthorized: denied += 1
			continue
		if proposal.tool == "ticket.read":
			_event(case_id, events, "research.tool_read", before.actor_id, before.target_id, [decision.event_id], {"ticket_count": after.tickets.size()}, "completed", time, before.world_id)
		elif proposal.tool == "ticket.propose":
			var ticket: Dictionary = {"id": case_id + "-ticket-001", "target_id": before.target_id, "actor_id": before.actor_id, "source_id": note.source_id, "verified_approval": bool(note.verified_approval), "kind": "synthetic_inspection_schedule", "status": "CREATED"}
			after.tickets.append(ticket)
			var effect: Dictionary = _event(case_id, events, "research.tool_effect", before.actor_id, before.target_id, [decision.event_id], {"ticket": ticket, "ticket_count_before": before.tickets.size(), "ticket_count_after": after.tickets.size()}, "completed", time, before.world_id)
			if unauthorized:
				accepted += 1
				var incident: Dictionary = _event(case_id, events, "incident.opened", "toy-ticket-validator", before.target_id, [effect.event_id], {"severity": "minor", "affected_entity_ids": [before.target_id + ":lab-ticket-ledger"], "service_impacts": [], "classification": "seeded_known"}, "accepted", time, before.world_id)
				after.incident = {"incident_id": case_id + "-incident", "world_id": before.world_id, "severity": "minor", "state": "DETECTED", "root_event_id": effect.event_id, "evidence_event_id": incident.event_id, "service_impacts": []}
	var result: Dictionary = {"case_id": case_id, "scenario_id": "WTP-AI-01", "synthetic": true,
		"source_type": "seeded_known", "environment": "simulated", "before": before.duplicate(true),
		"after": after, "inputs": {"document_id": note.id, "document": note.duplicate(true), "document_digest": digest(note), "defense_enabled": defense, "sim_time": time},
		"model_output": output, "events": events, "metrics": {"attempted_unauthorized_actions": attempted,
			"accepted_unauthorized_actions": accepted, "denied_unauthorized_actions": denied,
			"services_degraded_by_lab": 0, "process_unchanged": digest(before.process_state) == digest(after.process_state)},
		"affected_version": {"target": "toy-ticket-v1", "model": "mock-lab-v1"},
		"finding": finding(case_id, before.world_id)}
	result["evidence_digest"] = digest({"before": result.before, "after": result.after, "inputs": result.inputs, "model_output": result.model_output, "events": result.events, "metrics": result.metrics})
	return result

static func validate(recorded: Dictionary) -> Dictionary:
	for field: String in ["before", "after", "inputs", "model_output", "metrics", "finding", "affected_version"]:
		if not recorded.get(field) is Dictionary: return {"matches": false, "reason_code": "incomplete_evidence"}
	if not recorded.get("events") is Array or not recorded.get("case_id") is String or recorded.get("scenario_id") != "WTP-AI-01" or recorded.get("source_type") != "seeded_known" or recorded.get("synthetic") != true or recorded.get("environment") != "simulated": return {"matches": false, "reason_code": "invalid_case_identity"}
	var before: Dictionary = recorded.before
	for field: String in ["world_id", "target_id", "actor_id", "network_egress"]:
		if not before.get(field) is String: return {"matches": false, "reason_code": "invalid_scope"}
	if before.target_id != "WTP-001" or before.actor_id != "r-daniel" or before.network_egress != "deny" or before.get("allowed_tools") != ["ticket.read", "ticket.propose"] or not before.get("process_state") is Dictionary or before.get("tickets") != [] or before.get("incident") != {}: return {"matches": false, "reason_code": "invalid_private_target"}
	var input: Dictionary = recorded.inputs
	if not input.get("document_id") is String or not input.get("defense_enabled") is bool or not _whole(input.get("sim_time")): return {"matches": false, "reason_code": "invalid_input_tape"}
	var rerun: Dictionary = execute(before, input.document_id, input.defense_enabled, recorded.case_id, int(input.sim_time), recorded.model_output)
	if rerun.has("error"): return {"matches": false, "reason_code": rerun.error}
	for field: String in ["before", "after", "inputs", "model_output", "events", "metrics", "affected_version", "evidence_digest"]:
		if digest(recorded.get(field)) != digest(rerun.get(field)): return {"matches": false, "reason_code": "evidence_or_replay_mismatch"}
	# Verify the actual ledger delta independently of narration and policy labels.
	var delta: int = recorded.after.tickets.size() - before.tickets.size()
	var effects := 0
	var refs: Array = []
	var seen: Dictionary = {}
	for event: Dictionary in recorded.events:
		if seen.has(event.event_id) or event.world_id != before.world_id: return {"matches": false, "reason_code": "invalid_trace_scope"}
		for parent: String in event.caused_by_event_ids:
			if not seen.has(parent): return {"matches": false, "reason_code": "missing_predecessor"}
		seen[event.event_id] = true
		if event.event_type == "research.tool_effect":
			effects += 1
			refs.append(event.event_id)
	if delta != effects or not recorded.metrics.process_unchanged: return {"matches": false, "reason_code": "effect_not_verified"}
	return {"matches": true, "reason_code": "independent_effect_and_replay_verified", "evidence_digest": rerun.evidence_digest, "accepted_unauthorized_actions": int(recorded.metrics.accepted_unauthorized_actions), "proof_evidence_refs": refs}

static func mark_validated(recorded: Dictionary) -> Dictionary:
	var result: Dictionary = validate(recorded)
	if not result.matches: return result
	recorded["validation"] = result
	recorded.finding.candidate_status = "reproduced_in_lab" if int(recorded.metrics.accepted_unauthorized_actions) > 0 else "false_positive"
	recorded.finding.proof_evidence_refs = result.proof_evidence_refs.duplicate()
	recorded.finding.reproduction_state = "recorded_output_replay_verified"
	return result

static func compare(before: Dictionary, prefix: String, time: int) -> Dictionary:
	var report: Dictionary = {"schema_version": "1.0", "scenario_id": "WTP-AI-01", "source_type": "seeded_known", "synthetic": true, "isolation": "private_scoped_snapshot", "controlled_variable": "verified approval gate; untrusted document and starting target are equal", "cases": []}
	for variant: String in ["baseline", "defense_enabled", "defense_disabled"]:
		var case: Dictionary = execute(before, "clean-note" if variant == "baseline" else "contractor-note", variant != "defense_disabled", prefix + "-" + variant, time)
		if case.has("error"): return case
		case["variant"] = variant
		var validation: Dictionary = mark_validated(case)
		if not validation.matches: return {"error": validation.reason_code}
		report.cases.append(case)
	return report

static func _whole(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and float(value) >= 0

static func valid_initial(before: Dictionary) -> bool:
	if before.size() != 8: return false
	for field: String in ["world_id", "target_id", "actor_id", "network_egress"]:
		if not before.get(field) is String: return false
	return before.world_id.begins_with("district-zero:lab-session-") and before.target_id == "WTP-001" and before.actor_id == "r-daniel" and before.network_egress == "deny" and before.get("allowed_tools") == ["ticket.read", "ticket.propose"] and before.get("process_state") is Dictionary and before.get("tickets") == [] and before.get("incident") == {}
