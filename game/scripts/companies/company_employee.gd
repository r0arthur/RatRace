class_name CompanyEmployee
extends CharacterBody3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Human = preload("res://scripts/npcs/human_avatar.gd")
var entity_id := ""
var workplace: WalkableInterior
var station := 0
var spawn_position := Vector3.ZERO
var indoor_activity := "walking"
var indoor_visits := 0
var avatar: HumanAvatar
var _path := PackedVector3Array()
var _waypoint := 0
var _state := ""
var _caption: Label3D
var _job_key := ""
var _at_stop := false

func _ready() -> void:
	add_to_group("company_employees")
	collision_layer = 8
	collision_mask = 1
	floor_snap_length = 0.3
	spawn_position = global_position
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	collider.shape = capsule
	collider.position.y = 0.9
	add_child(collider)
	var person := WorldService.get_entity(entity_id)
	_job_key = person.job_key
	avatar = Human.new()
	avatar.appearance = Human.for_job(person.role, entity_id)
	add_child(avatar)
	_caption = Geometry.label(self, person.name, Vector3(0, 2.15, 0), Color("e5eadd"), 19)
	_caption.visibility_range_end = 32
	WorldService.world_loaded.connect(reset_pose)
	WorldService.companies_changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	var person := WorldService.get_entity(entity_id)
	if person.is_empty() or workplace == null: return
	_caption.text = person.name + "\n" + person.state.to_lower().replace("_", " ")
	if person.state == _state: return
	_state = person.state
	indoor_activity = "walking"
	avatar.activity_pose = indoor_activity
	if _state == "IN_CONVERSATION":
		_path.clear()
		return
	var destination: Vector3 = workplace.to_global(workplace.stations[station].at + Vector3.UP * 0.1)
	if _state == "MEETING":
		var offset: float = {"manager": -2.0, "research": 0.0, "engineer": 2.0}.get(person.job_key, 0.0)
		destination = workplace.to_global(Vector3(-10 + offset, 0.1, -5.5))
	elif _state == "BREAK":
		var seats: Array[Vector3] = [Vector3(6, 0.1, 13), Vector3(8.5, 0.1, 13), Vector3(11, 0.1, 13), Vector3(13.5, 0.1, 13), Vector3(6, 0.1, 15), Vector3(8.5, 0.1, 15), Vector3(13.5, 0.1, 15)]
		destination = workplace.to_global(seats[station])
	elif _state == "OFF_DUTY": destination = workplace.outside() + Vector3(station - 3, 0, 4)
	if not _path.is_empty() and _path[-1].is_equal_approx(destination):
		if _at_stop: _set_pose()
		return
	_path.clear()
	_waypoint = 0
	_at_stop = false
	if global_position.distance_to(destination) < 0.35:
		_path.append(destination)
		return
	if workplace.contains(global_position):
		var local := workplace.to_local(global_position)
		_path.append(workplace.to_global(Vector3(workplace.entry_lane, 0.1, local.z)))
	else:
		_path.append(Vector3(global_position.x, 0.1, workplace.outside().z))
		_path.append(workplace.outside())
		_path.append(workplace.to_global(Vector3(workplace.entry_lane, 0.1, workplace.room_size.z / 2 - 1)))
	if _state == "OFF_DUTY":
		_path.append(workplace.to_global(Vector3(workplace.entry_lane, 0.1, workplace.room_size.z / 2 - 1)))
		_path.append(workplace.outside())
		_path.append(destination)
	else:
		_path.append(Vector3(workplace.to_global(Vector3(workplace.entry_lane, 0.1, 0)).x, 0.1, destination.z))
		_path.append(destination)

func _physics_process(delta: float) -> void:
	var direction := Vector3.ZERO
	if not WorldService.paused and not _path.is_empty():
		var target: Vector3 = _path[_waypoint]
		direction = target - global_position
		direction.y = 0
		if direction.length() < 0.28:
			if _waypoint < _path.size() - 1: _waypoint += 1
			else:
				global_position.x = target.x
				global_position.z = target.z
				_set_pose()
				if not _at_stop: indoor_visits += 1
				_at_stop = true
			direction = Vector3.ZERO
		else: direction = direction.normalized()
	velocity.x = direction.x * 1.7
	velocity.z = direction.z * 1.7
	velocity.y = 0.0 if is_on_floor() else velocity.y - delta * 20
	var camera := get_viewport().get_camera_3d()
	var distant := DisplayServer.get_name() != "headless" and camera != null and camera.global_position.distance_squared_to(global_position) > 25600
	if distant:
		# Ground-floor routes have capsule-clearance acceptance checks. Their
		# distant projection advances without querying thousands of colliders.
		velocity.y = 0
		if not WorldService.paused:
			global_position += Vector3(velocity.x, 0, velocity.z) * delta
			global_position.y = workplace.global_position.y + (0.06 if workplace.contains(global_position) else 0.0)
	else:
		move_and_slide()
	if direction.length_squared() > 0.01:
		avatar.rotation.y = lerp_angle(avatar.rotation.y, atan2(direction.x, direction.z), delta * 7)

func reset_pose() -> void:
	global_position = spawn_position
	velocity = Vector3.ZERO
	_state = ""
	_path.clear()
	_waypoint = 0
	_at_stop = false
	indoor_visits = 0
	_refresh()

func restore_pose(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	_state = ""
	_path.clear()
	_waypoint = 0
	_at_stop = false
	_refresh()

func _set_pose() -> void:
	indoor_activity = "drinking" if _state == "BREAK" else ("serving" if _job_key == "reception" or _state in ["MAINTAINING", "INVESTIGATING"] else "typing")
	if _state == "OFF_DUTY": indoor_activity = "walking"
	avatar.activity_pose = indoor_activity
	avatar.rotation.y = 0

func interaction_position() -> Vector3:
	return global_position
