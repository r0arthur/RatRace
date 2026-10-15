extends "res://tests/city_visual_review.gd"

func _review() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	get_tree().create_timer(40).timeout.connect(func() -> void: get_tree().quit(1))
	var main: Node3D = $Main
	get_viewport().set_disable_input(true)
	main.player.controls_locked = true
	main.rig.controls_locked = true
	main.rig.set_process(false)
	main.rig.camera.near = 0.15
	WorldService.set_paused(false)
	SceneCoordinator.select("robot-AIC-001-service")
	_look(Vector3(16, 2.8, 14), Vector3(16, 1.7, 9))
	await _capture("ai_building")
	SceneCoordinator.select("equipment-lobby--22--64-workstation")
	_look(Vector3(-22, 2.7, -47), Vector3(-22, 1.5, -60))
	await _capture("automation_lobby")
	SceneCoordinator.select("robot-WTP-001-inspection")
	_look(Vector3(-31, 4.5, 12), Vector3(-25, 1.5, 6))
	await _capture("plant_inspection_robot")
	SceneCoordinator.select("plant-seabrook-auto")
	_look(Vector3(-612, 5.5, -272), Vector3(-612, 1.8, -301))
	await _capture("car_assembly")
	SceneCoordinator.select("robot-plant-eastport-auto-assembly-1-1")
	_look(Vector3(624, 3.5, -289), Vector3(621.3, 1.8, -296))
	await _capture("assembly_robot")
	main.rig.set_process(true)
	SceneCoordinator.select("")
	main.rig.show_region()
	await get_tree().create_timer(0.8).timeout
	await _capture("region_active")
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../artifacts/city/performance_automation.json"), FileAccess.WRITE)
	if file == null:
		get_tree().quit(1)
		return
	file.store_string(JSON.stringify(_results, "\t"))
	file.close()
	print("AUTOMATION_REVIEW_COMPLETE")
	get_tree().quit()

func _look(eye: Vector3, target: Vector3) -> void:
	$Main.rig.camera.global_position = eye
	$Main.rig.camera.look_at(target)

func _capture(view_name: String) -> void:
	await super._capture(view_name)
	_results[-1]["simulation_paused"] = WorldService.paused
	_results[-1]["simulation_tick"] = WorldService.adapter.tick
