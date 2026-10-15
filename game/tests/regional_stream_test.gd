extends Node

const Feed = preload("res://scripts/regions/regional_stream.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0

func _ready() -> void:
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _run() -> void:
	WorldService.set_paused(true)
	var original: Dictionary = WorldService.adapter.snapshot()
	var path: String = ProjectSettings.globalize_path("res://") + "../artifacts/durability/stream_fixture.json"
	var fixture: Dictionary = Seed.read_json(path)
	_check(not fixture.is_empty(), "actual backend regional stream fixture exists")
	if fixture.is_empty():
		get_tree().quit(1)
		return
	var feed := Feed.new()
	feed.set_interest(["region-harbor-reach"])
	feed._handle(fixture.baseline)
	_check(feed.synchronized and feed.rows.size() == 1, "scoped baseline synchronizes exactly one city")
	_check(feed.rows["region-harbor-reach"].status == "NORMAL", "baseline reports actual normal services")
	_check(feed.runs.is_empty() and feed.sequence == 1, "baseline clears stale audit and owns initial cursor")
	feed._handle(fixture.delta)
	_check(feed.delta_count == 1 and feed.sequence == 2, "incremental packet advances consecutive cursor")
	_check(feed.rows["region-harbor-reach"].values.capacities.electricity == 0, "confirmed outage updates scoped services")
	_check(feed.runs["REG-0001"].support_status == "ASSIGNED", "delta carries only confirmed scoped support audit")
	feed._handle(fixture.delivery)
	_check(feed.runs["REG-0001"].support_status == "DELIVERED", "delivery follows actual authoritative clock")
	_check(feed.rows["region-harbor-reach"].values.capacities.business == 100, "delivered backup changes measured availability")
	var prior: Dictionary = feed.rows.duplicate(true)
	feed._handle(fixture.unrelated)
	_check(feed.rows == prior and feed.runs.size() == 1, "unrelated region advances cursor without leaking its records")
	_check(feed.revision == int(fixture.unrelated.world_revision), "empty delta retains confirmed global revision")
	var minute: int = feed.sim_time
	feed.poll(100.0)
	_check(feed.sim_time == minute and feed.rows == prior, "read-only cache has no simulation clock")
	feed.set_interest(["region-paris"])
	_check(not feed.synchronized, "country interest change requires a fresh baseline")
	feed._handle(fixture.delivery)
	_check(not feed.synchronized and feed.rows == prior, "in-flight prior-country packet is ignored")
	feed._handle(fixture.france)
	_check(feed.synchronized and feed.rows.keys() == ["region-paris"], "replacement baseline removes former country rows")
	_check(feed.runs.keys() == ["REG-0002"], "replacement baseline excludes former country audit")
	feed._handle(fixture.reset)
	_check(feed.generation == 1 and feed.runs.is_empty(), "world reset replaces projection and audit atomically")
	var reset_rows: Dictionary = feed.rows.duplicate(true)
	feed._handle(fixture.france)
	_check(feed.rows == reset_rows and feed.generation == 1, "obsolete generation cannot overwrite reset")
	var restart: Dictionary = fixture.baseline.duplicate(true)
	restart.authority_id = "restarted-authority"
	feed.set_interest(["region-harbor-reach"])
	feed._handle(restart)
	_check(feed.synchronized and feed.generation == 0 and feed.sequence == 1, "restarted connection accepts a full new-authority baseline")
	var gap: Dictionary = fixture.delta.duplicate(true)
	gap.authority_id = restart.authority_id
	gap.base_sequence = 99
	var retained: Dictionary = feed.rows.duplicate(true)
	feed._handle(gap)
	_check(not feed.synchronized and feed.rows == retained, "cursor gap freezes cache for reconnection")
	feed._handle(restart)
	_check(feed.synchronized, "complete resync baseline restores readiness")
	for corruption: String in ["capacity", "duplicate", "incomplete", "audit", "cursor", "controls"]:
		var invalid: Dictionary = restart.duplicate(true)
		invalid.sequence = 2
		match corruption:
			"capacity": invalid.regions[0].values.capacities.water = 101
			"duplicate": invalid.regions.append(invalid.regions[0].duplicate(true))
			"incomplete": invalid.regions = []
			"audit": invalid.runs = {"REG-forged": {"id": "REG-forged", "region_id": "region-paris"}}
			"cursor": invalid.sequence = true
			"controls": invalid.paused = "false"
		feed._handle(invalid)
		_check(not feed.synchronized and feed.rows == retained and feed.runs.is_empty(), "invalid %s is rejected atomically" % corruption)
		feed._handle(restart)
	var invalid_delta: Dictionary = fixture.delta.duplicate(true)
	invalid_delta.authority_id = restart.authority_id
	invalid_delta.regions[0].values.capacities.water = -1
	feed._handle(invalid_delta)
	_check(not feed.synchronized and feed.rows == retained, "invalid delta cannot partially change cache")
	feed.open("ws://192.168.1.1:8765/v1/worlds/district-zero/stream")
	_check(feed._url.is_empty(), "regional helper also rejects non-loopback addresses")
	feed.select_country("country-coastal")
	_check(feed.interest.size() == 6, "country selection resolves existing six-city interest")
	feed.set_interest(["unknown"])
	_check(feed.interest.size() == 6, "unknown interest cannot replace valid scope")
	feed.close()
	_check(WorldService.adapter.snapshot() == original, "regional baseline/delta handling never mutates live world")
	print("REGIONAL_STREAM_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
