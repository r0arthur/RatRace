class_name CapacityModel
extends RefCounted

# Fictional service-unit balances; no industrial setpoints or device commands.
const Seed = preload("res://scripts/data/world_seed.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const SCENARIO := "REGION-CAPACITY-01"
const OFFICES: Array[String] = ["administration", "business"]
static var _config: Dictionary = {}

static func config() -> Dictionary:
	if _config.is_empty(): _config = Seed.read_json("res://data/capacity_simulation.json")
	return _config

static func _targets(capacities: Dictionary, edges: Array, aided: bool, ramp: int) -> void:
	for target: String in ["water", "administration", "business"]:
		var requested := 100
		for edge: Dictionary in edges:
			if edge.to == target: requested = mini(requested, 100 if aided and edge.redundancy else int(capacities[edge.from]))
		capacities[target] = requested if requested < int(capacities[target]) else mini(requested, int(capacities[target]) + ramp)

static func simulate(run: Dictionary, time: int, edges: Array) -> Dictionary:
	var rules: Dictionary = config()
	var restored: int = int(run.natural_restore_at) if int(run.restored_at) < 0 else mini(int(run.natural_restore_at), int(run.restored_at))
	var elapsed: int = clampi(time - int(run.started_at), 0, int(rules.horizon_minutes))
	var buffer: int = int(rules.buffer_capacity_units)
	var capacities: Dictionary = {"electricity": int(rules.source_capacity_pct), "telecom": 100, "water": 100, "administration": 100, "business": 100, "healthcare": 100}
	_targets(capacities, edges, false, 100)
	var queues: Dictionary = {}
	for service: String in OFFICES: queues[service] = {"pending": 0, "submitted": 0, "completed": 0, "discarded": 0, "peak_pending": 0}
	var produced := 0
	var delivered := 0
	var spilled := 0
	var requested := 0
	var aided := false
	var down: bool = int(run.started_at) < restored
	capacities.electricity = int(rules.source_capacity_pct) if down else 100
	var measured := 0
	var history: Array = [{"minute": 0, "buffer_units": buffer, "care_capacity_pct": 100, "administration_pending": 0, "business_pending": 0}]
	for minute: int in range(1, elapsed + 1):
		measured = minute
		var at: int = int(run.started_at) + minute
		down = at < restored
		aided = run.defense_enabled and int(run.support_delivered_at) >= 0 and at >= int(run.support_delivered_at) and down
		capacities.electricity = int(rules.source_capacity_pct) if down else 100
		_targets(capacities, edges, aided, int(rules.recovery_pct_per_minute))
		# Produce only the bounded refill increment once supply is fully available.
		var inflow: int = int(capacities.water)
		if int(capacities.water) == 100: inflow += mini(int(rules.buffer_refill_units_per_minute), int(rules.buffer_capacity_units) - buffer)
		var care: int = mini(int(rules.care_demand_units_per_minute), buffer + inflow)
		var remaining: int = buffer + inflow - care
		var overflow: int = maxi(0, remaining - int(rules.buffer_capacity_units))
		buffer = mini(int(rules.buffer_capacity_units), remaining)
		produced += inflow
		delivered += care
		spilled += overflow
		requested += int(rules.care_demand_units_per_minute)
		capacities.healthcare = int(care * 100 / int(rules.care_demand_units_per_minute))
		for service: String in OFFICES:
			var queue: Dictionary = queues[service]
			var work: int = int(queue.pending) + int(rules.office_demand_units_per_minute)
			var completed: int = mini(work, int(int(rules.office_service_units_per_minute) * int(capacities[service]) / 100))
			var waiting: int = work - completed
			queue.submitted += int(rules.office_demand_units_per_minute)
			queue.completed += completed
			queue.discarded += maxi(0, waiting - int(rules.queue_limit_units))
			queue.pending = mini(int(rules.queue_limit_units), waiting)
			queue.peak_pending = maxi(int(queue.peak_pending), int(queue.pending))
		history.append({"minute": minute, "buffer_units": buffer, "care_capacity_pct": capacities.healthcare, "administration_pending": queues.administration.pending, "business_pending": queues.business.pending})
		if not down and capacities.values().all(func(value: int) -> bool: return value == 100) and buffer == int(rules.buffer_capacity_units) and OFFICES.all(func(service: String) -> bool: return int(queues[service].pending) == 0): break
	var complete: bool = not down and capacities.values().all(func(value: int) -> bool: return value == 100) and buffer == int(rules.buffer_capacity_units) and OFFICES.all(func(service: String) -> bool: return int(queues[service].pending) == 0)
	var process: Dictionary = {"model_id": rules.model_id, "scenario_id": SCENARIO, "region_id": run.region_id, "run_id": run.id, "units": rules.units, "elapsed_minutes": measured, "buffer_units": buffer, "buffer_capacity_units": int(rules.buffer_capacity_units), "water_produced_units": produced, "care_requested_units": requested, "care_delivered_units": delivered, "water_spilled_units": spilled, "care_unserved_units": requested - delivered, "queues": queues, "history": history, "mass_balance_ok": true}
	var values: Dictionary = {"capacities": capacities, "hospital_reserve_minutes": int(buffer / int(rules.care_demand_units_per_minute)), "support_available": aided, "mode": "NORMAL" if complete else "SUPPORTED" if aided else "SOURCE_OUTAGE" if down else "RECOVERY"}
	process.mass_balance_ok = valid_projection(process)
	return {"values": values, "process": process}

static func _whole(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and float(value) == floorf(float(value))

static func valid_projection(process: Variant) -> bool:
	if not Fixture.closed(process, ["model_id", "scenario_id", "region_id", "run_id", "units", "elapsed_minutes", "buffer_units", "buffer_capacity_units", "water_produced_units", "care_requested_units", "care_delivered_units", "water_spilled_units", "care_unserved_units", "queues", "history", "mass_balance_ok"]): return false
	var rules: Dictionary = config()
	if process.model_id != rules.model_id or process.scenario_id != SCENARIO or process.units != rules.units or not process.region_id is String or not process.run_id is String or process.run_id.is_empty() or process.mass_balance_ok != true or not process.queues is Dictionary: return false
	for key: String in ["elapsed_minutes", "buffer_units", "buffer_capacity_units", "water_produced_units", "care_requested_units", "care_delivered_units", "water_spilled_units", "care_unserved_units"]:
		if not _whole(process[key]) or int(process[key]) > 10000: return false
	if int(process.elapsed_minutes) > 24 or int(process.buffer_capacity_units) != int(rules.buffer_capacity_units) or int(process.buffer_units) > int(rules.buffer_capacity_units): return false
	if int(process.care_requested_units) != int(process.elapsed_minutes) * int(rules.care_demand_units_per_minute) or int(process.care_unserved_units) != int(process.care_requested_units) - int(process.care_delivered_units): return false
	if int(rules.buffer_capacity_units) + int(process.water_produced_units) != int(process.buffer_units) + int(process.care_delivered_units) + int(process.water_spilled_units): return false
	if process.queues.size() != 2: return false
	for service: String in OFFICES:
		var queue: Variant = process.queues.get(service)
		if not Fixture.closed(queue, ["pending", "submitted", "completed", "discarded", "peak_pending"]): return false
		for key: String in queue:
			if not _whole(queue[key]) or int(queue[key]) > 10000: return false
		if int(queue.submitted) != int(process.elapsed_minutes) * int(rules.office_demand_units_per_minute) or int(queue.submitted) != int(queue.completed) + int(queue.pending) + int(queue.discarded) or int(queue.pending) > int(rules.queue_limit_units) or int(queue.peak_pending) > int(rules.queue_limit_units) or int(queue.peak_pending) < int(queue.pending): return false
	if not process.history is Array or process.history.size() != int(process.elapsed_minutes) + 1: return false
	for index: int in range(process.history.size()):
		var sample: Variant = process.history[index]
		if not Fixture.closed(sample, ["minute", "buffer_units", "care_capacity_pct", "administration_pending", "business_pending"]): return false
		for key: String in sample:
			if not _whole(sample[key]): return false
		if int(sample.minute) != index or int(sample.buffer_units) > int(rules.buffer_capacity_units) or int(sample.care_capacity_pct) > 100 or int(sample.administration_pending) > int(rules.queue_limit_units) or int(sample.business_pending) > int(rules.queue_limit_units): return false
	var last: Dictionary = process.history.back()
	if last.buffer_units != process.buffer_units or last.administration_pending != process.queues.administration.pending or last.business_pending != process.queues.business.pending: return false
	return true
