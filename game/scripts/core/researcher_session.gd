class_name ResearcherSession
extends RefCounted

const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const LOCAL: Dictionary = {"mode": "local", "researcher_id": "human-local", "display_name": "Local researcher", "role": "operator", "can_mutate": true}

static func valid(profile: Variant) -> bool:
	if not Fixture.closed(profile, ["mode", "researcher_id", "display_name", "role", "can_mutate"]): return false
	for key: String in ["mode", "researcher_id", "display_name", "role"]:
		if not profile[key] is String: return false
	if profile.mode not in ["local", "shared"] or profile.role not in ["operator", "viewer"] or not profile.can_mutate is bool or profile.can_mutate != (profile.role == "operator"): return false
	if profile.display_name.is_empty() or profile.display_name.length() > 60: return false
	for index: int in range(profile.display_name.length()):
		if profile.display_name.unicode_at(index) < 32: return false
	if profile.mode == "local": return profile.researcher_id == "human-local" and profile.role == "operator"
	var pattern := RegEx.new()
	pattern.compile("^researcher-[a-z0-9-]{1,40}$")
	return pattern.search(profile.researcher_id) != null

static func valid_collaboration(data: Variant) -> bool:
	if not data is Dictionary: return false
	var fields: Array = ["researchers", "receipts"]
	if data.has("coordination"): fields.append("coordination")
	if not Fixture.closed(data, fields) or not data.researchers is Array or not data.receipts is Array or data.researchers.is_empty() or data.researchers.size() > 8 or data.receipts.size() > 12: return false
	var ids: Array = []
	for profile: Variant in data.researchers:
		if not valid(profile) or profile.mode != "shared" or profile.researcher_id in ids: return false
		ids.append(profile.researcher_id)
	var previous := 0
	for receipt: Variant in data.receipts:
		if not Fixture.closed(receipt, ["researcher", "request_id", "execution_id", "operation", "target_id", "status", "reason_code", "committed_event_ids", "committed_event_count", "commit_id", "epoch", "generation", "world_revision", "sim_time"]): return false
		if not valid(receipt.researcher) or receipt.researcher.mode != "shared" or receipt.researcher.role != "operator" or receipt.status not in ["accepted", "rejected"]: return false
		for key: String in ["request_id", "execution_id", "operation", "target_id", "reason_code"]:
			if not receipt[key] is String or receipt[key].is_empty() or receipt[key].length() > 100: return false
		if receipt.execution_id != receipt.researcher.researcher_id + ":" + receipt.request_id.sha256_text().substr(0, 40): return false
		for key: String in ["commit_id", "epoch", "generation", "world_revision", "sim_time", "committed_event_count"]:
			if not LocalWorldAdapter.whole_number(receipt[key]) or int(receipt[key]) < 0: return false
		if int(receipt.commit_id) <= previous or not receipt.committed_event_ids is Array or receipt.committed_event_ids.size() > 32 or receipt.committed_event_ids.size() != mini(32, int(receipt.committed_event_count)): return false
		previous = int(receipt.commit_id)
		for id: Variant in receipt.committed_event_ids:
			if not id is String or not id.begins_with("evt-") or id.length() > 100: return false
	return true
