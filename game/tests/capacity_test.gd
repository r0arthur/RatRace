extends Node

const Adapter = preload("res://scripts/core/local_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const Replay = preload("res://scripts/regions/regional_replay.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
var checks := 0
var failures := 0
var serial := 0
const CITY := "region-harbor-reach"

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func submit(world: LocalWorldAdapter, type: String, payload: Dictionary, target: String = CITY) -> Dictionary:
	serial += 1
	return world.submit_action({"schema_version": "1.0", "world_id": "district-zero", "actor_id": "human-local", "action_id": "capacity-%03d" % serial, "target_id": target, "action_type": type, "expected_revision": world.revision, "payload": payload})

func make_world() -> LocalWorldAdapter:
	var world := Adapter.new()
	world.load_world(Seed.read_json("res://data/world_seed.json"))
	return world

func _run() -> void:
	var basic := make_world()
	var initial: Dictionary = basic.snapshot()
	check(basic.snapshot().save_version == 10, "capacity scenario preserves the existing domain snapshot format")
	check(RegionalModel.scenario(CapacityModel.SCENARIO).duration_minutes == 8, "new scenario has a fixed bounded source window")
	check(submit(basic, "regional.start", {"scenario_id": CapacityModel.SCENARIO, "defense_enabled": false}, "region-district-zero").status == "rejected", "linked-core RatRace retains its existing controls")
	check(submit(basic, "regional.start", {"scenario_id": CapacityModel.SCENARIO, "defense_enabled": false, "capacity_pct": 999}).status == "rejected", "arbitrary process parameters cannot enter a regional action")
	var outcomes: Dictionary = {}
	for defended: bool in [false, true]:
		var world := make_world()
		var facilities: String = Fixture.signature(world.world.facilities)
		check(submit(world, "regional.start", {"scenario_id": CapacityModel.SCENARIO, "defense_enabled": defended}).status == "accepted", "capacity exercise starts with defense " + str(defended))
		var row: Dictionary = world.get_entity(CITY)
		check(row.values.capacities.electricity == 40 and row.values.capacities.healthcare == 100 and row.process.buffer_units == 400, "partial supply starts with a finite full care buffer")
		var valid := true
		var stock := true
		var work := true
		var ramp := true
		var previous: Dictionary = row.values.capacities.duplicate(true)
		for minute: int in range(1, 25):
			world.step()
			row = world.get_entity(CITY)
			var process: Dictionary = row.process
			valid = valid and CapacityModel.valid_projection(process)
			stock = stock and 400 + int(process.water_produced_units) == int(process.buffer_units) + int(process.care_delivered_units) + int(process.water_spilled_units)
			for service: String in CapacityModel.OFFICES:
				var queue: Dictionary = process.queues[service]
				work = work and int(queue.submitted) == int(queue.completed) + int(queue.pending) + int(queue.discarded)
			for service: String in ["water", "administration", "business"]: ramp = ramp and int(row.values.capacities[service]) - int(previous[service]) <= 20
			previous = row.values.capacities.duplicate(true)
			if minute == 7:
				check(row.values.capacities.healthcare == (100 if defended else 80), "finite buffer changes care only after measured depletion")
				var saved: Dictionary = world.snapshot()
				var restored := Adapter.new()
				check(restored.restore(saved).is_empty() and restored.snapshot() == saved, "buffer and queue progress restore from run evidence")
				restored.dispose()
		check(valid and stock and work, "every observed stock and work balance remains valid")
		check(ramp, "consumer recovery respects its per-minute ramp")
		check(row.values == RegionalModel.baseline() and row.run_id.is_empty() and row.process.buffer_units == 400 and row.process.queues.business.pending == 0, "closure waits for full buffer and empty queues")
		check(row.process.elapsed_minutes == (8 if defended else 15), "resolved process metrics freeze at actual recovery")
		check(row.process.care_unserved_units == (0 if defended else 80), "recorded care shortfall is quantitative and bounded")
		check(row.process.queues.administration.peak_pending == (90 if defended else 290), "headroom drains the measured office backlog")
		check(Fixture.signature(world.world.facilities) == facilities, "aggregate process simulation leaves core facility state unchanged")
		outcomes[str(defended)] = row.process.duplicate(true)
		if not defended:
			var file := FileAccess.open(ProjectSettings.globalize_path("res://") + "../artifacts/capacity/snapshot.json", FileAccess.WRITE)
			file.store_string(JSON.stringify(world.snapshot(), "\t"))
			file.close()
		world.dispose()
	var recovering := make_world()
	submit(recovering, "regional.start", {"scenario_id": CapacityModel.SCENARIO, "defense_enabled": false})
	for minute: int in range(8): recovering.step()
	var saved: Dictionary = recovering.snapshot()
	check(recovering.get_entity(CITY).values.capacities.electricity == 100 and recovering.get_entity(CITY).values.capacities.water == 60 and recovering.regions.state.runs["REG-0001"].phase == "RECOVERING", "source restoration starts consumer recovery rather than erasing backlog")
	var restored := Adapter.new()
	check(restored.restore(saved).is_empty(), "active recovery can be restored")
	for corruption: String in ["capacity", "backlog_metric", "assumptions", "digest"]:
		var invalid: Dictionary = saved.duplicate(true)
		match corruption:
			"capacity": invalid.world.regional_state.regions[CITY].values.capacities.water = 100
			"backlog_metric": invalid.world.regional_state.runs["REG-0001"].minimum_capacity_pct.business = 100
			"assumptions": invalid.events[0].payload.process_model.buffer_capacity_units += 1
			"digest": invalid.events[0].payload.process_model_digest = "invented"
		check(not restored.restore(invalid).is_empty() and restored.snapshot() == saved, "altered " + corruption + " fails restore atomically")
	for corruption: String in ["buffer", "queue", "history", "flag", "clock"]:
		var invalid: Dictionary = recovering.get_entity(CITY).process.duplicate(true)
		match corruption:
			"buffer": invalid.buffer_units += 1
			"queue": invalid.queues.business.pending += 1
			"history": invalid.history.back().care_capacity_pct = 101
			"flag": invalid.mass_balance_ok = false
			"clock": invalid.elapsed_minutes = true
		check(not CapacityModel.valid_projection(invalid), "invalid " + corruption + " projection is rejected")
	var manual := make_world()
	submit(manual, "regional.start", {"scenario_id": CapacityModel.SCENARIO, "defense_enabled": true})
	check(submit(manual, "regional.recover", {}).status == "accepted" and manual.get_entity(CITY).values.capacities.electricity == 100, "immediate controller recovery restores the source without skipping the ramp")
	for minute: int in range(4): manual.step()
	check(manual.get_entity(CITY).run_id.is_empty(), "early recovery settles without an overdue team delivery")
	var report: Dictionary = Replay.compare(initial, CITY, CapacityModel.SCENARIO)
	check(not report.has("error") and report.cases.size() == 3 and report.cases.all(func(case: Dictionary) -> bool: return case.replay.matches), "private capacity variants replay exactly")
	if not report.has("error"):
		check(report.cases[1].metrics.capacity.care_unserved_units < report.cases[2].metrics.capacity.care_unserved_units and report.cases[1].metrics.capacity.recovery_minutes < report.cases[2].metrics.capacity.recovery_minutes, "comparison measures support benefit using the same source and horizon")
		var file := FileAccess.open(ProjectSettings.globalize_path("res://") + "../artifacts/capacity/comparison.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	check(basic.world.facilities == initial.world.facilities and basic.events.is_empty(), "private comparisons do not change shared process state")
	for world: LocalWorldAdapter in [basic, recovering, restored, manual]: world.dispose()
	print("CAPACITY_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
