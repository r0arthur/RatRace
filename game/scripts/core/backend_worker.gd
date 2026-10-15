extends SceneTree

# Private length-prefixed stdin RPC. No scene or client simulation runs here.
const Adapter = preload("res://scripts/core/local_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const SectorReplay = preload("res://scripts/sectors/sector_replay.gd")
const RegionReplay = preload("res://scripts/regions/regional_replay.gd")
var adapter := Adapter.new()
var _paused := false
var _speed := 1
var _staged: LocalWorldAdapter = null
var _stage_id := ""
var _stage_frame := 0
var _stage_remaining := 0

func _abort_stage() -> void:
	if _staged != null: _staged.dispose()
	_staged = null
	_stage_id = ""
	_stage_frame = 0
	_stage_remaining = 0

func _prepare_frame() -> Dictionary:
	_staged.step(null, [], true)
	_stage_frame += 1
	return {"stage_id": _stage_id, "frame": _stage_frame, "sim_time": _staged.sim_time, "jobs": _staged.regions.sample_jobs(), "done": false}

func _initialize() -> void:
	call_deferred("_run")

func _snapshot() -> Dictionary:
	var saved: Dictionary = adapter.snapshot()
	saved.merge({"paused": _paused, "simulation_speed": _speed, "clock_remainder": 0.0, "action_counter": 0})
	return saved

func _regions() -> Dictionary:
	return {"sim_time": adapter.sim_time, "world_revision": adapter.revision, "regions": adapter.regions.summaries(), "runs": adapter.regions.state.runs.duplicate(true)}

func _run() -> void:
	var error: String = adapter.load_world(Seed.read_json("res://data/world_seed.json"))
	print("RPC:" + JSON.stringify({"ready": error.is_empty(), "error": error}))
	if not error.is_empty():
		quit(1)
		return
	while true:
		var header: PackedByteArray = OS.read_buffer_from_stdin(4)
		if header.size() != 4: break
		var length: int = (int(header[0]) << 24) | (int(header[1]) << 16) | (int(header[2]) << 8) | int(header[3])
		if length < 1 or length > 16777216: break
		var bytes: PackedByteArray = OS.read_buffer_from_stdin(length)
		if bytes.size() != length: break
		var request: Variant = JSON.parse_string(bytes.get_string_from_utf8())
		if not request is Dictionary: break
		var result: Dictionary = {}
		if _staged != null and request.get("op") not in ["stage_samples", "stage_abort", "snapshot"]:
			print("RPC:" + JSON.stringify({"error": "regional_stage_pending", "result": {}, "snapshot": _snapshot(), "regions": _regions()}))
			continue
		match request.get("op", ""):
			"stage_tick":
				if not request.get("stage_id") is String or request.stage_id.is_empty() or request.stage_id.length() > 100:
					error = "invalid_regional_stage"
				elif _paused: result = {"done": true}
				else:
					_staged = Adapter.new()
					error = _staged.restore(_snapshot())
					if error.is_empty():
						_stage_id = request.stage_id
						_stage_remaining = _speed
						result = _prepare_frame()
					else: _abort_stage()
			"stage_samples":
				if _staged == null or request.get("stage_id") != _stage_id or request.get("frame") != _stage_frame or not request.get("samples") is Dictionary:
					error = "stale_regional_stage"
				else:
					error = _staged.regions.apply_samples(request.samples)
					if error.is_empty():
						_staged.population.step(_staged.sim_time, _staged.events)
						_stage_remaining -= 1
						if _stage_remaining > 0: result = _prepare_frame()
						else:
							adapter.dispose()
							adapter = _staged
							_staged = null
							_abort_stage()
							result = {"done": true}
			"stage_abort":
				if _staged != null and request.get("stage_id") != _stage_id: error = "stale_regional_stage"
				else:
					_abort_stage()
					result = {"aborted": true}
			"action":
				result = adapter.submit_action(request.action)
				if result.status == "accepted" and request.get("model_reply") is String:
					result["model_reply"] = request.model_reply
					result["trace_id"] = request.action.action_id
					adapter._results[request.action.action_id] = result.duplicate(true)
			"tick":
				if not _paused:
					for index: int in range(_speed): adapter.step()
			"reset":
				error = adapter.load_world(Seed.read_json("res://data/world_seed.json"))
				_paused = false
				_speed = 1
			"restore":
				error = adapter.restore(request.snapshot)
				if error.is_empty():
					_paused = bool(request.snapshot.get("paused", false))
					_speed = int(request.snapshot.get("simulation_speed", 1))
			"control":
				_paused = bool(request.get("paused", _paused))
				_speed = int(request.get("simulation_speed", _speed))
			"snapshot": pass
			"sector_compare": result = SectorReplay.compare(_snapshot(), request.get("scenario_id", "GRID-01"), request.get("include_builder", true))
			"region_summary": result = {"schema_version": "1.0", "sim_time": adapter.sim_time, "world_revision": adapter.revision, "regions": adapter.regions.summaries(request.get("country_id", "")), "runs": adapter.regions.state.runs.duplicate(true)}
			"region_compare": result = RegionReplay.compare(_snapshot(), request.get("region_id", "region-harbor-reach"), request.get("scenario_id", "REGION-GRID-01"))
			_: error = "unknown_operation"
		print("RPC:" + JSON.stringify({"error": error, "result": result, "snapshot": _snapshot(), "regions": _regions(), "population": adapter.population.summaries(adapter.sim_time)}))
		error = ""
	_abort_stage()
	adapter.dispose()
	quit()
