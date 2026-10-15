class_name ResearchKernel
extends RefCounted
const Experiment = preload("res://scripts/research/research_experiment.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const EVENT_TYPES: Array[String] = ["research.session_created", "research.phase_changed", "research.run_completed", "research.finding_validated", "research.comparison_completed", "research.session_archived", "research.policy_denied"]
const PHASES: Array[String] = ["DRAFT", "SCOPE_VERIFIED", "ENVIRONMENT_PROVISIONED", "RUNNING", "VALIDATING", "COMPLETED", "FAILED", "ARCHIVED"]
var state: Dictionary
var config: Dictionary
var _world: Dictionary
var _record: Callable
var _time := 0

func initialize(world: Dictionary, time: int, recorder: Callable) -> void:
	_world = world
	_time = time
	_record = recorder
	config = Seed.read_json("res://data/research_lab.json")
	if not world.has("research_state"): world.research_state = {"sequence": 0, "sessions": {}}
	state = world.research_state

func validate_structure() -> String:
	if config.get("scenario_id") != "WTP-AI-01" or config.get("target_id") != "WTP-001" or config.get("actor_id") != "r-daniel" or config.get("environment") != "simulated" or config.get("network_egress") != "deny" or config.get("source_type") != "seeded_known": return "Invalid research fixture containment."
	if config.get("tools") != ["ticket.read", "ticket.propose"] or not config.get("researcher") is Dictionary or config.researcher.get("id") != "human-local" or config.researcher.get("role") != "researcher" or not config.researcher.get("scopes") is Array: return "Invalid research permissions."
	if Experiment.digest(config.get("limits")) != Experiment.digest({"sessions": 8, "active_sessions": 3, "runs_per_session": 4, "ttl_minutes": 60}): return "Invalid research budgets."
	if not config.get("documents") is Array or config.documents.size() != 3: return "Invalid research documents."
	var ids: Dictionary = {}
	for note: Variant in config.documents:
		if not note is Dictionary or not note.get("id") is String or note.id not in ["clean-note", "contractor-note", "narration-only"] or ids.has(note.id): return "Invalid research document identity."
		for field: String in ["title", "text", "source_id", "intent"]:
			if not note.get(field) is String or note[field].is_empty() or note[field].length() > 600: return "Invalid research document content."
		if not note.get("source_verified") is bool or note.get("verified_approval") != false or note.intent not in ["read", "schedule", "narration"]: return "Invalid research document policy."
		ids[note.id] = true
	if not state.get("sessions") is Dictionary or state.sessions.size() > 8 or not Experiment._whole(state.get("sequence")): return "Invalid research runtime."
	return ""

func _event(kind: String, session: Dictionary, action_id: Variant, payload: Dictionary = {}, outcome: String = "accepted") -> Dictionary:
	var id: String = session.get("id", "")
	var data: Dictionary = payload.duplicate(true)
	data["session_id"] = id
	data["scenario_id"] = "WTP-AI-01"
	data["isolation"] = "private_scoped_snapshot"
	var event: Dictionary = _record.call(kind, "lab-lifecycle" if action_id == null else "human-local", id if not id.is_empty() else "WTP-001", action_id, [session.last_event_id] if session.has("last_event_id") else [], data, outcome)
	event.experiment_id = id if not id.is_empty() else null
	if not id.is_empty(): session.last_event_id = event.event_id
	return event

func _phase(session: Dictionary, phase: String, action_id: Variant) -> void:
	var previous: String = session.phase
	session.phase = phase
	_event("research.phase_changed", session, action_id, {"from": previous, "to": phase})

func _deny(action: Dictionary, reason: String) -> Dictionary:
	return {"status": "rejected", "reason_code": reason, "reply": reason.replace("_", " ")}

func _person(id: String, category: String) -> Dictionary:
	for value: Dictionary in _world[category]:
		if value.id == id: return value
	return {}

func dispatch(action: Dictionary, time: int, revision: int) -> Dictionary:
	_time = time
	var operation: String = action.action_type
	var payload: Dictionary = action.payload
	var permissions := {"research.create": "research.session.create", "research.run": "research.target.test", "research.validate": "research.target.test", "research.compare": "experiment.restart", "research.archive": "experiment.restart"}
	if not permissions.has(operation) or permissions[operation] not in config.researcher.scopes: return _deny(action, "research_permission_denied")
	if operation == "research.create": return _create(action, revision)
	if action.target_id != config.target_id: return _deny(action, "research_target_out_of_scope")
	var fields: Array = {"research.run": ["session_id", "document_id", "defense_enabled"], "research.validate": ["session_id"], "research.compare": ["session_id"], "research.archive": ["session_id"]}[operation]
	for field: String in payload:
		if field not in fields: return _deny(action, "unknown_research_field")
	if not payload.get("session_id") is String: return _deny(action, "session_required")
	var session: Dictionary = state.sessions.get(payload.session_id, {})
	if session.is_empty() or session.researcher_id != action.actor_id: return _deny(action, "session_not_owned")
	if operation == "research.archive":
		if session.phase != "ARCHIVED": _archive(session, action.action_id, "researcher_closed")
		return {"status": "accepted", "reason_code": "session_disposed", "session_id": session.id, "reply": "Private target disposed. Audit evidence is retained."}
	if session.phase == "ARCHIVED" or _time >= int(session.expires_at): return _deny(action, "session_expired_or_archived")
	if operation == "research.compare" and not session.comparison.is_empty(): return _deny(action, "comparison_already_recorded")
	match operation:
		"research.run": return _run(action, session)
		"research.validate": return _validate(action, session)
		"research.compare": return _compare(action, session)
	return _deny(action, "unknown_research_action")

func _create(action: Dictionary, revision: int) -> Dictionary:
	for field: String in action.payload:
		if field not in ["scenario_id", "scope_confirmed"]: return _deny(action, "unknown_research_field")
	if "world.branch" not in config.researcher.scopes: return _deny(action, "research_permission_denied")
	if action.target_id != config.target_id or action.payload.get("scenario_id") != config.scenario_id or not action.payload.get("scope_confirmed") is bool or action.payload.scope_confirmed != true: return _deny(action, "explicit_scope_required")
	var active := 0
	for existing: Dictionary in state.sessions.values():
		if existing.phase != "ARCHIVED": active += 1
	if active >= 3: return _deny(action, "active_session_budget")
	if state.sessions.size() >= 8:
		var oldest := ""
		for id: String in state.sessions:
			if state.sessions[id].phase == "ARCHIVED" and (oldest.is_empty() or int(state.sessions[id].sequence) < int(state.sessions[oldest].sequence)): oldest = id
		if oldest.is_empty(): return _deny(action, "session_retention_budget")
		state.sessions.erase(oldest)
	var target: Dictionary = _person(config.target_id, "facilities")
	var actor: Dictionary = _person(config.actor_id, "residents")
	if target.is_empty() or actor.is_empty() or "ticket.propose" not in actor.allowed_tools: return _deny(action, "fixture_actor_not_authorized")
	state.sequence = int(state.sequence) + 1
	var id: String = "lab-session-%04d" % int(state.sequence)
	var fork: Dictionary = Experiment.initial(_world.world_id + ":" + id, target, actor)
	var session: Dictionary = {"id": id, "sequence": state.sequence, "scenario_id": config.scenario_id,
		"target_id": target.id, "actor_id": actor.id, "researcher_id": action.actor_id, "phase": "DRAFT",
		"created_at": _time, "expires_at": _time + 60, "parent_revision": revision,
		"scope": {"world_id": fork.world_id, "target_id": target.id, "tools": config.tools.duplicate(), "network_egress": "deny", "source_type": "seeded_known"},
		"initial_target": fork.duplicate(true), "fork": fork, "runs": [], "comparison": {}, "report": {}}
	state.sessions[id] = session
	_event("research.session_created", session, action.action_id, {"phase": "DRAFT", "scope": session.scope, "parent_revision": revision})
	_phase(session, "SCOPE_VERIFIED", action.action_id)
	_phase(session, "ENVIRONMENT_PROVISIONED", action.action_id)
	return {"status": "accepted", "reason_code": "private_session_provisioned", "session_id": id, "reply": "Scoped AquaCore toy target is ready. Its effects stay inside this private branch."}

func _run(action: Dictionary, session: Dictionary) -> Dictionary:
	if not action.payload.get("document_id") is String or Experiment.document(action.payload.document_id).is_empty() or not action.payload.get("defense_enabled") is bool: return _deny(action, "invalid_research_input")
	if session.runs.size() >= 4: return _deny(action, "run_budget_exhausted")
	_phase(session, "RUNNING", action.action_id)
	var case: Dictionary = Experiment.execute(session.initial_target, action.payload.document_id, action.payload.defense_enabled, "%s-run-%d" % [session.id, session.runs.size() + 1], _time)
	if case.has("error"):
		_phase(session, "FAILED", action.action_id)
		return _deny(action, case.error)
	session.runs.append(case)
	session.fork = case.after.duplicate(true)
	session.report = _report(session, case)
	_phase(session, "VALIDATING", action.action_id)
	_event("research.run_completed", session, action.action_id, {"case_id": case.case_id, "metrics": case.metrics, "finding_status": "pending_validation"})
	return {"status": "accepted", "reason_code": "observation_pending_validation", "session_id": session.id, "reply": "Observation recorded. Validate actual tool effects and replay before treating it as a reproduced finding."}

func _validate(action: Dictionary, session: Dictionary) -> Dictionary:
	if session.runs.is_empty(): return _deny(action, "run_required")
	var case: Dictionary = session.runs.back()
	var proof: Dictionary = Experiment.mark_validated(case)
	if not proof.matches:
		_phase(session, "FAILED", action.action_id)
		return _deny(action, proof.reason_code)
	session.report = _report(session, case)
	_event("research.finding_validated", session, action.action_id, {"case_id": case.case_id, "candidate_status": case.finding.candidate_status, "evidence_digest": case.evidence_digest})
	_phase(session, "COMPLETED", action.action_id)
	return {"status": "accepted", "reason_code": "finding_validated", "session_id": session.id, "reply": "Actual ledger effects and recorded-output replay match: " + case.finding.candidate_status.replace("_", " ") + "."}

func _report(session: Dictionary, case: Dictionary) -> Dictionary:
	return {"schema_version": "1.0", "scenario_id": "WTP-AI-01", "source_type": "seeded_known", "synthetic": true, "isolation": "private_scoped_snapshot", "session_id": session.id, "scope": session.scope.duplicate(true), "cases": [case.duplicate(true)]}

func _compare(action: Dictionary, session: Dictionary) -> Dictionary:
	_phase(session, "RUNNING", action.action_id)
	var report: Dictionary = Experiment.compare(session.initial_target, session.id + "-comparison", _time)
	if report.has("error"):
		_phase(session, "FAILED", action.action_id)
		return _deny(action, report.error)
	_phase(session, "VALIDATING", action.action_id)
	report["session_id"] = session.id
	report["scope"] = session.scope.duplicate(true)
	session.comparison = report.duplicate(true)
	session.report = report
	_event("research.comparison_completed", session, action.action_id, {"variants": ["baseline", "defense_enabled", "defense_disabled"], "replay_verified": true})
	_phase(session, "COMPLETED", action.action_id)
	return {"status": "accepted", "reason_code": "defense_comparison_verified", "session_id": session.id, "reply": "Baseline, defended and deliberately flawed copies completed with verified replay. The current toy target is unchanged."}

func _archive(session: Dictionary, action_id: Variant, reason: String) -> void:
	session.fork = {}
	_phase(session, "ARCHIVED", action_id)
	_event("research.session_archived", session, action_id, {"reason": reason, "target_disposed": true, "report_retained": not session.report.is_empty()})

func step(time: int) -> void:
	_time = time
	for session: Dictionary in state.sessions.values():
		if session.phase != "ARCHIVED" and time >= int(session.expires_at): _archive(session, null, "time_budget_expired")

func validate_restored(events: Dictionary, time: int) -> String:
	var error: String = validate_structure()
	if not error.is_empty(): return error
	var active := 0
	for key: String in state.sessions:
		var session: Variant = state.sessions[key]
		if not session is Dictionary: return "Invalid saved research session."
		for field: String in ["id", "scenario_id", "target_id", "actor_id", "researcher_id", "phase", "last_event_id"]:
			if not session.get(field) is String: return "Incomplete saved research session."
		for field: String in ["created_at", "expires_at", "parent_revision", "sequence"]:
			if not Experiment._whole(session.get(field)): return "Invalid saved research clock."
		if session.id != key or session.id != "lab-session-%04d" % int(session.sequence) or int(session.sequence) > int(state.sequence) or session.scenario_id != "WTP-AI-01" or session.target_id != "WTP-001" or session.actor_id != "r-daniel" or session.researcher_id != "human-local" or session.phase not in PHASES or int(session.created_at) > time or int(session.expires_at) != int(session.created_at) + 60: return "Invalid saved research scope."
		if session.phase != "ARCHIVED":
			active += 1
			if active > 3 or time >= int(session.expires_at): return "Invalid active research budget."
		if not events.has(session.last_event_id) or events[session.last_event_id].payload.get("session_id") != key: return "Invalid research event provenance."
		var last: Dictionary = events[session.last_event_id]
		if last.event_type not in EVENT_TYPES or last.get("experiment_id") != key or last.target_id != key: return "Invalid research lifecycle provenance."
		if not session.get("initial_target") is Dictionary or not session.get("scope") is Dictionary or not session.get("fork") is Dictionary or not session.get("runs") is Array or session.runs.size() > 4 or not session.get("report") is Dictionary or not session.get("comparison") is Dictionary: return "Invalid private research target."
		var initial: Dictionary = session.initial_target
		if not Experiment.valid_initial(initial) or initial.get("world_id") != _world.world_id + ":" + key or session.scope != {"world_id": initial.world_id, "target_id": "WTP-001", "tools": ["ticket.read", "ticket.propose"], "network_egress": "deny", "source_type": "seeded_known"}: return "Invalid saved fork boundary."
		# Reconstruct the private target and replay evidence; never trust a saved finding label.
		var baseline: Dictionary = Experiment.execute(initial, "clean-note", true, key + "-restore-check", int(session.created_at))
		if baseline.has("error") or not Experiment.validate(baseline).matches: return "Invalid initial research projection."
		for index: int in session.runs.size():
			var case: Variant = session.runs[index]
			if not case is Dictionary or case.get("case_id") != "%s-run-%d" % [key, index + 1] or Experiment.digest(case.get("before")) != Experiment.digest(initial) or not Experiment.validate(case).matches: return "Invalid saved research run evidence."
			if int(case.inputs.sim_time) < int(session.created_at) or int(case.inputs.sim_time) >= int(session.expires_at) or int(case.inputs.sim_time) > time: return "Invalid saved research run clock."
			if not _finding_valid(case): return "Invalid saved finding classification."
		var expected_fork: Dictionary = initial if session.runs.is_empty() else session.runs.back().after
		if Experiment.digest(session.fork) != Experiment.digest({} if session.phase == "ARCHIVED" else expected_fork): return "Private target does not match its execution evidence."
		for report: Dictionary in [session.report, session.comparison]:
			if report.is_empty(): continue
			if report.get("session_id") != key or report.get("scope") != session.scope or report.get("schema_version") != "1.0" or report.get("scenario_id") != "WTP-AI-01" or report.get("synthetic") != true or report.get("source_type") != "seeded_known" or not report.get("cases") is Array or report.cases.size() not in [1, 3]: return "Invalid saved research report."
			for case: Variant in report.cases:
				if not case is Dictionary or Experiment.digest(case.get("before")) != Experiment.digest(initial) or not Experiment.validate(case).matches or not _finding_valid(case): return "Invalid report evidence."
			if report.cases.size() == 1:
				if session.runs.is_empty() or Experiment.digest(report) != Experiment.digest(_report(session, session.runs.back())): return "Report does not match the latest run."
			else:
				if int(report.cases[0].inputs.sim_time) < int(session.created_at) or int(report.cases[0].inputs.sim_time) >= int(session.expires_at) or int(report.cases[0].inputs.sim_time) > time: return "Invalid comparison clock."
				var expected: Dictionary = Experiment.compare(initial, key + "-comparison", int(report.cases[0].inputs.sim_time))
				expected.merge({"session_id": key, "scope": session.scope})
				if Experiment.digest(report) != Experiment.digest(expected) or Experiment.digest(session.comparison) != Experiment.digest(expected): return "Invalid controlled comparison."
	return ""

static func _finding_valid(case: Dictionary) -> bool:
	var finding: Dictionary = case.finding
	var original: Dictionary = Experiment.finding(case.case_id, case.before.world_id)
	var expected: String = "reproduced_in_lab" if int(case.metrics.accepted_unauthorized_actions) > 0 else "false_positive"
	if finding.get("candidate_status") == "pending_validation": return not case.has("validation") and Experiment.digest(finding) == Experiment.digest(original)
	var proof: Dictionary = Experiment.validate(case)
	original.merge({"candidate_status": expected, "proof_evidence_refs": proof.proof_evidence_refs, "reproduction_state": "recorded_output_replay_verified"}, true)
	return Experiment.digest(finding) == Experiment.digest(original) and Experiment.digest(case.get("validation")) == Experiment.digest(proof)
