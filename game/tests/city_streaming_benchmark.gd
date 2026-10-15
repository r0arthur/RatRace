extends Node

const Fixture = preload("res://scripts/builder/builder_fixture.gd")
var geometry: CityGeometryStreaming

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_run")

func settle(focus: Vector3, overview: bool = false) -> void:
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		geometry.stream_at(focus, Vector3.ZERO, overview)
		geometry._finish_loads()
		var stats: Dictionary = geometry.statistics()
		if stats.pending_loads == 0 and stats.wanted_regions.all(func(id: String) -> bool: return is_instance_valid(geometry.chunks[id].root)): return
		await get_tree().process_frame
	push_error("Benchmark geometry load timed out")
	get_tree().quit(1)

func measurement() -> Dictionary:
	return {"static_memory_bytes": OS.get_static_memory_usage(), "objects": Performance.get_monitor(Performance.OBJECT_COUNT), "resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), "geometry": geometry.statistics()}

func _run() -> void:
	geometry = $Main.get_node("CityGeometryStreaming")
	await get_tree().process_frame
	geometry.set_enabled(true)
	while not geometry.prepared: await get_tree().process_frame
	geometry.set_process(false)
	var original: String = Fixture.signature(WorldService.adapter.snapshot())
	geometry.set_enabled(false)
	await settle(Vector3.ZERO)
	var resident: Dictionary = measurement()
	geometry.enabled = true
	await settle(Vector3.ZERO, true)
	var nearby: Dictionary = measurement()
	await settle(Vector3(1500, 0, -1350))
	await settle(Vector3.ZERO, true)
	var warmed: Dictionary = measurement()
	var started: int = Time.get_ticks_usec()
	for _cycle: int in range(12):
		await settle(Vector3(1500, 0, -1350))
		await settle(Vector3.ZERO, true)
	var repeated: Dictionary = measurement()
	var result: Dictionary = {"engine": Engine.get_version_info().string, "environment": "headless", "resident": resident, "nearby": nearby, "warmed": warmed, "after_twelve_round_trips": repeated, "round_trip_cycles": 12, "round_trip_total_ms": (Time.get_ticks_usec() - started) / 1000.0, "authoritative_state_unchanged": original == Fixture.signature(WorldService.adapter.snapshot()), "notes": "Engine allocation and resource/node counts. Headless loads are staged on the main thread to avoid dummy-renderer allocator races; this is not graphical FPS or process RSS."}
	var path: String = ProjectSettings.globalize_path("res://../artifacts/city_streaming/benchmark.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	print("CITY_STREAMING_BENCHMARK ", JSON.stringify(result))
	get_tree().quit(0 if result.authoritative_state_unchanged else 1)
