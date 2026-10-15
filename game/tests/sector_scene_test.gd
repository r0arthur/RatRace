extends Node

const Main = preload("res://scenes/core/Main.tscn")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const Local = preload("res://scripts/core/local_world_adapter.gd")
const Remote = preload("res://scripts/core/remote_world_adapter.gd")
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

func _packet() -> Dictionary:
	var saved: Dictionary = backend.snapshot()
	saved.merge({"paused": true, "simulation_speed": 1, "clock_remainder": 0.0})
	return {"schema_version": "1.0", "authority_id": "sector-scene", "generation": 0, "snapshot": saved}

func _ack() -> void:
	var command: Dictionary = remote._queue.pop_front()
	command.payload.expected_revision = backend.revision
	var result: Dictionary = backend.submit_action(command.payload)
	var packet: Dictionary = _packet()
	packet.merge({"kind": "result", "request_id": command.request_id, "result": result})
	remote._handle(packet)

func _run() -> void:
	get_tree().create_timer(65).timeout.connect(func() -> void: get_tree().quit(1))
	WorldService.set_paused(true)
	main = Main.instantiate()
	add_child(main)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := main.get_world_3d().direct_space_state
	for site: ProcessSite in get_tree().get_nodes_in_group("process_sites"):
		check(site.interior != null and site.staff.workplace == site.interior, site.entity_id + " has a staffed continuity office")
		var clear := true
		var floor := true
		var shape := CapsuleShape3D.new()
		shape.radius = 0.31
		shape.height = 1.8
		for index: int in range(4):
			var path: PackedVector3Array = site.interior.station_path(index)
			for at: Vector3 in path:
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at - Vector3.UP, 1)).is_empty(): floor = false
			for step: int in range(path.size() - 1):
				var query := PhysicsShapeQueryParameters3D.new()
				query.shape = shape
				query.collision_mask = 1
				query.transform.origin = path[step] + Vector3.UP * 0.9
				query.motion = path[step + 1] - path[step]
				if space.cast_motion(query)[0] < 0.99:
					clear = false
					print("SECTOR_ROUTE_BLOCKED ", site.entity_id, " ", index, " ", step)
		check(clear and floor, site.entity_id + " office routes have floor and capsule clearance")
		var state: String = Fixture.signature(WorldService.adapter.snapshot())
		site.stream_at(Vector3(3000, 50, -1400))
		check(not site.detailed and not site.staff.is_physics_processing() and not site.interior.visible, site.entity_id + " suspends distant presentation updates")
		check(Fixture.signature(WorldService.adapter.snapshot()) == state, "streaming does not change authoritative services or NPC decisions")
		site.stream_at(site.interior.global_position)
		check(site.detailed and site.staff.is_physics_processing() and site.interior.visible, site.entity_id + " restores nearby detail and movement")
	WorldService.builder_action(Fixture.example())
	var key := InputEventKey.new()
	key.keycode = KEY_J
	key.physical_keycode = KEY_J
	key.pressed = true
	Input.parse_input_event(key)
	key = key.duplicate() as InputEventKey
	key.pressed = false
	Input.parse_input_event(key)
	await get_tree().process_frame
	await get_tree().process_frame
	check(main.hud.sectors != null and main.hud.sectors.visible, "J opens connected service operations")
	var panel: SectorPanel = main.hud.sectors
	check(panel.size.x <= 1280 and panel.size.y <= 800, "service operations fit the viewport")
	panel.defense.button_pressed = false
	panel.start()
	check(panel.services.text.contains("Community Bank / 0%") and panel.services.text.contains("City Administration Office / 0%"), "live panel shows measured business and administration failures")
	check(panel.incidents.text.contains("major") and panel.incidents.text.contains("builder-community-bank"), "causal incident view shows measured cross-sector scope")
	WorldService.advance_minutes(6)
	panel.refresh()
	check(panel.services.text.contains("Horizon Hospital / 60%") and panel.incidents.text.contains("completed"), "hospital effect and scoped cooperative reviews reach the UI")
	panel.show_map()
	await get_tree().create_timer(0.3).timeout
	var map: Node3D = main.get_node("SectorMap")
	check(map.root.visible and map.links.size() == 7, "overhead graph includes the five sector and two bank edges")
	check(map.links.any(func(link: Dictionary) -> bool: return link.label.text.contains("UNAVAILABLE")), "directed map labels actual unavailable service paths")
	main.save()
	main.reset_world()
	main.load_saved()
	WorldService.set_paused(true)
	check(WorldService.get_entity("builder-community-bank").status == "DEGRADED" and not WorldService.adapter.sectors.state.run.is_empty(), "scene load resumes shared incident and business state")
	main.hud.show_sectors()
	panel.recover()
	WorldService.advance_minutes(28)
	panel.refresh()
	check(panel.incidents.text.contains("RESOLVED") and WorldService.get_entity("CIV-001").status == "NORMAL", "recovery appears consistently in the incident view and world")
	var saved: String = Fixture.signature(WorldService.adapter.snapshot())
	panel.compare()
	check(panel.report.cases.size() == 3 and panel.comparison.text.count("MATCHED") == 3, "curated report contains three verified private comparisons")
	check(Fixture.signature(WorldService.adapter.snapshot()) == saved, "comparison screen preserves the shared world")
	panel.export_report()
	check(JSON.parse_string(FileAccess.get_file_as_string(panel.EXPORT_PATH)).cases.size() == 3, "UI exports replayable service evidence")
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
	main.hud.show_sectors()
	panel.defense.button_pressed = false
	panel.start()
	check(remote.sectors.state.run.is_empty() and panel.run_button.disabled, "pending remote exercise cannot fabricate a local outage")
	_ack()
	check(not remote.sectors.state.run.is_empty() and panel.services.text.contains("City Administration Office / 0%"), "confirmed backend exercise updates the shared service view")
	var tick: int = remote.tick
	remote.step()
	check(remote.tick == tick, "remote sector simulation has no second client clock")
	remote._disconnect("Backend disconnected / read-only")
	panel.refresh()
	check(panel.run_button.disabled and panel.recover_button.disabled, "disconnected sector controls are read-only")
	main.hud.close_overlay()
	WorldService.use_local()
	main.queue_free()
	await get_tree().process_frame
	print("SECTOR_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
