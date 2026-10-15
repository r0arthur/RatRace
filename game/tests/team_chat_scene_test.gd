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
	var fixture: Dictionary = Seed.read_json(ProjectSettings.globalize_path("res://") + "../artifacts/team_chat/two_clients.json")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	WorldService.adapter.dispose()
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.chat_feed.changed.connect(func() -> void: WorldService.chat_changed.emit())
	remote._handle(fixture.viewer_world)
	remote.chat_feed.handle(fixture.viewer_final)
	$Main.hud.show_collaboration()
	var panel: CollaborationPanel = $Main.hud.collaboration
	var controls: TeamChatControls = panel.chat
	var saved: Dictionary = remote.snapshot()
	check(controls.transcript.text.contains("Sam / viewer") and controls.transcript.text.contains("Lee / operator"), "team panel attributes actual confirmed messages to both authenticated roles")
	check(not controls.transcript.bbcode_enabled and controls.transcript.text.contains("[b]Ready[/b] /reset"), "chat markup and commands are literal display text")
	check(controls.entry.max_length == 280 and controls.send.focus_mode == Control.FOCUS_ALL and controls.transcript.selection_enabled, "message controls have a character bound, keyboard focus and selectable history")
	check(controls.send.disabled and not controls.entry.editable, "recorded packets cannot enable a send without a live chat socket")
	remote.chat_feed.suspend("Test matching confirmation", true)
	remote.chat_feed.handle(fixture.viewer_initial)
	controls.entry.text = fixture.viewer_command.text
	controls._submitted = fixture.viewer_command.request_id
	remote.chat_feed.pending = fixture.viewer_command.request_id
	remote.chat_feed.handle(fixture.viewer_first)
	controls.refresh()
	check(controls.entry.text.is_empty(), "matching host confirmation clears the submitted UI draft")
	remote.chat_feed.handle(fixture.viewer_final)
	controls.refresh()
	controls.entry.text = "Should never become a world command"
	controls._send()
	check(remote.snapshot() == saved and remote.chat_feed.pending.is_empty() and remote._queue.is_empty(), "disabled send cannot enter either chat or world command queues")
	remote._disconnect("Test connection lost")
	panel.refresh()
	check(controls.transcript.text.contains("Ready") and controls.status.text.contains("cached history") and controls.send.disabled, "disconnect labels cached messages and disables sending")
	remote.chat_feed.set_world(remote.authority_id, remote.generation + 1, remote.researcher_session)
	panel.refresh()
	check(not controls.transcript.text.contains("Ready") and controls.entry.text.is_empty(), "generation change clears both transcript and draft in the visible panel")
	WorldService.use_local()
	WorldService.set_paused(true)
	panel.refresh()
	check(controls.status.text.contains("offline") and controls.send.disabled and controls.rejoin.disabled, "offline play has no shared chat controls or stale private messages")
	check(WorldService.authority_mode == "local" and WorldService.adapter is LocalWorldAdapter, "returning offline retains one local authority")
	print("TEAM_CHAT_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
