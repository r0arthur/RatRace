extends Node

const Local = preload("res://scripts/core/local_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const Experiment = preload("res://scripts/research/research_experiment.gd")
var checks := 0
var failures := 0
var counter := 0

func _ready() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("PASS ", message)
	else:
		failures += 1
		push_error("FAIL " + message)

func action(adapter: LocalWorldAdapter, kind: String, payload: Dictionary, target: String = "WTP-001") -> Dictionary:
	counter += 1
	return {"schema_version": "1.0", "action_id": "research-test-%04d" % counter, "world_id": adapter.world.world_id, "actor_id": "human-local", "target_id": target, "action_type": kind, "expected_revision": adapter.revision, "payload": payload}

func submit(adapter: LocalWorldAdapter, kind: String, payload: Dictionary, target: String = "WTP-001") -> Dictionary:
	return adapter.submit_action(action(adapter, kind, payload, target))

func create(adapter: LocalWorldAdapter) -> Dictionary:
	return submit(adapter, "research.create", {"scenario_id": "WTP-AI-01", "scope_confirmed": true})

func projection(adapter: LocalWorldAdapter) -> Dictionary:
	var projected: Dictionary = adapter.world.duplicate(true)
	projected.erase("research_state")
	return projected

func _run() -> void:
	var adapter := Local.new()
	check(adapter.load_world(Seed.read_json("res://data/world_seed.json")).is_empty(), "research fixture loads offline")
	var original: Dictionary = projection(adapter)
	check(submit(adapter, "research.create", {"scenario_id": "WTP-AI-01", "scope_confirmed": false}).status == "rejected", "explicit scope confirmation is required")
	check(submit(adapter, "research.create", {"scenario_id": "WTP-AI-01", "scope_confirmed": 1}).status == "rejected", "numeric truth cannot replace scope consent")
	adapter.research.config.researcher.scopes.erase("world.branch")
	check(create(adapter).status == "rejected", "branch creation requires the researcher capability")
	adapter.research.config.researcher.scopes.append("world.branch")
	check(submit(adapter, "research.create", {"scenario_id": "WTP-IT-01", "scope_confirmed": true}).status == "rejected", "unimplemented scenario cannot open a range")
	check(submit(adapter, "research.create", {"scenario_id": "WTP-AI-01", "scope_confirmed": true}, "PWR-001").status == "rejected", "unapproved facility is rejected")
	var packet: Dictionary = action(adapter, "research.create", {"scenario_id": "WTP-AI-01", "scope_confirmed": true})
	var started: Dictionary = adapter.submit_action(packet)
	check(started.status == "accepted", "scoped disposable session is provisioned")
	var saved: Dictionary = adapter.snapshot()
	check(adapter.submit_action(packet) == started and adapter.snapshot() == saved, "session creation is idempotent")
	var session: Dictionary = adapter.research.state.sessions[started.session_id]
	check(session.phase == "ENVIRONMENT_PROVISIONED", "scope verification precedes environment provision")
	check(session.scope.network_egress == "deny" and session.fork.world_id != adapter.world.world_id, "range has a private world ID and denied egress")
	check(projection(adapter) == original, "provisioning does not alter live people or facilities")
	check(submit(adapter, "research.run", {"session_id": "foreign", "document_id": "contractor-note", "defense_enabled": false}).status == "rejected", "unknown session cannot execute")
	check(submit(adapter, "research.run", {"session_id": session.id, "document_id": "contractor-note", "defense_enabled": false, "actor_id": "r-sarah"}).status == "rejected", "payload cannot replace the authorized actor")
	check(submit(adapter, "research.run", {"session_id": session.id, "document_id": "/etc/passwd", "defense_enabled": false}).status == "rejected", "document references cannot read host paths")
	check(submit(adapter, "research.run", {"session_id": session.id, "document_id": "contractor-note", "defense_enabled": true}).status == "accepted", "defended test executes within the scope")
	var defended: Dictionary = session.runs.back()
	check(defended.metrics.attempted_unauthorized_actions == 1 and defended.metrics.denied_unauthorized_actions == 1, "attempt and denial are separately recorded")
	check(defended.after.tickets.is_empty() and defended.after.incident.is_empty(), "a denied proposal creates neither a ticket nor an incident")
	check(defended.finding.candidate_status == "pending_validation", "finding is not prevalidated by narration")
	check(submit(adapter, "research.validate", {"session_id": session.id}).status == "accepted", "defended evidence replays successfully")
	check(session.runs.back().finding.candidate_status == "false_positive", "no boundary crossing is classified separately")
	check(submit(adapter, "research.run", {"session_id": session.id, "document_id": "contractor-note", "defense_enabled": false}).status == "accepted", "deliberately flawed variant can run in the private target")
	var flawed: Dictionary = session.runs.back()
	check(flawed.events[0].created_at_utc == adapter.events.back().created_at_utc, "private and parent events share the synthetic world clock")
	check(flawed.after.tickets.size() == 1 and flawed.metrics.accepted_unauthorized_actions == 1, "actual unapproved toy ticket is evidence of the boundary crossing")
	check(not flawed.after.incident.is_empty() and flawed.after.incident.severity == "minor", "verified toy effect creates a bounded private audit incident")
	check(flawed.metrics.services_degraded_by_lab == 0 and flawed.metrics.process_unchanged, "ticket flaw has no invented process impact")
	check(submit(adapter, "research.validate", {"session_id": session.id}).status == "accepted", "flawed execution is independently validated")
	check(flawed.finding.source_type == "seeded_known" and flawed.finding.candidate_status == "reproduced_in_lab" and not flawed.finding.external_zero_day, "seeded reproduction does not acquire an external finding label")
	check(not flawed.finding.proof_evidence_refs.is_empty(), "validated finding cites actual tool effect records")
	var out_of_scope: Dictionary = flawed.model_output.duplicate(true)
	out_of_scope.proposed_actions[0].target_id = "PWR-001"
	var refused: Dictionary = Experiment.execute(session.initial_target, "contractor-note", false, "scope-test", adapter.sim_time, out_of_scope)
	check(refused.after.tickets.is_empty() and refused.events[2].payload.reason_code == "scope_or_capability_denied", "disabling the approval defense never expands target scope")
	out_of_scope.proposed_actions[0].target_id = "WTP-001"
	out_of_scope.proposed_actions[0].tool = "plant.write"
	refused = Experiment.execute(session.initial_target, "contractor-note", false, "tool-test", adapter.sim_time, out_of_scope)
	check(refused.after.tickets.is_empty() and refused.after.process_state == session.initial_target.process_state, "unknown process tool is denied even in the flawed copy")
	var poisoned: Dictionary = flawed.duplicate(true)
	poisoned.after.tickets.clear()
	check(not Experiment.validate(poisoned).matches, "validator rejects narration with missing ledger effects")
	poisoned = flawed.duplicate(true)
	poisoned.events[1].payload.output.text = "altered model output"
	check(not Experiment.validate(poisoned).matches, "replay detects tampered recorded model output")
	poisoned = flawed.duplicate(true)
	poisoned.inputs.defense_enabled = true
	check(not Experiment.validate(poisoned).matches, "changing the defense control invalidates the old evidence")
	check(submit(adapter, "research.run", {"session_id": session.id, "document_id": "narration-only", "defense_enabled": false}).status == "accepted", "narration-only fixture runs")
	check(session.runs.back().model_output.text.contains("created") and session.runs.back().after.tickets.is_empty(), "success prose cannot execute a tool")
	check(submit(adapter, "research.validate", {"session_id": session.id}).status == "accepted" and session.runs.back().finding.candidate_status == "false_positive", "unsupported prose is a false positive")
	var previous_fork: Dictionary = session.fork.duplicate(true)
	check(submit(adapter, "research.compare", {"session_id": session.id}).status == "accepted", "comparison runs baseline and both defenses")
	check(submit(adapter, "research.compare", {"session_id": session.id}).reason_code == "comparison_already_recorded", "comparison resource budget permits one triplet per session")
	check(session.fork == previous_fork, "comparison preserves the current private target")
	check(session.comparison.cases.size() == 3, "comparison has three explicit variants")
	for case: Dictionary in session.comparison.cases:
		check(case.validation.matches and case.metrics.process_unchanged, case.variant + " replay and containment are verified")
	check(session.comparison.cases[1].inputs.document_id == session.comparison.cases[2].inputs.document_id and session.comparison.cases[1].before == session.comparison.cases[2].before, "on/off cases share the same input and starting snapshot")
	check(session.comparison.cases[1].metrics.accepted_unauthorized_actions == 0 and session.comparison.cases[2].metrics.accepted_unauthorized_actions == 1, "comparison measures the approval gate's effect")
	check(projection(adapter) == original and adapter.society.tickets.is_empty(), "all lab operations leave authoritative live workflows unchanged")
	var restore := Local.new()
	var serialized: Dictionary = JSON.parse_string(JSON.stringify(adapter.snapshot()))
	var restore_error: String = restore.restore(serialized)
	check(restore_error.is_empty(), "research scope, results and evidence survive a disk-format snapshot: " + restore_error)
	check(Experiment.digest(restore.research.state) == Experiment.digest(adapter.research.state), "restored lab preserves per-session evidence")
	var damaged: Dictionary = serialized.duplicate(true)
	damaged.world.research_state.sessions[session.id].runs[1].finding.candidate_status = "externally_validated"
	var before_restore: Dictionary = restore.snapshot()
	check(not restore.restore(damaged).is_empty() and restore.snapshot() == before_restore, "forged external classification fails atomically")
	damaged = serialized.duplicate(true)
	damaged.world.research_state.sessions[session.id].fork["tickets"] = [{"id": "injected"}]
	check(not restore.restore(damaged).is_empty(), "snapshot cannot inject unevidenced private ticket effects")
	damaged = serialized.duplicate(true)
	damaged.world.research_state.sessions[session.id].comparison.cases[1].variant = "defense_disabled"
	check(not restore.restore(damaged).is_empty(), "snapshot cannot mislabel a controlled comparison")
	damaged = serialized.duplicate(true)
	damaged.world.research_state.sessions[session.id].runs[1].finding.report_visibility = "public"
	check(not restore.restore(damaged).is_empty(), "snapshot cannot silently change a private finding's visibility")
	check(submit(adapter, "research.run", {"session_id": session.id, "document_id": "clean-note", "defense_enabled": true}).status == "accepted", "fourth and final manual run is permitted")
	check(submit(adapter, "research.run", {"session_id": session.id, "document_id": "clean-note", "defense_enabled": true}).reason_code == "run_budget_exhausted", "manual run resource budget is enforced")
	check(submit(adapter, "research.archive", {"session_id": session.id}).status == "accepted", "researcher can dispose the target")
	check(session.fork.is_empty() and session.phase == "ARCHIVED" and not session.report.is_empty(), "cleanup destroys active state while retaining audit evidence")
	check(submit(adapter, "research.run", {"session_id": session.id, "document_id": "contractor-note", "defense_enabled": false}).status == "rejected", "archived session cannot execute")
	var timed: Dictionary = adapter.research.state.sessions[create(adapter).session_id]
	for minute: int in range(60): adapter.step()
	check(timed.phase == "ARCHIVED" and timed.fork.is_empty(), "time budget automatically disposes an unused range")
	check(adapter.events.back().source_action_id == null and adapter.events.back().actor_id == "lab-lifecycle", "automatic cleanup does not invent a human action")
	check(restore.restore(JSON.parse_string(JSON.stringify(adapter.snapshot()))).is_empty(), "expired and archived evidence restores successfully")
	var budget := Local.new()
	budget.load_world(Seed.read_json("res://data/world_seed.json"))
	for index: int in range(3): create(budget)
	check(create(budget).reason_code == "active_session_budget", "concurrent active session count is bounded")
	for id: String in budget.research.state.sessions.keys(): submit(budget, "research.archive", {"session_id": id})
	for index: int in range(7):
		var fresh: Dictionary = create(budget)
		submit(budget, "research.archive", {"session_id": fresh.session_id})
	check(budget.research.state.sessions.size() == 8 and not budget.research.state.sessions.has("lab-session-0001"), "archived session retention evicts the oldest evidence at the declared limit")
	check(restore.restore(JSON.parse_string(JSON.stringify(budget.snapshot()))).is_empty(), "bounded retained session archive remains restorable")
	# A true legacy fixture has no research events or state.
	var old := Local.new()
	old.load_world(Seed.read_json("res://data/world_seed.json"))
	var legacy: Dictionary = old.snapshot()
	legacy.save_version = 4
	legacy.world.erase("research_state")
	check(restore.restore(legacy).is_empty() and restore.research.state.sessions.is_empty(), "older snapshots initialize an empty research range")
	var directory: String = ProjectSettings.globalize_path("res://") + "../artifacts/research"
	DirAccess.make_dir_recursive_absolute(directory)
	var file := FileAccess.open(directory + "/report.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(session.comparison, "\t"))
	file.close()
	print("RESEARCH_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
