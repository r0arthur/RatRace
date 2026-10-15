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
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/team/"
	var fixture: Dictionary = Seed.read_json(output + "two_clients.json")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	WorldService.adapter.dispose()
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	remote.team_feed.changed.connect(func() -> void: WorldService.team_changed.emit())
	remote.connection_changed.connect(func(value: String) -> void:
		WorldService.connection_status = value
		WorldService.authority_changed.emit()
	)
	remote._handle(fixture.viewer_world)
	remote.team_feed.handle(fixture.viewer_join)
	var world: TeamWorld = $Main/TeamWorld
	world._process(0.0)
	check(world.peers.size() == 1 and world.peers.has("researcher-lee"), "viewer renders the other researcher as a separate avatar")
	check($Main.player.global_position == Vector3(3, 0.2, 23) and world.peers["researcher-lee"].global_position == Vector3(0, 0.2, 23), "server spawn slots separate local and remote players")
	var actor: TeamAvatar = world.peers["researcher-lee"]
	check(actor.avatar is HumanAvatar and actor.nameplate.text.contains("Lee / operator"), "teammate uses the existing articulated model and identity label")
	check(actor.collision_layer == 0 and actor.collision_mask == 0, "remote avatars cannot push players or operate colliders")
	check(world.local_label.text.contains("Sam (you) / viewer"), "local nameplate identifies the current player")
	var saved: Dictionary = remote.snapshot()
	var camera: Transform3D = $Main.rig.camera.global_transform
	$Main.player.global_position += Vector3(0.5, 0, -0.5)
	world._process(0.0)
	check(remote.team_feed._pose.position == [3.5, 0.2, 22.5] and remote.snapshot() == saved, "local movement prepares only an owned presentation pose")
	remote.team_feed.handle(fixture.viewer_moved)
	world._process(0.0)
	check($Main.player.global_position == Vector3(3.5, 0.2, 22.5), "confirmation of the same session does not overwrite local movement")
	check($Main.rig.camera.global_transform == camera, "receiving teammate poses cannot move the local camera")
	$Main.hud.show_collaboration()
	var panel: CollaborationPanel = $Main.hud.collaboration
	check(panel.team.text.contains("2 online") and panel.team.text.contains("Sam / viewer"), "team panel shows actual connected membership and roles")
	check(panel.teammate.item_count == 1 and not panel.locate.disabled, "online teammates can be selected for map location")
	var position: Vector3 = $Main.player.global_position
	panel._locate()
	check($Main.rig.overhead_focus == actor.global_position and $Main.player.global_position == position and remote.snapshot() == saved, "locating a teammate changes only the local map focus")
	$Main.hud.show_collaboration()
	remote._disconnect("Test team disconnected")
	world._process(0.0)
	panel.refresh()
	check(world.peers.is_empty() and not world.local_label.visible and panel.locate.disabled, "disconnect hides avatar ghosts and disables stale teammate locations")
	check(not remote.can_mutate() and remote.snapshot() == saved, "team disconnect does not grant world permissions or alter cached evidence")
	var travel: Dictionary = Seed.read_json(output + "travel_fixture.json")
	remote._handle(travel.viewer)
	$Main/TravelController._process(0.0)
	check(not $Main.player.controls_locked and $Main/TravelController.vehicle == null, "another researcher's charter cannot board or teleport the viewer")
	remote._handle(travel.operator)
	$Main/TravelController._process(0.0)
	check($Main.player.controls_locked and $Main/TravelController.vehicle != null, "confirmed charter still carries its owning operator")
	remote.close()
	WorldService.use_local()
	WorldService.set_paused(true)
	world._process(0.0)
	check(world.peers.is_empty() and WorldService.authority_mode == "local", "offline play creates no remote player bodies")
	print("TEAM_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
