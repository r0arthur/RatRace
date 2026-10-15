extends Node

const Main = preload("res://scenes/core/Main.tscn")

func _ready() -> void:
	call_deferred("_review")

func _capture(name: String) -> void:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	var directory: String = ProjectSettings.globalize_path("res://../artifacts/research")
	DirAccess.make_dir_recursive_absolute(directory)
	var error: Error = get_viewport().get_texture().get_image().save_png(directory + "/" + name + ".png")
	if error != OK: push_error("Research capture failed: " + str(error))

func _review() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	get_tree().create_timer(45).timeout.connect(func() -> void: get_tree().quit(1))
	WorldService.set_paused(true)
	var main: Node3D = Main.instantiate()
	add_child(main)
	await get_tree().process_frame
	get_viewport().set_disable_input(true)
	main.player.controls_locked = true
	main.rig.controls_locked = true
	main.rig.set_process(false)
	main.rig.camera.global_position = Vector3(-40, 18, 26)
	main.rig.camera.look_at(Vector3(-18, 3, 5))
	main.hud.show_research()
	var panel: ResearchPanel = main.hud.research
	await _capture("scope")
	panel.consent.button_pressed = true
	panel.create_session()
	panel.run_note()
	panel.validate_finding()
	await _capture("defended")
	panel.defense.button_pressed = false
	panel.run_note()
	panel.validate_finding()
	await _capture("flawed")
	panel.compare()
	await _capture("comparison")
	print("RESEARCH_VISUAL_REVIEW_COMPLETE / ", RenderingServer.get_video_adapter_name())
	get_tree().quit()
