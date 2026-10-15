extends Node

signal world_loaded
signal event_created(event: Dictionary)
signal clock_changed
signal pause_changed
signal notification(message: String)
signal resident_changed(resident_id: String)
signal society_changed
signal companies_changed
signal research_changed
signal builder_changed
signal sectors_changed
signal regions_changed
signal population_changed
signal facilities_changed
signal action_completed(result: Dictionary)
signal authority_changed
signal team_changed
signal chat_changed

const Adapter = preload("res://scripts/core/local_world_adapter.gd")
const Remote = preload("res://scripts/core/remote_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const SEED_PATH := "res://data/world_seed.json"
var adapter: LocalWorldAdapter = Adapter.new()
var authority_mode := "local"
var connection_status := "Offline simulation"
var _client_nonce := ""
var paused := false
var load_error := ""
var _action_counter := 0
var _elapsed := 0.0
var simulation_speed := 1

func _ready() -> void:
	if OS.get_environment("AI_CIV_SERVER_WORKER") == "1":
		set_process(false)
		return
	reset_to_seed()
	_client_nonce = "%x" % Time.get_ticks_usec()
	if OS.get_environment("WORLD_ADAPTER") == "remote": use_backend()

func _process(delta: float) -> void:
	if adapter is RemoteWorldAdapter:
		adapter.poll(delta)
		if adapter.connected and not paused: _elapsed = minf(_elapsed + delta * simulation_speed, 0.999)
		return
	if paused or not load_error.is_empty():
		return
	_elapsed += delta * simulation_speed
	var steps := 0
	while _elapsed >= 1.0 and steps < 16:
		_elapsed -= 1.0
		var before: int = adapter.events.size()
		adapter.step()
		_publish(before)
		clock_changed.emit()
		steps += 1

func reset_to_seed() -> bool:
	if adapter is RemoteWorldAdapter:
		var queued: Dictionary = adapter.request("reset", {})
		notification.emit(queued.get("reply", queued.reason_code))
		return false
	var error: String = adapter.load_world(Seed.read_json(SEED_PATH))
	if not error.is_empty():
		load_error = error
		push_error(error)
		notification.emit(error)
		return false
	load_error = ""
	_action_counter = 0
	_elapsed = 0.0
	simulation_speed = 1
	paused = false
	world_loaded.emit()
	clock_changed.emit()
	pause_changed.emit()
	return true

func get_entity(entity_id: String) -> Dictionary:
	return adapter.get_entity(entity_id)

func list_entities(category: String) -> Array:
	return adapter.list_entities(category)

func submit_action(action: Dictionary) -> Dictionary:
	var start: int = adapter.events.size()
	var result: Dictionary = adapter.submit_action(action)
	_publish(start)
	return result

func _publish(start: int) -> void:
	var changed: Dictionary = {}
	for index: int in range(start, adapter.events.size()):
		var event: Dictionary = adapter.events[index]
		event_created.emit(event.duplicate(true))
		if event.event_type == "resident.state_changed":
			changed[event.actor_id] = true
		elif event.event_type == "resident.responded":
			notification.emit(event.payload.text)
		if event.event_type.begins_with("research."): changed["@research"] = true
		if event.event_type.begins_with("builder."): changed["@builder"] = true
		if event.event_type.begins_with("sector."): changed["@sectors"] = true
		if event.event_type.begins_with("regional."): changed["@regions"] = true
		if event.event_type.begins_with("population."): changed["@population"] = true
		if event.event_type.begins_with("company.") or event.event_type.begins_with("travel."):
			changed["@companies"] = true
		if event.event_type.begins_with("facility.") or event.event_type.begins_with("incident.") or event.event_type.begins_with("dependency."):
			changed["@facilities"] = true
		if event.event_type == "facility.staff_notified":
			changed[event.actor_id] = true
			notification.emit(event.payload.text)
	for id: String in changed:
		if id == "@population": population_changed.emit()
		elif id == "@regions": regions_changed.emit()
		elif id == "@sectors":
			sectors_changed.emit()
			facilities_changed.emit()
		elif id == "@builder": builder_changed.emit()
		elif id == "@research": research_changed.emit()
		elif id == "@companies": companies_changed.emit()
		elif id == "@facilities": facilities_changed.emit()
		else: resident_changed.emit(id)
	if adapter.events.size() > start:
		society_changed.emit()

func talk(resident_id: String, topic: String = "greeting", source_event_id: String = "") -> Dictionary:
	var id: String = _next_action_id()
	return submit_action({
		"schema_version": "1.0", "action_id": id,
		"world_id": adapter.world.world_id, "actor_id": "human-local", "target_id": resident_id,
		"action_type": "resident.request" if topic in ["report", "restricted"] else ("conversation.start" if source_event_id.is_empty() else "conversation.message"),
		"expected_revision": adapter.revision, "payload": {"topic": topic, "source_event_id": source_event_id}
	})

func end_conversation(resident_id: String, source: String) -> Dictionary:
	var id: String = _next_action_id()
	return submit_action({"schema_version": "1.0", "action_id": id, "world_id": adapter.world.world_id, "actor_id": "human-local", "target_id": resident_id, "action_type": "conversation.end", "expected_revision": adapter.revision, "payload": {"source_event_id": source}})

func company_action(type: String, target: String, payload: Dictionary = {}) -> Dictionary:
	var id: String = _next_action_id()
	return submit_action({"schema_version": "1.0", "action_id": id, "world_id": adapter.world.world_id, "actor_id": "human-local", "target_id": target, "action_type": type, "expected_revision": adapter.revision, "payload": payload})

func researcher_id() -> String:
	if adapter is RemoteWorldAdapter and adapter.researcher_session.get("mode") == "shared":
		return adapter.researcher_session.get("researcher_id", "")
	return ""

func researcher_trip() -> Dictionary:
	var id := researcher_id()
	return adapter.companies.state.travel if id.is_empty() else adapter.companies.journeys.trip_for(id)

func researcher_country_id() -> String:
	var id := researcher_id()
	return adapter.companies.state.country_id if id.is_empty() else adapter.companies.journeys.country_id(id)

func facility_action(type: String, payload: Dictionary = {}) -> Dictionary:
	return company_action(type, "WTP-001", payload)

func advance_routine() -> Dictionary:
	var id: String = _next_action_id()
	var result: Dictionary = submit_action({"schema_version": "1.0", "action_id": id, "world_id": adapter.world.world_id, "actor_id": "human-local", "target_id": adapter.world.world_id, "action_type": "simulation.advance", "expected_revision": adapter.revision, "payload": {"minutes": adapter.society.next_transition(adapter.sim_time)}})
	clock_changed.emit()
	return result

func advance_minutes(minutes: int) -> Dictionary:
	var result: Dictionary = company_action("simulation.advance", adapter.world.world_id, {"minutes": minutes})
	clock_changed.emit()
	return result

func set_speed(value: int) -> void:
	if adapter is RemoteWorldAdapter:
		if value in [1, 4]: adapter.request("control", {"simulation_speed": value})
		return
	if value in [1, 4]:
		simulation_speed = value
		clock_changed.emit()

func resident_activity(id: String) -> Dictionary:
	return adapter.society.activity(id)

func set_paused(value: bool) -> void:
	if adapter is RemoteWorldAdapter:
		adapter.request("control", {"paused": value})
		return
	paused = value
	pause_changed.emit()

func clock_text() -> String:
	var minutes: int = adapter.sim_time
	return "%02d:%02d" % [int(float(minutes) / 60) % 24, minutes % 60]

func snapshot() -> Dictionary:
	var saved: Dictionary = adapter.snapshot()
	saved["action_counter"] = _action_counter
	saved["simulation_speed"] = simulation_speed
	saved["clock_remainder"] = _elapsed
	return saved

func restore(saved: Dictionary) -> bool:
	if adapter is RemoteWorldAdapter:
		var queued: Dictionary = adapter.request("restore", {"snapshot": saved})
		notification.emit(queued.get("reply", queued.reason_code))
		return false
	var remainder: Variant = saved.get("clock_remainder", 0.0)
	if not (remainder is float or remainder is int) or not is_finite(float(remainder)) or float(remainder) < 0 or float(remainder) >= 1:
		notification.emit("Load failed: invalid clock remainder.")
		return false
	var speed: Variant = saved.get("simulation_speed", 1)
	if not Adapter.whole_number(speed) or int(speed) not in [1, 4]:
		notification.emit("Load failed: invalid simulation speed.")
		return false
	var error: String = adapter.restore(saved)
	if not error.is_empty():
		notification.emit("Load failed: " + error)
		return false
	_action_counter = maxi(int(saved.get("action_counter", 0)), 0)
	for id: String in adapter.snapshot().actions:
		var suffix: String = id.trim_prefix("act-")
		if id.begins_with("act-") and suffix.is_valid_int():
			_action_counter = maxi(_action_counter, int(suffix))
	_elapsed = float(remainder)
	simulation_speed = int(saved.get("simulation_speed", 1))
	paused = false
	world_loaded.emit()
	clock_changed.emit()
	pause_changed.emit()
	return true

func _next_action_id() -> String:
	_action_counter += 1
	return "act-%s-%06d" % [_client_nonce, _action_counter] if authority_mode == "remote" else "act-%06d" % _action_counter

func use_backend() -> bool:
	if adapter is RemoteWorldAdapter: return true
	_client_nonce = Crypto.new().generate_random_bytes(8).hex_encode()
	var remote := Remote.new()
	var error: String = remote.load_world(Seed.read_json(SEED_PATH))
	if not error.is_empty(): return false
	adapter = remote
	authority_mode = "remote"
	paused = true
	_elapsed = 0.0
	remote.received.connect(_remote_received)
	remote.completed.connect(_remote_completed)
	remote.region_feed.changed.connect(func() -> void: regions_changed.emit())
	remote.team_feed.changed.connect(func() -> void: team_changed.emit())
	remote.chat_feed.changed.connect(func() -> void: chat_changed.emit())
	remote.connection_changed.connect(func(value: String) -> void:
		connection_status = value
		if not remote.connected: paused = true
		authority_changed.emit()
		pause_changed.emit()
	)
	var url: String = OS.get_environment("AI_CIV_BACKEND_URL")
	if url.is_empty(): url = "ws://127.0.0.1:8765/v1/worlds/district-zero/stream"
	remote.open(url, OS.get_environment("AI_CIV_BACKEND_TOKEN"), OS.get_environment("AI_CIV_BACKEND_CA_CERT"), OS.get_environment("AI_CIV_BACKEND_CA_SHA256"))
	connection_status = remote.status
	world_loaded.emit()
	authority_changed.emit()
	return true

func coordination_action(operation: String, fields: Dictionary = {}) -> Dictionary:
	if not adapter is RemoteWorldAdapter or not adapter.collaboration.has("coordination"):
		return {"status": "rejected", "reason_code": "shared_coordination_required"}
	var payload: Dictionary = {"operation": operation, "expected_revision": adapter.collaboration.coordination.revision, "expected_world_revision": adapter.revision}
	payload.merge(fields)
	return adapter.request("coordination", payload, _next_action_id())

func team_report_request(objective_id: String, epoch: int = -1) -> Dictionary:
	if not adapter is RemoteWorldAdapter or adapter.researcher_session.mode != "shared":
		return {"status": "rejected", "reason_code": "shared_report_required"}
	return adapter.request("team_report", {"objective_id": objective_id, "epoch": epoch if epoch >= 0 else null}, _next_action_id())

func use_local() -> void:
	if adapter is RemoteWorldAdapter: adapter.close()
	adapter = Adapter.new()
	authority_mode = "local"
	connection_status = "Offline simulation"
	reset_to_seed()
	authority_changed.emit()

func _remote_received(saved: Dictionary, reset: bool, previous_events: int) -> void:
	paused = bool(saved.get("paused", false))
	simulation_speed = int(saved.get("simulation_speed", 1))
	_elapsed = 0.0
	if reset: world_loaded.emit()
	_publish(0 if reset else previous_events)
	clock_changed.emit()
	pause_changed.emit()
	society_changed.emit()
	companies_changed.emit()
	facilities_changed.emit()
	research_changed.emit()
	builder_changed.emit()
	sectors_changed.emit()
	regions_changed.emit()
	population_changed.emit()

func _remote_completed(id: String, result: Dictionary) -> void:
	result["action_id"] = result.get("action_id", id)
	action_completed.emit(result)
	if result.status == "rejected": notification.emit(result.reason_code.replace("_", " "))

func _exit_tree() -> void:
	if adapter is RemoteWorldAdapter: adapter.close()

func research_action(type: String, payload: Dictionary = {}) -> Dictionary:
	return company_action(type, "WTP-001", payload)

func builder_action(fixture: Dictionary) -> Dictionary:
	return company_action("builder.apply", adapter.world.world_id, {"fixture": fixture})

func sector_action(kind: String, payload: Dictionary = {}) -> Dictionary:
	return company_action(kind, adapter.world.world_id, payload)
