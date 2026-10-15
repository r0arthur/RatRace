extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Model = preload("res://scripts/sectors/sector_model.gd")
var root: Node3D
var links: Array[Dictionary] = []
var signature := ""

func _ready() -> void:
	add_to_group("dynamic_visuals")
	root = Node3D.new()
	add_child(root)
	WorldService.sectors_changed.connect(refresh)
	WorldService.builder_changed.connect(refresh)
	WorldService.world_loaded.connect(refresh)
	SceneCoordinator.mode_changed.connect(refresh)
	refresh()

func refresh() -> void:
	var adapter: LocalWorldAdapter = WorldService.adapter
	var active: bool = not adapter.sectors.state.run.is_empty()
	var graph: Array = adapter.sectors.state.graph if active else Model.graph(adapter.world, true)
	var fingerprint: String = BuilderFixture.signature(graph)
	if fingerprint != signature:
		signature = fingerprint
		for child: Node in root.get_children():
			root.remove_child(child)
			child.queue_free()
		links.clear()
		for edge: Dictionary in graph:
			var from: Dictionary = adapter.get_entity(edge.from_facility_id).location
			var to: Dictionary = adapter.get_entity(edge.to_facility_id).location
			var a := Vector3(from.x, 5.5, from.z)
			var b := Vector3(to.x, 5.5, to.z)
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.no_depth_test = true
			var pipe: MeshInstance3D = Geometry.cylinder(root, 0.16, a.distance_to(b), (a + b) / 2, Color("8dc6cc"))
			pipe.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
			pipe.material_override = material
			var cone := CylinderMesh.new()
			cone.top_radius = 0
			cone.bottom_radius = 0.7
			cone.height = 1.8
			var arrow: MeshInstance3D = Geometry.mesh(root, cone, b - (b - a).normalized() * 4, Color("8dc6cc"))
			arrow.quaternion = pipe.quaternion
			arrow.material_override = material
			var label: Label3D = Geometry.label(root, edge.service, (a + b) / 2 + Vector3.UP, Color.WHITE, 18)
			label.no_depth_test = true
			label.pixel_size = 0.045
			links.append({"edge": edge, "material": material, "label": label})
	root.visible = SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD
	for link: Dictionary in links:
		var mode: String = adapter.sectors.state.edge_states.get(Model.edge_key(link.edge), {}).get("value", {}).get("mode", "CONFIGURED")
		link.material.albedo_color = Color("e78e71") if mode in ["UNAVAILABLE", "PARTIAL"] else Color("e5b66d") if mode == "BACKUP" else Color("8dc6cc")
		link.label.text = link.edge.service.to_upper() + " / " + mode
