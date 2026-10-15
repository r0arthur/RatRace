extends Node

const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _run() -> void:
	await get_tree().process_frame
	var fixture: Dictionary = Seed.read_json(ProjectSettings.globalize_path("res://") + "../artifacts/coordination/two_clients.json")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	WorldService.adapter.dispose()
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	remote.connection_changed.connect(func(value: String) -> void:
		WorldService.connection_status = value
		WorldService.authority_changed.emit()
	)
	remote._handle(fixture.created)
	$Main.hud.show_collaboration()
	var panel: TeamObjectiveControls = $Main.hud.collaboration.objectives
	check(panel.objectives.item_count == 1 and panel.detail.text.contains("Owner: Lee"), "team panel displays confirmed ownership and exercise evidence")
	check(not panel.recover.disabled and panel.complete.disabled and not panel.cancel.disabled, "owner can restore/cancel while completion requires measured closure")
	check(panel.recipient.item_count == 1 and panel._selected(panel.recipient) == "researcher-morgan" and not panel.handover.disabled, "handover lists the other configured operator")
	check(panel.exercises.item_count == 0 and panel.track.disabled, "an already tracked exercise cannot be added twice")
	var before: Dictionary = remote.snapshot()
	panel._send("transfer", {"objective_id": "objective-0001", "owner_id": "researcher-morgan"})
	check(remote._queue.size() == 1 and remote._queue[0].kind == "coordination" and remote._queue[0].payload.expected_revision == 1, "handover sends a fenced request through the active adapter")
	check(panel.handover.disabled and panel.detail.text.contains("Owner: Lee") and remote.snapshot() == before, "pending handover leaves ownership unchanged and waits for confirmation")
	var id: String = remote._queue[0].request_id
	remote._queue.clear()
	remote._handle(fixture.transferred)
	remote._finish({"kind": "result", "request_id": id, "result": {"status": "accepted", "reason_code": "coordination_committed"}})
	panel.refresh()
	check(panel.pending.is_empty() and panel.detail.text.contains("Owner: Morgan") and panel.recover.disabled and panel.handover.disabled, "confirmed handover removes the previous owner's controls")
	remote._handle(fixture.viewer)
	panel.refresh()
	check(panel.complete.disabled and panel.cancel.disabled and panel.handover.disabled and panel.claim.disabled, "viewer has observation-only objective controls")
	var queued: int = remote._queue.size()
	panel._send("cancel", {"objective_id": "objective-0001"})
	check(remote._queue.size() == queued and panel.message.text.contains("read only"), "direct viewer button callbacks remain denied by the adapter")
	before = remote.snapshot()
	remote._disconnect("Test disconnected")
	panel.refresh()
	check(panel.detail.text.contains("Disconnected") and panel.recover.disabled and remote.snapshot() == before, "disconnect preserves objective evidence with all mutations disabled")
	WorldService.use_local()
	WorldService.set_paused(true)
	panel.refresh()
	check(panel.track.disabled and panel.detail.text.contains("Offline play"), "offline world remains playable without a shared objective authority")
	print("COORDINATION_SCENES: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
