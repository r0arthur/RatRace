extends CharacterBody3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Human = preload("res://scripts/npcs/human_avatar.gd")
@export var entity_id := "person-local"
@export var person_name := "Local staff"
@export var role := "Security officer"
@export var uniform := Color("345a73")
@export var route := PackedVector3Array()
@export_enum("Walking", "Shopping", "Working", "Selling", "Commuting", "Resting") var activity_kind := 0
var activity_cycles := 0
var _waiting := 0.0
var _waypoint := 0
var _start := Vector3.ZERO
var _avatar: Node3D
var workplace: WalkableInterior
var activity_steps: Array[Dictionary] = []
var indoor_activity := "walking"
var indoor_visits := 0
var _caption: Label3D
var _personal_mode := ""
var _personal_station := 0

func assign_interior(room: WalkableInterior, station_index: int, _visitor: bool = false) -> void:
	workplace = room
	_personal_station = station_index
	activity_steps.clear()
	var station: Dictionary = room.stations[station_index % room.stations.size()]
	var entry := room.station_path(station_index)
	# Existing pedestrians approach along the pavement before entering.
	var approach := Vector3(global_position.x, 0.1, room.outside().z)
	activity_steps.append({"at": approach, "pose": "walking", "duration": 0.0})
	for at: Vector3 in entry:
		activity_steps.append({"at": at, "pose": "walking", "duration": 0.0})
	activity_steps.back().merge({"pose": station.pose, "duration": station.duration, "facing": station.facing}, true)
	for index: int in range(entry.size() - 2, -1, -1):
		activity_steps.append({"at": entry[index], "pose": "walking", "duration": 0.0})
	activity_steps.back().duration = 3.0
	route = PackedVector3Array()
	for step: Dictionary in activity_steps: route.append((get_parent() as Node3D).to_local(step.at))
	_waypoint = 0
	_waiting = 0
	if not PopulationModel.person(entity_id).is_empty():
		_personal_mode = ""
		_sync_personal_goal()

func _ready() -> void:
	add_to_group("regional_personnel")
	collision_layer = 8
	collision_mask = 1
	floor_snap_length = 0.3
	_start = position
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	collider.shape = capsule
	collider.position.y = 0.9
	add_child(collider)
	var human := Human.new()
	human.appearance = Human.for_job(role, entity_id)
	human.carrying = activity_kind == 2
	_avatar = human
	add_child(_avatar)
	_caption = Geometry.label(self, person_name, Vector3(0, 2.15, 0), Color("e4e6cc"), 18)
	_caption.visibility_range_end = 24.0
	WorldService.world_loaded.connect(reset_pose)
	if not PopulationModel.person(entity_id).is_empty():
		var profile: Dictionary = PopulationModel.person(entity_id)
		person_name = profile.name
		role = profile.role
		_caption.text = person_name
		WorldService.clock_changed.connect(_sync_personal_goal)
		WorldService.population_changed.connect(_sync_personal_goal)

func _sync_personal_goal() -> void:
	if workplace == null or _caption == null: return
	var person: Dictionary = WorldService.get_entity(entity_id)
	if person.is_empty(): return
	_caption.text = person.name + "\n" + person.state.capitalize().replace("_", " ")
	if _personal_mode == person.state: return
	_personal_mode = person.state
	var room_path: PackedVector3Array = workplace.station_path(_personal_station)
	# Every change follows the existing doorway and aisle path. Renderer residency
	# never advances a personal decision or writes simulation state.
	var path: Array[Vector3] = []
	var indoors: bool = person.state in ["WORKING", "WAITING_SERVICE", "RESTING"]
	var at_seat: bool = indoors and global_position.distance_squared_to(room_path[-1]) < 0.3
	if at_seat:
		path.append(room_path[-1])
	elif workplace.contains(global_position):
		for index: int in range(room_path.size() - 2, -1, -1): path.append(room_path[index])
	if indoors and not at_seat:
		for at: Vector3 in room_path: path.append(at)
	elif not indoors: path.append(workplace.outside())
	var goal_index: int = path.size() - 1
	# Keep a valid return path even while the goal holds the actor at its chair.
	# The cyclic route must never connect a workstation directly to the doorway.
	if indoors:
		for index: int in range(room_path.size() - 2, -1, -1): path.append(room_path[index])
		if at_seat:
			for index: int in range(1, room_path.size() - 1): path.append(room_path[index])
	activity_steps.clear()
	route = PackedVector3Array()
	for at: Vector3 in path:
		activity_steps.append({"at": at, "pose": "walking", "duration": 0.0, "facing": 0.0})
		route.append((get_parent() as Node3D).to_local(at))
	var pose: String = "typing" if person.state == "WORKING" else "drinking" if person.state == "RESTING" else "idle"
	activity_steps[goal_index].merge({"pose": pose, "duration": 999999.0, "facing": 0.0}, true)
	_waypoint = 0
	_waiting = 0

