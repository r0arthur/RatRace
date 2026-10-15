extends Node

const Remote = preload("res://scripts/core/remote_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _run() -> void:
	await get_tree().process_frame
	var path: String = ProjectSettings.globalize_path("res://") + "../artifacts/durability/stream_fixture.json"
	var fixture: Dictionary = Seed.read_json(path)
	check(fixture.has("coastal_packets") and fixture.coastal_packets.size() == 4, "actual six-city subscription packets exist")
	if not fixture.has("coastal_packets"):
		get_tree().quit(1)
		return
	var remote := Remote.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	remote.region_feed.changed.connect(func() -> void: WorldService.regions_changed.emit())
	var envelope: Dictionary = fixture.world_envelope.duplicate(true)
	envelope.kind = "snapshot"
	remote._handle(envelope)
	WorldService.paused = true
	remote.region_feed.select_country("country-coastal")
	remote.region_feed._handle(fixture.coastal_packets[0])
	$Main.hud.show_regions("region-harbor-reach")
	var panel: RegionalPanel = $Main.hud.regions
	check(panel.connection_label.text.contains("6 cities"), "K panel identifies scoped incremental connection")
	check(panel.table.text.contains("Harbor Reach / NORMAL"), "country table uses its confirmed regional baseline")
	var unchanged: Dictionary = remote.snapshot()
	remote.region_feed._handle(fixture.coastal_packets[1])
	panel.refresh()
	check(panel.table.text.contains("Harbor Reach / DEGRADED"), "confirmed delta updates K country table")
	check(panel.details.text.contains("Support ASSIGNED"), "city audit follows the same incremental projection")
	remote.region_feed._handle(fixture.coastal_packets[2])
	panel.refresh()
	check(panel.details.text.contains("Support DELIVERED") and panel.table.text.contains("Business 100%"), "delivery updates services and audit together")
	remote.region_feed._handle(fixture.coastal_packets[3])
	panel.refresh()
	check(panel.connection_label.text.contains("3 incremental updates"), "panel reports observed incremental updates")
	check(remote.snapshot() == unchanged, "regional UI updates cannot mutate full authoritative cache")
	for index: int in range(panel.country.item_count):
		if panel.country.get_item_metadata(index) == "country-france": panel.country.select(index)
	panel._cities()
	check(remote.region_feed.interest == ["region-paris"] and not remote.region_feed.synchronized, "country selector changes regional stream interest")
	remote.region_feed._handle(fixture.france)
	panel.refresh()
	check(panel.table.text.contains("Paris / DEGRADED") and not panel.table.text.contains("Harbor Reach"), "new country baseline replaces old rows")
	var invalid: Dictionary = fixture.france.duplicate(true)
	invalid.kind = "regions_delta"
	invalid.base_sequence = 999
	remote.region_feed._handle(invalid)
	panel.refresh()
	check(panel.connection_label.text.contains("cached view"), "lost stream displays its stale-cache status")
	remote._disconnect("Backend disconnected / read-only")
	panel.refresh()
	check(panel.start_button.disabled and panel.recover_button.disabled, "world disconnect still disables physical mutation controls")
	remote.close()
	WorldService.use_local()
	WorldService.set_paused(true)
	print("REGIONAL_STREAM_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
