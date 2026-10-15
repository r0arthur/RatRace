extends Node

const Replay = preload("res://scripts/facilities/facility_replay.gd")
var checks := 0
var failures := 0

func check(condition: bool, description: String) -> void:
	checks += 1
	if condition: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	get_tree().create_timer(60).timeout.connect(func() -> void: get_tree().quit(1))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var main: Node3D = $Main
	WorldService.set_paused(true)
	main.player.controls_locked = true
	var terminals: Array[Node] = get_tree().get_nodes_in_group("facility_terminals")
	check(terminals.size() == 1, "AquaCore has one interactive operations terminal")
	var terminal: PlantDisplay = terminals[0]
	var room: WalkableInterior = terminal.get_parent().get_parent()
	check(room.owner_entity_id == "WTP-001" and room.stations.size() == 4, "The control room keeps four staff workstations and the original facility identity")
	check(get_tree().get_nodes_in_group("process_sites").size() == 3, "Power, telecom and hospital have state-linked service monitors")
	main.player.global_position = room.to_global(Vector3(0.4, 0.3, 2.9))
	main.player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	main.interact()
	check(main.hud.operations != null and main.hud.operations.visible, "Walking to the plant terminal and interacting opens operations")
	var panel: FacilityPanel = main.hud.operations
	check(panel.gauges.service_capacity_pct.value == 100, "The operations HMI reads the authoritative treatment state")
	panel.start("WTP-DEP-01", "backup_unavailable")
	check(panel.gauges.service_capacity_pct.value == 0 and terminal._readings.text.contains("SERVICE 0%"), "The 2D and 3D HMIs display the same confirmed outage immediately")
	check(WorldService.get_entity("WTP-001").status == "DEGRADED", "The building's status reflects its verified process transition")
	var pause_time: int = WorldService.adapter.sim_time
	var paused_process: Dictionary = Replay.projection(WorldService.adapter)
	await get_tree().create_timer(0.5).timeout
	check(WorldService.adapter.sim_time == pause_time and Replay.projection(WorldService.adapter) == paused_process, "Pause freezes process, reserves and incident progression")
	WorldService.advance_minutes(6)
	panel.refresh()
	check(panel.readings.text.contains("Hospital service: 60%") and panel.incident_details.text.contains("HSP-001"), "The panel shows the hospital's measured effect after reserve exhaustion")
	check(panel.response_details.text.contains("verified service evidence"), "Verified staff observations are visible with their evidence references")
	var network: Node3D = main.get_node("FacilityNetwork")
	check(network.links.size() == 4, "The network overlay contains the four configured directed service edges")
	var prior: String = Replay.digest(WorldService.adapter.snapshot())
	panel.show_map()
	await get_tree().create_timer(0.8).timeout
	check(SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD and network.link_root.visible, "The operations map exposes dependencies in the shared overhead camera")
	check(Replay.digest(WorldService.adapter.snapshot()) == prior, "Switching views preserves the complete authoritative incident state")
	main.save()
	main.load_saved()
	WorldService.set_paused(true)
	await get_tree().physics_frame
	check(WorldService.get_entity("HSP-001").process_state.service_capacity_pct == 60 and WorldService.adapter.facilities.state.scenario.id == "WTP-DEP-01", "Scene save/load resumes the same active incident and hospital reserve state")
	main.hud.show_facility()
	panel.recover()
	check(WorldService.adapter.facilities.state.scenario.restored and WorldService.adapter.facilities.state.incidents.values()[0].state == "RECOVERING", "The source recovery control enters the incident recovery phase")
	WorldService.advance_minutes(26)
	panel.refresh()
	check(panel.gauges.service_capacity_pct.value == 100 and panel.incident_details.text.contains("RESOLVED"), "Live displays and incident records show verified full recovery")
	var before_comparison: String = Replay.digest(WorldService.adapter.snapshot())
	panel.compare()
	check(panel.report.cases.size() == 3 and panel.plot.cases.size() == 3, "Comparison creates three process curves and their metrics")
	check(panel.comparison_details.text.count("MATCHED") == 3 and Replay.digest(WorldService.adapter.snapshot()) == before_comparison, "All private experiment replays match while the live world remains unchanged")
	panel.export_report()
	var exported: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://aquacore_comparison.json"))
	check(exported.synthetic and exported.cases.size() == 3 and Replay.replay(exported.initial_snapshot, exported.cases[2]).matches, "The exported JSON report contains a reproducible initial snapshot and input tape")
	main.hud.close_overlay()
	var key := InputEventKey.new()
	key.keycode = KEY_H
	key.physical_keycode = KEY_H
	key.pressed = true
	Input.parse_input_event(key)
	key = key.duplicate() as InputEventKey
	key.pressed = false
	Input.parse_input_event(key)
	await get_tree().process_frame
	await get_tree().process_frame
	check(panel.visible, "H provides accessible keyboard access to AquaCore operations")
	main.hud.close_overlay()
	print("FACILITY_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
