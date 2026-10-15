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

func write_text(path: String, value: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(value)
	file.close()

func _run() -> void:
	await get_tree().process_frame
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/team_reports/"
	var packets: Dictionary = Seed.read_json(output + "client_packets.json")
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
	remote._handle(packets.world)
	$Main.hud.show_collaboration()
	var panel: TeamReportControls = $Main.hud.collaboration.reports
	var before: Dictionary = remote.snapshot()
	check(not panel.export_selected.disabled and not remote.can_mutate(), "viewer has an enabled export control without mutation permission")
	panel._export_selected()
	check(remote._queue.size() == 1 and remote._queue[0].kind == "team_report" and remote._queue[0].payload.objective_id == "objective-0001", "real export button sends a read-only scoped report request")
	check(panel.export_selected.disabled and panel.report.is_empty() and remote.snapshot() == before, "pending export changes neither the world nor the local report")
	var packet: Dictionary = packets.result.duplicate(true)
	packet.request_id = remote._queue[0].request_id
	remote._queue.clear()
	remote._handle(packet)
	panel.dialog.hide()
	check(not panel.report.is_empty() and panel.detail.text.contains("UNSIGNED SYNTHETIC") and panel.pending_id.is_empty(), "confirmed report opens in the read-only viewer and clears its pending request")
	check(panel.dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE and panel.dialog.current_file.contains("epoch-0"), "export provides a portable epoch-scoped save filename")
	check(remote.snapshot() == before and not remote.can_mutate() and remote.collaboration.coordination.objectives[0].owner_id == "researcher-morgan", "report display cannot grant its recorded owner identity to the viewer")
	var path := "user://team-report-scene-test.json"
	check(panel.save_report(path) and panel.load_report(path), "actual file save and import round trip preserves a valid report")
	var valid_report: Dictionary = panel.report.duplicate(true)
	write_text(path, "{\"payload_json\":\"broken\"}")
	check(not panel.load_report(path) and panel.report == valid_report and remote.snapshot() == before, "malformed import preserves the previously open report and authoritative cache")
	write_text(path, "x".repeat(TeamSessionReport.MAX_FILE + 1))
	check(not panel.load_report(path) and panel.report == valid_report, "oversized file import is rejected before loading its contents")
	remote._disconnect("Report test disconnected")
	panel.refresh()
	check(panel.export_selected.disabled and panel.export_archive.disabled and not panel.open_button.disabled and not panel.save_button.disabled, "disconnect disables live export while preserving offline report viewing/copying")
	WorldService.use_local()
	WorldService.set_paused(true)
	panel.refresh()
	before = WorldService.snapshot()
	check(panel.load_report(output + "completed.json") and WorldService.snapshot() == before and WorldService.authority_mode == "local", "offline import cannot restore a world or create shared ownership")
	panel.archive_id.text = "objective-0001"
	panel.archive_epoch.value = 0
	panel._request(panel.archive_id.text, 0)
	check(panel.message.text.contains("shared report required") and WorldService.snapshot() == before, "direct offline export callback remains behind the backend boundary")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("TEAM_REPORT_SCENES: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
