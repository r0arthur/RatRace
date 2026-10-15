extends Node

const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0

func _ready() -> void:
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _run() -> void:
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/team_reports/"
	var wrapper: Dictionary = Seed.read_json(output + "completed.json")
	var parsed: Dictionary = TeamSessionReport.parse(wrapper)
	check(parsed.error.is_empty(), "portable backend report passes Godot checksum, canonical and evidence checks")
	if not parsed.error.is_empty():
		get_tree().quit(1)
		return
	check(parsed.data.history.size() == 3 and parsed.data.objective.owner_id == "researcher-morgan", "ownership history records creation, handover and current owner")
	check(parsed.data.objective.completed_event_id == parsed.data.closure_event.event_id, "completion joins actual closure evidence")
	check(TeamSessionReport.summary(parsed.data).contains("UNSIGNED SYNTHETIC") and TeamSessionReport.summary(parsed.data).contains("does not grant ownership"), "report viewer states consistency and authority limits")
	check(TeamSessionReport.parse(Seed.read_json(output + "open.json")).data.objective.status == "OPEN", "unfinished reports remain open")
	check(TeamSessionReport.parse(Seed.read_json(output + "archived.json")).data == parsed.data, "archived report preserves its original epoch and evidence")
	for corruption: String in ["checksum", "owner", "closure", "root", "role", "epoch", "history", "future", "extra", "canonical", "budget", "provenance"]:
		var invalid: Dictionary = wrapper.duplicate(true)
		var data: Dictionary = parsed.data.duplicate(true)
		match corruption:
			"owner": data.objective.owner_id = "researcher-lee"
			"closure": data.closure_event = null
			"root": data.root_event.event_id = "evt-999999"
			"role": data.history[0].receipt.role = "viewer"
			"epoch": data.history[1].receipt.epoch += 1
			"history": data.history.remove_at(1)
			"future": data.through_commit = 0
			"extra": data.start_receipt.token = "synthetic-forbidden-field"
			"budget":
				for index: int in range(129): data.history.append(data.history[0].duplicate(true))
			"provenance": data.verification = "signed_authenticated"
		invalid.payload_json = JSON.stringify(data, "", true)
		if corruption == "canonical": invalid.payload_json += " "
		invalid.sha256 = invalid.payload_json.sha256_text()
		if corruption == "checksum": invalid.sha256 = "0".repeat(64)
		check(not TeamSessionReport.parse(invalid).error.is_empty(), "invalid " + corruption + " report is refused even when rehashed")
	var oversized: Dictionary = wrapper.duplicate(true)
	oversized.payload_json = "x".repeat(TeamSessionReport.MAX_PAYLOAD + 1)
	oversized.sha256 = oversized.payload_json.sha256_text()
	check(not TeamSessionReport.parse(oversized).error.is_empty(), "payload size bound applies before JSON validation")
	var packets: Dictionary = Seed.read_json(output + "client_packets.json")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	remote._handle(packets.world)
	var before: Dictionary = remote.snapshot()
	var result: Dictionary = remote.request("team_report", {"objective_id": "objective-0001"}, "viewer-export")
	check(result.status == "pending" and remote._queue.size() == 1 and not remote.can_mutate(), "viewer can enqueue only the read-only report command")
	check(remote.request("coordination", {"operation": "cancel"}, "viewer-mutate").reason_code == "researcher_read_only", "report permission does not grant objective mutation")
	remote._handle(packets.result)
	check(remote.snapshot() == before and not remote.can_mutate(), "report reply preserves confirmed world and viewer permissions")
	remote._disconnect("Test disconnected")
	check(remote.request("team_report", {"objective_id": "objective-0001"}, "offline-export").reason_code == "backend_disconnected_read_only", "disconnected client cannot manufacture a live export")
	remote.dispose()
	print("TEAM_REPORT: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
