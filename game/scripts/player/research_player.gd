class_name ResearchPlayer
extends CharacterBody3D

var camera_yaw := 0.0
var controls_locked := false
var last_safe_position := Vector3(0, 0.2, 23)
@onready var avatar: Node3D = $Avatar

func _ready() -> void:
	add_to_group("research_player")

func _physics_process(delta: float) -> void:
	if global_position.y < -6:
		global_position = last_safe_position + Vector3(0, 0.3, 0)
		velocity = Vector3.ZERO
	var motion := Vector2.ZERO
	if SceneCoordinator.movement_allowed() and not controls_locked:
		motion = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Vector3(motion.x, 0, motion.y).rotated(Vector3.UP, camera_yaw)
	var speed := 7.0 if Input.is_action_pressed("sprint") else 4.5
	velocity.x = move_toward(velocity.x, direction.x * speed, 24 * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, 24 * delta)
	if not is_on_floor():
		velocity.y -= 20 * delta
	else:
		velocity.y = 0
		last_safe_position = global_position
	move_and_slide()
	if direction.length_squared() > 0.01:
		avatar.rotation.y = lerp_angle(avatar.rotation.y, atan2(direction.x, direction.z), delta * 10)
