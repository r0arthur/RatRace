extends Node

const Main = preload("res://scenes/core/Main.tscn")
const Local = preload("res://scripts/core/local_world_adapter.gd")
const Remote = preload("res://scripts/core/remote_world_adapter.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0
var main: Node3D
var remote := Remote.new()
var backend := Local.new()

func _ready() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("PASS ", message)
	else:
		failures += 1
		push_error("FAIL " + message)

func packet() -> Dictionary:
	var snapshot: Dictionary = backend.snapshot()
	snapshot.merge({"paused": true, "simulation_speed": 1, "clock_remainder": 0.0})
	return {"schema_version": "1.0", "authority_id": "regional-scene", "generation": 0, "snapshot": snapshot}

func acknowledge() -> void:
	var command: Dictionary = remote._queue.pop_front()
	command.payload.expected_revision = backend.revision
	var result: Dictionary = backend.submit_action(command.payload)
	var envelope: Dictionary = packet()
	envelope.merge({"kind": "result", "request_id": command.request_id, "result": result})
	remote._handle(envelope)

func _run() -> void:
	get_tree().create_timer(60).timeout.connect(func() -> void: get_tree().quit(1))
	WorldService.set_paused(true)
	main = Main.instantiate()
	add_child(main)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var stream: RegionStreaming = main.get_node("RegionStreaming")
	check(not stream.enabled, "legacy headless collision checks opt out of presentation streaming")
	var frozen: String = Fixture.signature(WorldService.adapter.snapshot())
	var actor: Node3D = get_tree().get_nodes_in_group("regional_personnel")[0]
	var avatar: Node3D = actor.get("_avatar")
	var room: WalkableInterior = get_tree().get_nodes_in_group("walkable_interiors")[0]
	stream.set_enabled(true)
	stream.stream_at(Vector3(8000, 100, 8000), Vector3(8000, 0, 8000))
	check(not actor.visible and not actor.is_physics_processing() and not avatar.is_processing(), "distant crowd body and animation updates suspend together")
	check(not room.is_processing() and not room.furnishings.visible and room.roof.visible, "distant furniture updates suspend while skyline roofs remain")
	check(stream.statistics().suspended_actors == stream.statistics().total_actors, "streaming has a bounded complete actor inventory")
	check(Fixture.signature(WorldService.adapter.snapshot()) == frozen, "detail suspension cannot change authoritative decisions or services")
	stream.stream_at(Vector3(8000, 100, 8000), actor.global_position)
	check(actor.visible and actor.is_physics_processing() and avatar.is_processing(), "player proximity preserves physical interaction even while the map looks elsewhere")
	stream.stream_at(room.global_position, Vector3(8000, 0, 8000))
	check(room.is_processing(), "camera proximity restores room visibility updates")
	stream.set_enabled(false)
	check(actor.visible and actor.is_physics_processing() and avatar.is_processing(), "disabling streaming restores the original presentation processors")
	check(get_tree().get_nodes_in_group("region_markers").size() == 12, "each configured city has an inspectable regional map marker")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_K
	key.keycode = KEY_K
	key.pressed = true
	Input.parse_input_event(key)
	key = key.duplicate() as InputEventKey
	key.pressed = false
	Input.parse_input_event(key)
	await get_tree().process_frame
	await get_tree().process_frame
	check(main.hud.regions != null and main.hud.regions.visible, "K opens the national country/city operations view")
	var panel: RegionalPanel = main.hud.regions
	check(panel.size.x <= 1280 and panel.size.y <= 800, "regional operations fit the viewport")
	var header: Control = main.hud.root.get_child(0).get_child(0)
	var menu_button: Control = header.get_children().back()
	check(menu_button.get_global_rect().end.x <= 1280, "the shared clock and menu remain inside the viewport")
	check(panel.table.text.contains("RatRace / NORMAL / Live core"), "country table labels the existing core separately from regional rehearsals")
	panel.defense.button_pressed = false
	panel.start()
	check(panel.table.text.contains("Harbor Reach / DEGRADED"), "country table reads the committed regional outage")
	check(panel.details.text.contains("service interrupted"), "aggregate workforce reflects the measured business interruption")
	WorldService.advance_minutes(4)
	panel.refresh()
	check(panel.table.text.contains("Care 60%") and panel.details.text.contains("limited service"), "regional care reserve and workforce effect reach the UI")
	panel.focus_city()
	await get_tree().create_timer(0.8).timeout
	check(SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD and main.rig.overhead_focus.x == -284, "city focus changes the camera without moving the researcher")
	var marker: RegionMarker = main.get_node("RegionalMap").markers["region-harbor-reach"]
	check(marker.caption.text.contains("Care 60%") and marker.is_visible_in_tree(), "overhead marker shows the same measured regional service state")
	main.hud.show_regions("region-district-zero")
	check(panel.start_button.disabled and panel.details.text.contains("RatRace"), "regional controls cannot invent a second RatRace process")
	main.hud.show_regions("region-harbor-reach")
	main.save()
	main.reset_world()
	main.load_saved()
	WorldService.set_paused(true)
	check(WorldService.get_entity("region-harbor-reach").values.capacities.healthcare == 60, "save/load resumes the shared regional reserve incident")
	main.hud.show_regions("region-harbor-reach")
	panel.recover()
	WorldService.advance_minutes(4)
	panel.refresh()
	check(panel.details.text.contains("RESOLVED") and panel.table.text.contains("Harbor Reach / NORMAL"), "country table and exercise history agree on recovery")
	frozen = Fixture.signature(WorldService.adapter.snapshot())
	panel.compare()
	check(not panel.report.has("error") and panel.report.cases.size() == 3 and panel.comparison.text.count("MATCHED") == 3, "operations compare three private replay-verified scenarios")
	check(Fixture.signature(WorldService.adapter.snapshot()) == frozen, "regional comparison preserves the shared scene authority")
	panel.export_report()
	check(JSON.parse_string(FileAccess.get_file_as_string(panel.EXPORT_PATH)).cases.size() == 3, "regional UI exports structured comparison evidence")
	main.hud.close_overlay()
	var seed: Dictionary = Seed.read_json("res://data/world_seed.json")
	backend.load_world(seed)
	remote.load_world(seed)
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	remote.connection_changed.connect(func(_status: String) -> void: WorldService.authority_changed.emit())
	var envelope: Dictionary = packet()
	envelope.kind = "snapshot"
	remote._handle(envelope)
	main.hud.show_regions("region-harbor-reach")
	panel.start()
	check(remote.regions.state.runs.is_empty() and panel.start_button.disabled, "pending backend rehearsal has no predicted local service effect")
	acknowledge()
	check(not remote.regions.state.runs.is_empty() and panel.table.text.contains("Harbor Reach / DEGRADED"), "confirmed backend snapshot updates the shared country table")
	var tick: int = remote.tick
	remote.step()
	check(remote.tick == tick, "regional remote mode has no independent client clock")
	remote._disconnect("Backend disconnected / read-only")
	panel.refresh()
	check(panel.start_button.disabled and panel.recover_button.disabled, "disconnected regional mutation controls remain read-only")
	main.hud.close_overlay()
	WorldService.use_local()
	main.queue_free()
	await get_tree().process_frame
	print("REGIONAL_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
