extends "res://tests/development_visual_review.gd"

func _review() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	get_tree().create_timer(90).timeout.connect(func() -> void: get_tree().quit(1))
	var main: Node3D = $Main
	get_viewport().set_disable_input(true)
	main.player.controls_locked = true
	main.rig.controls_locked = true
	main.rig.set_process(false)
	main.rig.camera.near = 0.15
	main.hud.root.visible = false
	WorldService.set_paused(false)
	SceneCoordinator.select("WTP-001")
	_look(Vector3(-41, 23, 31), Vector3(-18, 4, 5))
	await _capture("aquacore_exterior")
	await get_tree().create_timer(7).timeout
	var terminal: PlantDisplay = get_tree().get_first_node_in_group("facility_terminals")
	var room: WalkableInterior = terminal.get_parent().get_parent()
	main.player.global_position = room.to_global(Vector3(0, 0.2, 2.8))
	_look(room.to_global(Vector3(0.8, 2.5, 2.95)), room.to_global(Vector3(0.3, 2.2, -3.0)))
	await _capture("aquacore_control_room")
	main.hud.root.visible = true
	main.hud.show_facility()
	main.hud.operations.start("WTP-DEP-01", "backup_unavailable")
	WorldService.advance_minutes(6)
	await _capture("aquacore_operations_failure")
	main.hud.operations.show_tab("Incidents and staff")
	await _capture("aquacore_incident_staff")
	main.hud.close_overlay()
	main.hud.root.visible = false
	WorldService.advance_minutes(32)
	WorldService.facility_action("facility.scenario.start", {"scenario_id": "WTP-DEP-01", "variant": "backup_unavailable"})
	WorldService.advance_minutes(6)
	main.rig.set_process(true)
	main.rig.show_city(Vector3(-8, 0, -12))
	await get_tree().create_timer(0.8).timeout
	main.rig.set_process(false)
	SceneCoordinator.select("WTP-001")
	_look(Vector3(-8, 112, 70), Vector3(-8, 0, -12))
	await _capture("aquacore_dependencies_failure")
	WorldService.advance_minutes(32)
	main.hud.root.visible = true
	main.hud.show_facility()
	main.hud.operations.compare()
	await _capture("aquacore_comparison")
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../artifacts/city/performance_aquacore.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(_results, "\t"))
	file.close()
	print("FACILITY_VISUAL_REVIEW_COMPLETE")
	get_tree().quit()
