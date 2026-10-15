extends Node

const Local = preload("res://scripts/core/local_world_adapter.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0
var counter := 0

func _ready() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("PASS ", message)
	else:
		failures += 1
		push_error("FAIL " + message)

func action(adapter: LocalWorldAdapter, fixture: Dictionary) -> Dictionary:
	counter += 1
	return {"schema_version": "1.0", "action_id": "builder-test-%04d" % counter, "world_id": adapter.world.world_id, "actor_id": "human-local", "target_id": adapter.world.world_id, "action_type": "builder.apply", "expected_revision": adapter.revision, "payload": {"fixture": fixture}}

func _run() -> void:
	var adapter := Local.new()
	check(adapter.load_world(Seed.read_json("res://data/world_seed.json")).is_empty(), "builder initializes offline")
	var seed: Dictionary = adapter.snapshot()
	var fixture: Dictionary = Fixture.example()
	check(Fixture.validate(fixture).is_empty(), "bank fixture passes the closed configuration contract")
	var foreign_world := Local.new()
	var foreign_seed: Dictionary = Seed.read_json("res://data/world_seed.json")
	foreign_seed.world_id = "other-local-world"
	foreign_world.load_world(foreign_seed)
	check(foreign_world.submit_action(action(foreign_world, fixture)).reason_code == "builder_world_scope_mismatch", "RatRace fixture cannot author a different active world")
	for malformed: String in ["type", "core_model", "brain", "plot", "staff", "provider", "service", "redundancy", "scope", "path", "status", "schedule", "duplicate_key", "duplicate_plot", "duplicate_model", "challenge", "numeric_synthetic"]:
		var invalid: Dictionary = fixture.duplicate(true)
		var entry: Dictionary = invalid.entries[0]
		match malformed:
			"type": entry.facility_type = "unknown"
			"core_model": entry.model_service_ids = ["model-maintenance-mock"]
			"brain": entry.staff[0].brain_model_id = "private-model"
			"plot": entry.plot_id = "ocean"
			"staff": entry.staff = []
			"provider": entry.dependencies[0].provider_facility_id = "foreign"
			"service": entry.dependencies[0].service = "water"
			"redundancy": entry.dependencies[0].redundancy = 1
			"scope": invalid.world_id = "external"
			"path": entry["config_ref"] = "/etc/passwd"
			"status": entry["process_state"] = {"service_capacity_pct": 0}
			"schedule": entry.staff[0].schedule.break = "23:00"
			"duplicate_key": invalid.entries.append(entry.duplicate(true))
			"duplicate_plot":
				invalid.entries.append(entry.duplicate(true))
				invalid.entries[1].key = "another"
			"duplicate_model":
				entry.facility_type = "hybrid"
				entry.model_service_ids = ["model-maintenance-mock", "model-maintenance-mock"]
			"challenge": entry.research_scenario_ids = ["PUBLIC-TARGET"]
			"numeric_synthetic": invalid.synthetic = 1
		check(not Fixture.validate(invalid).is_empty(), malformed + " fails fixture validation")
		check(adapter.submit_action(action(adapter, invalid)).status == "rejected" and adapter.world == seed.world, malformed + " cannot mutate the world")
	var forged: Dictionary = action(adapter, fixture)
	forged.actor_id = "visitor"
	check(adapter.submit_action(forged).reason_code == "actor_not_authorized", "visitor cannot author the world")
	var packet: Dictionary = action(adapter, fixture)
	var placed: Dictionary = adapter.submit_action(packet)
	check(placed.status == "accepted" and placed.created_facility_ids == ["builder-community-bank"], "bank placement commits through the adapter")
	var saved: Dictionary = adapter.snapshot()
	check(adapter.submit_action(packet) == placed and adapter.snapshot() == saved, "placement action ID is idempotent")
	check(adapter.submit_action(action(adapter, fixture)).reason_code == "builder_configuration_already_present" and adapter.revision == saved.revision, "reimport of the same configuration is a no-op")
	var bank: Dictionary = adapter.get_entity("builder-community-bank")
	check(bank.facility_type == "traditional" and bank.model_service_ids.is_empty(), "bank stays conventional with zero core AI services")
	check(bank.systems.size() == 1 and bank.systems[0].kind == "IT", "bank core contains a conventional IT system")
	check(bank.resident_ids.size() == 2 and adapter.get_entity(bank.resident_ids[0]).brain_model_id == "model-resident-mock", "AI employees are independently assigned to the bank")
	check(adapter.society.residents.has(bank.resident_ids[0]), "new staff join existing society routines")
	for record: Dictionary in seed.world.facilities: check(adapter.get_entity(record.id) == record, record.id + " retains its protected facility state")
	check(adapter.world.company_state == seed.world.company_state and adapter.world.facility_state == seed.world.facility_state and adapter.world.research_state == seed.world.research_state, "placement preserves company, incident and research state")
	var second: Dictionary = fixture.duplicate(true)
	second.entries[0].key = "model-office"
	second.entries[0].plot_id = "district-north-east"
	second.entries[0].facility_type = "ai_native"
	second.entries[0].model_service_ids = ["model-novamind-mock"]
	second.entries[0].research_scenario_ids = ["WTP-AI-01"]
	check(adapter.submit_action(action(adapter, second)).status == "accepted", "AI-native building and scoped challenge references can be configured")
	var model_office: Dictionary = adapter.get_entity("builder-model-office")
	check(model_office.systems[1].kind == "AI_SERVICE" and model_office.resident_ids[0] != bank.resident_ids[0], "building services and employee identities remain separate")
	var hybrid: Dictionary = fixture.duplicate(true)
	hybrid.entries[0].key = "hybrid-office"
	hybrid.entries[0].plot_id = "district-north-west"
	hybrid.entries[0].facility_type = "hybrid"
	hybrid.entries[0].model_service_ids = ["model-maintenance-mock"]
	check(adapter.submit_action(action(adapter, hybrid)).status == "accepted", "hybrid facility type is supported")
	var occupied: Dictionary = fixture.duplicate(true)
	occupied.entries[0].key = "collision"
	var before: Dictionary = adapter.snapshot()
	check(adapter.submit_action(action(adapter, occupied)).reason_code == "builder_plot_occupied" and adapter.world == before.world, "occupied plots reject a second owner")
	var modified: Dictionary = fixture.duplicate(true)
	modified.entries[0].facility_name = "Renamed bank"
	check(adapter.submit_action(action(adapter, modified)).reason_code == "builder_key_conflicts_with_existing_configuration", "import cannot silently rewrite a placed business")
	var batch: Dictionary = fixture.duplicate(true)
	var fourth: Dictionary = fixture.entries[0].duplicate(true)
	fourth.key = "last-office"
	fourth.plot_id = "district-north-outer"
	batch.entries.push_front(fourth)
	batch.entries[1].facility_name = "Conflicting name"
	before = adapter.snapshot()
	check(adapter.submit_action(action(adapter, batch)).status == "rejected" and adapter.world == before.world, "later batch conflict cannot partially place an earlier valid facility")
	check(adapter.submit_action(action(adapter, Fixture.envelope([fourth]))).status == "accepted", "fourth reserved plot is available within the facility budget")
	var excess: Dictionary = fourth.duplicate(true)
	excess.key = "over-budget"
	check(adapter.submit_action(action(adapter, Fixture.envelope([excess]))).status == "rejected", "all occupied plots prevent over-budget creation")
	var exported: Dictionary = adapter.builder.export_fixture()
	check(Fixture.validate(exported).is_empty() and exported.entries.size() == 4, "export contains a portable four-facility configuration")
	var fresh := Local.new()
	fresh.load_world(Seed.read_json("res://data/world_seed.json"))
	check(fresh.submit_action(action(fresh, exported)).status == "accepted" and Fixture.signature(fresh.builder.export_fixture()) == Fixture.signature(exported), "export imports into a fresh world repeatably")
	var restore := Local.new()
	var disk: Dictionary = JSON.parse_string(JSON.stringify(adapter.snapshot()))
	var error: String = restore.restore(disk)
	check(error.is_empty(), "builder entities and assignments survive a disk snapshot: " + error)
	check(Fixture.signature(restore.builder.export_fixture()) == Fixture.signature(exported), "snapshot preserves the authored configuration")
	var corrupt: Dictionary = disk.duplicate(true)
	for record: Dictionary in corrupt.world.facilities:
		if record.id == bank.id: record.model_service_ids = ["model-maintenance-mock"]
	before = restore.snapshot()
	check(not restore.restore(corrupt).is_empty() and restore.snapshot() == before, "snapshot cannot turn a traditional bank into an AI core")
	corrupt = disk.duplicate(true)
	corrupt.world.builder_state.created_event_ids["community-bank"] = "evt-999999"
	check(not restore.restore(corrupt).is_empty(), "builder snapshot requires creation evidence")
	corrupt = disk.duplicate(true)
	corrupt.world.world_id = "other-local-world"
	for event: Dictionary in corrupt.events: event.world_id = "other-local-world"
	check(not restore.restore(corrupt).is_empty(), "snapshot cannot move authored content outside its RatRace scope")
	var legacy: Dictionary = seed.duplicate(true)
	legacy.save_version = 5
	legacy.world.erase("builder_state")
	check(restore.restore(legacy).is_empty() and restore.builder.state.entries.is_empty(), "version-five snapshots initialize an empty builder")
	adapter.load_world(Seed.read_json("res://data/world_seed.json"))
	check(adapter.get_entity(bank.id).is_empty() and adapter.builder.state.entries.is_empty(), "world reset removes authored content")
	var path: String = ProjectSettings.globalize_path("res://../artifacts/builder")
	var file := FileAccess.open(path + "/fixture.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(exported, "\t"))
	file.close()
	file = FileAccess.open(path + "/snapshot.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(disk, "\t"))
	file.close()
	print("BUILDER_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
