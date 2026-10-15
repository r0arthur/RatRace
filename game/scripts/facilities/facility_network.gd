extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Site = preload("res://scripts/facilities/process_site.gd")
var links: Array[Dictionary] = []
var sites: Array[ProcessSite] = []
var link_root: Node3D
var map_labels: Dictionary = {}

func _ready() -> void:
	link_root = Node3D.new()
	link_root.name = "DirectedServiceDependencies"
	link_root.add_to_group("dynamic_visuals")
	add_child(link_root)
	for id: String in ["PWR-001", "TEL-001", "HSP-001"]:
		var site := Site.new()
		site.entity_id = id
		add_child(site)
		site.build()
		sites.append(site)
	_build_links()
	WorldService.facilities_changed.connect(_refresh)
	WorldService.world_loaded.connect(_reset)
	SceneCoordinator.mode_changed.connect(_refresh)
	SceneCoordinator.selection_changed.connect(func(_id: String) -> void: _refresh())
	_refresh()

func _position(id: String) -> Vector3:
	var location: Dictionary = WorldService.get_entity(id).location
	return Vector3(location.x, 2.1, location.z)

func _build_links() -> void:
	var names := {"WTP-001": "AQUACORE WTP", "PWR-001": "EMBERGRID POWER", "TEL-001": "CEDAR TELECOM", "HSP-001": "HORIZON HOSPITAL"}
	for id: String in FacilityKernel.PROCESS_IDS:
		var badge: Label3D = Geometry.label(link_root, names[id], _position(id) + Vector3.UP * 9, Color("e4edea"), 27)
		badge.pixel_size = 0.07
		badge.no_depth_test = true
		badge.outline_size = 10
		map_labels[id] = badge
	for edge: Dictionary in WorldService.adapter.world.dependencies:
		if not edge.get("active", true): continue
		var from: Vector3 = _position(edge.from_facility_id)
		var to: Vector3 = _position(edge.to_facility_id)
		var direction: Vector3 = (to - from).normalized()
		from += direction * 5
		to -= direction * 7
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.no_depth_test = true
		material.albedo_color = Color("66dbc0")
		var pipe: MeshInstance3D = Geometry.cylinder(link_root, 0.22, from.distance_to(to), (from + to) / 2, Color("66dbc0"))
		pipe.quaternion = Quaternion(Vector3.UP, direction)
		pipe.material_override = material
		var cone := CylinderMesh.new()
		cone.top_radius = 0
		cone.bottom_radius = 1.0
		cone.height = 2.4
		var arrow: MeshInstance3D = Geometry.mesh(link_root, cone, to, Color("66dbc0"))
		arrow.quaternion = Quaternion(Vector3.UP, direction)
		arrow.material_override = material
		var caption: Label3D = Geometry.label(link_root, edge.service.to_upper(), (from + to) / 2 + Vector3.UP * 2.2, Color("d7ede5"), 22)
		caption.no_depth_test = true
		caption.pixel_size = 0.055
		caption.outline_size = 8
		links.append({"edge": edge.duplicate(true), "material": material, "label": caption})

func _reset() -> void:
	for child: Node in link_root.get_children():
		link_root.remove_child(child)
		child.queue_free()
	links.clear()
	map_labels.clear()
	_build_links()
	_refresh()

func _refresh() -> void:
	link_root.visible = SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD and SceneCoordinator.selected_entity_id in FacilityKernel.PROCESS_IDS
	for site: ProcessSite in sites: site.refresh()
	for id: String in map_labels:
		var values: Dictionary = WorldService.get_entity(id).process_state
		var label: Label3D = map_labels[id]
		label.text = label.text.split("\n")[0] + "\n%d%% / %s" % [values.service_capacity_pct, values.get("mode", values.get("availability", values.get("water_supply_state", "AVAILABLE"))).replace("_", " ")]
		label.modulate = Color("f2af70") if int(values.service_capacity_pct) < 100 else Color("b4eee0")
	for item: Dictionary in links:
		var edge: Dictionary = item.edge
		var key: String = "%s>%s:%s" % [edge.from_facility_id, edge.to_facility_id, edge.service]
		var mode: String = WorldService.adapter.facilities.state.dependency_states.get(key, {}).get("state", "AVAILABLE")
		item.material.albedo_color = Color("e78e71") if mode in ["OFFLINE", "UNAVAILABLE"] else (Color("e5b66d") if mode != "AVAILABLE" else Color("66dbc0"))
		item.label.text = "%s / %s" % [edge.service.to_upper(), mode]
		item.label.modulate = item.material.albedo_color
