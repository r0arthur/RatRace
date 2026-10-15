extends Node

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_capture")

func _capture() -> void:
	await get_tree().process_frame
	assert(ProjectSettings.get_setting("application/config/name") == "RatRace")
	assert($Main.hud.location_title.text == "RatRace")
	assert($Main.has_node("RatRace"))
	assert(WorldService.adapter.world.display_name == "RatRace")
	if DisplayServer.get_name() == "headless":
		print("RATRACE_BRANDING_PREVIEW project, world and HUD use RatRace")
		get_tree().quit()
		return
	var geometry: Node = $Main.get_node("CityGeometryStreaming")
	while not geometry.prepared or geometry.preparing: await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/branding/"
	get_viewport().get_texture().get_image().save_png(output + "ratrace.png")
	print("RATRACE_BRANDING_PREVIEW graphical RatRace project, scene and HUD / offline world")
