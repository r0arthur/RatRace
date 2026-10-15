extends Node
const Local = preload("res://scripts/core/local_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const Replay = preload("res://scripts/regions/regional_replay.gd")

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var adapter := Local.new()
	adapter.load_world(Seed.read_json("res://data/world_seed.json"))
	var initial: Dictionary = adapter.snapshot()
	var started: int = Time.get_ticks_usec()
	var report: Dictionary = Replay.compare(initial)
	if report.has("error"):
		push_error(report.error)
		get_tree().quit(1)
		return
	var compare_ms: float = (Time.get_ticks_usec() - started) / 1000.0
	var timings: Array = []
	for case: Dictionary in report.cases: timings.append({"variant": case.variant, "benchmark": case.benchmark, "replay_matches": case.replay.matches})
	started = Time.get_ticks_usec()
	for region_id: String in ["region-harbor-reach", "region-meridian-bay", "region-seabrook", "region-paris"]:
		var result: Dictionary = adapter.submit_action({"schema_version": "1.0", "action_id": "regional-benchmark-" + region_id, "actor_id": "human-local", "world_id": "district-zero", "target_id": region_id, "action_type": "regional.start", "expected_revision": adapter.revision, "payload": {"scenario_id": "REGION-GRID-01", "defense_enabled": true}})
		if result.status != "accepted":
			push_error(result.reason_code)
			get_tree().quit(1)
			return
	var phases: Array = []
	for minute: int in range(24):
		adapter.step()
		phases.append(adapter.regions.state.runs.values().map(func(run: Dictionary) -> String: return run.phase))
	var outcome: Dictionary = {"engine": Engine.get_version_info().string, "environment": "headless", "region_count": 12, "horizon_minutes": 24, "private_compare_and_replay_ms": compare_ms, "variants": timings, "concurrent_exercises": 4, "concurrent_steps_ms": (Time.get_ticks_usec() - started) / 1000.0, "all_resolved": adapter.regions.state.runs.values().all(func(run: Dictionary) -> bool: return run.phase == "RESOLVED"), "new_event_count": adapter.events.size(), "static_memory_bytes": OS.get_static_memory_usage(), "notes": "Timings include the existing society/company workload; engine static memory is not process RSS or rendered FPS."}
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../artifacts/regions/benchmark.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(outcome, "\t"))
	file.close()
	adapter.dispose()
	print("REGIONAL_BENCHMARK ", JSON.stringify(outcome))
	get_tree().quit(0 if outcome.all_resolved else 1)
