extends Node

const Local = preload("res://scripts/core/local_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const Model = preload("res://scripts/sectors/sector_model.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const Replay = preload("res://scripts/sectors/sector_replay.gd")
var checks := 0
var failures := 0
var serial := 0

func _ready() -> void:
	call_deferred("_run")

func check(ok: bool, text: String) -> void:
	checks += 1
	if ok: print("PASS ", text)
	else:
		failures += 1
		push_error("FAIL " + text)

func world(bank: bool = false) -> LocalWorldAdapter:
	var adapter := Local.new()
	adapter.load_world(Seed.read_json("res://data/world_seed.json"))
	if bank: submit(adapter, "builder.apply", {"fixture": Fixture.example()})
	return adapter

func submit(adapter: LocalWorldAdapter, kind: String, payload: Dictionary = {}, actor: String = "human-local") -> Dictionary:
	serial += 1
	return adapter.submit_action({"schema_version": "1.0", "action_id": "sector-test-%04d" % serial, "world_id": adapter.world.world_id, "actor_id": actor, "target_id": "district-zero", "action_type": kind, "expected_revision": adapter.revision, "payload": payload})

func start(adapter: LocalWorldAdapter, defense: bool, scenario: String = "GRID-01", builders: bool = true) -> Dictionary:
	return submit(adapter, "sector.start", {"scenario_id": scenario, "defense_enabled": defense, "include_builder": builders})

func _run() -> void:
	var basic := world(true)
	check(basic.sectors.validate_structure().is_empty(), "sector engine initializes offline with a bank")
	var before: Dictionary = basic.world.duplicate(true)
	check(submit(basic, "sector.start", {"scenario_id": "external", "defense_enabled": false, "include_builder": true}).status == "rejected" and basic.world == before, "unknown source cannot change services")
	check(submit(basic, "sector.start", {"scenario_id": "GRID-01", "defense_enabled": 1, "include_builder": true}).status == "rejected", "defense input must be boolean")
	check(submit(basic, "sector.start", {"scenario_id": "GRID-01", "defense_enabled": false, "include_builder": true, "target_id": "external"}).status == "rejected", "payload cannot expand service scope")
	check(submit(basic, "sector.start", {"scenario_id": "GRID-01", "defense_enabled": false, "include_builder": true}, "r-daniel").reason_code == "actor_not_authorized", "NPC cannot impersonate the exercise controller")
	var cyclic: Array = Model.graph(basic.world, true)
	cyclic.append({"from_facility_id": "AIC-001", "to_facility_id": "CIV-001", "service": "administration", "redundancy": false})
	check(Model.order(basic.world, cyclic).get("error") == "dependency_cycle_denied", "bounded topology denies feedback cycles")
	check(Model.order(basic.world, cyclic + cyclic).has("error"), "duplicate edges fail closed")
	var protected := world(true)
	check(start(protected, true).status == "accepted", "defended power exercise starts through the existing provider model")
	check(protected.get_entity("PWR-001").process_state.service_capacity_pct == 0 and protected.get_entity("WTP-001").process_state.service_capacity_pct == 100, "power outage and plant backup are measured separately")
	for id: String in ["CIV-001", "AIC-001", "builder-community-bank"]:
		check(protected.get_entity(id).process_state.service_capacity_pct == 100 and protected.get_entity(id).status == "NORMAL", id + " remains available with declared backup")
	check(protected.get_entity("builder-community-bank").model_service_ids.is_empty(), "service backup does not add AI to a conventional bank")
	check(start(protected, false).status == "rejected", "overlapping exercise is rejected")
	check(submit(protected, "builder.apply", {"fixture": Fixture.example()}).reason_code == "active_sector_exercise_requires_fixed_topology", "active exercise keeps topology fixed")
	var damaged := world(true)
	check(start(damaged, false).status == "accepted", "unguarded power variant starts")
	for id: String in ["CIV-001", "AIC-001", "builder-community-bank"]:
		check(damaged.get_entity(id).process_state.service_capacity_pct == 0 and damaged.get_entity(id).status == "DEGRADED", id + " follows only its declared failed service paths")
	check(damaged.get_entity("HSP-001").process_state.service_capacity_pct == 100, "hospital initially uses its finite reserve and independent power backup")
	for minute: int in range(6): damaged.step()
	check(damaged.get_entity("HSP-001").process_state.service_capacity_pct == 60, "hospital degrades only after modeled water reserve exhaustion")
	var incident: Dictionary = damaged.sectors.state.incidents.values()[0]
	check(incident.severity == "major" and incident.affected_entity_ids.has("HSP-001"), "cross-organization incident expands with measured evidence")
	check(not damaged.sectors.state.responses.is_empty() and damaged.sectors.state.responses.values().any(func(value: Dictionary) -> bool: return not value.completed_event_id.is_empty()), "staff complete scoped cooperative status reviews")
	check(damaged.events.any(func(value: Dictionary) -> bool: return value.event_type == "resident.memory_updated" and value.actor_id == "r-abena" and value.payload.get("verification") == "measured_service_state"), "city administrator receives verified local service observations")
	var disk: Dictionary = JSON.parse_string(JSON.stringify(damaged.snapshot()))
	var restored := Local.new()
	var error: String = restored.restore(disk)
	check(error.is_empty(), "active cross-sector incident restores: " + error)
	check(Fixture.signature(restored.snapshot()) == Fixture.signature(disk), "snapshot preserves services, phases, graph and response provenance")
	var invalid: Dictionary = disk.duplicate(true)
	invalid.world.sector_state.services["CIV-001"].values.service_capacity_pct = 100
	var frozen: Dictionary = restored.snapshot()
	check(not restored.restore(invalid).is_empty() and restored.snapshot() == frozen, "forged availability fails atomic restore")
	invalid = disk.duplicate(true)
	invalid.world.sector_state.graph[0].from_facility_id = "HSP-001"
	check(not restored.restore(invalid).is_empty(), "snapshot cannot invent a dependency path")
	invalid = disk.duplicate(true)
	invalid.world.sector_state.incidents[incident.id].severity = "critical"
	check(not restored.restore(invalid).is_empty(), "severity cannot exceed evidenced organizations")
	invalid = disk.duplicate(true)
	invalid.world.sector_state.graph.pop_back()
	check(not restored.restore(invalid).is_empty() and restored.snapshot() == frozen, "restored graph cannot omit a declared service path")
	invalid = disk.duplicate(true)
	invalid.world.sector_state.incidents[incident.id].evidence_ids = [{}]
	check(not restored.restore(invalid).is_empty() and restored.snapshot() == frozen, "malformed incident evidence fails atomic restore")
	invalid = disk.duplicate(true)
	var audit: Dictionary = invalid.world.sector_state.responses.values()[0]
	var completed: Dictionary = invalid.events.filter(func(event: Dictionary) -> bool: return event.event_id == audit.completed_event_id)[0]
	completed.actor_id = "r-daniel"
	check(not restored.restore(invalid).is_empty() and restored.snapshot() == frozen, "staff execution cannot acquire another employer's role")
	invalid = disk.duplicate(true)
	invalid.world.sector_state.responses.values()[0].completed_event_id = ""
	check(not restored.restore(invalid).is_empty() and restored.snapshot() == frozen, "response audit cannot erase a completed delivery")
	invalid = disk.duplicate(true)
	invalid.world.sector_state.responses[invalid.world.sector_state.responses.keys()[0]] = false
	check(not restored.restore(invalid).is_empty() and restored.snapshot() == frozen, "malformed response records fail atomic restore")
	invalid = disk.duplicate(true)
	invalid.world.sector_state.run = {}
	check(not restored.restore(invalid).is_empty() and restored.snapshot() == frozen, "consumer projection cannot survive a missing active exercise")
	check(submit(damaged, "sector.recover").status == "accepted", "controller can restore the fictional source")
	for minute: int in range(28): damaged.step()
	check(incident.state == "RESOLVED" and damaged.sectors.state.run.is_empty(), "measured recovery closes the multi-sector incident")
	check(damaged.get_entity("builder-community-bank").process_state.simulation_mode == "configuration_only", "resolved exercise releases the bank's temporary process model")
	check(restored.restore(JSON.parse_string(JSON.stringify(damaged.snapshot()))).is_empty(), "resolved history remains restorable")
	var communications := world(true)
	check(start(communications, false, "COMMS-01").status == "accepted", "telecom source has a separate curated exercise")
	check(communications.get_entity("CIV-001").process_state.service_capacity_pct == 0 and communications.get_entity("builder-community-bank").process_state.service_capacity_pct == 0, "unprotected communications affect connected public and business services")
	check(communications.get_entity("WTP-001").process_state.service_capacity_pct == 100 and communications.get_entity("HSP-001").process_state.service_capacity_pct == 100, "local conventional water control prevents invented telecom-driven clinical outages")
	var excluded := world(true)
	start(excluded, false, "GRID-01", false)
	check(excluded.get_entity("builder-community-bank").process_state.simulation_mode == "configuration_only" and excluded.get_entity("builder-community-bank").status == "NORMAL", "builder inclusion flag preserves an out-of-scope business")
	var comparison_world := world(true)
	before = comparison_world.snapshot()
	var report: Dictionary = Replay.compare(before)
	check(not report.has("error") and report.cases.size() == 3, "curated comparison creates three private variants")
	if not report.has("error"):
		for case: Dictionary in report.cases: check(case.replay.matches, case.variant + " deterministic replay matches")
		check(report.cases[1].metrics.minimum_capacity_pct["builder-community-bank"] == 100 and report.cases[2].metrics.minimum_capacity_pct["builder-community-bank"] == 0, "comparison measures the bank's actual backup effect")
		check(report.cases[2].metrics.minimum_capacity_pct["HSP-001"] == 60, "comparison contains measured clinical service impact")
		check(comparison_world.snapshot() == before, "private comparison preserves the live society and process state")
		var altered: Dictionary = report.cases[2].duplicate(true)
		altered.inputs[0].action.payload.defense_enabled = true
		check(not Replay.replay(before, altered).matches, "replay detects a changed defense input")
		var file := FileAccess.open(ProjectSettings.globalize_path("res://../artifacts/sectors/comparison.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	var legacy: Dictionary = comparison_world.snapshot()
	legacy.save_version = 6
	legacy.world.erase("sector_state")
	check(restored.restore(legacy).is_empty() and restored.sectors.state.incidents.is_empty(), "older snapshots initialize the new sector runtime")
	comparison_world.load_world(Seed.read_json("res://data/world_seed.json"))
	check(comparison_world.sectors.state.incidents.is_empty(), "reset clears sector exercises and history")
	var disposable := world()
	var reference: WeakRef = weakref(disposable)
	disposable.dispose()
	disposable = null
	check(reference.get_ref() == null, "temporary adapters release their recorder cycles")
	var classroom := world()
	var entries: Array = []
	var plots: Array = Fixture.catalog().plots
	for index: int in range(4):
		var entry: Dictionary = Fixture.example().entries[0]
		entry.key = "classroom-%d" % (3 - index) # Deliberately differs from canonical key order.
		entry.plot_id = plots[index].id
		entry.staff.append(entry.staff[0].duplicate(true))
		entry.staff.append(entry.staff[1].duplicate(true))
		entries.append(entry)
	check(submit(classroom, "builder.apply", {"fixture": Fixture.envelope(entries)}).status == "accepted", "classroom supports the four-business, sixteen-staff authoring limit")
	check(start(classroom, false).status == "accepted" and classroom.sectors.state.services.size() == 6 and classroom.sectors.state.graph.size() == 13, "largest classroom propagates within the bounded service graph")
	var classroom_disk: Dictionary = JSON.parse_string(JSON.stringify(classroom.snapshot()))
	check(restored.restore(classroom_disk).is_empty(), "multi-business graph survives JSON key ordering on save/load")
	print("SECTOR_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
