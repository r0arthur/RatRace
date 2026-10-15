class_name ResearcherTravel
extends RefCounted

# Bookings belong to authenticated execution IDs. Presentation poses grant no rights.
const CAPACITY := {"ship": 2, "plane": 2, "helicopter": 1}
const DURATION := {"ship": 36, "plane": 18, "helicopter": 24}
const MAX_RESEARCHERS := 8
const MAX_JOURNEYS := 64
var state: Dictionary
var company: Dictionary
var config: Dictionary
var history: Array
var _record: Callable
var _expected: Dictionary = {}
var _replay_error := ""

func initialize(company_state: Dictionary, configuration: Dictionary, events: Array, recorder: Callable) -> void:
	company = company_state
	config = configuration
	history = events
	_record = recorder
	if not company.has("researcher_travel"):
		company.researcher_travel = empty_state()
	if company.researcher_travel is Dictionary: state = company.researcher_travel

static func empty_state() -> Dictionary:
	return {"schema_version": "1.0", "sequence": 0, "researchers": {}}

static func owner(action_id: Variant) -> String:
	if not action_id is String: return ""
	var pattern := RegEx.new()
	pattern.compile("^(researcher-[a-z0-9-]{1,40}):[a-f0-9]{40}$")
	var matched := pattern.search(action_id)
	return matched.get_string(1) if matched else ""

func _country(id: String) -> Dictionary:
	for row: Dictionary in config.countries:
		if row.id == id: return row
	return {}

func _legacy_owner(trip: Dictionary) -> String:
	for event: Dictionary in history:
		if event.event_id == trip.get("source_event_id", ""): return owner(event.source_action_id)
	return ""

func country_id(researcher: String) -> String:
	if state.researchers.has(researcher): return state.researchers[researcher].country_id
	# Older shared saves used one charter. Recover each owner's last verified arrival.
	var result := "country-coastal"
	var departures: Dictionary = {}
	for event: Dictionary in history:
		if event.event_type == "travel.departed": departures[event.event_id] = event
		elif event.event_type == "travel.arrived":
			for parent: Variant in event.caused_by_event_ids:
				if departures.has(parent) and owner(departures[parent].source_action_id) == researcher:
					result = departures[parent].payload.destination_country_id
	return result

func trip_for(researcher: String) -> Dictionary:
	if state.researchers.has(researcher): return state.researchers[researcher].trip
	var legacy: Dictionary = company.travel
	return legacy if not legacy.is_empty() and _legacy_owner(legacy) == researcher else {}

func occupied(origin: String, mode: String) -> int:
	var count := 0
	for record: Dictionary in state.researchers.values():
		var trip: Dictionary = record.trip
		if trip.status == "IN_TRANSIT" and trip.origin_country_id == origin and trip.mode == mode: count += 1
	var legacy: Dictionary = company.travel
	if not legacy.is_empty() and legacy.status == "IN_TRANSIT" and legacy.origin_country_id == origin and legacy.mode == mode: count += 1
	return count

func depart(action: Dictionary, time: int) -> Dictionary:
	var researcher := owner(action.action_id)
	if researcher.is_empty(): return _deny("researcher_identity_required")
	var payload: Dictionary = action.payload
	if payload.size() != 3 or not payload.has_all(["mode", "destination_country_id", "position"]): return _deny("invalid_booking_payload")
	var mode: Variant = payload.mode
	var destination: Variant = payload.destination_country_id
	var origin := country_id(researcher)
	if not mode is String or not CAPACITY.has(mode) or not destination is String or _country(destination).is_empty() or action.target_id != destination or origin == destination: return _deny("invalid_transport_route")
	var current := trip_for(researcher)
	if not current.is_empty() and current.status == "IN_TRANSIT": return _deny("already_in_transit")
	if not state.researchers.has(researcher) and state.researchers.size() >= MAX_RESEARCHERS: return _deny("researcher_travel_capacity")
	if int(state.sequence) >= MAX_JOURNEYS: return _deny("journey_history_capacity")
	var position: Variant = payload.position
	if not position is Array or position.size() != 3: return _deny("boarding_position_required")
	for value: Variant in position:
		if not (value is int or value is float) or not is_finite(float(value)): return _deny("invalid_boarding_position")
	var country := _country(origin)
	var point: Array = country.dock if mode == "ship" else country.hub
	if Vector3(position[0], position[1], position[2]).distance_to(Vector3(point[0], point[1], point[2])) > 8: return _deny("walk_to_departure_terminal")
	if occupied(origin, mode) >= int(CAPACITY[mode]): return _deny("transport_capacity")
	state.sequence = int(state.sequence) + 1
	var id := "JOURNEY-%04d" % state.sequence
	var data := {"researcher_id": researcher, "trip_id": id, "mode": mode, "origin_country_id": origin, "destination_country_id": destination, "departure_time": time, "arrival_time": time + int(DURATION[mode])}
	var event: Dictionary = _record.call("travel.researcher_departed", "human-local", destination, action.action_id, [], data, "accepted")
	var trip := data.duplicate(true)
	trip.erase("trip_id")
	trip.merge({"id": id, "status": "IN_TRANSIT", "source_event_id": event.event_id, "arrival_event_id": ""})
	state.researchers[researcher] = {"country_id": origin, "trip": trip}
	return {"status": "accepted", "reason_code": "transport_boarded", "reply": "Your " + mode + " booking is confirmed for " + _country(destination).name + ".", "trip_id": id}

func _deny(reason: String) -> Dictionary:
	return {"status": "rejected", "reason_code": reason}

func step(time: int) -> void:
	var researchers: Array = state.researchers.keys()
	researchers.sort()
	for researcher: String in researchers:
		var trip: Dictionary = state.researchers[researcher].trip
		if trip.status == "IN_TRANSIT" and time >= int(trip.arrival_time): _arrive(researcher)

