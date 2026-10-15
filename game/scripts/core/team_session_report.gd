class_name TeamSessionReport
extends RefCounted

const MAX_PAYLOAD := 262144
const MAX_FILE := 524288
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const OBJECTIVE_FIELDS: Array = ["id", "run_id", "region_id", "root_event_id", "created_by", "owner_id", "status", "completed_event_id"]
const RECEIPT_FIELDS: Array = ["commit_id", "epoch", "generation", "world_revision", "sim_time", "researcher_id", "role", "execution_id", "operation", "target_id", "committed_event_ids"]

static func matches(value: Variant, expression: String) -> bool:
	if not value is String: return false
	var pattern := RegEx.new()
	pattern.compile(expression)
	return pattern.search(value) != null

static func count_ok(value: Variant) -> bool:
	return LocalWorldAdapter.whole_number(value) and float(value) >= 0 and float(value) <= 2147483647

static func objective_ok(item: Variant) -> bool:
	if not Fixture.closed(item, OBJECTIVE_FIELDS): return false
	if not matches(item.id, "^objective-[0-9]{4}$") or not matches(item.run_id, "^REG-[0-9]{4}$") or not matches(item.region_id, "^region-[a-z0-9-]{1,60}$") or not matches(item.root_event_id, "^evt-[0-9]{6,10}$"): return false
	for key: String in ["created_by", "owner_id"]:
		if not matches(item[key], "^researcher-[a-z0-9-]{1,40}$"): return false
	if item.status not in ["OPEN", "COMPLETED", "CANCELLED"] or not item.completed_event_id is String: return false
	return matches(item.completed_event_id, "^evt-[0-9]{6,10}$") if item.status == "COMPLETED" else item.completed_event_id.is_empty()

static func receipt_ok(receipt: Variant, data: Dictionary) -> bool:
	if not Fixture.closed(receipt, RECEIPT_FIELDS): return false
	for key: String in ["commit_id", "epoch", "generation", "world_revision", "sim_time"]:
		if not count_ok(receipt[key]): return false
	if receipt.commit_id < 1 or receipt.epoch != data.epoch or receipt.generation != data.generation or receipt.commit_id > data.through_commit: return false
	if receipt.role != "operator" or not matches(receipt.researcher_id, "^researcher-[a-z0-9-]{1,40}$") or not matches(receipt.execution_id, "^researcher-[a-z0-9-]{1,40}:[a-f0-9]{40}$") or not receipt.execution_id.begins_with(receipt.researcher_id + ":"): return false
	if receipt.operation not in ["regional.start", "coordination.create", "coordination.transfer", "coordination.claim", "coordination.cancel", "coordination.complete"] or not matches(receipt.target_id, "^(objective-[0-9]{4}|region-[a-z0-9-]{1,60})$"): return false
	if not receipt.committed_event_ids is Array or receipt.committed_event_ids.size() > 32: return false
	for id: Variant in receipt.committed_event_ids:
		if not matches(id, "^evt-[0-9]{6,10}$"): return false
	return true

static func event_ok(event: Variant, data: Dictionary, root: bool) -> bool:
	if not Fixture.closed(event, ["commit_id", "event_id", "event_type", "sim_time", "actor_id", "target_id", "run_id", "source_action_id", "scenario_id"]): return false
	if not count_ok(event.commit_id) or event.commit_id < 1 or event.commit_id > data.through_commit or not count_ok(event.sim_time): return false
	if not matches(event.event_id, "^evt-[0-9]{6,10}$") or event.target_id != data.objective.region_id or event.run_id != data.objective.run_id: return false
	if event.event_type != ("regional.exercise_started" if root else "regional.exercise_closed") or event.actor_id != ("human-local" if root else "regional-engine"): return false
	if event.scenario_id != (data.scenario_id if root else null): return false
	return matches(event.source_action_id, "^researcher-[a-z0-9-]{1,40}:[a-f0-9]{40}$") if root else event.source_action_id == ""

