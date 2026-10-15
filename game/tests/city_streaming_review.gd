extends Node

@export var phase := "baseline"
@export var geometry_enabled := false
var sampling := false
var frames := 0
var frame_ms: Array[float] = []
var rows: Array = []

func _process(delta: float) -> void:
	if sampling:
		frames += 1
		frame_ms.append(delta * 1000.0)

static func rss_bytes() -> int:
	var file := FileAccess.open("/proc/self/status", FileAccess.READ)
	if file == null: return -1
	for line: String in file.get_as_text().split("\n"):
		if line.begins_with("VmRSS:"):
			return int(line.trim_prefix("VmRSS:").strip_edges().get_slice("kB", 0).strip_edges()) * 1024
	return -1

func _ready() -> void:
	call_deferred("_run")

func sample(view: String) -> void:
	await get_tree().create_timer(2.0).timeout
	frames = 0
	frame_ms.clear()
	var started: int = Time.get_ticks_usec()
	sampling = true
	await get_tree().create_timer(4.0).timeout
	sampling = false
	var seconds: float = (Time.get_ticks_usec() - started) / 1000000.0
	frame_ms.sort()
	var row: Dictionary = {"view": view, "fps": frames / seconds, "sample_seconds": seconds, "frame_p95_ms": frame_ms[mini(frame_ms.size() - 1, floori(frame_ms.size() * 0.95))], "static_memory_bytes": OS.get_static_memory_usage(), "rss_bytes": rss_bytes(), "objects": Performance.get_monitor(Performance.OBJECT_COUNT), "resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "render_memory_bytes": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED), "tick": WorldService.adapter.tick}
	if $Main.has_node("CityGeometryStreaming"): row["geometry"] = $Main.get_node("CityGeometryStreaming").statistics()
	rows.append(row)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../artifacts/city_streaming/") + phase + "_" + view + ".png")
	print("CITY_GEOMETRY_SAMPLE ", JSON.stringify(row))

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	get_tree().create_timer(80).timeout.connect(func() -> void: get_tree().quit(1))
	get_viewport().set_disable_input(true)
	$Main.player.controls_locked = true
	$Main.rig.controls_locked = true
	if $Main.has_node("CityGeometryStreaming"):
		var geometry: CityGeometryStreaming = $Main.get_node("CityGeometryStreaming")
		# Prepare the same chunk format in both modes, then compare full residency with streaming.
		geometry.set_enabled(true)
		while not geometry.prepared: await get_tree().process_frame
		geometry.set_enabled(geometry_enabled)
		while geometry.statistics().pending_loads > 0 or (not geometry_enabled and geometry.statistics().loaded_regions.size() < 12): await get_tree().process_frame
	WorldService.set_paused(false)
	await sample("district")
	$Main.rig.show_region()
	await get_tree().create_timer(0.8).timeout
	await sample("coastal")
	$Main.rig.show_city(Vector3(1500, 0, -310))
	await get_tree().create_timer(0.8).timeout
	await sample("international")
	var result: Dictionary = {"phase": phase, "geometry_enabled": geometry_enabled, "engine": Engine.get_version_info().string, "renderer": RenderingServer.get_current_rendering_method(), "adapter": RenderingServer.get_video_adapter_name(), "resolution": [get_viewport().size.x, get_viewport().size.y], "simulation_paused": WorldService.paused, "samples": rows, "notes": "Four-second active-world samples after two-second warmup. Engine allocation, process RSS and renderer-reported memory are separate measures; no sustained throughput claim."}
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../artifacts/city_streaming/") + phase + "_graphics.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	print("CITY_GEOMETRY_REVIEW_COMPLETE ", phase)
	get_tree().quit()
