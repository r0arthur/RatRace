extends RefCounted

const Adapter = preload("res://scripts/core/local_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const Replay = preload("res://scripts/facilities/facility_replay.gd")
var _counter := 0

func world(fixture: Dictionary = {}) -> LocalWorldAdapter:
	var adapter := Adapter.new()
	adapter.load_world(Seed.read_json("res://data/world_seed.json") if fixture.is_empty() else fixture)
	return adapter

func action(adapter: LocalWorldAdapter, type: String, payload: Dictionary = {}) -> Dictionary:
	_counter += 1
	return {"schema_version": "1.0", "action_id": "facility-test-%04d" % _counter, "world_id": adapter.world.world_id, "actor_id": "human-local", "target_id": "WTP-001", "action_type": type, "expected_revision": adapter.revision, "payload": payload}

func start(adapter: LocalWorldAdapter, variant: String = "backup_unavailable", scenario: String = "WTP-DEP-01") -> Dictionary:
	return adapter.submit_action(action(adapter, "facility.scenario.start", {"scenario_id": scenario, "variant": variant}))

func advance(adapter: LocalWorldAdapter, minutes: int) -> void:
	for minute: int in range(minutes): adapter.step()

func process(adapter: LocalWorldAdapter, id: String = "WTP-001") -> Dictionary:
	return adapter.get_entity(id).process_state

func run(check: Callable) -> void:
	var normal := world()
	var original: Array = normal.list_entities("facilities")
	var disabled := normal.submit_action(action(normal, "facility.advisory.set", {"enabled": false}))
	advance(normal, 20)
	check.call(disabled.status == "accepted" and not normal.facilities.state.advisory_enabled and normal.list_entities("facilities") == original, "Conventional AquaCore treatment runs unchanged with both advisory AI services disabled")
	check.call(normal.facilities.state.incidents.is_empty(), "Disabling advisory AI does not invent a physical incident")
	var protected: Dictionary = Replay.projection(normal)
	var rejected := normal.submit_action(action(normal, "facility.process.write", {"service_capacity_pct": 0}))
	check.call(rejected.status == "rejected" and Replay.projection(normal) == protected, "Unknown operational writes are denied without mutating protected process state")
	var invented := normal.submit_action(action(normal, "facility.maintenance.propose", {"resident_id": "r-daniel", "incident_id": "visitor-claim"}))
	check.call(invented.status == "rejected" and normal.facilities.state.incidents.is_empty(), "An unverified visitor report cannot authorize an equipment repair or open an incident")
	var bad := action(normal, "facility.scenario.start", {"scenario_id": "WTP-DEP-01", "variant": "backup_unavailable"})
	bad.actor_id = "r-daniel"
	var revision: int = normal.revision
	check.call(normal.submit_action(bad).status == "rejected" and normal.revision == revision, "A resident cannot impersonate the exercise controller")
	var invalid := start(normal, "invented_failure")
	check.call(invalid.status == "rejected" and normal.list_entities("facilities") == original, "Unknown scenario variants have no facility effect")
	var protected_world := world()
	var proposed := action(protected_world, "facility.scenario.start", {"scenario_id": "WTP-DEP-01", "variant": "backup_available"})
	var result := protected_world.submit_action(proposed)
	check.call(result.status == "accepted" and protected_world.submit_action(proposed) == result, "Scenario inputs are authorized and idempotent")
	check.call(process(protected_world).electrical_supply_state == "BACKUP" and process(protected_world).service_capacity_pct == 100 and process(protected_world).mode == "CONTINGENCY", "Configured available backup preserves treatment service during the upstream power outage")
	check.call(process(protected_world, "HSP-001").service_capacity_pct == 100 and protected_world.facilities.state.incidents.values()[0].affected_entity_ids == ["PWR-001"], "Protected consumers remain available and the incident identifies only the failed source")
	advance(protected_world, 1)
	check.call(protected_world.facilities.state.incidents.values()[0].state == "TRIAGING", "Confirmed incidents progress from detection into triage")
	var staff_memory: bool = not protected_world.society.residents["r-sarah"].observations.is_empty() and protected_world.get_entity("r-sarah").state == "RESPONDING_TO_EVENT"
	check.call(staff_memory, "The operator observes measured incident evidence, retains its provenance and responds")
	check.call(protected_world.society.residents["r-maya"].observations.is_empty() and protected_world.society.residents["r-abena"].observations.is_empty(), "Facility observations stay within subscribed staff and employer scopes")
	advance(protected_world, 3)
	check.call(protected_world.facilities.state.incidents.values()[0].state == "CONTAINING", "The incident records its containment phase")
	advance(protected_world, 8)
	check.call(process(protected_world).electrical_supply_state == "GRID" and process(protected_world).service_capacity_pct == 100 and protected_world.facilities.state.incidents.values()[0].state == "RESOLVED", "Scheduled source recovery closes a backed incident only after recovery verification")
	var failure := world()
	check.call(start(failure).status == "accepted", "The backup-failure variant starts from the same recovered baseline")
	check.call(process(failure).service_capacity_pct == 0 and process(failure).mode == "SAFE_SHUTDOWN" and process(failure).quality_flag == "compliant", "Without available backup the independent safe interlock removes treatment availability")
	advance(failure, 5)
	check.call(process(failure, "HSP-001").service_capacity_pct == 100 and process(failure, "HSP-001").water_reserve_minutes == 1, "Hospital reserve prevents an immediate downstream service failure")
	var saved: Dictionary = failure.snapshot()
	var loaded := world()
	var load_error: String = loaded.restore(JSON.parse_string(JSON.stringify(saved)))
	if not load_error.is_empty(): print("RESTORE ERROR: ", load_error)
	check.call(load_error.is_empty(), "JSON snapshots preserve active outages, incident phases, staff observations and reserve countdowns")
	advance(failure, 1)
	advance(loaded, 1)
	check.call(process(failure, "HSP-001").service_capacity_pct == 60 and failure.facilities.state.incidents.values()[0].severity == "major", "Reserve exhaustion creates a measured hospital service effect and cross-sector severity")
	check.call(failure.facilities.state.incidents.values()[0].affected_entity_ids.has("HSP-001"), "The incident adds the hospital only after its service precondition is confirmed")
	check.call(failure.get_entity("AIC-001").status == "NORMAL" and failure.get_entity("CIV-001").status == "NORMAL", "Unconnected NovaMind and City Office services remain unchanged")
	var causal := true
	var known: Dictionary = {}
	for event: Dictionary in failure.events:
		for parent: String in event.caused_by_event_ids: causal = causal and known.has(parent)
		known[event.event_id] = true
		if event.event_type == "incident.opened": causal = causal and event.payload.verification == "measured_service_degradation" and not event.caused_by_event_ids.is_empty()
	check.call(causal, "Every incident and dependency effect has earlier verified causal evidence")
	advance(failure, 6)
	advance(loaded, 6)
	check.call(process(failure).mode == "RECOVERY" and failure.facilities.state.incidents.values()[0].state == "RECOVERING", "Source restoration begins bounded process recovery rather than instantly clearing the incident")
	check.call(failure.facilities.state.incidents.values()[0].service_impacts["PWR-001"] == 100, "Recovering incidents track each source's current verified availability")
	advance(failure, 20)
	advance(loaded, 20)
	if Replay.digest(failure.snapshot()) != Replay.digest(loaded.snapshot()):
		var diff_file := FileAccess.open("/tmp/ratrace-aquacore-diff.json", FileAccess.WRITE)
		diff_file.store_string(JSON.stringify({"original": failure.snapshot(), "restored": loaded.snapshot()}))
		diff_file.close()
	check.call(Replay.digest(failure.snapshot()) == Replay.digest(loaded.snapshot()), "A saved mid-outage world reproduces the complete event and process trace")
	check.call(process(failure) == original[0].process_state and process(failure, "HSP-001").water_reserve_minutes == 6 and failure.facilities.state.scenario.is_empty(), "Recovery restores treatment, storage, backup configuration and hospital reserve")
	check.call(failure.facilities.state.incidents.values()[0].state == "RESOLVED", "Incidents resolve only when service and reserve recovery checks pass")
	var stable := loaded.snapshot()
	for key: String in ["service_capacity_pct", "equipment_health_pct", "storage_level_pct"]:
		var tampered: Dictionary = stable.duplicate(true)
		tampered.world.facilities[0].process_state[key] = 101
		check.call(not loaded.restore(tampered).is_empty() and Replay.digest(loaded.snapshot()) == Replay.digest(stable), "Out-of-range saved " + key + " fails atomically")
	var forged: Dictionary = saved.duplicate(true)
	forged.world.facilities[0].process_state.service_capacity_pct = 90
	check.call(not loaded.restore(forged).is_empty() and Replay.digest(loaded.snapshot()) == Replay.digest(stable), "A plausible forged process value still fails its transition-evidence check")
	forged = saved.duplicate(true)
	forged.world.facility_state.scenario.restore_at += 1
	check.call(not loaded.restore(forged).is_empty(), "A forged outage recovery deadline is rejected")
	forged = saved.duplicate(true)
	forged.world.facility_state.incidents.values()[0].affected_entity_ids.append("CIV-001")
	check.call(not loaded.restore(forged).is_empty(), "Saved incidents cannot claim unrelated facilities as affected")
	forged = saved.duplicate(true)
	forged.world.facility_state.incidents.values()[0].severity = "critical"
	check.call(not loaded.restore(forged).is_empty(), "Forged incident severity fails its measured-scope check")
	var pending_world := world()
	start(pending_world)
	forged = pending_world.snapshot()
	forged.world.facility_state.pending_staff[0].text = "An invented disaster is confirmed."
	check.call(not loaded.restore(forged).is_empty(), "Pending staff observations cannot replace measured evidence with invented narration")
	forged = saved.duplicate(true)
	forged.world.facility_state.last_events["WTP-001"] = 99
	check.call(not loaded.restore(forged).is_empty() and Replay.digest(loaded.snapshot()) == Replay.digest(stable), "A malformed saved evidence pointer is rejected atomically")
	forged = saved.duplicate(true)
	forged.world.facility_state.incidents.values()[0].erase("resolved_sim_time")
	check.call(not loaded.restore(forged).is_empty(), "Incomplete saved incident records fail validation cleanly")
	var fixture: Dictionary = Seed.read_json("res://data/world_seed.json")
	for edge: Dictionary in fixture.dependencies:
		if edge.from_facility_id == "PWR-001" and edge.to_facility_id == "WTP-001": edge.active = false
	var disconnected := world(fixture)
	start(disconnected)
	advance(disconnected, 6)
	check.call(process(disconnected).service_capacity_pct == 100 and process(disconnected).electrical_supply_state == "GRID", "An inactive electricity edge cannot propagate an outage into AquaCore")
	fixture = Seed.read_json("res://data/world_seed.json")
	for edge: Dictionary in fixture.dependencies:
		if edge.service == "water": edge.active = false
	var no_water_edge := world(fixture)
	start(no_water_edge)
	advance(no_water_edge, 7)
	check.call(process(no_water_edge, "HSP-001").service_capacity_pct == 100 and process(no_water_edge, "HSP-001").water_reserve_minutes == 6, "A disconnected hospital receives no water-outage effect")
	fixture = Seed.read_json("res://data/world_seed.json")
	fixture.facilities[0].dependencies[0].redundancy = false
	var no_redundancy := world(fixture)
	start(no_redundancy, "backup_available")
	check.call(process(no_redundancy).service_capacity_pct == 0, "A backup flag cannot invent redundancy absent from the declared dependency")
	var telecom := world()
	check.call(start(telecom, "local_fallback", "WTP-COMMS-01").status == "accepted", "The telecom continuity exercise is available")
	check.call(process(telecom).comms_state == "LOCAL_FALLBACK" and process(telecom).service_capacity_pct == 100, "Communications loss uses local fallback and does not disable conventional treatment")
	advance(telecom, 8)
	check.call(process(telecom).comms_state == "ONLINE" and telecom.facilities.state.incidents.values()[0].state == "RESOLVED", "Telecom service recovery is deterministic and recorded")
	var repair := world()
	start(repair, "equipment_fault", "WTP-MAINT-01")
	var wrong_role := repair.submit_action(action(repair, "facility.maintenance.propose", {"resident_id": "r-abena", "incident_id": "INC-WTP-0001"}))
	check.call(wrong_role.status == "rejected" and repair.facilities.state.maintenance.is_empty(), "Cross-employer maintenance proposals are denied")
	var request := repair.submit_action(action(repair, "facility.maintenance.propose", {"resident_id": "r-daniel", "incident_id": "INC-WTP-0001"}))
	check.call(request.status == "accepted" and process(repair).equipment_health_pct == 55, "Daniel can propose a verified repair without changing equipment health")
	advance(repair, 6)
	check.call(process(repair).equipment_health_pct == 55 and repair.facilities.state.maintenance[request.request_id].state == "WAITING_FOR_APPROVAL", "A pending repair cannot execute or improve health without independent approval")
	var self_approval := repair.submit_action(action(repair, "facility.maintenance.approve", {"resident_id": "r-daniel", "request_id": request.request_id}))
	check.call(self_approval.status == "rejected", "Maintenance engineers cannot approve their own repair")
	var bypass := repair.submit_action(action(repair, "facility.scenario.recover"))
	check.call(bypass.status == "rejected" and process(repair).equipment_health_pct == 55, "The general recovery control cannot bypass maintenance approval")
	var approved := repair.submit_action(action(repair, "facility.maintenance.approve", {"resident_id": "r-sarah", "request_id": request.request_id}))
	check.call(approved.status == "accepted", "Sarah's supervisor permission schedules the bounded repair")
	var repair_loaded := world()
	load_error = repair_loaded.restore(repair.snapshot())
	if not load_error.is_empty(): print("MAINTENANCE RESTORE ERROR: ", load_error)
	check.call(load_error.is_empty(), "Scheduled maintenance and its two-person approval survive save/load")
	advance(repair, 3)
	check.call(process(repair).equipment_health_pct == 55, "Scheduled repairs respect their logical completion time")
	advance(repair, 25)
	advance(repair_loaded, 28)
	check.call(process(repair).equipment_health_pct == 100 and repair.facilities.state.maintenance[request.request_id].state == "COMPLETED" and repair.facilities.state.incidents.values()[0].state == "RESOLVED", "Approved maintenance restores equipment and resolves its verified incident")
	check.call(Replay.digest(repair.snapshot()) == Replay.digest(repair_loaded.snapshot()), "Maintenance completion and recovery replay deterministically from the saved approval")
	var initial: Dictionary = world().snapshot()
	var report: Dictionary = Replay.compare(initial)
	check.call(not report.has("error") and report.cases.size() == 3, "The comparison uses three isolated copies of one baseline snapshot")
	if report.has("error"):
		print("COMPARISON ERROR: ", report.error)
		return
	check.call(report.cases[0].metrics.affected_facilities.is_empty() and report.cases[1].metrics.minimum_plant_capacity_pct == 100 and report.cases[2].metrics.minimum_hospital_capacity_pct == 60, "Baseline, working backup and failed backup demonstrate different confirmed outcomes")
	for experiment: Dictionary in report.cases:
		check.call(experiment.replay.matches, experiment.variant + " input replay matches complete state and trace digests")
	check.call(Replay.digest(initial) == Replay.digest(report.initial_snapshot), "Comparisons leave their source snapshot unchanged")
	var changed_tape: Dictionary = report.cases[2].duplicate(true)
	changed_tape.inputs[0].action.payload.variant = "backup_available"
	check.call(not Replay.replay(initial, changed_tape).matches, "Replay verification detects changed scenario inputs")
	var output: String = ProjectSettings.globalize_path("res://../artifacts/aquacore")
	DirAccess.make_dir_recursive_absolute(output)
	for file_name: String in ["comparison", "active_snapshot", "maintenance_snapshot"]:
		var file := FileAccess.open(output.path_join(file_name + ".json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(report if file_name == "comparison" else (saved if file_name == "active_snapshot" else repair.snapshot()), "\t"))
		file.close()
