class_name TeamAvatar
extends CharacterBody3D

const Avatar = preload("res://scenes/npcs/HumanAvatar.tscn")
const COLORS: Array[Color] = [Color("65d9b7"), Color("e2be72"), Color("82b4e8"), Color("d897cc"), Color("c0d58b"), Color("ec9e7d"), Color("a5a0e5"), Color("83c9cb")]
var target_position := Vector3.ZERO
var target_yaw := 0.0
var profile: Dictionary = {}
var avatar: HumanAvatar
var nameplate: Label3D
var moving := false

func _ready() -> void:
	add_to_group("team_avatars")
	collision_layer = 0
	collision_mask = 0
	avatar = Avatar.instantiate()
	avatar.appearance = 5
	add_child(avatar)
	nameplate = label()
	add_child(nameplate)

static func label() -> Label3D:
	var result := Label3D.new()
	result.position = Vector3(0, 2.5, 0)
	result.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	result.font_size = 36
	result.pixel_size = 0.008
	result.outline_size = 8
	result.no_depth_test = false
	return result

func observe(peer: Dictionary, initial: bool = false) -> void:
	profile = peer.profile.duplicate(true)
	target_position = Vector3(peer.position[0], peer.position[1], peer.position[2])
	target_yaw = float(peer.yaw)
	moving = peer.moving
	nameplate.text = "%s / %s" % [profile.display_name, profile.role]
	nameplate.modulate = COLORS[int(peer.slot)]
	if initial:
		global_position = target_position
		avatar.rotation.y = target_yaw

func _physics_process(delta: float) -> void:
	var before: Vector3 = global_position
	global_position = target_position if global_position.distance_squared_to(target_position) > 400 else global_position.lerp(target_position, minf(1.0, delta * 14))
	avatar.rotation.y = lerp_angle(avatar.rotation.y, target_yaw, minf(1.0, delta * 14))
	velocity = (global_position - before) / maxf(delta, 0.001)
	if not moving and global_position.distance_squared_to(target_position) < 0.0025: velocity = Vector3.ZERO
