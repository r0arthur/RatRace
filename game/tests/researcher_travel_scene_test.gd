extends Node

const Seed = preload("res://scripts/data/world_seed.gd")
const Geography = preload("res://scripts/companies/international_layout.gd")
var checks := 0
var failures := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_run")

func _run() -> void:
	await get_tree().process_frame
	var packets: Dictionary = Seed.read_json(ProjectSettings.globalize_path("res://") + "../artifacts/researcher_travel/client_packets.json")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	WorldService.adapter.dispose()
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	var travel: Node3D = $Main/TravelController
	remote._handle(packets.viewer)
	travel._loaded()
	var position: Vector3 = $Main.player.global_position
	travel._process(0.0)
	check(remote.connected and WorldService.researcher_trip().is_empty() and not $Main.player.controls_locked, "viewer inherits neither operator's concurrent journey")
	check($Main.player.global_position == position and travel.vehicle == null, "another owner's travel cannot create a vehicle or move this player")
	$Main.hud.show_companies()
	var panel: CompanyPanel = $Main.hud.businesses
	panel._refresh_travel()
	check(panel.board_button.disabled and panel.travel_label.text.contains("lee: plane") and panel.travel_label.text.contains("morgan: ship"), "viewer sees concurrent bookings while their boarding control stays disabled")
	remote._handle(packets.lee)
	travel._loaded()
	travel._process(0.0)
	check($Main.player.controls_locked and travel.vehicle.mode == "plane" and WorldService.researcher_trip().researcher_id == "researcher-lee", "Lee's confirmed booking creates only Lee's plane ride")
	check(WorldService.researcher_country_id() == "country-coastal", "local country remains origin until verified arrival")
	var plane_position: Vector3 = $Main.player.global_position
	remote._handle(packets.morgan)
	travel._process(0.0)
	check(travel.vehicle.mode == "ship" and WorldService.researcher_trip().researcher_id == "researcher-morgan", "changing authenticated local identity selects its independent vehicle")
	check($Main.player.global_position != plane_position and WorldService.researcher_trip().destination_country_id == "country-china", "a second booking follows its own route and destination")
	var saved := remote.snapshot()
	position = $Main.player.global_position
	remote._disconnect("Travel test disconnected")
	WorldService._elapsed = 0.9
	travel._process(1.0)
	panel._refresh_travel()
	check($Main.player.global_position == position and remote.snapshot() == saved, "disconnect freezes a verified ride without extrapolated movement or domain changes")
	check(panel.board_button.disabled and travel.board("country-us", "plane").status == "rejected", "disconnected UI and direct boarding callback remain read-only")
	remote._handle(packets.morgan)
	travel._process(0.0)
	check(remote.connected and travel.vehicle.mode == "ship" and $Main.player.controls_locked, "reconnect resumes the owner's confirmed journey")
	remote._handle(packets.lee_arrived)
	travel._process(0.0)
	var landing: Vector3 = Geography.vector(Geography.country("country-us").landing) + Vector3.UP * 0.2
	check(WorldService.researcher_country_id() == "country-us" and $Main.player.global_position == landing and not $Main.player.controls_locked, "verified arrival places only the local owner at their destination")
	check(travel.vehicle == null and WorldService.adapter.companies.journeys.trip_for("researcher-morgan").status == "IN_TRANSIT", "arrival frees the local vehicle while another journey continues")
	$Main.player.global_position += Vector3(2, 0, 2)
	position = $Main.player.global_position
	travel._process(0.0)
	check($Main.player.global_position == position, "an already applied arrival cannot repeatedly teleport a walking player")
	travel._loaded()
	$Main.player.global_position = Vector3(0, 0.2, 23)
	travel._process(0.0)
	check($Main.player.global_position == landing, "fresh reconnect after arrival restores the owned destination without an earlier local ride")
	$Main.hud.refresh_location()
	check($Main.hud.location_title.text == Geography.country("country-us").name, "HUD country follows the local owner's confirmed country")
	panel._refresh_travel()
	check(panel.travel_label.text.contains("United States") and panel.travel_label.text.contains("Your trip: Plane / ARRIVED"), "travel panel follows the local country and latest owned status")
	remote._handle(packets.viewer_arrived)
	travel._loaded()
	travel._process(0.0)
	check(not $Main.player.controls_locked and travel.vehicle == null and WorldService.researcher_country_id() == "country-coastal", "a viewer reconnect never inherits an arrived operator's destination")
	WorldService.use_local()
	WorldService.set_paused(true)
	travel._process(0.0)
	check(WorldService.researcher_trip().is_empty() and WorldService.researcher_country_id() == "country-coastal" and not $Main.player.controls_locked, "offline reset clears travel presentation and retains the offline charter path")
	print("RESEARCHER_TRAVEL_SCENES %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
