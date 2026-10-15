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

func remote() -> RemoteWorldAdapter:
	var adapter := RemoteWorldAdapter.new()
	adapter.load_world(Seed.read_json("res://data/world_seed.json"))
	return adapter

func _run() -> void:
	var fixture: Dictionary = Seed.read_json(ProjectSettings.globalize_path("res://") + "../artifacts/researchers/two_clients.json")
	check(fixture.has("viewer") and fixture.has("operator"), "actual distinct two-client packets exist")
	if not fixture.has("viewer"):
		get_tree().quit(1)
		return
	var viewer := remote()
	var operator := remote()
	viewer._handle(fixture.viewer)
	operator._handle(fixture.operator)
	check(viewer.connected and operator.connected, "both confirmed client packets load")
	check(viewer.snapshot() == operator.snapshot(), "both clients observe the exact same authoritative world")
	check(viewer.researcher_session.researcher_id == "researcher-sam" and not viewer.can_mutate(), "viewer identity has confirmed read-only permissions")
	check(operator.researcher_session.researcher_id == "researcher-lee" and operator.can_mutate(), "operator identity is distinct and can request mutations")
	check(viewer.status.contains("Sam") and viewer.status.contains("read-only"), "confirmed status names the viewer and role")
	check(viewer.collaboration.researchers.size() == 3 and viewer.collaboration.receipts.size() == 2, "bounded roster and committed provenance are available")
	var saved: Dictionary = viewer.snapshot()
	for kind: String in ["action", "control", "reset", "restore"]:
		check(viewer.request(kind, {}, "viewer-" + kind).reason_code == "researcher_read_only" and viewer._queue.is_empty() and viewer.snapshot() == saved, "viewer " + kind + " never queues or changes cached state")
	check(viewer.request("snapshot", {}, "viewer-sync").status == "pending", "viewer can request a fresh confirmed snapshot")
	viewer._pending.clear()
	viewer._queue.clear()
	check(operator.request("control", {"paused": true}, "operator-pause").status == "pending" and operator.snapshot() == saved, "operator command waits for backend confirmation")
	operator._pending.clear()
	operator._queue.clear()
	for corruption: String in ["role", "flag", "identity", "missing_session", "roster", "receipt_identity", "receipt_count", "receipt_clock", "future_generation", "future_revision"]:
		var invalid: Dictionary = fixture.viewer.duplicate(true)
		match corruption:
			"role": invalid.session.role = "administrator"
			"flag": invalid.session.can_mutate = true
			"identity": invalid.session.researcher_id = "researcher-morgan"
			"missing_session": invalid.erase("session")
			"roster": invalid.collaboration.researchers.append(invalid.collaboration.researchers[0])
			"receipt_identity": invalid.collaboration.receipts[0].researcher.researcher_id = "researcher-morgan"
			"receipt_count": invalid.collaboration.receipts[0].committed_event_count = 0
			"receipt_clock": invalid.collaboration.receipts[0].commit_id = true
			"future_generation": invalid.collaboration.receipts[0].generation = int(invalid.generation) + 1
			"future_revision": invalid.collaboration.receipts[0].world_revision = int(invalid.snapshot.revision) + 1
		viewer._handle(invalid)
		check(not viewer.connected and viewer.snapshot() == saved, "invalid " + corruption + " metadata fails closed before replacing the world")
		viewer._handle(fixture.viewer)
	viewer.step()
	check(viewer.snapshot() == saved, "shared viewer presentation cannot advance simulation")
	viewer._disconnect("Test disconnected / read-only")
	check(not viewer.can_mutate() and viewer.snapshot() == saved, "disconnection preserves a read-only confirmed cache")
	operator.close()
	viewer.close()
	print("RESEARCHER_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
