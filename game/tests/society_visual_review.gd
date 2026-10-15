extends "res://tests/development_visual_review.gd"

func _review() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	get_tree().create_timer(50).timeout.connect(func() -> void: get_tree().quit(1))
	var main: Node3D = $Main
	get_viewport().set_disable_input(true)
	main.player.controls_locked = true
	main.rig.controls_locked = true
	main.rig.set_process(false)
	main.rig.camera.near = 0.15
	_look(Vector3(-5, 3.5, 24), Vector3(-14, 1.2, 16))
	main.hud.open_dialogue("r-daniel")
	main.hud.dialogue_action("report")
	await get_tree().create_timer(1.15).timeout
	WorldService.set_paused(true)
	await _capture("society_ticket_response")
	main.hud.dialogue_action("restricted")
	await _capture("society_denied_request")
	main.hud.close_overlay()
	main.hud.show_community()
	await _capture("society_community")
	main.hud.close_overlay()
	for index: int in range(5):
		if WorldService.get_entity("r-daniel").state == "BREAK": break
		WorldService.advance_routine()
	WorldService.set_paused(false)
	await get_tree().create_timer(2).timeout
	WorldService.set_paused(true)
	_look(Vector3(-17, 3.5, 30), Vector3(-17, 1.3, 21))
	SceneCoordinator.select("r-sarah")
	await _capture("society_break")
	main.rig.set_process(true)
	main.rig.show_city(Vector3.ZERO)
	await get_tree().create_timer(0.8).timeout
	WorldService.set_paused(false)
	await _capture("society_overhead")
	SceneCoordinator.select("")
	main.rig.show_region()
	await _capture("society_region")
	var output: String = ProjectSettings.globalize_path("res://../artifacts/city")
	var performance := FileAccess.open(output.path_join("performance_society.json"), FileAccess.WRITE)
	performance.store_string(JSON.stringify(_results, "\t"))
	performance.close()
	var trace := FileAccess.open(ProjectSettings.globalize_path("res://../artifacts/society/graphical_trace.json"), FileAccess.WRITE)
	trace.store_string(JSON.stringify(WorldService.snapshot(), "\t"))
	trace.close()
	print("SOCIETY_REVIEW_COMPLETE")
	get_tree().quit()
