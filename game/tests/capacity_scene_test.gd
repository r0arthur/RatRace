extends Node

const Seed = preload("res://scripts/data/world_seed.gd")
const Remote = preload("res://scripts/core/remote_world_adapter.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
var checks := 0
var failures := 0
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

func _run() -> void:
	await get_tree().process_frame
	$Main.hud.show_regions(CITY)
	var panel: RegionalPanel = $Main.hud.regions
	var found := false
	for index: int in range(panel.scenario.item_count):
		if panel.scenario.get_item_metadata(index) == CapacityModel.SCENARIO:
			panel.scenario.select(index)
			found = true
	check(found, "K exposes the fixed capacity-pressure scenario")
	var facilities: String = Fixture.signature(WorldService.adapter.world.facilities)
	panel.defense.button_pressed = false
	panel.start()
	check(panel.capacity_chart.visible and panel.capacity_chart.samples.size() == 1, "confirmed start exposes the initial buffer observation")
	WorldService.advance_minutes(8)
	panel.refresh()
	check(panel.details.text.contains("ILLUSTRATIVE CAPACITY MODEL") and panel.details.text.contains("business 290"), "selected city exposes actual office backlog and model label")
	check(panel.details.text.contains("Care buffer 0/400") and panel.details.text.contains("VERIFIED"), "care stock and balance evidence are visible")
	check(panel.capacity_chart.samples.size() == 9 and panel.capacity_chart.samples.back().care_capacity_pct == 60, "chart uses bounded confirmed history")
	var snapshot: Dictionary = WorldService.adapter.snapshot()
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(panel.capacity_chart._plot().position.x + panel.capacity_chart._plot().size.x * 7.0 / 24.0, 90)
	panel.capacity_chart._gui_input(motion)
	check(panel.capacity_chart._hover == 7 and WorldService.adapter.snapshot() == snapshot, "history hover inspects a minute without changing authority")
	check(Fixture.signature(WorldService.adapter.world.facilities) == facilities, "capacity UI leaves core process state unchanged")
	await get_tree().process_frame
	await get_tree().process_frame
	check(panel.size.x <= 970 and panel.size.y <= 690, "capacity history fits the regional scroll layout")
	WorldService.advance_minutes(8)
	panel.refresh()
	check(WorldService.get_entity(CITY).run_id.is_empty() and panel.capacity_chart.samples.size() == 16, "closed process retains its measured recovery history")
	panel.compare()
	check(panel.report.cases.size() == 3 and panel.comparison.text.contains("Peak office queues") and panel.comparison.text.contains("Unserved care units"), "comparison presents quantitative support outcomes")
	var path: String = ProjectSettings.globalize_path("res://") + "../artifacts/capacity/stream_fixture.json"
	var fixture: Dictionary = Seed.read_json(path)
	check(fixture.has("packets"), "actual backend capacity packets exist")
	if not fixture.has("packets"):
		get_tree().quit(1)
		return
	var remote := Remote.new()
	remote._handle({"kind": "snapshot", "schema_version": "1.0", "snapshot": fixture.world_envelope.snapshot, "authority_id": fixture.world_envelope.authority_id, "generation": fixture.world_envelope.generation})
	WorldService.adapter.dispose()
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	remote.region_feed.changed.connect(func() -> void: WorldService.regions_changed.emit())
	# The real panel subscribes by country, so use the one-city feed directly for
	# transport validation before confirming the same row through the full cache.
	remote.region_feed.set_interest([CITY])
	for packet: Dictionary in fixture.packets: remote.region_feed._handle(packet)
	check(remote.region_feed.synchronized and remote.region_feed.rows[CITY].process.queues.business.pending == 290, "read-only regional stream accepts actual capacity history")
	snapshot = remote.snapshot()
	for corruption: String in ["buffer", "queue", "scope", "history"]:
		var feed := RegionalStream.new()
		feed.set_interest([CITY])
		for packet: Dictionary in fixture.packets: feed._handle(packet)
		var invalid: Dictionary = fixture.packets.back().duplicate(true)
		invalid.sequence = feed.sequence + 1
		invalid.base_sequence = feed.sequence
		match corruption:
			"buffer": invalid.regions[0].process.buffer_units += 1
			"queue": invalid.regions[0].process.queues.business.pending += 1
			"scope": invalid.regions[0].process.region_id = "region-paris"
			"history": invalid.regions[0].process.history.back().care_capacity_pct = 101
		feed._handle(invalid)
		check(not feed.synchronized and remote.snapshot() == snapshot, "invalid " + corruption + " history freezes the cache atomically")
		feed.close()
	remote.region_feed.close()
	panel.refresh()
	check(panel.capacity_chart.samples.size() == 9 and remote.snapshot() == snapshot, "backend panel can use the confirmed full-world capacity cache")
	remote._disconnect("Test disconnected / read-only")
	panel.refresh()
	check(panel.recover_button.disabled, "disconnected capacity recovery remains read-only")
	remote.close()
	WorldService.use_local()
	WorldService.set_paused(true)
	print("CAPACITY_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
