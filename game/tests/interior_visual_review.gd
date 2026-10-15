extends "res://tests/development_visual_review.gd"

func _review() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	get_tree().create_timer(80).timeout.connect(func() -> void: get_tree().quit(1))
	var main: Node3D = $Main
	get_viewport().set_disable_input(true)
	main.player.controls_locked = true
	main.rig.controls_locked = true
	main.rig.set_process(false)
	main.rig.camera.near = 0.15
	main.hud.root.visible = false
	WorldService.set_paused(false)
	_look(Vector3(-16, 2.3, 14), Vector3(-17, 1.2, 8))
	await _capture("interior_office_entry")
	await get_tree().create_timer(20).timeout
	_look(Vector3(-17.8, 2.5, 10.7), Vector3(-17, 1.15, 6.5))
	await _capture("interior_aquacore_work")
	_look(Vector3(-21.2, 2.7, 60.8), Vector3(-22, 1.2, 50))
	await _capture("interior_mall_activity")
	_look(Vector3(-17.5, 2.2, 59.3), Vector3(-15, 1, 54))
	await _capture("interior_mall_counters")
	var police: WalkableInterior
	var tower: WalkableInterior
	for room: WalkableInterior in get_tree().get_nodes_in_group("walkable_interiors"):
		if room.owner_entity_id == "police-district-zero": police = room
		if tower == null and room.owner_entity_id.is_empty(): tower = room
	_look(police.to_global(Vector3(0, 2.5, 4.5)), police.to_global(Vector3(-2, 1.2, -2)))
	await _capture("interior_police_work")
	_look(tower.to_global(Vector3(0, 2.7, tower.room_size.z / 2 - 1)), tower.to_global(Vector3(-2, 1.2, -3)))
	await _capture("interior_tower_work")
	SceneCoordinator.select(tower.entity_id)
	main.rig.show_city(tower.global_position)
	await get_tree().create_timer(0.8).timeout
	main.rig.set_process(false)
	_look(tower.global_position + Vector3(23, 30, 27), tower.global_position)
	await _capture("interior_tower_cutaway")
	SceneCoordinator.select("site-central-mall")
	main.player.global_position = Vector3(-22, 0.1, 59)
	main.rig.show_city(Vector3(-22, 0, 54))
	await get_tree().create_timer(0.8).timeout
	main.rig.set_process(false)
	_look(Vector3(-2, 32, 78), Vector3(-22, 0, 54))
	await _capture("interior_mall_cutaway")
	main.hud.root.visible = true
	main.rig.set_process(true)
	SceneCoordinator.select("")
	main.rig.show_region()
	await get_tree().create_timer(0.8).timeout
	await _capture("interior_region_active")
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../artifacts/city/performance_interiors.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(_results, "\t"))
	file.close()
	print("INTERIOR_REVIEW_COMPLETE")
	get_tree().quit()
