extends Node3D

const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const Facility = preload("res://scripts/builder/builder_facility.gd")
const Resident = preload("res://scenes/npcs/ResidentView.tscn")
const Geometry = preload("res://scripts/world/prototype_geometry.gd")
var views: Dictionary = {}
var plot_labels: Dictionary = {}

func _ready() -> void:
	# Runtime-created geometry must disappear with its owner; exclude it from static batches.
	add_to_group("dynamic_visuals")
	WorldService.builder_changed.connect(sync)
	WorldService.world_loaded.connect(sync)
	for plot: Dictionary in Fixture.catalog().plots:
		plot_labels[plot.id] = Geometry.label(self, "BUILDER PLOT\n" + plot.name, Vector3(plot.x, 0.4, plot.z), Color("d8c891"), 14)
		plot_labels[plot.id].visibility_range_end = 55
	sync()

func sync() -> void:
	var entries: Dictionary = WorldService.adapter.builder.state.entries
	for key: String in views.keys():
		if entries.has(key): continue
		var old: Node3D = views[key]
		remove_child(old)
		old.queue_free()
		views.erase(key)
	for label: Label3D in plot_labels.values(): label.visible = true
	for key: String in entries:
		var entry: Dictionary = entries[key]
		plot_labels[entry.plot_id].visible = false
		if views.has(key): continue
		var group := Node3D.new()
		group.name = key
		add_child(group)
		views[key] = group
		var facility := Facility.new()
		facility.entity_id = "builder-" + key
		group.add_child(facility)
		var record: Dictionary = WorldService.get_entity(facility.entity_id)
		for index: int in record.resident_ids.size():
			var actor: ResidentView = Resident.instantiate()
			actor.entity_id = record.resident_ids[index]
			var start: Vector3 = facility.global_position + Vector3(-3 + index * 2, 0.2, 7)
			actor.position = start
			actor.route = PackedVector3Array([start, start + Vector3(0, 0, 2)])
			actor.break_point = start + Vector3(0, 0, 4)
			actor.off_duty_point = start + Vector3(2, 0, 5)
			actor.commute_route = PackedVector3Array([actor.off_duty_point, start])
			group.add_child(actor)
			actor.assign_interior(facility.interior, index)
		for dependency: Dictionary in record.dependencies:
			var provider: Dictionary = WorldService.get_entity(dependency.provider_facility_id)
			var from := Vector3(provider.location.x, 0.24, provider.location.z)
			var to: Vector3 = facility.global_position + Vector3(0, 0.24, 0)
			var route := Node3D.new()
			route.add_to_group("builder_dependency_links")
			group.add_child(route)
			for segment: int in range(1, 10):
				Geometry.box(route, Vector3(0.6, 0.05, 0.6), from.lerp(to, float(segment) / 10), Color("d8c891"))
			var label: Label3D = Geometry.label(route, dependency.service + " / CONFIGURED", (from + to) / 2 + Vector3(0, 1, 0), Color("d8c891"), 14)
			label.visibility_range_end = 160
			SceneCoordinator.mode_changed.connect(func() -> void: route.visible = SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD)
			route.visible = SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD
