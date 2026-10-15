class_name TeamObjectives
extends RefCounted

const Fixture = preload("res://scripts/builder/builder_fixture.gd")

static func core_signature(board: Dictionary) -> String:
	var core: Dictionary = board.duplicate(true)
	for row: Dictionary in core.objectives:
		row.erase("phase")
		row.erase("closure_event_id")
	return Fixture.signature(core)

static func valid(board: Variant, snapshot: Dictionary) -> bool:
	if not Fixture.closed(board, ["schema_version", "revision", "sequence", "objectives"]) or board.schema_version != "1.0": return false
	if not LocalWorldAdapter.whole_number(board.revision) or int(board.revision) < 0 or int(board.revision) > 2147483647 or not LocalWorldAdapter.whole_number(board.sequence) or int(board.sequence) < 0 or int(board.sequence) > 9999 or int(board.sequence) > int(board.revision): return false
	if not board.objectives is Array or board.objectives.size() > 16: return false
	var world: Variant = snapshot.get("world")
	if not world is Dictionary or not world.get("regional_state") is Dictionary or not world.regional_state.get("runs") is Dictionary: return false
	var ids: Array = []
	var runs: Array = []
	var pattern := RegEx.new()
	pattern.compile("^objective-[0-9]{4}$")
	for item: Variant in board.objectives:
		if not Fixture.closed(item, ["id", "run_id", "region_id", "root_event_id", "created_by", "owner_id", "status", "completed_event_id", "phase", "closure_event_id"]): return false
		for key: String in item:
			if not item[key] is String or item[key].length() > 100: return false
		if pattern.search(item.id) == null or int(item.id.trim_prefix("objective-")) < 1 or int(item.id.trim_prefix("objective-")) > int(board.sequence) or item.id in ids or item.run_id in runs: return false
		for key: String in ["created_by", "owner_id"]:
			if not ResearcherSession.valid({"mode": "shared", "researcher_id": item[key], "display_name": "Owner", "role": "operator", "can_mutate": true}): return false
		var run: Variant = world.regional_state.runs.get(item.run_id)
		if not run is Dictionary or item.region_id != run.get("region_id") or item.root_event_id != run.get("root_event_id") or item.phase != run.get("phase") or item.closure_event_id != run.get("closed_event_id"): return false
		if item.status not in ["OPEN", "COMPLETED", "CANCELLED"] or item.phase not in ["ACTIVE", "RECOVERING", "RESOLVED"]: return false
		if item.status == "COMPLETED":
			if item.phase != "RESOLVED" or item.completed_event_id.is_empty() or item.completed_event_id != item.closure_event_id: return false
		elif not item.completed_event_id.is_empty(): return false
		ids.append(item.id)
		runs.append(item.run_id)
	return true