func _physics_process(delta: float) -> void:
	var direction := Vector3.ZERO
	if not WorldService.paused and not route.is_empty():
		if _waiting > 0:
			_waiting = maxf(0, _waiting - delta)
		else:
			direction = route[_waypoint] - position
			direction.y = 0
			if direction.length() < 0.35:
				if not activity_steps.is_empty():
					var step: Dictionary = activity_steps[_waypoint]
					indoor_activity = step.pose
					_waiting = step.duration
					_avatar.activity_pose = indoor_activity
					if indoor_activity != "walking":
						global_position.x = step.at.x
						global_position.z = step.at.z
						_avatar.rotation.y = step.facing
						indoor_visits += 1
					_caption.text = person_name + "\n" + indoor_activity.capitalize()
				_waypoint = (_waypoint + 1) % route.size()
				if activity_steps.is_empty(): _waiting = [1.0, 4.0, 3.0, 6.0, 1.5, 8.0][activity_kind]
				activity_cycles += 1
				direction = Vector3.ZERO
			else:
				direction = direction.normalized()
				if not activity_steps.is_empty():
					indoor_activity = "walking"
					_avatar.activity_pose = indoor_activity
	velocity.x = direction.x * (1.45 if workplace != null else 1.05)
	velocity.z = direction.z * (1.45 if workplace != null else 1.05)
	velocity.y = 0.0 if is_on_floor() else velocity.y - delta * 20
	var camera := get_viewport().get_camera_3d()
	var distant := workplace != null and DisplayServer.get_name() != "headless" and camera != null and camera.global_position.distance_squared_to(global_position) > 25600
	if distant:
		velocity.y = 0
		if not WorldService.paused:
			global_position += Vector3(velocity.x, 0, velocity.z) * delta
			global_position.y = workplace.global_position.y + (0.06 if workplace.contains(global_position) else 0.0)
	else:
		move_and_slide()
	if direction.length_squared() > 0.01:
		_avatar.rotation.y = lerp_angle(_avatar.rotation.y, atan2(direction.x, direction.z), delta * 6)

func reset_pose() -> void:
	position = _start
	velocity = Vector3.ZERO
	_waypoint = 0
	_waiting = 0.0
	activity_cycles = 0
	indoor_visits = 0
	indoor_activity = "walking"
	_avatar.activity_pose = "walking"
	_personal_mode = ""
	if not PopulationModel.person(entity_id).is_empty(): call_deferred("_sync_personal_goal")

func information() -> Dictionary:
	if not PopulationModel.person(entity_id).is_empty(): return WorldService.get_entity(entity_id)
	var activity: String = ["Walking / Patrolling", "Shopping", "Working / Delivering", "Serving customers", "Commuting", "Taking a break"][activity_kind]
	if workplace != null:
		activity = {"typing": "Working at desk", "browsing": "Browsing / shopping", "serving": "Serving at counter", "drinking": "Taking a seated break", "walking": "Walking to activity"}[indoor_activity]
	return {"id": entity_id, "name": person_name, "category": role, "record_kind": "personnel", "status": activity, "description": "Local simulated resident. " + activity + " along a repeatable route; pauses at activity stops."}

func interaction_position() -> Vector3:
	return global_position
