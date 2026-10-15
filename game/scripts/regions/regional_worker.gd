extends SceneTree

# Pure country-scoped samples. No world adapter, events, clocks, tools or persistence.
const Model = preload("res://scripts/regions/regional_model.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const JOB_FIELDS: Array[String] = ["id", "region_id", "country_id", "scenario_id", "source_service", "started_at", "natural_restore_at", "restored_at", "defense_enabled", "support_delivered_at"]
var country_id := ""
var config_digest := ""

func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--country="): country_id = argument.trim_prefix("--country=")
	config_digest = (FileAccess.get_file_as_string("res://data/regional_simulation.json") + "\n" + FileAccess.get_file_as_string("res://data/capacity_simulation.json")).sha256_text()
	call_deferred("_run")

func _valid_job(job: Variant, time: int) -> bool:
	if not Fixture.closed(job, JOB_FIELDS): return false
	if not job.id is String or not job.region_id is String or job.country_id != country_id or job.source_service not in ["electricity", "telecom"] or not job.defense_enabled is bool: return false
	if job.id.length() != 8 or not job.id.begins_with("REG-") or not job.id.substr(4).is_valid_int() or int(job.id.substr(4)) not in range(1, 25): return false
	var region: Dictionary = Model.region(job.region_id)
	if region.is_empty() or region.country_id != country_id or region.mode == "linked_core": return false
	for key: String in ["started_at", "natural_restore_at", "restored_at", "support_delivered_at"]:
		if not LocalWorldAdapter.whole_number(job[key]): return false
	var start: int = int(job.started_at)
	if not job.scenario_id is String: return false
	var scenario: Dictionary = Model.scenario(job.scenario_id)
	if scenario.is_empty() or scenario.source_service != job.source_service: return false
	var duration: int = int(scenario.duration_minutes)
	var restored: int = int(job.restored_at)
	var delivered: int = int(job.support_delivered_at)
	return start >= 0 and time >= start and time - start <= 24 and int(job.natural_restore_at) == start + duration and (restored == -1 or restored >= start and restored <= mini(time, int(job.natural_restore_at))) and (delivered == -1 or job.defense_enabled and delivered >= start and delivered <= time)

func _sample(request: Dictionary) -> Dictionary:
	if not Fixture.closed(request, ["op", "stage_id", "frame", "sim_time", "country_id", "config_digest", "jobs"]) or request.op != "sample" or request.country_id != country_id or request.config_digest != config_digest:
		return {"error": "regional_worker_scope_mismatch"}
	if not request.stage_id is String or request.stage_id.is_empty() or request.stage_id.length() > 100 or not LocalWorldAdapter.whole_number(request.frame) or int(request.frame) not in [1, 2, 3, 4] or not LocalWorldAdapter.whole_number(request.sim_time) or int(request.sim_time) < 0 or not request.jobs is Array or request.jobs.size() > 4:
		return {"error": "invalid_regional_job"}
	var samples: Dictionary = {}
	for job: Variant in request.jobs:
		if not _valid_job(job, int(request.sim_time)) or samples.has(job.id): return {"error": "invalid_regional_job"}
		samples[job.id] = Model.measure(job, int(request.sim_time))
	return {"error": "", "stage_id": request.stage_id, "frame": request.frame, "sim_time": request.sim_time, "country_id": country_id, "config_digest": config_digest, "samples": samples}

func _run() -> void:
	var ready: bool = not Model.country(country_id).is_empty()
	print("RPC:" + JSON.stringify({"ready": ready, "country_id": country_id, "config_digest": config_digest}))
	if not ready:
		quit(1)
		return
	while true:
		var header: PackedByteArray = OS.read_buffer_from_stdin(4)
		if header.size() != 4: break
		var length: int = (int(header[0]) << 24) | (int(header[1]) << 16) | (int(header[2]) << 8) | int(header[3])
		if length < 1 or length > 65536: break
		var bytes: PackedByteArray = OS.read_buffer_from_stdin(length)
		if bytes.size() != length: break
		var request: Variant = JSON.parse_string(bytes.get_string_from_utf8())
		if not request is Dictionary: break
		print("RPC:" + JSON.stringify(_sample(request)))
	quit()