static func valid(data: Variant) -> bool:
	if not Fixture.closed(data, ["schema_version", "kind", "world_id", "provenance", "verification", "epoch", "generation", "through_commit", "objective", "history", "start_receipt", "root_event", "closure_event", "scenario_id"]): return false
	if data.schema_version != "1.0" or data.kind != "team_session_report" or data.world_id != "district-zero" or data.provenance != "synthetic_backend_recording" or data.verification != "consistency_only_unsigned": return false
	for key: String in ["epoch", "generation", "through_commit"]:
		if not count_ok(data[key]): return false
	if data.scenario_id not in ["REGION-GRID-01", "REGION-COMMS-01", "REGION-CAPACITY-01"] or not objective_ok(data.objective): return false
	if not data.history is Array or data.history.is_empty() or data.history.size() > 128: return false
	if not receipt_ok(data.start_receipt, data) or not event_ok(data.root_event, data, true): return false
	var item: Dictionary = data.objective
	var root: Dictionary = data.root_event
	var start: Dictionary = data.start_receipt
	if start.operation != "regional.start" or start.researcher_id != item.created_by or start.target_id != item.region_id or start.commit_id != root.commit_id or start.execution_id != root.source_action_id or not root.event_id in start.committed_event_ids or root.event_id != item.root_event_id or root.sim_time != start.sim_time: return false
	if data.closure_event != null:
		if not event_ok(data.closure_event, data, false): return false
		if data.closure_event.event_id == root.event_id or data.closure_event.sim_time < root.sim_time or data.closure_event.commit_id < root.commit_id: return false
	var previous: Dictionary = {}
	var revision := 0
	var last_commit: int = int(start.commit_id)
	var last_time: int = int(start.sim_time)
	var last_world: int = int(start.world_revision)
	for entry: Variant in data.history:
		if not Fixture.closed(entry, ["board_revision", "objective", "receipt"]) or not count_ok(entry.board_revision) or entry.board_revision <= revision or not objective_ok(entry.objective) or not receipt_ok(entry.receipt, data): return false
		var current: Dictionary = entry.objective
		var receipt: Dictionary = entry.receipt
		if receipt.commit_id <= last_commit or receipt.world_revision < last_world or receipt.sim_time < last_time or receipt.target_id != item.id or not receipt.committed_event_ids.is_empty(): return false
		for key: String in ["id", "run_id", "region_id", "root_event_id", "created_by"]:
			if current[key] != item[key]: return false
		if previous.is_empty():
			if receipt.operation != "coordination.create" or current.status != "OPEN" or current.owner_id != current.created_by or current.owner_id != receipt.researcher_id: return false
		else:
			if previous.status != "OPEN": return false
			if receipt.operation in ["coordination.transfer", "coordination.claim"]:
				if current.status != "OPEN" or current.owner_id == previous.owner_id or receipt.researcher_id != (previous.owner_id if receipt.operation == "coordination.transfer" else current.owner_id): return false
			else:
				if current.owner_id != previous.owner_id or receipt.researcher_id != current.owner_id: return false
				if receipt.operation == "coordination.complete":
					if data.closure_event == null or current.status != "COMPLETED" or current.completed_event_id != data.closure_event.event_id or receipt.commit_id < data.closure_event.commit_id or receipt.sim_time < data.closure_event.sim_time: return false
				elif receipt.operation != "coordination.cancel" or current.status != "CANCELLED": return false
		previous = current
		revision = int(entry.board_revision)
		last_commit = int(receipt.commit_id)
		last_time = int(receipt.sim_time)
		last_world = int(receipt.world_revision)
	return previous == item

static func normalize(value: Variant) -> Variant:
	# Godot parses JSON numbers as floats; normalize validated whole counters for canonical encoding.
	if value is float and LocalWorldAdapter.whole_number(value): return int(value)
	if value is Array:
		var result: Array = []
		for entry: Variant in value: result.append(normalize(entry))
		return result
	if value is Dictionary:
		var result: Dictionary = {}
		for key: String in value: result[key] = normalize(value[key])
		return result
	return value

static func parse(value: Variant) -> Dictionary:
	if not Fixture.closed(value, ["schema_version", "payload_json", "sha256"]) or value.schema_version != "1.0" or not value.payload_json is String or not matches(value.sha256, "^[a-f0-9]{64}$"): return {"error": "Invalid report file"}
	if value.payload_json.to_utf8_buffer().size() > MAX_PAYLOAD or value.payload_json.sha256_text() != value.sha256: return {"error": "Report checksum mismatch"}
	var data: Variant = JSON.parse_string(value.payload_json)
	if not valid(data): return {"error": "Report evidence is inconsistent"}
	data = normalize(data)
	if JSON.stringify(data, "", true) != value.payload_json: return {"error": "Report evidence is inconsistent"}
	return {"error": "", "data": data}

static func summary(data: Dictionary) -> String:
	var lines: Array[String] = ["UNSIGNED SYNTHETIC REPORT / consistency checks passed", "%s / epoch %d / %s" % [data.objective.id, data.epoch, data.objective.status], "Exercise: %s / %s / %s" % [data.objective.run_id, data.objective.region_id, data.scenario_id], "Recorded owner: " + data.objective.owner_id, "Start evidence: " + data.root_event.event_id]
	lines.append("Closure evidence: " + data.closure_event.event_id if data.closure_event != null else "Closure evidence: pending")
	for step: Dictionary in data.history:
		lines.append("Commit %d / %s / %s → %s" % [step.receipt.commit_id, step.receipt.operation.trim_prefix("coordination.").capitalize(), step.receipt.researcher_id, step.objective.owner_id])
	lines.append("Read-only record. Import does not grant ownership or change the world.")
	return "\n".join(lines)
