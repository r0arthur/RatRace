extends Node3D

const Model = preload("res://scripts/regions/regional_model.gd")
const Marker = preload("res://scripts/regions/region_marker.gd")
const Geometry = preload("res://scripts/world/prototype_geometry.gd")
var markers: Dictionary = {}
var routes: Node3D
var _signature := ""

func _ready() -> void:
	add_to_group("dynamic_visuals")
	for config: Dictionary in Model.config().regions:
		var marker := Marker.new()
		add_child(marker)
		marker.build(config)
		markers[config.id] = marker
	routes = Node3D.new()
	add_child(routes)
	WorldService.regions_changed.connect(refresh)
	WorldService.facilities_changed.connect(refresh)
	WorldService.world_loaded.connect(refresh)
	SceneCoordinator.mode_changed.connect(refresh)
	refresh()

func refresh() -> void:
	visible = SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD
	for row: Dictionary in WorldService.adapter.regions.summaries(): markers[row.id].refresh(row)
	var selected: Array = []
	for run: Dictionary in WorldService.adapter.regions.state.runs.values():
		if run.support_status in ["ASSIGNED", "DELIVERED"]: selected.append({"run_id": run.id, "region_id": run.region_id, "country_id": run.country_id, "status": run.support_status})
	var signature: String = BuilderFixture.signature(selected)
	if signature == _signature: return
	_signature = signature
	for child: Node in routes.get_children():
		routes.remove_child(child)
		child.queue_free()
	for row: Dictionary in selected:
		var region: Dictionary = Model.region(row.region_id)
		var country: Dictionary = Model.country(row.country_id)
		var a := Vector3(country.center[0], 7, country.center[2])
		var b := Vector3(region.center[0], 7, region.center[2])
		if a.distance_squared_to(b) < 1: a += Vector3(-40, 0, 30)
		var line: MeshInstance3D = Geometry.cylinder(routes, 0.12, a.distance_to(b), (a + b) / 2, Color("e5b66d"))
		line.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
		var cone := CylinderMesh.new()
		cone.top_radius = 0
		cone.bottom_radius = 0.8
		cone.height = 2
		var arrow: MeshInstance3D = Geometry.mesh(routes, cone, b - (b - a).normalized() * 4, Color("e5b66d"))
		arrow.quaternion = line.quaternion
		var label: Label3D = Geometry.label(routes, "SUPPORT / " + row.status, (a + b) / 2 + Vector3.UP, Color("e5b66d"), 18)
		label.pixel_size = 0.07
		label.visibility_range_end = 2200
