extends Node
const Local = preload("res://scripts/core/local_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const Replay = preload("res://scripts/sectors/sector_replay.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")

func _ready() -> void:
	call_deferred("_run")

func compare_released(initial: Dictionary) -> bool:
	# The report and its private copies leave scope before the memory reading.
	var report: Dictionary = Replay.compare(initial, "GRID-01")
	return not report.has("error")

func _run() -> void:
	var adapter := Local.new()
	adapter.load_world(Seed.read_json("res://data/world_seed.json"))
	var initial: Dictionary = adapter.snapshot()
	var results: Array = []
	for scenario: String in ["GRID-01", "COMMS-01"]:
		var memory_before: int = OS.get_static_memory_usage()
		var started: int = Time.get_ticks_usec()
		var report: Dictionary = Replay.compare(initial, scenario)
		var elapsed: float = (Time.get_ticks_usec() - started) / 1000.0
		if report.has("error"):
			push_error(report.error)
			get_tree().quit(1)
			return
		var timings: Array = []
		for case: Dictionary in report.cases: timings.append({"variant": case.variant, "benchmark": case.benchmark})
		results.append({"scenario_id": scenario, "private_compare_and_replay_ms": elapsed, "static_memory_before_bytes": memory_before, "static_memory_after_bytes": OS.get_static_memory_usage(), "variants": timings})
	# A classroom at the authoring limit exercises the maximum added service/staff cost.
	var entries: Array = []
	var plots: Array = Fixture.catalog().plots
	for index: int in range(4):
		var entry: Dictionary = Fixture.example().entries[0]
		entry.key = "benchmark-%d" % index
		entry.plot_id = plots[index].id
		entry.staff.append(entry.staff[0].duplicate(true))
		entry.staff.append(entry.staff[1].duplicate(true))
		entries.append(entry)
	var placed: Dictionary = adapter.submit_action({"schema_version": "1.0", "action_id": "benchmark-classroom", "actor_id": "human-local", "world_id": "district-zero", "target_id": "district-zero", "action_type": "builder.apply", "expected_revision": adapter.revision, "payload": {"fixture": Fixture.envelope(entries)}})
	if placed.status != "accepted":
		get_tree().quit(1)
		return
	var largest_started: int = Time.get_ticks_usec()
	var largest: Dictionary = Replay.compare(adapter.snapshot(), "GRID-01")
	if largest.has("error"):
		push_error(largest.error)
		get_tree().quit(1)
		return
	var classroom: Dictionary = {"authored_facilities": 4, "authored_staff": 16, "service_nodes": Replay.ids(adapter).size(), "scenario_id": "GRID-01", "private_compare_and_replay_ms": (Time.get_ticks_usec() - largest_started) / 1000.0, "replays_matched": largest.cases.all(func(case: Dictionary) -> bool: return case.replay.matches)}
	largest.clear()
	var repeated_memory: Array = []
	for iteration: int in range(5):
		if not compare_released(initial):
			get_tree().quit(1)
			return
		repeated_memory.append(OS.get_static_memory_usage())
	var result: Dictionary = {"engine": Engine.get_version_info().string, "environment": "headless", "renderer": RenderingServer.get_current_rendering_method(), "horizon_minutes": 32, "notes": "Wall timings include comparison and replay; static engine memory is not process RSS or graphical FPS. Repeated readings follow report release.", "results": results, "maximum_classroom": classroom, "repeated_compare_static_memory_bytes": repeated_memory}
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../artifacts/sectors/benchmark.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("SECTOR_BENCHMARK ", JSON.stringify(result))
	get_tree().quit()
