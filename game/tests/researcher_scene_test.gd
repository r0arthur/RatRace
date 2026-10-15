extends Node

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
	var fixture: Dictionary = Seed.read_json(ProjectSettings.globalize_path("res://") + "../artifacts/researchers/two_clients.json")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	WorldService.adapter.dispose()
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	remote.connection_changed.connect(func(value: String) -> void:
		WorldService.connection_status = value
		WorldService.authority_changed.emit()
	)
	remote._handle(fixture.viewer)
	$Main.hud.show_collaboration()
	var panel: CollaborationPanel = $Main.hud.collaboration
	check(panel.visible and SceneCoordinator.overlay_open, "menu opens the accessible shared researchers panel")
	check(panel.session_label.text.contains("Sam / VIEWER") and panel.session_label.text.contains("Only operators"), "panel clearly labels authenticated identity and permissions")
	check(panel.roster.text.contains("Lee / operator") and panel.roster.text.contains("Sam / viewer"), "panel shows configured roles without inventing online presence")
	check(panel.history.text.contains("Lee / regional.start / ACCEPTED") and panel.history.text.contains("simulation.advance"), "actual committed commands retain researcher provenance")
	check($Main.hud.authority_badge.text == "SHARED / VIEWER", "HUD labels the shared viewer session")
	var saved: Dictionary = remote.snapshot()
	$Main.hud.show_regions("region-harbor-reach")
	check($Main.hud.regions.recover_button.disabled, "regional mutation controls are disabled for a connected viewer")
	check(WorldService.company_action("regional.recover", "region-harbor-reach", {}).reason_code == "researcher_read_only" and remote.snapshot() == saved, "direct UI callbacks still cannot bypass the role gate")
	$Main.hud.show_population(remote.population.state.people.keys()[0] if not remote.population.state.people.is_empty() else "")
	check(remote.snapshot() == saved, "viewing individual records cannot alter shared state")
	remote._handle(fixture.operator)
	$Main.hud.show_regions("region-harbor-reach")
	check(not $Main.hud.regions.recover_button.disabled and $Main.hud.authority_badge.text == "SHARED / OPERATOR", "confirmed operator packet enables an authorized recovery request")
	remote._disconnect("Recorded shared-session verification / read-only")
	$Main.hud.show_collaboration()
	check(panel.notice.text.contains("Recorded") and panel.history.text.contains("Lee / regional.start"), "disconnected panel keeps confirmed history and labels its recording")
	await get_tree().process_frame
	await get_tree().process_frame
	check(panel.size.x <= 900 and panel.size.y <= 650, "shared researcher panel fits the existing viewport")
	$Main.hud.close_overlay()
	check(not panel.visible and not SceneCoordinator.overlay_open, "Escape/menu closure restores the standard interaction context")
	remote.close()
	WorldService.use_local()
	WorldService.set_paused(true)
	$Main.hud.show_collaboration()
	check(panel.session_label.text.contains("Local researcher / OPERATOR") and panel.notice.text.contains("Offline"), "offline mode retains its local researcher and independent authority")
	print("RESEARCHER_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
