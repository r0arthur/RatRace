extends Node

const Adapter = preload("res://scripts/core/local_world_adapter.gd")
const Model = preload("res://scripts/population/population_model.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
var checks := 0
var failures := 0
var sequence := 0

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func command(world: LocalWorldAdapter, id: String, topic: String) -> Dictionary:
	sequence += 1
	return {"schema_version": "1.0", "world_id": "district-zero", "actor_id": "human-local", "target_id": id, "action_id": "pop-%03d" % sequence, "action_type": "population.talk", "expected_revision": world.revision, "payload": {"topic": topic}}

func _run() -> void:
	var world := Adapter.new()
	check(world.load_world(Seed.read_json("res://data/world_seed.json")).is_empty(), "individual simulation initializes offline")
	var profile: Dictionary = Model.config().people[0]
	var id: String = profile.id
	var peer: String = profile.peer_id
	check(world.list_entities("population").size() == 24, "24 named records promote existing visual identities")
	check(world.snapshot().save_version == 10 and world.events.is_empty(), "version nine seeds individual state without invented events")
	var regions: Dictionary = {}
	for person: Dictionary in Model.config().people:
		regions[person.region_id] = int(regions.get(person.region_id, 0)) + 1
		check(Model.person(person.peer_id).region_id == person.region_id and Model.person(person.peer_id).peer_id == person.id, "colleague pair stays within " + person.region_id)
	check(regions.size() == 12 and regions.values().all(func(count: int) -> bool: return count == 2), "every existing city has two individual records")
	var facilities: String = Fixture.signature(world.world.facilities)
	var input: Dictionary = command(world, id, "work")
	var reply: Dictionary = world.submit_action(input)
	check(reply.status == "accepted" and reply.reply.contains(profile.name), "work dialogue uses the configured individual")
	var saved: Dictionary = world.snapshot()
	check(world.submit_action(input) == reply and world.snapshot() == saved, "personal request retries preserve exact evidence")
	var restricted: Dictionary = world.submit_action(command(world, id, "equipment.change"))
	check(restricted.status == "rejected" and world.world == saved.world and world.events == saved.events, "personal conversations cannot request equipment operations")
	var extra: Dictionary = command(world, id, "work")
	extra.payload["host_command"] = "invented"
	check(world.submit_action(extra).status == "rejected" and world.world == saved.world and world.events == saved.events, "unknown input fields fail closed")
	check(world.submit_action(command(world, id, "check_in")).status == "accepted", "scoped colleague check-in is planned")
	world.step()
	check(world.get_entity(id).rapport == 0 and int(world.get_entity(id).peer_due) > 0, "pending message waits for authoritative time")
	world.step()
	check(world.get_entity(id).rapport == 1 and world.get_entity(peer).rapport == 1, "approved message updates both bounded relationships")
	check(world.get_entity(peer).memories.back().verification == "approved_colleague_message", "colleague memory retains verified message provenance")
	for index: int in range(40): world.step()
	var energy: int = int(world.get_entity(id).energy)
	check(world.submit_action(command(world, id, "break")).status == "accepted" and world.get_entity(id).state == "RESTING", "visitor suggestion becomes a bounded personal break")
	check(world.submit_action(command(world, id, "break")).status == "rejected", "duplicate break cannot extend its clock")
	var active: Dictionary = world.snapshot()
	var restored := Adapter.new()
	check(restored.restore(active).is_empty() and restored.snapshot() == active, "active break and relationship memories restore exactly")
	for index: int in range(3):
		world.step()
		restored.step()
	check(world.snapshot() == restored.snapshot() and world.get_entity(id).state == "WORKING" and int(world.get_entity(id).energy) >= energy, "restored personal break completes deterministically")
	for index: int in range(12): world.submit_action(command(world, id, "greeting"))
	check(world.get_entity(id).memories.size() == 8, "individual memory remains bounded to eight observations")
	check(Fixture.signature(world.world.facilities) == facilities, "all personal activity leaves facility state unchanged")
	var outage: Dictionary = {"schema_version": "1.0", "world_id": "district-zero", "actor_id": "human-local", "target_id": profile.region_id, "action_id": "population-outage", "action_type": "regional.start", "expected_revision": world.revision, "payload": {"scenario_id": "REGION-GRID-01", "defense_enabled": false}}
	check(world.submit_action(outage).status == "accepted", "fictional regional exercise supplies external service evidence")
	check(world.get_entity(id).state == "WAITING_SERVICE" and not world.get_entity(id).service_event_id.is_empty(), "individual goal reacts only to the confirmed local service projection")
	var other: String = Model.config().people[4].id
	check(world.get_entity(other).state != "WAITING_SERVICE", "another city's individual retains their own service scope")
	saved = world.snapshot()
	check(restored.restore(saved).is_empty() and restored.snapshot() == saved, "service reaction and bounded memories replay from evidence")
	for corruption: String in ["rapport", "memory", "mode", "deadline", "scope", "counter"]:
		var invalid: Dictionary = saved.duplicate(true)
		match corruption:
			"rapport": invalid.world.population_state.people[id].rapport = 5
			"memory": invalid.world.population_state.people[id].memories.back().summary = "invented"
			"mode": invalid.world.population_state.people[id].mode = "WORKING"
			"deadline": invalid.world.population_state.people[id].break_until += 1
			"scope": invalid.world.population_state.people["unknown"] = invalid.world.population_state.people[id].duplicate(true)
			"counter": invalid.world.population_state.requests += 1
		check(not restored.restore(invalid).is_empty() and restored.snapshot() == saved, "tampered " + corruption + " fails atomically")
	var legacy: Dictionary = Seed.read_json(ProjectSettings.globalize_path("res://") + "../artifacts/population/legacy_v8.json")
	check(legacy.save_version == 8 and not legacy.world.has("population_state"), "retained pre-population snapshot is a genuine version eight input")
	check(restored.restore(legacy).is_empty() and restored.snapshot().save_version == 10, "old snapshots migrate at their own clock without personal history fabrication")
	check(restored.snapshot().world.population_state.origin_revision == legacy.revision, "migration retains the original event history boundary")
	var autonomous := Adapter.new()
	autonomous.load_world(Seed.read_json("res://data/world_seed.json"))
	for minute: int in range(360): autonomous.step()
	var personal_breaks: Array = autonomous.events.filter(func(event: Dictionary) -> bool: return event.event_type == "population.break_planned" and event.source_action_id == null)
	var personal_messages: Array = autonomous.events.filter(func(event: Dictionary) -> bool: return event.event_type == "population.checkin_completed")
	check(not personal_breaks.is_empty() and personal_breaks.all(func(event: Dictionary) -> bool: return event.payload.initiative == "personal_need" and event.actor_id == event.target_id), "energy needs autonomously initiate bounded personal breaks")
	check(not personal_messages.is_empty() and autonomous.population.state.requests == 0, "social needs autonomously produce scoped colleague messages without researcher requests")
	check(restored.restore(autonomous.snapshot()).is_empty() and restored.snapshot() == autonomous.snapshot(), "autonomous need decisions and service history replay exactly")
	autonomous.dispose()
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/population/"
	var file := FileAccess.open(output + "snapshot.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(saved, "\t"))
	file.close()
	world.dispose()
	restored.dispose()
	print("POPULATION_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
