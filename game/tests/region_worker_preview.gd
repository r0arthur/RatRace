extends Node

# Actual acceptance packets from the local process pool, shown as a read-only recording.
const Remote = preload("res://scripts/core/remote_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_review")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _review() -> void:
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/region_workers/"
	var fixture: Dictionary = Seed.read_json(output + "stream_fixture.json")
	check(fixture.has("coastal_packets") and fixture.coastal_packets.size() == 5, "actual country-worker acceptance packets exist")
	if not fixture.has("coastal_packets"):
		get_tree().quit(1)
		return
	var remote := Remote.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	WorldService.adapter.dispose()
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	remote.region_feed.changed.connect(func() -> void: WorldService.regions_changed.emit())
	remote.connection_changed.connect(func(value: String) -> void:
		WorldService.connection_status = value
		WorldService.paused = true
		WorldService.authority_changed.emit()
	)
	var envelope: Dictionary = fixture.world_envelope.duplicate(true)
	envelope.kind = "snapshot"
	remote._handle(envelope)
	remote._disconnect("Recorded country-worker trace / read-only")
	WorldService.connection_status = "Recorded worker recovery / read-only"
	WorldService.paused = true
	remote.region_feed.select_country("country-coastal")
	remote.region_feed._handle(fixture.coastal_packets[0])
	$Main.hud.show_regions("region-harbor-reach")
	var panel: RegionalPanel = $Main.hud.regions
	check(panel.connection_label.text.contains("Country workers 4/4 ready"), "K panel shows confirmed worker mode")
	var before: Dictionary = remote.snapshot()
	for index: int in range(1, fixture.coastal_packets.size()):
		remote.region_feed._handle(fixture.coastal_packets[index])
		panel.refresh()
	check(panel.connection_label.text.contains("1 recoveries"), "K panel shows actual subprocess recovery")
	check(panel.details.text.contains("Support DELIVERED"), "recovered worker tick delivers confirmed support")
	check(remote.snapshot() == before, "worker metadata and projections cannot mutate the world cache")
	check(panel.start_button.disabled and panel.recover_button.disabled and $Main.hud.authority_badge.text.contains("READ ONLY"), "recorded preview labels its read-only controls and connection")
	panel.result_label.text = "Recorded local worker recovery / READ ONLY: one process restarted, support delivered, no duplicate tick."
	await get_tree().process_frame
	await get_tree().process_frame
	check(panel.size.x <= 970 and panel.size.y <= 690, "worker status fits the operations panel")
	print("REGION_WORKER_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	if DisplayServer.get_name() == "headless":
		remote.close()
		WorldService.use_local()
		get_tree().quit(0 if failures == 0 else 1)
	else:
		var geometry: Node = $Main.get_node("CityGeometryStreaming")
		while not geometry.prepared or geometry.preparing:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(output + "operations_preview.png")
		print("REGION_WORKER_PREVIEW recorded local subprocess recovery / read-only")
