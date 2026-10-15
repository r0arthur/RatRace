@tool
class_name HumanAvatar
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const MODEL_NAMES: Array[String] = ["civilian_01", "civilian_02", "civilian_03", "worker", "security", "researcher"]
@export_range(0, 5) var appearance := 0
@export var carrying := false
var gait_phase := 0.0
var _near: Node3D
var _distant: Node3D
var _arms: Array[Node3D] = []
var _forearms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _is_near := true
var _is_distant := false
var activity_pose := "walking"
var _cargo: MeshInstance3D
var _cup: MeshInstance3D

static func for_job(job: String, id: String) -> int:
	var title: String = job.to_lower()
	for term: String in ["police", "security", "military", "sentry"]:
		if title.contains(term):
			return 4
	for term: String in ["engineer", "operator", "technician", "construction", "facade", "fire", "loading", "manufacturing"]:
		if title.contains(term):
			return 3
	return int(posmod(id.hash(), 3))

func _ready() -> void:
	add_to_group("human_avatars")
	configure(appearance, carrying)
	set_process(not Engine.is_editor_hint())

func configure(style: int, carries_supplies: bool = false) -> void:
	appearance = clampi(style, 0, MODEL_NAMES.size() - 1)
	carrying = carries_supplies
	if _near != null:
		_near.queue_free()
		_distant.queue_free()
	_arms.clear()
	_forearms.clear()
	_legs.clear()
	_knees.clear()
	var path: String = "res://assets/models/people/" + MODEL_NAMES[appearance]
	_near = (load(path + ".glb") as PackedScene).instantiate()
	_distant = (load(path + "_lod.glb") as PackedScene).instantiate()
	add_child(_near)
	add_child(_distant)
	_distant.visible = false
	for suffix: String in ["L", "R"]:
		_arms.append(_joint("Arm_" + suffix))
		_forearms.append(_joint("Forearm_" + suffix))
		_legs.append(_joint("Leg_" + suffix))
		_knees.append(_joint("Knee_" + suffix))
		_arms.back().rotation.x = -0.72 if carrying else 0.0
		_forearms.back().rotation.x = -0.72 if carrying else -0.08
	if carrying:
		_cargo = Geometry.box(_near, Vector3(0.52, 0.35, 0.36), Vector3(0, 1.12, 0.4), Color("a78b68"))
	_cup = Geometry.cylinder(_forearms[1], 0.055, 0.10, Vector3(0, -0.27, 0.07), Color("e3d4b5"))
	_cup.visible = false
	_limit_meshes(_near, 80)
	_limit_meshes(_distant, 240)
	gait_phase = 0
	_is_near = true
	_is_distant = false

func _joint(joint_name: String) -> Node3D:
	var joint: Node3D = _near.find_child(joint_name, true, false) as Node3D
	if joint == null:
		push_error("Human model is missing joint: " + joint_name)
		joint = Node3D.new()
		_near.add_child(joint)
	joint.add_to_group("human_motion_joints")
	return joint

func _process(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		var distance: float = global_position.distance_squared_to(camera.global_position)
		var nearby: bool = distance < 6400
		var far_visible: bool = not nearby and distance < 57600
		if nearby != _is_near:
			_is_near = nearby
			_near.visible = nearby
		if far_visible != _is_distant:
			_is_distant = far_visible
			_distant.visible = far_visible
	if not _is_near:
		return
	var actor: CharacterBody3D = get_parent() as CharacterBody3D
	if actor == null or (WorldService.paused and not actor is ResearchPlayer and not actor.is_in_group("team_avatars")) or actor.get("in_conversation") == true:
		return
	var speed: float = Vector2(actor.velocity.x, actor.velocity.z).length()
	gait_phase += delta * (speed * 4.3 if speed > 0.1 else 1.0)
	var seated := speed < 0.1 and activity_pose in ["typing", "drinking"]
	_near.position.y = -0.38 if seated else 0.0
	_distant.position.y = _near.position.y
	_cup.visible = seated and activity_pose == "drinking"
	if is_instance_valid(_cargo): _cargo.visible = not seated and activity_pose == "walking"
	for index: int in range(2):
		var swing: float = sin(gait_phase + index * PI)
		if seated:
			_legs[index].rotation.x = -1.35
			_knees[index].rotation.x = 1.45
			_arms[index].rotation.x = -0.8 + sin(gait_phase * 4 + index) * 0.035
			_forearms[index].rotation.x = -0.65 if activity_pose == "typing" else -1.6
			continue
		_legs[index].rotation.x = -swing * 0.36 if speed > 0.1 else 0.0
		_knees[index].rotation.x = maxf(0, swing) * 0.35 if speed > 0.1 else 0.0
		var using_counter := speed < 0.1 and activity_pose in ["browsing", "serving"]
		_arms[index].rotation.x = -0.65 + sin(gait_phase * 2 + index) * 0.08 if using_counter else (-0.72 + swing * 0.035 if carrying else (swing * 0.25 if speed > 0.1 else 0.0))
		_forearms[index].rotation.x = -0.5 if using_counter else (-0.72 if carrying else -0.12)

func _limit_meshes(node: Node, distance: float) -> void:
	if node is GeometryInstance3D:
		node.visibility_range_end = distance
	if node is MeshInstance3D:
		for index: int in range(node.mesh.get_surface_count()):
			var imported: Material = node.mesh.surface_get_material(index)
			if imported is StandardMaterial3D:
				# Exported COLOR_0 values already contain linear clothing/skin colors.
				imported.vertex_color_use_as_albedo = true
				imported.vertex_color_is_srgb = false
		if distance > 80:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node in node.get_children():
		_limit_meshes(child, distance)
