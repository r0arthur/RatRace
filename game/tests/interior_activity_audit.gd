extends Node

func _ready() -> void:
	call_deferred("_audit")

func _audit() -> void:
	# Accelerated game time retains the normal physics step size.
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 240
	WorldService.set_paused(false)
	await get_tree().create_timer(48).timeout
	var failed := 0
	var assigned := 0
	var report: Array[Dictionary] = []
	for actor: Node3D in get_tree().get_nodes_in_group("regional_personnel"):
		if actor.workplace == null: continue
		assigned += 1
		var row := {"id": actor.entity_id, "room": actor.workplace.entity_id, "visits": actor.indoor_visits, "activity": actor.indoor_activity, "position": [actor.global_position.x, actor.global_position.y, actor.global_position.z]}
		report.append(row)
		if actor.indoor_visits == 0:
			failed += 1
			print("INDOOR_STALLED ", JSON.stringify(row))
	var directory := ProjectSettings.globalize_path("res://../artifacts/interiors")
	DirAccess.make_dir_recursive_absolute(directory)
	var file := FileAccess.open(directory.path_join("activity_audit.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("INTERIOR_ACTIVITY_AUDIT ", assigned, " assigned people, ", failed, " failed to reach an indoor activity")
	get_tree().quit(0 if failed == 0 else 1)