func _arrive(researcher: String) -> void:
	var record: Dictionary = state.researchers[researcher]
	var trip: Dictionary = record.trip
	var event: Dictionary = _record.call("travel.researcher_arrived", "human-local", trip.destination_country_id, null, [trip.source_event_id], {"researcher_id": researcher, "trip_id": trip.id, "mode": trip.mode}, "completed")
	trip.status = "ARRIVED"
	trip.arrival_event_id = event.event_id
	record.country_id = trip.destination_country_id

static func _same(a: Variant, b: Variant) -> bool:
	return JSON.parse_string(JSON.stringify(a)) == JSON.parse_string(JSON.stringify(b))

func _replay_record(kind: String, actor: String, target: String, action: Variant, parents: Array, payload: Dictionary, outcome: String) -> Dictionary:
	var data := payload.duplicate(true)
	data.synthetic = true
	if _expected.get("event_type") != kind or _expected.get("actor_id") != actor or _expected.get("target_id") != target or _expected.get("source_action_id") != action or not _same(_expected.get("caused_by_event_ids"), parents) or not _same(_expected.get("payload"), data) or _expected.get("result") != outcome:
		_replay_error = "Researcher journey provenance differs from replay."
	return _expected

func validate_restored(events: Dictionary, actions: Dictionary, time: int) -> String:
	if not company.get("researcher_travel") is Dictionary or not state.get("researchers") is Dictionary or state.size() != 3 or state.get("schema_version") != "1.0": return "Invalid researcher travel state."
	var sequence: Variant = state.get("sequence")
	if not (sequence is int or sequence is float) or not is_finite(float(sequence)) or float(sequence) != floorf(float(sequence)) or sequence < 0 or sequence > MAX_JOURNEYS or state.researchers.size() > MAX_RESEARCHERS: return "Invalid researcher travel bounds."
	var replay := ResearcherTravel.new()
	var previous: Dictionary = {"travel": {}, "researcher_travel": empty_state()}
	replay.initialize(previous, config, [], replay._replay_record)
	var error := ""
	var used_actions: Dictionary = {}
	for event: Dictionary in events.values():
		if event.event_type == "travel.departed":
			var p: Dictionary = event.payload
			if not p.get("trip_id") is String or not p.get("mode") is String or not DURATION.has(p.mode) or not p.get("origin_country_id") is String or not p.get("destination_country_id") is String or _country(p.origin_country_id).is_empty() or _country(p.destination_country_id).is_empty():
				error = "Invalid legacy journey payload."
				break
			previous.travel = {"id": p.trip_id, "mode": p.mode, "origin_country_id": p.origin_country_id, "destination_country_id": p.destination_country_id, "status": "IN_TRANSIT", "source_event_id": event.event_id}
		elif event.event_type == "travel.arrived":
			if not previous.travel.is_empty(): previous.travel.status = "ARRIVED"
		elif event.event_type == "travel.researcher_departed":
			replay._expected = event
			if not event.source_action_id is String:
				error = "Invalid researcher action identity."
				break
			for record: Dictionary in replay.state.researchers.values():
				if record.trip.status == "IN_TRANSIT" and int(record.trip.arrival_time) <= int(event.sim_time): error = "Departure precedes a due arrival."
			if not error.is_empty(): break
			var action: Variant = actions.get(event.source_action_id)
			if not action is Dictionary or not action.has_all(["schema_version", "action_id", "world_id", "actor_id", "target_id", "action_type", "payload", "expected_revision"]) or not action.payload is Dictionary or action.schema_version != "1.0" or action.get("action_type") != "travel.depart" or action.get("actor_id") != "human-local" or action.get("action_id") != event.source_action_id or action.get("world_id") != event.world_id:
				error = "Missing researcher journey action."
				break
			if used_actions.has(event.source_action_id) or action.get("expected_revision") != int(str(event.event_id).trim_prefix("evt-")) - 1 or not (event.sim_time is int or event.sim_time is float) or not is_finite(float(event.sim_time)) or float(event.sim_time) != floorf(float(event.sim_time)):
				error = "Invalid researcher departure revision or clock."
				break
			used_actions[event.source_action_id] = true
			var result := replay.depart(action, int(event.sim_time))
			if result.status != "accepted":
				error = "Invalid researcher journey departure: " + result.reason_code
				break
		elif event.event_type == "travel.researcher_arrived":
			replay._expected = event
			var researcher: Variant = event.payload.get("researcher_id")
			if not researcher is String or not replay.state.researchers.has(researcher):
				error = "Unknown arriving researcher."
				break
			var trip: Dictionary = replay.state.researchers[researcher].trip
			if trip.status != "IN_TRANSIT" or not (event.sim_time is int or event.sim_time is float) or float(event.sim_time) != float(trip.arrival_time):
				error = "Invalid researcher journey arrival clock."
				break
			var ordered: Array = replay.state.researchers.keys()
			ordered.sort()
			for id: String in ordered:
				var pending: Dictionary = replay.state.researchers[id].trip
				if pending.status == "IN_TRANSIT" and int(pending.arrival_time) <= int(event.sim_time):
					if id != researcher: error = "Researcher arrivals are out of order."
					break
			if not error.is_empty(): break
			replay._arrive(researcher)
		if not replay._replay_error.is_empty():
			error = replay._replay_error
			break
		replay.history.append(event)
	if error.is_empty():
		for record: Dictionary in replay.state.researchers.values():
			if record.trip.status == "IN_TRANSIT" and int(record.trip.arrival_time) <= time: error = "Missing researcher arrival."
	if error.is_empty() and not _same(replay.state, state): error = "Researcher bookings differ from verified history."
	replay._record = Callable()
	return error
