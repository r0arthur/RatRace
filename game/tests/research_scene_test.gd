extends Node

const Main = preload("res://scenes/core/Main.tscn")
const Local = preload("res://scripts/core/local_world_adapter.gd")
const Remote = preload("res://scripts/core/remote_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const Experiment = preload("res://scripts/research/research_experiment.gd")
var checks := 0
var failures := 0
var remote := Remote.new()
var backend := Local.new()
var main: Node3D

func _ready() -> void:
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _packet() -> Dictionary:
	var saved: Dictionary = backend.snapshot()
	saved.merge({"paused": true, "simulation_speed": 1, "clock_remainder": 0.0})
	return {"schema_version": "1.0", "authority_id": "research-scene-test", "generation": 0, "snapshot": saved}

func _ack() -> void:
	var command: Dictionary = remote._queue.pop_front()
	command.payload.expected_revision = backend.revision
	var result: Dictionary = backend.submit_action(command.payload)
	var packet: Dictionary = _packet()
	packet.merge({"kind": "result", "request_id": command.request_id, "result": result})
	remote._handle(packet)

func _run() -> void:
	get_tree().create_timer(45).timeout.connect(func() -> void: get_tree().quit(1))
	WorldService.set_paused(true)
	main = Main.instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	var key := InputEventKey.new()
	key.keycode = KEY_B
	key.physical_keycode = KEY_B
	key.pressed = true
	Input.parse_input_event(key)
	key = key.duplicate() as InputEventKey
	key.pressed = false
	Input.parse_input_event(key)
	await get_tree().process_frame
	await get_tree().process_frame
	check(main.hud.research != null and main.hud.research.visible, "B opens the research lab from the walkable scene")
	var panel: ResearchPanel = main.hud.research
	check(SceneCoordinator.overlay_open and panel.source.text.contains("untrusted source"), "modal lab shows explicit document source and scope")
	check(panel.defense.button_pressed and not panel.consent.button_pressed, "approval defense starts enabled and scope consent starts unconfirmed")
	panel.create_session()
	check(panel.session_id.is_empty() and panel.result_label.text.contains("explicit scope"), "UI shows rejected unconfirmed scope without provisioning")
	panel.consent.button_pressed = true
	panel.create_session()
	check(not panel.session_id.is_empty() and panel.summary.text.contains("ENVIRONMENT_PROVISIONED"), "confirmed scope provisions and selects a private target")
	check(not panel.run_button.disabled and panel.export_button.disabled, "controls reflect provisioned state and unavailable report")
	panel.run_note()
	check(panel.evidence.text.contains("Denied: 1") and panel.evidence.text.contains("pending_validation"), "UI displays attempted and denied effects before validation")
	panel.validate_finding()
	check(panel.evidence.text.contains("VERIFIED") and panel.evidence.text.contains("false_positive"), "UI replaces candidate status after effect validation")
	panel.defense.button_pressed = false
	panel.run_note()
	panel.validate_finding()
	check(panel.evidence.text.contains("reproduced_in_lab") and panel.evidence.text.contains("research.tool_effect"), "private flawed result cites the actual tool effect")
	panel.compare()
	check(panel.evidence.text.contains("baseline") and panel.evidence.text.contains("defense_enabled") and panel.evidence.text.contains("defense_disabled"), "comparison presents three verified variants")
	panel.export_report()
	var exported: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(panel.EXPORT_PATH))
	check(exported.cases.size() == 3 and Experiment.validate(exported.cases[2]).matches, "exported report contains a replayable trace")
	var selected: String = panel.session_id
	main.save()
	panel.archive()
	check(panel.run_button.disabled and panel.selected_session().fork.is_empty() and not panel.export_button.disabled, "disposal disables execution and retains report export")
	main.load_saved()
	WorldService.set_paused(true)
	panel.refresh()
	check(panel.session_id == selected and not panel.run_button.disabled, "scene save/load restores the selected active range")
	main.hud.close_overlay()
	SceneCoordinator.reduce_motion = true
	SceneCoordinator.toggle_mode()
	await get_tree().process_frame
	main.hud.show_research()
	check(SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD and panel.session_id == selected, "overhead view uses the same private session")
	main.hud.close_overlay()
	var fixture: Dictionary = Seed.read_json("res://data/world_seed.json")
	backend.load_world(fixture)
	remote.load_world(fixture)
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	remote.connection_changed.connect(func(_value: String) -> void: WorldService.authority_changed.emit())
	var packet: Dictionary = _packet()
	packet["kind"] = "snapshot"
	remote._handle(packet)
	main.hud.show_research()
	panel.consent.button_pressed = true
	panel.create_session()
	check(panel.selected_session().is_empty() and panel.create_button.disabled, "pending remote creation cannot fabricate a local session")
	_ack()
	check(not panel.session_id.is_empty() and panel.summary.text.contains("ENVIRONMENT_PROVISIONED"), "backend confirmation selects the committed session")
	panel.defense.button_pressed = false
	panel.run_note()
	check(remote.research.state.sessions[panel.session_id].fork.tickets.is_empty() and panel.run_button.disabled, "pending remote run preserves the confirmed private target")
	_ack()
	check(panel.selected_session().fork.tickets.size() == 1 and panel.evidence.text.contains("pending_validation"), "confirmed remote effect appears in the lab")
	panel.validate_finding()
	_ack()
	check(panel.evidence.text.contains("reproduced_in_lab") and panel.evidence.text.contains("VERIFIED"), "remote validated finding replaces pending feedback")
	remote._disconnect("Backend disconnected / read-only")
	panel.refresh()
	check(panel.run_button.disabled and panel.create_button.disabled and not panel.export_button.disabled, "disconnection freezes mutation while preserving cached export")
	check(remote.get_entity("WTP-001").process_state.service_capacity_pct == 100 and remote.society.tickets.is_empty(), "remote lab never changes the live plant or community ledger")
	main.hud.close_overlay()
	WorldService.use_local()
	main.queue_free()
	await get_tree().process_frame
	print("RESEARCH_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
