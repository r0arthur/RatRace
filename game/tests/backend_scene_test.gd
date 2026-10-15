extends Node

const Main = preload("res://scenes/core/Main.tscn")
const Remote = preload("res://scripts/core/remote_world_adapter.gd")
const Local = preload("res://scripts/core/local_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const Geography = preload("res://scripts/companies/international_layout.gd")
var checks := 0
var failures := 0
var remote := Remote.new()
var backend := Local.new()
var main: Node3D
var generation := 0

func _ready() -> void:
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _packet() -> Dictionary:
	var saved: Dictionary = backend.snapshot()
	saved.merge({"paused": true, "simulation_speed": 1, "clock_remainder": 0.0})
	return {"schema_version": "1.0", "authority_id": "scene-test-authority", "generation": generation, "snapshot": saved}

func _ack() -> Dictionary:
	var command: Dictionary = remote._queue.pop_front()
	var result: Dictionary
	if command.kind == "restore":
		var error: String = backend.restore(command.payload.snapshot)
		result = {"status": "accepted" if error.is_empty() else "rejected", "reason_code": "restore_committed" if error.is_empty() else error}
		if error.is_empty(): generation += 1
	else: result = backend.submit_action(command.payload)
	var packet: Dictionary = _packet()
	packet.merge({"kind": "result", "request_id": command.request_id, "result": result})
	remote._handle(packet)
	return result

func _run() -> void:
	WorldService.set_paused(true)
	main = Main.instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	var fixture: Dictionary = Seed.read_json("res://data/world_seed.json")
	backend.load_world(fixture)
	remote.load_world(fixture)
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	WorldService.connection_status = "Backend connected"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	remote.connection_changed.connect(func(value: String) -> void:
		WorldService.connection_status = value
		if not remote.connected: WorldService.paused = true
		WorldService.authority_changed.emit()
	)
	var packet: Dictionary = _packet()
	packet["kind"] = "snapshot"
	remote._handle(packet)
	main.hud.open_dialogue("r-daniel")
	_check(main.hud.dialogue.visible, "dialogue opens while awaiting backend")
	_check(main.hud.conversation_id.is_empty(), "pending conversation has no fabricated evidence")
	_check(remote.events.is_empty(), "pending dialogue does not commit locally")
	var result: Dictionary = _ack()
	_check(main.hud.conversation_id == result.committed_event_ids[0], "confirmed conversation keeps server provenance")
	_check(not main.hud.reply.text.is_empty(), "confirmed reply appears")
	main.hud.dialogue_action("report")
	_check(remote.society.tickets.is_empty(), "pending report does not create local ticket")
	_ack()
	_check(remote.society.tickets.size() == 1, "backend-confirmed ticket reaches community")
	_check(main.hud.workflow_status.text.contains("OPEN"), "dialogue displays confirmed ticket status")
	main.hud.close_overlay()
	_ack()
	main.hud.open_dialogue("r-sarah")
	main.hud.close_overlay()
	_ack()
	_check(not remote._queue.is_empty(), "closing pending dialogue queues provenance-preserving cleanup")
	_ack()
	_check(backend.society.conversation_for("r-sarah").is_empty(), "late conversation confirmation does not strand resident")
	main.hud.show_facility()
	main.hud.operations.start("WTP-DEP-01", "backup_unavailable")
	_check(remote.facilities.state.scenario.is_empty(), "pending continuity exercise does not change plant")
	_ack()
	_check(not remote.facilities.state.scenario.is_empty(), "confirmed continuity exercise reaches HMI")
	_check(not main.hud.operations.result_label.text.contains("Waiting"), "operations panel replaces pending result")
	main.hud.close_overlay()
	var employee: Node3D
	for actor: Node3D in get_tree().get_nodes_in_group("company_employees"):
		if actor.entity_id == "company-gpt-manager": employee = actor
	main.player.global_position = employee.global_position + Vector3(0, 0, 1)
	main.hud.show_companies("company-gpt", "company-gpt-manager")
	_check(main.hud.businesses.conversation_reply.text.contains("Waiting"), "company conversation shows pending confirmation")
	_ack()
	_check(main.hud.businesses.conversation_reply.text.contains("GPT"), "company reply appears after commitment")
	main.hud.close_overlay()
	_ack()
	main.player.global_position = Vector3(2, 0.2, 23)
	main.save()
	main.player.global_position = Vector3(4, 0.2, 23)
	main.load_saved()
	_check(not str(SaveService.get("_pending_restore")).is_empty(), "load waits for backend restore confirmation")
	_check(main.player.global_position.is_equal_approx(Vector3(4, 0.2, 23)), "pending load preserves current player pose")
	_ack()
	_check(main.player.global_position.is_equal_approx(Vector3(2, 0.2, 23)), "confirmed load restores saved player presentation")
	var coast: Dictionary = Geography.country("country-coastal")
	main.player.global_position = Geography.vector(coast.hub)
	var boarding: Dictionary = main.get_node("TravelController").board("country-us", "plane")
	_check(boarding.status == "pending" and not main.player.controls_locked, "pending boarding keeps researcher on ground")
	_ack()
	_check(main.player.controls_locked and remote.companies.state.travel.status == "IN_TRANSIT", "confirmed boarding starts shared journey")
	var tick: int = remote.tick
	WorldService.paused = false
	WorldService._process(2.0)
	_check(remote.tick == tick, "rendered backend world does not tick a second authority")
	remote._disconnect("Backend disconnected / read-only")
	_check(WorldService.paused and main.hud.authority_badge.text.contains("READ ONLY"), "disconnect visibly freezes simulation")
	_check(WorldService.facility_action("facility.advisory.set", {"enabled": false}).status == "rejected", "disconnected HMI mutation is rejected")
	WorldService.use_local()
	_check(WorldService.authority_mode == "local" and not main.player.controls_locked, "fresh offline world restores player control")
	main.queue_free()
	await get_tree().process_frame
	print("BACKEND_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
