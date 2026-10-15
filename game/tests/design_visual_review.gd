extends "res://tests/development_visual_review.gd"

func _review() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	get_tree().create_timer(55).timeout.connect(func() -> void: get_tree().quit(1))
	var main: Node3D = $Main
	get_viewport().set_disable_input(true)
	main.player.controls_locked = true
	main.rig.controls_locked = true
	main.rig.set_process(false)
	main.rig.camera.near = 0.15
	WorldService.set_paused(false)
	SceneCoordinator.select("")
	_look(Vector3(-37, 9, 45), Vector3(-46, 25, -42))
	await _capture("design_architecture")
	WorldService.set_paused(true)
	var resident: Node3D = main.get_node("Residents/Sarah")
	resident.get_node("Avatar").rotation.y = 0
	_look(resident.global_position + Vector3(0, 1.7, 3.5), resident.global_position + Vector3(0, 1.1, 0))
	await _capture("design_people")
	WorldService.set_paused(false)
	var cabinet: Node3D = get_tree().get_nodes_in_group("industrial_detail_kits")[0]
	_look(cabinet.global_position + Vector3(3, 2.4, 4), cabinet.global_position + Vector3(0, 1.2, 0))
	await _capture("design_control_equipment")
	_look(Vector3(-45, 12, 14), Vector3(-17, 2.3, -5))
	await _capture("design_water_plant")
	_look(Vector3(-627, 4, -283), Vector3(-611, 1.6, -297))
	await _capture("design_car_plant")
	SceneCoordinator.select("stadium-harbor")
	_look(Vector3(-372, 70, -238), Vector3(-284, 3, -334))
	await _capture("design_stadium")
	SceneCoordinator.select("build-brookfield")
	_look(Vector3(383, 65, -312), Vector3(284, 5, -390))
	await _capture("design_community")
	SceneCoordinator.select("machine-build-district-tower-excavator")
	_look(Vector3(-68, 4, -393), Vector3(-61, 1.5, -401))
	await _capture("design_construction")
	main.rig.set_process(true)
	SceneCoordinator.select("")
	main.rig.show_region()
	await get_tree().create_timer(0.8).timeout
	await _capture("design_region")
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../artifacts/city/performance_design.json"), FileAccess.WRITE)
	if file == null:
		get_tree().quit(1)
		return
	file.store_string(JSON.stringify(_results, "\t"))
	file.close()
	print("DESIGN_REVIEW_COMPLETE")
	get_tree().quit()

func _capture(view_name: String) -> void:
	await super._capture(view_name)
	_results[-1]["process_ms"] = snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000, 0.1)
	_results[-1]["physics_ms"] = snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000, 0.1)
