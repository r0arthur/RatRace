class_name RegionalModel
extends RefCounted

const Seed = preload("res://scripts/data/world_seed.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const Capacity = preload("res://scripts/regions/capacity_model.gd")
const SERVICES: Array[String] = ["electricity", "telecom", "water", "healthcare", "administration", "business"]
static var _config: Dictionary = {}
static var _regions: Dictionary = {}
static var _countries: Dictionary = {}
static var _scenarios: Dictionary = {}

static func config() -> Dictionary:
	if _config.is_empty():
		_config = Seed.read_json("res://data/regional_simulation.json")
		for value: Dictionary in _config.regions: _regions[value.id] = value
		for value: Dictionary in _config.countries: _countries[value.id] = value
		for value: Dictionary in _config.scenarios: _scenarios[value.id] = value
	return _config

static func region(id: String) -> Dictionary:
	config()
	return _regions.get(id, {})

static func country(id: String) -> Dictionary:
	config()
	return _countries.get(id, {})

static func scenario(id: String) -> Dictionary:
	config()
	return _scenarios.get(id, {})

static func baseline() -> Dictionary:
	var capacities: Dictionary = {}
	for service: String in SERVICES: capacities[service] = 100
	return {"capacities": capacities, "hospital_reserve_minutes": 4, "support_available": false, "mode": "NORMAL"}

static func restore_at(run: Dictionary) -> int:
	return int(run.natural_restore_at) if int(run.restored_at) < 0 else mini(int(run.natural_restore_at), int(run.restored_at))

static func compute(run: Dictionary, time: int) -> Dictionary:
	if run.get("scenario_id") == Capacity.SCENARIO: return Capacity.simulate(run, time, config().edges).values
	var restored: int = restore_at(run)
	var down: bool = time < restored
	var aided: bool = run.defense_enabled and int(run.support_delivered_at) >= 0 and time >= int(run.support_delivered_at) and down
	var capacities: Dictionary = {"electricity": 100, "telecom": 100}
	capacities[run.source_service] = 0 if down else 100
	# This fixed DAG evaluates providers, then administration/water, then consumers.
	for target: String in ["water", "administration", "business"]:
		var value := 100
		for edge: Dictionary in config().edges:
			if edge.to != target: continue
			var source: int = int(capacities[edge.from])
			value = mini(value, 100 if aided and edge.redundancy else source)
		capacities[target] = value
	var water_restored: int = restored
	if run.source_service != "electricity": water_restored = int(run.started_at)
	elif int(run.support_delivered_at) >= 0: water_restored = mini(water_restored, int(run.support_delivered_at))
	var consumed: int = mini(maxi(0, time - int(run.started_at)), water_restored - int(run.started_at))
	var reserve: int = maxi(0, 4 - consumed)
	var recovery: int = maxi(0, time - water_restored)
	if time >= water_restored: reserve = mini(4, reserve + recovery)
	var clinical: int = 100 if water_restored - int(run.started_at) < 4 or time - int(run.started_at) < 4 else mini(100, 60 + recovery * 20)
	capacities.healthcare = clinical
	return {"capacities": capacities, "hospital_reserve_minutes": reserve, "support_available": aided, "mode": "SUPPORTED" if aided else "SOURCE_OUTAGE" if down else "RECOVERY" if reserve < 4 or clinical < 100 else "NORMAL"}

static func core_values(world: Dictionary) -> Dictionary:
	var mapping: Dictionary = {"electricity": "PWR-001", "telecom": "TEL-001", "water": "WTP-001", "healthcare": "HSP-001", "administration": "CIV-001", "business": "AIC-001"}
	var values: Dictionary = baseline()
	for service: String in mapping:
		for facility: Dictionary in world.facilities:
			if facility.id == mapping[service]:
				values.capacities[service] = int(facility.process_state.get("service_capacity_pct", 100))
				if service == "healthcare": values.hospital_reserve_minutes = int(facility.process_state.water_reserve_minutes)
	values.mode = "LINKED_CORE"
	return values

static func measure(run: Dictionary, time: int) -> Dictionary:
	var minimum: Dictionary = baseline().capacities
	var degraded: Dictionary = {}
	for service: String in SERVICES: degraded[service] = 0
	for at: int in range(int(run.started_at), time + 1):
		var measured: Dictionary = compute(run, at).capacities
		for service: String in SERVICES:
			minimum[service] = mini(int(minimum[service]), int(measured[service]))
			if at > int(run.started_at) and int(measured[service]) < 100: degraded[service] += 1
	return {"values": compute(run, time), "minimum_capacity_pct": minimum, "degraded_minutes": degraded, "last_sample_at": time}

static func cohorts(values: Dictionary, time: int) -> Array:
	var on_duty: bool = time % 1440 >= 540 and time % 1440 < 1020
	var result: Array = []
	for service: String in ["administration", "business", "healthcare"]:
		var capacity: int = int(values.capacities[service])
		result.append({"service": service, "state": "OFF_DUTY" if not on_duty else "SERVICE_INTERRUPTED" if capacity == 0 else "LIMITED_SERVICE" if capacity < 100 else "WORKING", "capacity_pct": capacity, "mode": "anonymous_workforce_summary"})
	return result

static func summary(world: Dictionary, runtime: Dictionary, time: int, country_id: String = "") -> Array:
	var result: Array = []
	for item: Dictionary in config().regions:
		if not country_id.is_empty() and item.country_id != country_id: continue
		var record: Dictionary = runtime.regions[item.id]
		var values: Dictionary = core_values(world) if item.mode == "linked_core" else record.values.duplicate(true)
		var row: Dictionary = item.duplicate(true)
		row.merge({"record_kind": "region", "status": "DEGRADED" if values.capacities.values().any(func(pct: Variant) -> bool: return int(pct) < 100) else "NORMAL", "values": values, "run_id": record.run_id, "event_id": record.event_id, "cohorts": cohorts(values, time), "location": {"x": item.center[0], "y": 0, "z": item.center[2]}, "description": "Live RatRace projection." if item.mode == "linked_core" else "Fictional aggregate regional rehearsal; scenery buildings retain their own state."}, true)
		var latest: Dictionary = {}
		for run: Dictionary in runtime.runs.values():
			if run.region_id == item.id and (latest.is_empty() or run.id > latest.id): latest = run
		if latest.get("scenario_id") == Capacity.SCENARIO:
			row["process"] = Capacity.simulate(latest, int(latest.last_sample_at) if latest.phase == "RESOLVED" else time, config().edges).process
		result.append(row)
	return result
