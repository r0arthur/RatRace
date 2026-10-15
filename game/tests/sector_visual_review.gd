extends Node
const Main = preload("res://scenes/core/Main.tscn")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")

func _ready() -> void:
	call_deferred("_review")

func capture(name: String) -> void:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	var error: Error = get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../artifacts/sectors/") + name + ".png")
	if error != OK: push_error("Sector capture failed: " + str(error))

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
	WorldService.builder_action(Fixture.example())
	main.hud.show_sectors()
	main.hud.sectors.defense.button_pressed = false
	main.hud.sectors.start()
	WorldService.advance_minutes(6)
	await capture("connected_incident")
	main.hud.sectors.show_map()
	await get_tree().create_timer(0.5).timeout
	await capture("service_dependency_map")
	main.hud.show_sectors()
	main.hud.sectors.recover()
	WorldService.advance_minutes(28)
	main.hud.sectors.compare()
	await capture("curated_comparison")
	print("SECTOR_VISUAL_REVIEW_COMPLETE / ", RenderingServer.get_video_adapter_name())
	get_tree().quit()
