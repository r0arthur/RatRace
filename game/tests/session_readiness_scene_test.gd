extends Node

const Seed = preload("res://scripts/data/world_seed.gd")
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
	var fixture: Dictionary = Seed.read_json(ProjectSettings.globalize_path("res://") + "../artifacts/session_readiness/channels.json")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	WorldService.adapter.dispose()
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote._handle(fixture.viewer_world)
	remote.region_feed.set_interest(["region-harbor-reach"])
	remote.region_feed._handle(fixture.regions)
	remote.team_feed.handle(fixture.viewer_presence)
	remote.chat_feed.handle(fixture.chat)
	remote._url = "ws://127.0.0.1:8765/v1/worlds/district-zero/stream"
	remote.region_feed._url = "ws://127.0.0.1:8765/v1/regions/stream"
	remote._disconnect("Recorded status / no live connection")
	# Keep this test deterministic: no automatic network polling from WorldService.
	WorldService.set_process(false)
	$Main.hud.show_collaboration()
	var panel: CollaborationPanel = $Main.hud.collaboration
	var controls: SessionReadinessControls = panel.readiness
	var saved: Dictionary = remote.snapshot()
	check(controls.summary.text.contains("CACHED") and controls.summary.text.contains("read-only"), "real team panel labels recorded status as cached and read-only")
	check(controls.channels.text.contains("World authority") and controls.channels.text.contains("Selected regions") and controls.channels.text.contains("Team presence") and controls.channels.text.contains("Private chat"), "all four channel states are visible together")
	check(controls.detail.text.contains('"live_lan_acceptance": "unverified"') and not controls.detail.text.contains("SYNTHETIC_PRIVATE_CHAT_M21"), "selectable public status excludes message text and never claims LAN acceptance")
	check(controls.detail.selection_enabled and not controls.detail.bbcode_enabled and controls.buttons.world.focus_mode == Control.FOCUS_ALL, "status text and retry controls support keyboard focus and selection")
	check(not controls.buttons.world.disabled and not controls.buttons.regions.disabled and controls.buttons.chat.disabled and controls.buttons.presence.disabled, "world-disconnected recovery gates dependent team controls")
	controls._retry("regions")
	check(remote.region_feed._retry == 0.0 and remote.snapshot() == saved and remote.chat_feed.messages.size() == 1, "regional retry button leaves world evidence and chat cache intact")
	remote._pending["ui-unconfirmed"] = {}
	remote._queue.append({"request_id": "ui-unconfirmed"})
	controls._retry("world")
	check(remote._pending.is_empty() and remote._queue.is_empty() and remote.snapshot() == saved, "world retry button discards pending requests without resubmitting domain actions")
	remote.health.stop("Invalid backend address / SYNTHETIC_PRIVATE_ERROR_M21")
	remote._url = ""
	controls._process(0.5)
	check(controls.channels.text.contains("CONFIGURATION_ERROR") and controls.buttons.world.disabled and not controls.detail.text.contains("SYNTHETIC_PRIVATE"), "visible status refreshes local failures without clock events or raw error disclosure")
	controls._copy()
	check(controls.feedback.text.contains("Clipboard unavailable"), "headless status copy reports its actual clipboard limitation")
	WorldService.use_local()
	WorldService.set_paused(true)
	WorldService.set_process(true)
	panel.refresh()
	check(controls.summary.text.contains("OFFLINE") and controls.buttons.world.disabled and not controls.detail.text.contains("researcher-sam"), "offline switch removes cached shared identity and disables retries")
	check(controls.summary.text.contains("Offline world controls remain available"), "offline status does not mislabel local controls as read-only")
	check(WorldService.adapter is LocalWorldAdapter and WorldService.authority_mode == "local", "status controls preserve one offline world authority")
	print("SESSION_READINESS_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
