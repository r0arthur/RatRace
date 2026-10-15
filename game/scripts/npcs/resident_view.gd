class_name ResidentView
extends CharacterBody3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Human = preload("res://scripts/npcs/human_avatar.gd")
@export var entity_id := "r-daniel"
@export var route := PackedVector3Array()
@export var coat_color := Color("53c7b0")
@export var break_point := Vector3.ZERO
@export var off_duty_point := Vector3.ZERO
@export var commute_route := PackedVector3Array()
var waypoint := 0
var in_conversation := false
var start_position := Vector3.ZERO
var activity := "WORKING"
var _path := PackedVector3Array()
var _caption: Label3D
var workplace: WalkableInterior
var workstation := 0
var indoor_activity := "walking"
var _loop_start := 0
@onready var avatar: Node3D = $Avatar

func assign_interior(room: WalkableInterior, index: int) -> void:
	workplace = room
	workstation = index
	waypoint = 0
	_refresh_activity()

func _work_path() -> PackedVector3Array:
	var entry := workplace.station_path(workstation)
	if workplace.contains(global_position):
		return PackedVector3Array([entry[2], entry[3]])
	var approach := PackedVector3Array()
	if entity_id == "r-jamal":
		approach.append(Vector3(22, 0.1, 36))
		approach.append(Vector3(0, 0.1, 36))
	approach.append(Vector3(global_position.x if entity_id != "r-jamal" else 0.0, 0.1, entry[0].z))
	approach.append_array(entry)
	return approach

func _ready() -> void:
	add_to_group("residents")
	start_position = position
	var resident: Dictionary = WorldService.get_entity(entity_id)
	_caption = Geometry.label(self, resident.get("name", entity_id), Vector3(0, 2.15, 0), Color.WHITE, 20)
	_caption.visibility_range_end = 32
	avatar.call("configure", Human.for_job(resident.get("role", "Resident"), entity_id))
	WorldService.resident_changed.connect(func(id: String) -> void:
		if id == entity_id: _refresh_activity()
	)
	WorldService.world_loaded.connect(_refresh_activity)
	_refresh_activity()

func _refresh_activity() -> void:
	# Removed views may still receive this frame's reset/load signals before queue_free.
	if not is_inside_tree(): return
	_loop_start = 0
	var person: Dictionary = WorldService.get_entity(entity_id)
	if person.is_empty(): return # A reset can remove a builder-created resident before its view is freed.
	var previous: String = activity
	activity = person.get("state", "OFF_DUTY")
	in_conversation = activity == "IN_CONVERSATION"
	_caption.text = "%s\n%s" % [person.name, activity.to_lower().replace("_", " ")]
	match activity:
		"WORKING": _path = route
		"COMMUTING": _path = commute_route if not commute_route.is_empty() else route
		"BREAK": _path = PackedVector3Array([break_point if break_point != Vector3.ZERO else route[-1]])
		"OFF_DUTY": _path = PackedVector3Array([off_duty_point if off_duty_point != Vector3.ZERO else start_position])
		_: _path = PackedVector3Array()
	if is_instance_valid(workplace) and workplace.is_inside_tree():
		if activity == "WORKING":
			_path = _work_path()
		elif activity in ["BREAK", "OFF_DUTY", "COMMUTING"] and workplace.contains(global_position):
			var departure := workplace.station_path(workstation, true)
			departure.remove_at(0)
			if not _path.is_empty():
				departure.append(Vector3(_path[0].x, 0.1, departure[-1].z))
			_loop_start = departure.size()
			departure.append_array(_path)
			_path = departure
	indoor_activity = "walking"
	avatar.activity_pose = indoor_activity
	if previous != activity:
		waypoint = 0

func _physics_process(delta: float) -> void:
	var direction := Vector3.ZERO
	if not WorldService.paused and not in_conversation and not _path.is_empty():
		waypoint = clampi(waypoint, 0, _path.size() - 1)
		var target: Vector3 = _path[waypoint]
		direction = target - position
		direction.y = 0
		if direction.length() < 0.3:
			if workplace != null and activity == "WORKING" and waypoint == _path.size() - 1:
				indoor_activity = "typing"
				avatar.activity_pose = indoor_activity
				avatar.rotation.y = 0
				global_position.x = target.x
				global_position.z = target.z
			else:
				waypoint = waypoint + 1 if waypoint < _path.size() - 1 else _loop_start
			direction = Vector3.ZERO
		else:
			direction = direction.normalized()
	var pace := 1.65 if workplace != null else 1.15
	velocity.x = direction.x * pace
	velocity.z = direction.z * pace
	if not is_on_floor():
		velocity.y -= 20 * delta
	else:
		velocity.y = 0
	move_and_slide()
	if direction.length_squared() > 0.01:
		avatar.rotation.y = lerp_angle(avatar.rotation.y, atan2(direction.x, direction.z), delta * 7)

func reset_pose() -> void:
	position = start_position
	velocity = Vector3.ZERO
	waypoint = 0
	_refresh_activity()

func interaction_position() -> Vector3:
	return global_position
