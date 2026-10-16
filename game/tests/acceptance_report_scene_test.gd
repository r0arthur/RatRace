extends Node

const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0
var observations: Array = []

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func record(name: String, panel: AcceptanceReportControls) -> void:
	observations.append({"name": name, "status": panel.status.text, "message": panel.message.text, "detail": panel.detail.text, "report_checksum": panel.report.get("checksum", ""), "source_count": panel.sources.size()})

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_run")

func _run() -> void:
	await get_tree().process_frame
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/acceptance_review/"
	WorldService.set_process(false)
	$Main.hud.show_collaboration()
	var team: CollaborationPanel = $Main.hud.collaboration
	var panel: AcceptanceReportControls = team.acceptance
	var before: Dictionary = WorldService.snapshot()
	check(panel.is_visible_in_tree() and not panel.open_button.disabled and panel.clear_button.disabled, "actual team panel provides offline acceptance review")
	check(panel.detail.selection_enabled and not panel.detail.bbcode_enabled and panel.detail.focus_mode == Control.FOCUS_ALL, "review text supports plain selectable keyboard access")
	panel.open_button.pressed.emit()
	check(panel.dialog.visible and panel.dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILES and panel.dialog.access == FileDialog.ACCESS_FILESYSTEM, "open button presents the local multi-file import dialog")
	panel.dialog.hide()
	panel.dialog.files_selected.emit(PackedStringArray([output + "operator.json"]))
	check(panel.report.get("transport") == "in_process_asgi" and panel.status.text.contains("INCOMPLETE") and panel.detail.text.contains("In-process ASGI / no TCP tested"), "actual file-selection signal renders incomplete ASGI evidence")
	record("incomplete_asgi", panel)
	check(panel.load_reports(PackedStringArray([output + "preflight.json"])) and panel.detail.text.contains("Local files only / no network tested") and panel.detail.text.contains("Not observed"), "local preflight retains absent scope and pending result labels")
	record("local_preflight", panel)
	check(panel.load_reports(PackedStringArray([output + "synthetic_fixture.json"])) and panel.detail.text.contains("Synthetic inputs / no network evidence"), "synthetic input is visibly separate from network evidence")
	check(panel.load_reports(PackedStringArray([output + "failed_fixture.json"])) and panel.status.text.begins_with("FAILED") and panel.detail.text.contains("chat: FAILED / deadline"), "honest failed report is reviewable with its failed check")
	record("failed_fixture", panel)
	check(panel.load_reports(PackedStringArray([output + "viewer.json", output + "pair.json", output + "operator.json"])) and panel.sources.size() == 2 and panel.detail.text.contains("Paired results recomputed"), "unordered pair and source files render only after recomputing all joins")
	record("paired_asgi", panel)
	var saved: Dictionary = panel.report.duplicate(true)
	var saved_sources: Array = panel.sources.duplicate(true)
	var saved_text := panel.detail.text
	check(not panel.load_reports(PackedStringArray([output + "pair.json"])) and panel.report == saved and panel.sources == saved_sources and panel.detail.text == saved_text, "pair without sources preserves the complete previous review")
	check(not panel.load_reports(PackedStringArray([output + "wrong_sources_fixture.json", output + "operator.json", output + "viewer.json"])) and panel.report == saved, "checksummed pair with wrong source IDs cannot replace evidence")
	var corrupt := "user://corrupt-acceptance.json"
	var file := FileAccess.open(corrupt, FileAccess.WRITE)
	file.store_string('{"kind":"lan_acceptance_client","token":"PRIVATE_FIXTURE_M23"}')
	file.close()
	check(not panel.load_reports(PackedStringArray([corrupt])) and panel.report == saved and panel.sources == saved_sources and panel.detail.text == saved_text, "corrupt file leaves the last valid pair and details intact")
	check(not panel.message.text.contains("PRIVATE_FIXTURE_M23") and not panel.message.text.contains(corrupt), "rejection feedback exposes neither untrusted content nor file paths")
	record("corrupt_preserves_pair", panel)
	file = FileAccess.open(corrupt, FileAccess.WRITE)
	file.store_string(" ".repeat(AcceptanceReport.MAX_BYTES + 1))
	file.close()
	check(not panel.load_reports(PackedStringArray([corrupt])) and panel.message.text.contains("32 KiB") and panel.report == saved, "oversized file is rejected before parsing and retains the prior view")
	check(not panel.load_reports(PackedStringArray([output + "operator.json", output + "viewer.json"])) and panel.report == saved, "invalid selection size changes no displayed evidence")
	check(WorldService.snapshot() == before and WorldService.authority_mode == "local" and WorldService.adapter is LocalWorldAdapter, "offline imports preserve world state, saves and the single local authority")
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
	remote._disconnect("Recorded viewer / no live connection")
	remote._pending["m23-unconfirmed"] = {"fixture": true}
	remote._queue.append({"request_id": "m23-unconfirmed"})
	team.refresh()
	before = remote.snapshot()
	var session: Dictionary = remote.researcher_session.duplicate(true)
	var readiness: Dictionary = SessionReadiness.snapshot(remote)
	var chat: Array = remote.chat_feed.messages.duplicate(true)
	check(panel.load_reports(PackedStringArray([output + "fixture_claimed_network_pair.json", output + "fixture_claimed_network_viewer.json", output + "fixture_claimed_network_operator.json"])) and panel.detail.text.contains("Real network / unsigned recorded claim"), "fabricated network fixture stays an unsigned recorded claim in the actual UI")
	record("fixture_claimed_network", panel)
	check(panel.detail.text.contains("source and deployment remain unverified") and panel.detail.text.contains("physical_two_machines: PENDING") and panel.detail.text.contains("unlisted_peer: PENDING"), "even a claimed-network pair cannot certify deployment or physical checks")
	check(remote.snapshot() == before and remote.researcher_session == session and not remote.can_mutate(), "recorded operator role never grants permissions to the disconnected viewer")
	check(SessionReadiness.snapshot(remote) == readiness and remote._queue == [{"request_id": "m23-unconfirmed"}] and remote._pending == {"m23-unconfirmed": {"fixture": true}} and remote.chat_feed.messages == chat, "imports do not reconnect channels, replay pending requests or change chat/status caches")
	check(not team.reports.open_button.disabled and not team.readiness.detail.bbcode_enabled, "existing team-report and public-status controls remain available")
	team.readiness._copy()
	check(team.readiness.feedback.text.contains("Clipboard unavailable"), "existing clipboard control retains truthful headless feedback")
	panel.clear_button.pressed.emit()
	check(panel.report.is_empty() and panel.sources.is_empty() and panel.clear_button.disabled and remote.snapshot() == before and SessionReadiness.snapshot(remote) == readiness, "clear button drops only the local acceptance view")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(corrupt))
	file = FileAccess.open(output + "ui_observed.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"execution": "actual_team_panel_headless", "network_executed": false, "world_unchanged": remote.snapshot() == before, "session_unchanged": session == remote.researcher_session, "readiness_unchanged": readiness == SessionReadiness.snapshot(remote), "observations": observations}, "\t"))
	file.close()
	print("ACCEPTANCE_REPORT_SCENES: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
