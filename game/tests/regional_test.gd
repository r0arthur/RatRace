extends Node

const Local = preload("res://scripts/core/local_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const Model = preload("res://scripts/regions/regional_model.gd")
const Replay = preload("res://scripts/regions/regional_replay.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
var checks := 0
var failures := 0
var serial := 0

func _ready() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("PASS ", message)
	else:
		failures += 1
		push_error("FAIL " + message)

func world() -> LocalWorldAdapter:
	var adapter := Local.new()
	adapter.load_world(Seed.read_json("res://data/world_seed.json"))
	return adapter

func submit(adapter: LocalWorldAdapter, kind: String, target: String, payload: Dictionary = {}, actor: String = "human-local") -> Dictionary:
	serial += 1
	return adapter.submit_action({"schema_version": "1.0", "action_id": "regional-test-%04d" % serial, "world_id": "district-zero", "actor_id": actor, "target_id": target, "action_type": kind, "expected_revision": adapter.revision, "payload": payload})

func start(adapter: LocalWorldAdapter, target: String = "region-harbor-reach", defense: bool = true, scenario: String = "REGION-GRID-01") -> Dictionary:
	return submit(adapter, "regional.start", target, {"scenario_id": scenario, "defense_enabled": defense})

func _run() -> void:
	get_tree().create_timer(30).timeout.connect(func() -> void: get_tree().quit(1))
	var basic := world()
	check(basic.list_entities("regions").size() == 12 and basic.regions.summaries("country-us").size() == 4, "twelve existing cities partition into their configured countries")
	check(basic.regions.validate_restored({}, basic.sim_time).is_empty() and basic.events.is_empty(), "regional seed initializes without new actions or provider calls")
	var before: Dictionary = basic.snapshot()
	check(start(basic, "region-external").reason_code == "unknown_region", "foreign regional target fails closed")
	check(start(basic, "region-district-zero").reason_code == "district_zero_uses_existing_sector_controls", "RatRace keeps its existing process authority")
	check(submit(basic, "regional.start", "region-harbor-reach", {"scenario_id": "REGION-GRID-01", "defense_enabled": 1}).status == "rejected", "regional defense flag must be a boolean")
	check(submit(basic, "regional.start", "region-harbor-reach", {"scenario_id": "REGION-GRID-01", "defense_enabled": true}, "r-daniel").status == "rejected", "resident cannot impersonate a regional controller")
	check(basic.world == before.world and basic.events == before.events and basic.tick == before.tick, "rejected regional inputs preserve world state, events and time")
	var protected := world()
	var physical: Array = protected.world.facilities.duplicate(true)
	check(start(protected).status == "accepted", "regional power exercise starts through the world authority")
	var run: Dictionary = protected.regions.state.runs.values()[0]
	check(run.support_status == "ASSIGNED" and run.team_slot == 1, "country coordinator assigns the first bounded support slot")
	check(protected.get_entity("region-harbor-reach").values.capacities.business == 0 and protected.get_entity("region-eastport").values.capacities.business == 100, "only the selected regional service graph degrades")
	check(protected.get_entity("region-harbor-reach").cohorts[1].state == "SERVICE_INTERRUPTED", "workforce availability follows verified regional service state")
	for minute: int in range(3): protected.step()
	check(run.support_status == "DELIVERED" and protected.get_entity("region-harbor-reach").values.capacities.business == 100, "support arrives on the authoritative schedule and enables declared backups")
	check(protected.get_entity("region-harbor-reach").values.capacities.electricity == 0 and protected.get_entity("region-harbor-reach").values.capacities.healthcare == 100, "support preserves consumers without inventing restored upstream electricity")
	check(protected.world.facilities == physical, "regional rehearsal cannot mutate the original facility records")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(protected.snapshot()))
	var restored := world()
	var error: String = restored.restore(saved)
	check(error.is_empty(), "active support restores with provenance: " + error)
	var frozen: Dictionary = restored.snapshot()
	var invalid: Dictionary = saved.duplicate(true)
	invalid.world.regional_state.regions["region-harbor-reach"].values.capacities.business = 0
	check(not restored.restore(invalid).is_empty() and restored.snapshot() == frozen, "forged regional capacity fails atomic restore")
	invalid = saved.duplicate(true)
	invalid.world.regional_state.runs[run.id].country_id = "country-china"
	check(not restored.restore(invalid).is_empty(), "support cannot migrate across an undeclared country boundary")
	invalid = saved.duplicate(true)
	invalid.world.regional_state.runs[run.id].degraded_minutes.business = 100
	check(not restored.restore(invalid).is_empty(), "regional metrics must match bounded samples")
	invalid = saved.duplicate(true)
	var delivery: Dictionary = invalid.events.filter(func(event: Dictionary) -> bool: return event.event_type == "regional.support_delivered")[0]
	delivery.actor_id = "team-country-china-1"
	check(not restored.restore(invalid).is_empty(), "support execution must prove its country-owned team")
	invalid = saved.duplicate(true)
	invalid.world.regional_state.runs[run.id].support_status = "QUEUED"
	check(not restored.restore(invalid).is_empty() and restored.snapshot() == frozen, "support status cannot contradict a delivered team")
	invalid = saved.duplicate(true)
	invalid.world.regional_state.regions["region-harbor-reach"].run_id = ""
	check(not restored.restore(invalid).is_empty(), "regional projection cannot lose its active exercise")
	invalid = saved.duplicate(true)
	invalid.world.regional_state.runs[run.id] = false
	check(not restored.restore(invalid).is_empty(), "malformed regional episode fails closed")
	check(start(restored, "region-meridian-bay").status == "accepted" and restored.regions.state.runs.values()[1].team_slot == 2, "JSON-loaded country allocation retains the occupied slot")
	check(submit(protected, "regional.recover", "region-harbor-reach").status == "accepted", "controller can restore only the selected regional source")
	for minute: int in range(4): protected.step()
	check(run.phase == "RESOLVED" and run.support_status == "RELEASED", "recovery releases support and closes the regional exercise")
	var closed_saved: Dictionary = JSON.parse_string(JSON.stringify(protected.snapshot()))
	check(restored.restore(closed_saved).is_empty(), "closed regional history remains restorable")
	invalid = closed_saved.duplicate(true)
	invalid.world.regional_state.runs[run.id].team_slot = 99
	check(not restored.restore(invalid).is_empty(), "historical support slots remain inside country capacity")
	invalid = closed_saved.duplicate(true)
	var recovery_event: Dictionary = invalid.events.filter(func(event: Dictionary) -> bool: return event.event_type == "regional.source_restored")[0]
	recovery_event.actor_id = "r-daniel"
	check(not restored.restore(invalid).is_empty(), "manual regional recovery proves the exercise controller")
	var damaged := world()
	start(damaged, "region-harbor-reach", false)
	for minute: int in range(4): damaged.step()
	check(damaged.get_entity("region-harbor-reach").values.capacities.healthcare == 60, "unassisted regional water loss exhausts the fictional care reserve")
	check(submit(damaged, "regional.recover", "region-harbor-reach").status == "accepted", "manual recovery works after an unassisted reserve loss")
	check(restored.restore(JSON.parse_string(JSON.stringify(damaged.snapshot()))).is_empty(), "same-minute manual recovery preserves recomputable metrics")
	var queued := world()
	start(queued, "region-harbor-reach")
	start(queued, "region-meridian-bay")
	start(queued, "region-seabrook")
	check(queued.regions.state.runs.values()[2].support_status == "QUEUED", "third domestic request waits for a country resource slot")
	check(start(queued, "region-paris").status == "accepted" and queued.regions.state.runs.values()[3].support_status == "ASSIGNED", "a different country has an independent support budget")
	check(start(queued, "region-eastport").reason_code == "regional_exercise_budget", "active-region budget bounds propagation and queues")
	check(start(queued, "region-harbor-reach").reason_code == "region_exercise_already_active", "same region cannot host overlapping exercises")
	for minute: int in range(24): queued.step()
	check(queued.regions.state.runs.values().all(func(value: Dictionary) -> bool: return value.phase == "RESOLVED"), "queued and active regional requests all settle within the horizon")
	check(queued.regions.state.runs.values()[2].support_status == "CANCELLED", "late support is cancelled after its source restores")
	check(restored.restore(JSON.parse_string(JSON.stringify(queued.snapshot()))).is_empty(), "multi-country resource and queue history restores")
	var telecom := world()
	start(telecom, "region-paris", false, "REGION-COMMS-01")
	for minute: int in range(4): telecom.step()
	check(telecom.get_entity("region-paris").values.capacities.water == 100 and telecom.get_entity("region-paris").values.capacities.healthcare == 100, "telecom loss cannot invent a water or clinical effect")
	var core := world()
	var core_source: Dictionary = submit(core, "sector.start", "district-zero", {"scenario_id": "GRID-01", "defense_enabled": false, "include_builder": false})
	check(core_source.status == "accepted" and core.get_entity("region-district-zero").values.capacities.electricity == 0 and core.get_entity("region-district-zero").values.capacities.business == 0, "RatRace regional row projects the existing live sector authority")
	var comparison := world()
	before = comparison.snapshot()
	var report: Dictionary = Replay.compare(before)
	check(not report.has("error") and report.cases.size() == 3, "regional comparison runs three private variants")
	if not report.has("error"):
		for case: Dictionary in report.cases: check(case.replay.matches, case.variant + " regional trace replays deterministically")
		check(report.cases[1].metrics.degraded_minutes.business < report.cases[2].metrics.degraded_minutes.business and report.cases[1].metrics.minimum_capacity_pct.healthcare == 100 and report.cases[2].metrics.minimum_capacity_pct.healthcare == 60, "country assistance has a measured consumer and care effect")
		check(comparison.snapshot() == before, "private regional comparison preserves the shared world")
		var altered: Dictionary = report.cases[2].duplicate(true)
		altered.inputs[0].action.payload.defense_enabled = true
		check(not Replay.replay(before, altered).matches, "regional replay detects a changed support input")
		var file := FileAccess.open(ProjectSettings.globalize_path("res://../artifacts/regions/comparison.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	var legacy: Dictionary = before.duplicate(true)
	legacy.save_version = 7
	legacy.world.erase("regional_state")
	check(restored.restore(legacy).is_empty() and restored.regions.state.runs.is_empty(), "version-seven snapshots migrate into the regional seed")
	comparison.load_world(Seed.read_json("res://data/world_seed.json"))
	check(comparison.regions.state.runs.is_empty(), "reset removes regional exercises and resources")
	print("REGIONAL_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
