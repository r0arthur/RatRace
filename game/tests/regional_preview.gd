extends Node

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_open")

func _open() -> void:
	$Main.hud.show_regions("region-harbor-reach")
	if DisplayServer.get_name() != "headless":
		var geometry: CityGeometryStreaming = $Main.get_node("CityGeometryStreaming")
		while geometry.preparing: await get_tree().process_frame
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../artifacts/city_streaming/operations_preview.png"))
