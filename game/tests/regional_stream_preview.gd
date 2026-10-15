extends Node

# Graphical review of actual recorded ASGI packets; this does not claim live TCP connectivity.
const Remote = preload("res://scripts/core/remote_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_review")

func _review() -> void:
	var path: String = ProjectSettings.globalize_path("res://") + "../artifacts/durability/stream_fixture.json"
	var fixture: Dictionary = Seed.read_json(path)
	if not fixture.has("coastal_packets"): return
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
	remote._disconnect("Recorded backend trace / read-only")
	remote.region_feed.select_country("country-coastal")
	remote.region_feed._handle(fixture.coastal_packets[0])
	$Main.hud.show_regions("region-harbor-reach")
	var panel: RegionalPanel = $Main.hud.regions
	panel.result_label.text = "Recorded backend acceptance packets / read-only preview."
	for index: int in range(1, fixture.coastal_packets.size()):
		await get_tree().create_timer(1.0).timeout
		remote.region_feed._handle(fixture.coastal_packets[index])
		panel.refresh()
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image: Image = get_viewport().get_texture().get_image()
		image.save_png(ProjectSettings.globalize_path("res://") + "../artifacts/durability/regional_stream_preview.png")
	print("REGIONAL_STREAM_PREVIEW actual recorded backend packets / read-only; ", remote.region_feed.delta_count, " incremental updates")
