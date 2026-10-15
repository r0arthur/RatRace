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
	SceneCoordinator.select("stadium-harbor")
	_look(Vector3(-372, 70, -238), Vector3(-284, 3, -334))
	await _capture("stadium")
	_look(Vector3(-284, 4.5, -270), Vector3(-284, 2, -306))
	await _capture("stadium_concourse")
	SceneCoordinator.select("build-meridian-tower")
	_look(Vector3(400, 62, -224), Vector3(334, 25, -292))
	await _capture("tower_construction")
	SceneCoordinator.select("build-brookfield")
	_look(Vector3(383, 65, -312), Vector3(284, 5, -390))
	await _capture("community_construction")
	SceneCoordinator.select("machine-build-district-tower-excavator")
	_look(Vector3(-68, 5, -393), Vector3(-61, 1.5, -401))
	await _capture("construction_machinery")
	main.rig.set_process(true)
	SceneCoordinator.select("")
	main.rig.show_region()
	await get_tree().create_timer(0.8).timeout
	await _capture("region_active")
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../artifacts/city/performance_development.json"), FileAccess.WRITE)
	if file == null:
		get_tree().quit(1)
		return
	file.store_string(JSON.stringify(_results, "\t"))
	file.close()
	print("DEVELOPMENT_REVIEW_COMPLETE")
	get_tree().quit()

func _look(eye: Vector3, target: Vector3) -> void:
	$Main.rig.camera.global_position = eye
	$Main.rig.camera.look_at(target)

func _capture(view_name: String) -> void:
	await super._capture(view_name)
	_results[-1]["simulation_paused"] = WorldService.paused
	_results[-1]["simulation_tick"] = WorldService.adapter.tick
