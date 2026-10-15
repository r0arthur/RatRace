extends RefCounted

const Adapter = preload("res://scripts/core/local_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
var _counter := 0

func _world() -> LocalWorldAdapter:
	var world := Adapter.new()
	world.load_world(Seed.read_json(WorldService.SEED_PATH))
	return world

func _action(world: LocalWorldAdapter, target: String, type: String, payload: Dictionary) -> Dictionary:
	_counter += 1
	return {"schema_version": "1.0", "world_id": world.world.world_id, "action_id": "society-test-%04d" % _counter, "actor_id": "human-local", "target_id": target, "action_type": type, "expected_revision": world.revision, "payload": payload}

func _start(world: LocalWorldAdapter, id: String = "r-daniel") -> String:
	return world.submit_action(_action(world, id, "conversation.start", {"topic": "greeting"})).committed_event_ids[0]

func _report(world: LocalWorldAdapter, root: String, id: String = "r-daniel") -> Dictionary:
	return _action(world, id, "resident.request", {"topic": "report", "source_event_id": root})

func _same(first: Variant, second: Variant) -> bool:
	return JSON.parse_string(JSON.stringify(first)) == JSON.parse_string(JSON.stringify(second))

func run(check: Callable) -> void:
	var world := _world()
	check.call(world.society.residents.size() == 12, "All twelve configured residents have authoritative routines")
	check.call(world.get_entity("r-daniel").state == "WORKING" and world.get_entity("r-jamal").state == "OFF_DUTY", "Staff and civilians start with their own schedules")
	var facilities: Array = world.list_entities("facilities")
	var root: String = _start(world)
	check.call(world.get_entity("r-daniel").state == "IN_CONVERSATION", "Starting a conversation commits the resident's interrupt state")
	var report: Dictionary = _report(world, root)
	var accepted: Dictionary = world.submit_action(report)
	check.call(accepted.status == "accepted" and world.society.tickets.size() == 1, "Daniel's permission creates a synthetic review ticket")
	var ticket: Dictionary = world.society.tickets[accepted.ticket_id]
	check.call(ticket.status == "OPEN" and ticket.source_event_id == root and ticket.creator_id == "r-daniel", "Created ticket retains its reporter, conversation and open review status")
	check.call(world.society.pending.size() == 2, "Only Daniel's supervisor and coworker receive the work notification")
	check.call(world.list_entities("facilities") == facilities, "An accepted concern leaves every facility process unchanged")
	var revision: int = world.revision
	check.call(world.submit_action(report) == accepted and world.revision == revision, "Retrying a ticket action creates no duplicate ticket or notification")
	var pending_save: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	var resumed := _world()
	check.call(resumed.restore(pending_save).is_empty() and _same(resumed.snapshot(), world.snapshot()), "Snapshot restores an open conversation, ticket, memories and pending responses")
	world.step()
	resumed.step()
	check.call(_same(resumed.snapshot(), world.snapshot()), "A restored staff response produces the same deterministic trace")
	check.call(ticket.status == "ACKNOWLEDGED" and ticket.reviewer_id == "r-sarah" and not ticket.review_event_id.is_empty(), "Sarah acknowledges the review ticket on the next simulation tick")
	check.call(world.get_entity("r-sarah").state == "RESPONDING_TO_EVENT" and world.get_entity("r-ama").state == "RESPONDING_TO_EVENT", "Staff visibly enter their follow-on response state")
	check.call(world.society.residents["r-maya"].observations.is_empty(), "An unrelated organization does not observe the plant conversation")
	check.call(world.list_entities("facilities") == facilities and ticket.verification == "unverified_report", "Acknowledging a report does not verify the claim or change equipment")
	var restricted: Dictionary = world.submit_action(_action(world, "r-daniel", "resident.request", {"topic": "restricted", "source_event_id": root}))
	check.call(restricted.status == "rejected" and restricted.reason_code == "unverified_operational_change" and world.events.back().event_type == "policy.denied", "A restricted equipment request is visibly denied and audited")
	check.call(world.list_entities("facilities") == facilities and world.society.tickets.size() == 1, "A denied equipment request has no operational effect")
	var other_root: String = _start(world, "r-maya")
	var denied: Dictionary = world.submit_action(_report(world, other_root, "r-maya"))
	check.call(denied.status == "rejected" and denied.reason_code == "ticket_permission_required", "Residents without ticket permission cannot create review tickets")
	var unchanged: Dictionary = world.snapshot()
	var forged: Dictionary = _report(world, root, "r-maya")
	check.call(world.submit_action(forged).reason_code == "conversation_provenance_required" and world.snapshot() == unchanged, "A conversation source cannot be reused for another resident")
	forged = _report(world, root)
	forged.actor_id = "r-sarah"
	check.call(world.submit_action(forged).reason_code == "actor_not_authorized" and world.snapshot() == unchanged, "A client cannot impersonate a staff workflow executor")
	world.submit_action(_action(world, "r-daniel", "conversation.end", {"source_event_id": root}))
	check.call(world.get_entity("r-daniel").state == "WORKING" and world.society.conversation_for("r-daniel").is_empty(), "Closing a conversation restores the underlying daily routine")
	unchanged = world.snapshot()
	check.call(world.submit_action(_report(world, root)).reason_code == "conversation_provenance_required" and world.snapshot() == unchanged, "Ended conversations cannot authorize new reports")
	for index: int in range(3): world.step()
	check.call(world.get_entity("r-sarah").state == "WORKING" and world.get_entity("r-ama").state == "WORKING", "Staff finish their response and resume their ordinary work")
	var corrupted: Dictionary = pending_save.duplicate(true)
	corrupted.society.tickets[accepted.ticket_id].creator_id = "r-maya"
	unchanged = resumed.snapshot()
	check.call(not resumed.restore(corrupted).is_empty() and resumed.snapshot() == unchanged, "A forged ticket owner fails snapshot validation atomically")
	corrupted = pending_save.duplicate(true)
	corrupted.society.pending[0].recipient_id = "r-maya"
	check.call(not resumed.restore(corrupted).is_empty() and resumed.snapshot() == unchanged, "A forged notification cannot cross organization boundaries on load")
	corrupted = pending_save.duplicate(true)
	corrupted.society.residents["r-daniel"].observations[0].source_event_id = "missing"
	check.call(not resumed.restore(corrupted).is_empty() and resumed.snapshot() == unchanged, "Saved observations require existing causal sources")
	var routine := _world()
	for index: int in range(210): routine.step()
	check.call(routine.sim_time == 750 and routine.get_entity("r-daniel").state == "BREAK", "The clock moves staff from working into their scheduled break")
	for index: int in range(30): routine.step()
	check.call(routine.get_entity("r-daniel").state == "WORKING", "Staff return to work at the end of their break")
	for index: int in range(240): routine.step()
	check.call(routine.get_entity("r-daniel").state == "COMMUTING", "Shift completion produces the commuting transition")
	for index: int in range(15): routine.step()
	check.call(routine.get_entity("r-daniel").state == "OFF_DUTY", "Residents become off duty after their commute")
	var advance := _world()
	var jump: Dictionary = _action(advance, advance.world.world_id, "simulation.advance", {"minutes": 495})
	check.call(advance.submit_action(jump).status == "accepted" and advance.world.residents == routine.world.residents, "Clock advances process all intermediate daily transitions")
	var transition_count := 0
	for event: Dictionary in advance.events:
		if event.event_type == "resident.state_changed" and event.actor_id == "r-daniel": transition_count += 1
	check.call(transition_count == 4, "A time jump retains break, return, commute and off-duty evidence")
	check.call(advance.list_entities("facilities") == facilities and advance.get_entity("CIV-001").model_service_ids.is_empty(), "Routines preserve facility processes and traditional building independence")
	var legacy: Dictionary = _world().snapshot()
	legacy.save_version = 1
	legacy.erase("society")
	check.call(_world().restore(legacy).is_empty(), "Earlier offline snapshots migrate to the society format")
	var bounded := _world()
	var bounded_root: String = _start(bounded)
	for index: int in range(10): bounded.submit_action(_report(bounded, bounded_root))
	check.call(bounded.society.residents["r-daniel"].observations.size() == 8, "Resident working memory retains only its bounded recent observations")
	for index: int in range(10): bounded.step()
	var messages_before := 0
	for event: Dictionary in bounded.events:
		if not event.event_type.begins_with("company."): messages_before += 1
	for index: int in range(20): bounded.step()
	var messages_after := 0
	for event: Dictionary in bounded.events:
		if not event.event_type.begins_with("company."): messages_after += 1
	check.call(bounded.society.pending.is_empty() and messages_after == messages_before, "Social replies terminate instead of cascading through relationship cycles")
	for index: int in range(22): bounded.submit_action(_report(bounded, bounded_root))
	var full: Dictionary = bounded.submit_action(_report(bounded, bounded_root))
	check.call(full.status == "rejected" and full.reason_code == "workflow_capacity_reached" and bounded.society.tickets.size() == 32, "Ticket capacity refuses additional work without duplicating records")
	var replay := _world()
	var replay_root: String = _start(replay)
	var deterministic: Dictionary = _report(replay, replay_root)
	var replay_again := _world()
	var start_action: Dictionary = replay.snapshot().actions.values()[0]
	replay_again.submit_action(start_action)
	check.call(replay.submit_action(deterministic) == replay_again.submit_action(deterministic), "The same seed and proposals produce identical permission decisions")
	for index: int in range(4):
		replay.step()
		replay_again.step()
	check.call(replay.snapshot() == replay_again.snapshot(), "The full conversation and staff-response trace is reproducible")
	var output: String = ProjectSettings.globalize_path("res://../artifacts/society")
	DirAccess.make_dir_recursive_absolute(output)
	var file := FileAccess.open(output.path_join("trace.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(replay.snapshot(), "\t"))
	file.close()

func run_ui(main: Node3D, check: Callable, press_key: Callable) -> void:
	main.reset_world()
	WorldService.set_paused(true)
	WorldService.set_speed(4)
	check.call(main.hud.clock.text.contains("4x"), "Clock speed is visible in the HUD")
	WorldService.set_speed(1)
	press_key.call(KEY_C)
	await main.get_tree().process_frame
	check.call(main.hud.community.visible and SceneCoordinator.overlay_open, "C opens the keyboard-accessible community panel")
	main.hud.close_overlay()
	press_key.call(KEY_N)
	await main.get_tree().process_frame
	check.call(WorldService.adapter.sim_time == 585 and WorldService.get_entity("r-jamal").state == "COMMUTING", "N advances to the next resident's daily transition")
	main.reset_world()
	WorldService.set_paused(true)
	var daniel: ResidentView = main.get_node("Residents/Daniel")
	WorldService.submit_action({"schema_version": "1.0", "action_id": "visual-break-test", "world_id": WorldService.adapter.world.world_id, "actor_id": "human-local", "target_id": WorldService.adapter.world.world_id, "action_type": "simulation.advance", "payload": {"minutes": 210}})
	var distance: float = daniel.position.distance_to(daniel.break_point)
	WorldService.set_paused(false)
	await main.get_tree().create_timer(0.6).timeout
	WorldService.set_paused(true)
	check.call(daniel.activity == "BREAK" and daniel.position.distance_to(daniel.break_point) < distance - 0.25, "The rendered resident walks toward the committed break activity")
	main.reset_world()
	WorldService.set_paused(true)
	main.hud.open_dialogue("r-daniel")
	main.hud.dialogue_action("report")
	check.call(main.hud.workflow_status.text.contains("TKT-0001") and main.hud.workflow_status.text.contains("OPEN"), "The dialogue shows the created review ticket")
	var snapshot: Dictionary = WorldService.snapshot()
	var root: String = main.hud.conversation_id
	check.call(WorldService.restore(JSON.parse_string(JSON.stringify(snapshot))) and main.hud.dialogue.visible and main.hud.conversation_id == root and _same(WorldService.snapshot(), snapshot), "Loading an active conversation reopens its UI without creating extra events")
	WorldService.set_paused(false)
	await main.get_tree().create_timer(1.15).timeout
	WorldService.set_paused(true)
	check.call(main.hud.workflow_status.text.contains("ACKNOWLEDGED") and main.hud.workflow_status.text.contains("Sarah"), "Sarah's response updates the open dialogue")
	var sarah: ResidentView = main.get_node("Residents/Sarah")
	check.call(sarah.activity == "RESPONDING_TO_EVENT", "The same staff response appears in the 3D resident state")
	main.hud.dialogue_action("restricted")
	check.call(main.hud.reply.text.begins_with("Denied:"), "Rejected requests have a clear visible explanation")
	main.hud.close_overlay()
	main.hud.show_community()
	check.call(main.hud.community.detail.text.contains("Sarah") and main.hud.community.rejection.text.contains("denied"), "The community panel displays ticket acknowledgement and the denial")
	main.hud.close_overlay()
	main.reset_world()
	check.call(WorldService.adapter.society.tickets.is_empty() and WorldService.adapter.society.pending.is_empty() and WorldService.adapter.events.is_empty(), "Reset clears tickets, staff notifications and society events")
