extends Node

@export var phase := "baseline"
@export var streaming_mode := -1
var sampling := false
var frames := 0
var frame_ms: Array[float] = []
var rows: Array = []

func _ready() -> void:
	call_deferred("_run")

func _process(delta: float) -> void:
	if sampling:
		frames += 1
		frame_ms.append(delta * 1000.0)

func sample(name: String) -> void:
	await get_tree().create_timer(1.0).timeout
	frames = 0
	frame_ms.clear()
	var start: int = Time.get_ticks_usec()
	sampling = true
	await get_tree().create_timer(3.0).timeout
	sampling = false
	var elapsed: float = (Time.get_ticks_usec() - start) / 1000000.0
	frame_ms.sort()
	await RenderingServer.frame_post_draw
	var picture: Image = get_viewport().get_texture().get_image()
	picture.save_png(ProjectSettings.globalize_path("res://../artifacts/regions/") + phase + "_" + name + ".png")
	var row: Dictionary = {"view": name, "fps": frames / elapsed, "sample_seconds": elapsed, "frame_p95_ms": frame_ms[mini(frame_ms.size() - 1, floori(frame_ms.size() * 0.95))], "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "visible_objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), "static_memory_bytes": OS.get_static_memory_usage(), "tick": WorldService.adapter.tick}
	if $Main.has_node("RegionStreaming"): row["streaming"] = $Main.get_node("RegionStreaming").statistics()
	rows.append(row)
	print("REGION_VISUAL_SAMPLE ", JSON.stringify(row))

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Regional graphical review requires a display.")
		get_tree().quit(1)
		return
	get_tree().create_timer(50).timeout.connect(func() -> void: get_tree().quit(1))
	var main: Node3D = $Main
	if streaming_mode >= 0 and main.has_node("RegionStreaming"): main.get_node("RegionStreaming").set_enabled(streaming_mode == 1)
	get_viewport().set_disable_input(true)
	main.player.controls_locked = true
	main.rig.controls_locked = true
	WorldService.set_paused(false)
	await sample("district")
	main.rig.show_region()
	await get_tree().create_timer(0.8).timeout
	await sample("coastal")
	main.rig.show_city(Vector3(1500, 0, -310))
	await get_tree().create_timer(0.8).timeout
	await sample("international")
	var result: Dictionary = {"phase": phase, "engine": Engine.get_version_info().string, "adapter": RenderingServer.get_video_adapter_name(), "renderer": RenderingServer.get_current_rendering_method(), "resolution": [get_viewport().size.x, get_viewport().size.y], "simulation_paused": WorldService.paused, "samples": rows, "notes": "Three-second active-world samples; not sustained profiling."}
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../artifacts/regions/") + phase + "_graphics.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("REGION_VISUAL_REVIEW_COMPLETE ", phase)
	get_tree().quit()
