extends "res://tests/city_visual_review.gd"

func _review() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	get_tree().create_timer(30).timeout.connect(func() -> void: get_tree().quit(1))
	var main: Node3D = $Main
	get_viewport().set_disable_input(true)
	main.player.controls_locked = true
	main.rig.controls_locked = true
	WorldService.set_paused(true)
	main.rig.set_process(false)
	main.rig.camera.near = 0.15
	for camera_id: String in ["cctv-street-1--42-16", "cctv-police-district-zero"]:
		var sensor: Node3D = _sensor(camera_id)
		if sensor == null:
			get_tree().quit(1)
			return
		SceneCoordinator.select(camera_id)
		var offset := Vector3(-4, 1.5, 5) if sensor.camera_kind == 0 else Vector3(-4, 1.8, 8)
		main.rig.camera.global_position = sensor.global_position + offset
		main.rig.camera.look_at(sensor.global_position - Vector3(0, 0.8, 0))
		await _capture("cctv_street" if sensor.camera_kind == 0 else "cctv_building")
	var train_camera: Node3D = get_tree().get_first_node_in_group("train_cameras")
	SceneCoordinator.select(train_camera.entity_id)
	main.rig.camera.global_position = train_camera.global_position + train_camera.global_basis.z * 7 + Vector3.UP * 1.5
	main.rig.camera.look_at(train_camera.global_position - Vector3.UP * 0.8)
	await _capture("cctv_train")
	main.rig.set_process(true)
	SceneCoordinator.select("")
	main.rig.show_region()
	await get_tree().create_timer(0.8).timeout
	WorldService.set_paused(false)
	await _capture("region_active")
	_results[-1]["simulation_paused"] = WorldService.paused
	_results[-1]["simulation_tick"] = WorldService.adapter.tick
	var output: String = ProjectSettings.globalize_path("res://../artifacts/city")
	var file := FileAccess.open(output.path_join("performance_cctv.json"), FileAccess.WRITE)
	if file == null:
		get_tree().quit(1)
		return
	file.store_string(JSON.stringify(_results, "\t"))
	file.close()
	print("CCTV_REVIEW_COMPLETE ", output)
	get_tree().quit()

func _sensor(entity_id: String) -> Node3D:
	for sensor: Node3D in get_tree().get_nodes_in_group("surveillance_cameras"):
		if sensor.entity_id == entity_id:
			return sensor
	return null
