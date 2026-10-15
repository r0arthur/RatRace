class_name ModeCamera
extends Node3D

signal region_view_changed(enabled: bool)
const Layout = preload("res://scripts/world/city_layout.gd")
var player: ResearchPlayer
var controls_locked := false
var _region_view := false
var yaw := 0.0
var pitch := -0.28
var overhead_focus := Vector3(0, 0, 0)
var overhead_height := Layout.OVERHEAD_DEFAULT
var blend := 1.0
var _transition_start := Transform3D.IDENTITY
var _tween: Tween
@onready var camera: Camera3D = $Camera3D

func _ready() -> void:
	SceneCoordinator.mode_changed.connect(_on_mode_changed)

func _process(delta: float) -> void:
	if player == null:
		return
	player.camera_yaw = yaw
	if not controls_locked and SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD and not SceneCoordinator.overlay_open and not SceneCoordinator.transitioning:
		var direction := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		overhead_focus += Vector3(direction.x, 0, direction.y) * delta * 38
		overhead_focus.x = clampf(overhead_focus.x, -680, 3000)
		overhead_focus.z = clampf(overhead_focus.z, -1650, 190)
		if Input.is_action_pressed("zoom_in"):
			overhead_height = maxf(overhead_height - delta * 40, Layout.OVERHEAD_MIN)
		if Input.is_action_pressed("zoom_out"):
			overhead_height = minf(overhead_height + delta * 40, Layout.OVERHEAD_MAX)
	var target: Transform3D = _target_transform()
	camera.global_transform = _transition_start.interpolate_with(target, blend) if SceneCoordinator.transitioning else target
	# A larger overhead near plane keeps water, land and road surfaces distinct
	# in the depth buffer at regional viewing distances.
	camera.near = 4.0 if SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD and not SceneCoordinator.transitioning else 0.15
	var show_region_panels: bool = SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD and overhead_height > 500
	if show_region_panels != _region_view:
		_region_view = show_region_panels
		region_view_changed.emit(_region_view)

func _target_transform() -> Transform3D:
	var focus: Vector3
	var at: Vector3
	if SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD:
		focus = overhead_focus
		at = focus + Vector3(0, overhead_height, overhead_height * 0.55)
	else:
		focus = player.global_position + Vector3(0, 1.3, 0)
		at = focus + Vector3(0, 0, 7.5).rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
		var ray := PhysicsRayQueryParameters3D.create(focus, at, 1, [player.get_rid()])
		var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			at = hit.position + hit.normal * 0.35
	return Transform3D(Basis.IDENTITY, at).looking_at(focus, Vector3.UP)

func _on_mode_changed() -> void:
	if _tween != null:
		_tween.kill()
	_transition_start = camera.global_transform
	blend = 0.0
	SceneCoordinator.transitioning = true
	_tween = create_tween()
	_tween.tween_property(self, "blend", 1.0, 0.05 if SceneCoordinator.reduce_motion else 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.finished.connect(func() -> void: SceneCoordinator.transitioning = false)

func _unhandled_input(event: InputEvent) -> void:
	if SceneCoordinator.overlay_open or SceneCoordinator.transitioning:
		return
	if event is InputEventMouseMotion and SceneCoordinator.mode == SceneCoordinator.Mode.IMMERSIVE and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * SceneCoordinator.mouse_sensitivity
		pitch = clampf(pitch - event.relative.y * SceneCoordinator.mouse_sensitivity, -0.9, 0.1)
	if event is InputEventMouseButton and event.pressed and SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			overhead_height = maxf(overhead_height - 7, Layout.OVERHEAD_MIN)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			overhead_height = minf(overhead_height + 7, Layout.OVERHEAD_MAX)

func reset_rig() -> void:
	yaw = 0.0
	pitch = -0.28
	overhead_focus = Vector3.ZERO
	overhead_height = Layout.OVERHEAD_DEFAULT

func show_region() -> void:
	if SceneCoordinator.transitioning or SceneCoordinator.overlay_open:
		return
	overhead_focus = Vector3(-170, 0, -200)
	overhead_height = Layout.REGION_HEIGHT
	if SceneCoordinator.mode == SceneCoordinator.Mode.IMMERSIVE:
		SceneCoordinator.toggle_mode()
	else:
		_on_mode_changed()

func show_city(at: Vector3) -> void:
	if SceneCoordinator.transitioning or SceneCoordinator.overlay_open:
		return
	overhead_focus = at
	overhead_height = Layout.OVERHEAD_DEFAULT
	if SceneCoordinator.mode == SceneCoordinator.Mode.IMMERSIVE:
		SceneCoordinator.toggle_mode()
	else:
		_on_mode_changed()
