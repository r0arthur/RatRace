extends Node

const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0
var sequence := 0
var bound_event := 0

func bound_record(_kind: String, _actor: String, _target: String, _action: Variant, _parents: Array, _payload: Dictionary, _outcome: String) -> Dictionary:
	bound_event += 1
	return {"event_id": "bound-%04d" % bound_event}

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func world() -> LocalWorldAdapter:
	var value := LocalWorldAdapter.new()
	value.load_world(Seed.read_json("res://data/world_seed.json"))
	return value

func command(value: LocalWorldAdapter, researcher: String, mode := "plane", destination := "country-us") -> Dictionary:
	sequence += 1
	var origin := value.companies.country(value.companies.journeys.country_id(researcher))
	return {"schema_version": "1.0", "world_id": "district-zero", "actor_id": "human-local", "action_id": researcher + ":" + str(sequence).sha256_text().left(40), "action_type": "travel.depart", "target_id": destination, "expected_revision": value.revision, "payload": {"mode": mode, "destination_country_id": destination, "position": origin.dock if mode == "ship" else origin.hub}}

func _ready() -> void:
	WorldService.set_paused(true)
	var value := world()
	var lee := command(value, "researcher-lee")
	var first := value.submit_action(lee)
	check(first.status == "accepted", "authenticated owner books their own journey")
	var saved := value.snapshot()
	check(value.submit_action(lee) == first and value.snapshot() == saved, "booking retry returns exactly the original journey")
	check(value.submit_action(command(value, "researcher-morgan", "ship", "country-china")).status == "accepted", "another researcher books an independent mode and destination")
	check(value.companies.state.travel.is_empty() and value.companies.state.country_id == "country-coastal", "shared bookings do not mutate the offline charter or country")
	check(value.companies.journeys.trip_for("researcher-sam").is_empty(), "a researcher with no booking inherits no other journey")
	check(value.submit_action(command(value, "researcher-lee", "helicopter")).reason_code == "already_in_transit", "an owner cannot board a second craft during their trip")
	var restored := world()
	saved = value.snapshot()
	var restore_error := restored.restore(saved)
	check(restore_error.is_empty() and restored.snapshot() == saved, "concurrent in-flight bookings restore exactly")
	for index: int in range(18):
		value.step()
		restored.step()
	check(value.snapshot() == restored.snapshot(), "restored simultaneous journeys advance deterministically")
	check(value.companies.journeys.country_id("researcher-lee") == "country-us" and value.companies.journeys.country_id("researcher-morgan") == "country-coastal", "one arrival changes only its owner's country")
	check(value.companies.journeys.trip_for("researcher-morgan").status == "IN_TRANSIT", "the slower independent booking continues after another arrival")
	check(value.submit_action(command(value, "researcher-lee", "helicopter", "country-china")).status == "accepted", "arrived owner can depart from their own new terminal")
	for index: int in range(18): value.step()
	check(value.companies.journeys.country_id("researcher-morgan") == "country-china" and value.companies.journeys.country_id("researcher-lee") == "country-us", "later arrival leaves another owner's in-progress journey unchanged")
	saved = value.snapshot()
	check(restored.restore(saved).is_empty() and restored.snapshot() == saved, "arrived and in-transit records restore together")
	for corruption: String in ["owner", "country", "source", "clock", "counter", "missing", "payload", "action", "action_shape", "arrival", "extra"]:
		var invalid := saved.duplicate(true)
		var runtime: Dictionary = invalid.world.company_state.researcher_travel
		var trip: Dictionary = runtime.researchers["researcher-lee"].trip
		match corruption:
			"owner": trip.researcher_id = "researcher-morgan"
			"country": runtime.researchers["researcher-lee"].country_id = "country-china"
			"source": trip.source_event_id = "evt-000001"
			"clock": trip.arrival_time += 1
			"counter": runtime.sequence += 1
			"missing": invalid.world.company_state.erase("researcher_travel")
			"payload": invalid.events[0].payload.mode = "ship"
			"action": invalid.actions[lee.action_id].payload.position = [0, 0, 0]
			"action_shape": invalid.actions[lee.action_id].payload = []
			"arrival":
				for event: Dictionary in invalid.events:
					if event.event_type == "travel.researcher_arrived":
						event.payload.researcher_id = "researcher-unknown"
						break
			"extra": runtime.secret_owner = "invented"
		check(not restored.restore(invalid).is_empty() and restored.snapshot() == saved, "forged " + corruption + " booking restore fails atomically")
	var fleet := world()
	for researcher: String in ["researcher-one", "researcher-two"]:
		check(fleet.submit_action(command(fleet, researcher)).status == "accepted", "bounded plane accepts " + researcher)
	check(fleet.submit_action(command(fleet, "researcher-three")).reason_code == "transport_capacity", "a full plane fleet rejects a third simultaneous booking")
	check(fleet.submit_action(command(fleet, "researcher-three", "helicopter")).status == "accepted", "another mode has independent capacity")
	check(fleet.submit_action(command(fleet, "researcher-four", "helicopter")).reason_code == "transport_capacity", "helicopter capacity is enforced")
	for index: int in range(18): fleet.step()
	check(fleet.submit_action(command(fleet, "researcher-four")).status == "accepted", "verified arrival releases the origin fleet slot")
	for malformed: Variant in [[0, 0, 0], [true, 0, 0], [INF, 0, 0], []]:
		var bad := command(fleet, "researcher-five", "ship")
		bad.payload.position = malformed
		check(fleet.submit_action(bad).status == "rejected", "invalid or distant boarding position grants no booking")
	var injected := command(fleet, "researcher-five", "ship")
	injected.payload.researcher_id = "researcher-one"
	check(fleet.submit_action(injected).reason_code == "invalid_booking_payload", "payload cannot select another booking owner")
	# Genuine v9 shared singleton migration retains its in-flight source and ownership.
	var old := world()
	var legacy := command(old, "researcher-legacy", "ship")
	legacy.action_id = "legacy-charter"
	old.submit_action(legacy)
	var previous := old.snapshot()
	previous.save_version = 9
	previous.world.company_state.erase("researcher_travel")
	previous.actions["researcher-legacy:" + "a".repeat(40)] = previous.actions["legacy-charter"]
	previous.actions.erase("legacy-charter")
	previous.actions.values()[0].action_id = "researcher-legacy:" + "a".repeat(40)
	previous.events[0].source_action_id = "researcher-legacy:" + "a".repeat(40)
	check(restored.restore(previous).is_empty() and restored.snapshot().save_version == 10, "v9 singleton migrates without fabricating new booking history")
	var malformed_legacy := previous.duplicate(true)
	malformed_legacy.world.company_state.travel = {}
	malformed_legacy.events[0].payload = {}
	var before_legacy := restored.snapshot()
	check(not restored.restore(malformed_legacy).is_empty() and restored.snapshot() == before_legacy, "malformed older departure payload fails atomically without a script error")
	check(restored.companies.journeys.trip_for("researcher-legacy").status == "IN_TRANSIT" and restored.companies.journeys.trip_for("researcher-other").is_empty(), "older in-transit shared charter remains scoped to its original owner")
	check(restored.submit_action(command(restored, "researcher-legacy")).reason_code == "already_in_transit", "legacy owner cannot abandon an active saved charter")
	check(restored.submit_action(command(restored, "researcher-other", "ship", "country-china")).status == "accepted", "legacy charter reserves only its occupied fleet slot")
	for index: int in range(36): restored.step()
	check(restored.companies.journeys.country_id("researcher-legacy") == "country-us" and restored.companies.journeys.country_id("researcher-other") == "country-china", "old and new journeys arrive independently after migration")
	check(restored.submit_action(command(restored, "researcher-legacy", "plane", "country-coastal")).status == "accepted", "legacy arrival becomes the origin for that owner's first new booking")
	check(old.restore(restored.snapshot()).is_empty(), "mixed legacy and owned travel history remains replayable")
	# Exercise kernel lifetime limits without advancing unrelated company/population work.
	var roster := world()
	roster.companies.journeys._record = bound_record
	var at := 540
	var accepted := true
	for index: int in range(8):
		accepted = accepted and roster.companies.journeys.depart(command(roster, "researcher-member-%d" % index), at).status == "accepted"
		at += 18
		roster.companies.journeys.step(at)
	check(accepted and roster.companies.journeys.state.researchers.size() == 8, "eight distinct owners fit the bounded travel roster")
	check(roster.companies.journeys.depart(command(roster, "researcher-ninth"), at).reason_code == "researcher_travel_capacity", "a ninth historical travel owner is explicitly refused")
	var lifetime := world()
	lifetime.companies.journeys._record = bound_record
	at = 540
	accepted = true
	for index: int in range(64):
		var destination := "country-us" if index % 2 == 0 else "country-coastal"
		accepted = accepted and lifetime.companies.journeys.depart(command(lifetime, "researcher-lee", "plane", destination), at).status == "accepted"
		at += 18
		lifetime.companies.journeys.step(at)
	check(accepted and lifetime.companies.journeys.state.sequence == 64, "64 completed bookings remain bounded and release fleet slots")
	var limited: Dictionary = lifetime.companies.journeys.state.duplicate(true)
	check(lifetime.companies.journeys.depart(command(lifetime, "researcher-lee"), at).reason_code == "journey_history_capacity" and lifetime.companies.journeys.state == limited, "booking 65 is explicitly refused without dropping or mutating retained journeys")
	for item: LocalWorldAdapter in [value, restored, fleet, old, roster, lifetime]: item.dispose()
	print("RESEARCHER_TRAVEL_TESTS %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
