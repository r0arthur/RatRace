extends Node
const Main = preload("res://scenes/core/Main.tscn")

func _ready() -> void:
	call_deferred("_run")

func capture(name: String) -> void:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	var error: Error = get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../artifacts/regions/") + name + ".png")
	if error != OK: push_error("Regional capture failed: " + str(error))

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	get_tree().create_timer(45).timeout.connect(func() -> void: get_tree().quit(1))
	WorldService.set_paused(true)
	var main: Node3D = Main.instantiate()
	add_child(main)
	await get_tree().process_frame
	get_viewport().set_disable_input(true)
	main.hud.show_regions("region-harbor-reach")
	main.hud.regions.defense.button_pressed = false
	main.hud.regions.start()
	WorldService.advance_minutes(4)
	main.hud.regions.refresh()
	await capture("operations_outage")
	main.hud.regions.focus_city()
	await get_tree().create_timer(0.8).timeout
	await capture("regional_map")
	main.hud.show_regions("region-harbor-reach")
	main.hud.regions.recover()
	WorldService.advance_minutes(4)
	main.hud.regions.compare()
	await capture("regional_comparison")
	print("REGIONAL_VISUAL_DEMO_COMPLETE")
	get_tree().quit()
