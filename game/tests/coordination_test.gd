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

func adapter() -> RemoteWorldAdapter:
	var value := RemoteWorldAdapter.new()
	value.load_world(Seed.read_json("res://data/world_seed.json"))
	return value

func _run() -> void:
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/coordination/"
	var fixture: Dictionary = Seed.read_json(output + "two_clients.json")
	check(fixture.has("created") and fixture.has("viewer"), "executed shared objective fixtures exist")
	if not fixture.has("created"):
		get_tree().quit(1)
		return
	check(ResearcherSession.valid_collaboration(fixture.created.collaboration), "shared metadata accepts the bounded coordination projection")
	var remote: RemoteWorldAdapter = adapter()
	remote._handle(fixture.created)
	check(remote.connected and remote.collaboration.coordination.revision == 1, "objective ownership loads with its confirmed world")
	var before: Dictionary = remote.snapshot()
	remote._handle(fixture.transferred)
	check(remote.collaboration.coordination.revision == 2 and remote.collaboration.coordination.objectives[0].owner_id == "researcher-morgan" and remote.snapshot() == before, "handover updates ownership without changing domain state")
	remote._handle(fixture.created)
	check(remote.collaboration.coordination.revision == 2 and remote.connected, "older metadata cannot roll back ownership at the same world revision")
	remote._handle(fixture.ready)
	check(remote.connected and remote.collaboration.coordination.revision == 2 and remote.collaboration.coordination.objectives[0].phase == "RESOLVED" and remote.collaboration.coordination.objectives[0].status == "OPEN", "domain closure updates evidence while objective completion stays explicit")
	var confirmed: Dictionary = remote.snapshot()
	var conflict: Dictionary = fixture.ready.duplicate(true)
	conflict.collaboration.coordination.objectives[0].owner_id = "researcher-lee"
	remote._handle(conflict)
	check(not remote.connected and remote.snapshot() == confirmed and remote.collaboration.coordination.objectives[0].owner_id == "researcher-morgan", "same-revision ownership conflict fails closed without cache replacement")
	remote.dispose()
	for corruption: String in ["duplicate", "budget", "revision", "root", "closure", "phase", "owner", "status", "extra", "completion"]:
		remote = adapter()
		remote._handle(fixture.created)
		var invalid: Dictionary = fixture.transferred.duplicate(true)
		var board: Dictionary = invalid.collaboration.coordination
		match corruption:
			"duplicate": board.objectives.append(board.objectives[0].duplicate(true))
			"budget":
				for index: int in range(17): board.objectives.append(board.objectives[0].duplicate(true))
			"revision": board.revision = true
			"root": board.objectives[0].root_event_id = "evt-forged"
			"closure": board.objectives[0].closure_event_id = "evt-forged"
			"phase": board.objectives[0].phase = "RESOLVED"
			"owner": board.objectives[0].owner_id = "avatar-owner"
			"status": board.objectives[0].status = "VICTORY"
			"extra": board.objectives[0].can_operate_equipment = true
			"completion": board.objectives[0].status = "COMPLETED"
		remote._handle(invalid)
		check(not remote.connected and remote.snapshot() == before and remote.collaboration.coordination.revision == 1, "invalid " + corruption + " evidence cannot replace the confirmed cache")
		remote.dispose()
	remote = adapter()
	remote._handle(fixture.viewer)
	check(remote.connected and not remote.can_mutate() and remote.collaboration.coordination.objectives[0].status == "COMPLETED", "viewer can inspect the same completed objective")
	var denied: Dictionary = remote.request("coordination", {"operation": "cancel"}, "viewer-direct")
	check(denied.reason_code == "researcher_read_only" and remote._queue.is_empty(), "direct viewer callbacks cannot enqueue objective mutations")
	confirmed = remote.snapshot()
	remote._disconnect("Test disconnected")
	denied = remote.request("coordination", {"operation": "create"}, "disconnected-direct")
	check(denied.reason_code == "backend_disconnected_read_only" and remote.snapshot() == confirmed, "disconnected objective inspection grants no local authority")
	remote.dispose()
	print("COORDINATION: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
