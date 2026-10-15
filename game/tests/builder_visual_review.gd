extends Node
const Main = preload("res://scenes/core/Main.tscn")

func _ready() -> void:
	call_deferred("_review")

func capture(name: String) -> void:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	var error: Error = get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../artifacts/builder/") + name + ".png")
	if error != OK: push_error("Builder capture failed: " + str(error))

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
	main.hud.show_builder()
	await capture("builder_form")
	main.hud.builder.place_draft()
	main.hud.close_overlay()
	var bank: BuilderFacility = get_tree().get_first_node_in_group("builder_facilities")
	main.rig.camera.global_position = bank.global_position + Vector3(19, 11, 20)
	main.rig.camera.look_at(bank.global_position + Vector3(0, 2, 0))
	SceneCoordinator.select(bank.entity_id)
	await capture("conventional_bank")
	main.hud.show_builder()
	main.hud.builder.export_fixture()
	await capture("builder_export")
	print("BUILDER_VISUAL_REVIEW_COMPLETE / ", RenderingServer.get_video_adapter_name())
	get_tree().quit()
