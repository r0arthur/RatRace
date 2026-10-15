extends Node3D

# Static geometry only: all original colliders and inspection nodes stay live.
var merged_sources := 0
var batch_count := 0
var _cells: Dictionary = {}
var _materials: Dictionary = {}
var _sources: Array[MeshInstance3D] = []
var _scope_wires: Dictionary = {}
const Regions = preload("res://scripts/regions/regional_model.gd")
var _srgb_output := RenderingServer.get_current_rendering_method() == "gl_compatibility"

func _ready() -> void:
	call_deferred("_build")

func _build() -> void:
	_collect(get_parent())
	for key: String in _cells:
		var cell: Dictionary = _cells[key]
		var surface: SurfaceTool = cell.surface
		surface.index()
		var view := MeshInstance3D.new()
		view.mesh = surface.commit()
		view.material_override = cell.material
		view.position = cell.origin
		view.cast_shadow = cell.shadow
		view.set_meta("city_region_id", cell.region_id)
		add_child(view)
		var scope: Node3D = cell.scope
		if scope != null:
			view.set_meta("interior_scope_id", scope.get_instance_id())
			view.visible = scope.is_visible_in_tree()
			attach_scope(view)
		batch_count += 1
	_cells.clear()
	add_to_group("visual_batches")
	print("VISUAL_BATCHES ", merged_sources, " static sources into ", batch_count, " batches")
	var streaming: Node = get_tree().get_first_node_in_group("city_geometry_streaming")
	if streaming != null: streaming.bind_batcher(self)

func attach_scope(view: Node3D) -> void:
	var scope_id: int = view.get_meta("interior_scope_id", 0)
	if scope_id == 0 or not is_instance_id_valid(scope_id): return
	var scope: Node3D = instance_from_id(scope_id) as Node3D
	var callback: Callable = func() -> void:
		if is_instance_valid(view) and is_instance_valid(scope): view.visible = scope.is_visible_in_tree()
	if not scope.visibility_changed.is_connected(callback): scope.visibility_changed.connect(callback)
	_scope_wires[view.get_instance_id()] = {"scope_id": scope_id, "callback": callback}
	view.visible = scope.is_visible_in_tree()

func detach_scope(view: Node3D) -> void:
	var wire: Dictionary = _scope_wires.get(view.get_instance_id(), {})
	if wire.is_empty(): return
	if is_instance_id_valid(wire.scope_id):
		var scope: Node3D = instance_from_id(wire.scope_id) as Node3D
		if scope.visibility_changed.is_connected(wire.callback): scope.visibility_changed.disconnect(wire.callback)
	_scope_wires.erase(view.get_instance_id())

func _collect(node: Node, scope: Node3D = null) -> void:
	if node == self or node is CharacterBody3D or node.is_in_group("regional_vehicles") or node.is_in_group("robots") or node.is_in_group("construction_machines") or node.is_in_group("practice_balls") or node.is_in_group("dynamic_visuals"):
		return
	if node.is_in_group("interior_batch_scope"):
		scope = node as Node3D
	if node is MeshInstance3D:
		var source := node as MeshInstance3D
		if source.get_meta("static_batchable", false) and source.visible and source.visibility_range_end == 0 and source.mesh != null and source.material_override is ShaderMaterial:
			_append(source, scope)
	for child: Node in node.get_children():
		_collect(child, scope)

func _append(source: MeshInstance3D, scope: Node3D) -> void:
	var at: Vector3 = source.global_position
	var cell_x := floori(at.x / 224)
	var cell_z := floori(at.z / 224)
	var source_material: ShaderMaterial = source.material_override as ShaderMaterial
	var finish: int = source_material.get_shader_parameter("finish")
	var tint: Color = source_material.get_shader_parameter("base_color")
	var region_id := "region-district-zero"
	var distance := INF
	for region: Dictionary in Regions.config().regions:
		var center := Vector3(region.center[0], 0, region.center[2])
		var squared: float = Vector2(at.x - center.x, at.z - center.z).length_squared()
		if squared < distance:
			distance = squared
			region_id = region.id
	# Land slabs and long road/rail surfaces stay in the lightweight world shell.
	if source.mesh is BoxMesh and source.mesh.size.y <= 1.0 and maxf(source.mesh.size.x, source.mesh.size.z) >= 40.0:
		region_id = "global"
	if not _materials.has(finish):
		var merged: ShaderMaterial = source_material.duplicate() as ShaderMaterial
		merged.set_shader_parameter("use_vertex_color", true)
		_materials[finish] = merged
	var key := "%s:%d:%d:%d:%d:%d" % [region_id, cell_x, cell_z, finish, source.cast_shadow, scope.get_instance_id() if scope != null else 0]
	if not _cells.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_cells[key] = {"surface": surface, "material": _materials[finish], "origin": Vector3(cell_x * 224, 0, cell_z * 224), "shadow": source.cast_shadow, "scope": scope, "region_id": region_id}
	var cell: Dictionary = _cells[key]
	var pose: Transform3D = source.global_transform
	pose.origin -= cell.origin
	for index: int in range(source.mesh.get_surface_count()):
		var arrays: Array = source.mesh.surface_get_arrays(index)
		var colors := PackedColorArray()
		colors.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		# Compatibility uniforms use sRGB values; RenderingDevice uses linear.
		colors.fill(tint if _srgb_output else tint.srgb_to_linear())
		arrays[Mesh.ARRAY_COLOR] = colors
		var painted := ArrayMesh.new()
		painted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		(cell.surface as SurfaceTool).append_from(painted, 0, pose)
	source.visible = false
	_sources.append(source)
	merged_sources += 1
