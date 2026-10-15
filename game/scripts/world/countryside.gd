@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Site = preload("res://scripts/world/regional_site.gd")
const Person = preload("res://scripts/world/regional_person.gd")

func _ready() -> void:
	Geometry.box(self, Vector3(224, 0.6, 320), Vector3(0, -0.3, -272), Color("7b9275"), true)
	for x: float in [-284.0, 284.0]:
		Geometry.box(self, Vector3(224, 0.6, 140), Vector3(x, -0.3, -182), Color("8a9b81"), true)
		_road(Vector3(x, 0, -179), Vector3(8, 0.06, 134))
	_road(Vector3(0, 0, -267), Vector3(8, 0.06, 310))
	_road(Vector3(-32, 0, -320), Vector3(70, 0.06, 6))
	_road(Vector3(29, 0, -372), Vector3(64, 0.06, 6))
	_road(Vector3(-284, 0, -176), Vector3(175, 0.06, 7))
	_road(Vector3(284, 0, -123), Vector3(175, 0.06, 7))
	var ministry := _site("site-government", "Regional Government House", 4, Vector3(-36, 0, -151), Vector2(26, 22), "Regional public administration: civil records, public services and transport planning. Conventional systems; no core AI model.")
	var security := _site("site-security", "District Security Headquarters", 6, Vector3(36, 0, -151), Vector2(20, 18), "Security services headquarters and personnel patrol base. Local simulated staff protect the public district.")
	security.set("community", "RatRace")
	var factory := _site("site-foundry", "Harbor Manufacturing Works", 3, Vector3(-338, 0, -154), Vector2(32, 28), "Manufacturing company with an exterior production hall, loading bays and simulated industrial control systems.")
	var grid := _site("site-grid", "Coastal Grid Control", 0, Vector3(-236, 0, -204), Vector2(28, 24), "Simulated ICS power infrastructure: transformers, control house and an industrial network boundary. Exterior inspection only.")
	var water := _site("site-water", "River District Waterworks", 1, Vector3(-335, 0, -218), Vector2(28, 24), "Simulated ICS water infrastructure serving the port district. Tanks and a local control house use fictional process data.")
	var assembly := _site("site-assembly", "Meridian Assembly Company", 3, Vector3(234, 0, -154), Vector2(32, 28), "Manufacturing and assembly company with warehouses, loading bays and local staff. Industrial operations are represented abstractly.")
	var military := _site("site-military", "Coastal Defense Garrison", 5, Vector3(337, 0, -190), Vector2(50, 44), "Fictional military infrastructure: administrative barracks, perimeter towers, gatehouse and security personnel.")
	var telecom := _site("site-telecom", "Regional Communications Station", 2, Vector3(246, 0, -225), Vector2(20, 18), "Communications and simulated ICS network infrastructure linking regional services. No connection to operational equipment.")
	_site("site-port-authority", "Harbor Port Authority", 4, Vector3(-274, 0, -231), Vector2(25, 22), "Government institution responsible for the fictional ports and ferry services.")
	var town := _site("place-pinehaven", "Pinehaven", 7, Vector3(0, 0, -222), Vector2(76, 52), "Country town with homes, a market, public roads and local residents. Connected to RatRace by the northern road.")
	var village := _site("place-riverbend", "Riverbend Village", 8, Vector3(-64, 0, -320), Vector2(50, 40), "Small riverside village with detached homes and a lane into the country road.")
	var hillside := _site("place-hillstead", "Hillstead Village", 8, Vector3(57, 0, -372), Vector2(50, 40), "Quiet inland village beside the pine forest, connected by a local country lane.")
	_forest("North Pine Forest", Vector3(-64, 0, -270), Vector2(70, 60), 72)
	_forest("Hillstead Woods", Vector3(62, 0, -409), Vector2(70, 39), 56)
	if not Engine.is_editor_hint():
		_staff(ministry, "Clerk Nia", "Government staff", Color("778799"))
		_staff(security, "Officer Esi", "Security officer", Color("315e7b"))
		_staff(security, "Officer Kojo", "Security patrol", Color("315e7b"), 10)
		_staff(factory, "Technician Imani", "Manufacturing technician", Color("c39058"))
		_staff(grid, "Engineer Leon", "ICS engineer", Color("84a4a3"))
		_staff(water, "Operator Mari", "Waterworks operator", Color("759caf"))
		_staff(assembly, "Technician Ade", "Manufacturing staff", Color("c39058"))
		_staff(military, "Sentry Kai", "Military security", Color("667c5f"))
		_staff(military, "Sentry Noor", "Military security", Color("667c5f"), 11)
		_staff(telecom, "Engineer Amahle", "Communications staff", Color("86a3ab"))
		_staff(town, "Ari", "Town resident", Color("a77d68"))
		_staff(village, "Jules", "Village resident", Color("8f9e69"))
		_staff(hillside, "Sana", "Village resident", Color("9f8aa6"))

func _road(at: Vector3, size: Vector3) -> void:
	Geometry.box(self, size, at + Vector3(0, 0.04, 0), Color("4c5c5e"))
	var marks: Array[Transform3D] = []
	if size.x < size.z:
		for z: int in range(int(at.z - size.z / 2) + 3, int(at.z + size.z / 2), 7):
			marks.append(Transform3D(Basis.IDENTITY, Vector3(at.x, 0.085, z)))
		Geometry.boxes(self, Vector3(0.1, 0.02, 3), marks, Color("d6cfa7"))

func _site(id: String, title: String, kind: int, at: Vector3, footprint: Vector2, description: String) -> Node3D:
	var view := Node3D.new()
	view.set_script(Site)
	view.set("entity_id", id)
	view.set("site_name", title)
	view.set("site_kind", kind)
	view.set("footprint", footprint)
	view.set("description", description)
	view.position = at
	add_child(view)
	return view

func _staff(site: Node3D, person_name: String, job: String, uniform: Color, offset: float = 0.0) -> void:
	var staff := CharacterBody3D.new()
	staff.set_script(Person)
	staff.set("entity_id", "person-" + person_name.to_lower().replace(" ", "-"))
	staff.set("person_name", person_name)
	staff.set("role", job)
	staff.set("uniform", uniform)
	var site_size: Vector2 = site.get("footprint")
	var at: Vector3 = site.position + Vector3(-6 + offset, 0.2, site_size.y / 2 + 6)
	staff.position = at
	staff.set("route", PackedVector3Array([at, at + Vector3(10, 0, 0), at + Vector3(10, 0, 3), at + Vector3(0, 0, 3)]))
	add_child(staff)

func _forest(title: String, at: Vector3, extent: Vector2, tree_count: int) -> void:
	var forest := Node3D.new()
	forest.name = title.replace(" ", "")
	forest.position = at
	forest.add_to_group("forests")
	add_child(forest)
	var rng := RandomNumberGenerator.new()
	rng.seed = 731 + tree_count
	var trunks: Array[Transform3D] = []
	var leaves: Array[Transform3D] = []
	var tops: Array[Transform3D] = []
	var trunk_bounds := CylinderShape3D.new()
	trunk_bounds.radius = 0.25
	trunk_bounds.height = 2.8
	for index: int in range(tree_count):
		var position_2d := Vector2(rng.randf_range(-extent.x / 2, extent.x / 2), rng.randf_range(-extent.y / 2, extent.y / 2))
		var tree_at := Vector3(position_2d.x, 0, position_2d.y)
		var size: float = rng.randf_range(0.85, 1.2)
		trunks.append(Transform3D(Basis.IDENTITY, tree_at + Vector3(0, 1.4, 0)))
		leaves.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), tree_at + Vector3(0, 3.9, 0)))
		tops.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), tree_at + Vector3(0, 5.5, 0)))
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = tree_at + Vector3(0, 1.4, 0)
		var collider := CollisionShape3D.new()
		collider.shape = trunk_bounds
		body.add_child(collider)
		forest.add_child(body)
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.18
	trunk_mesh.bottom_radius = 0.22
	trunk_mesh.height = 2.8
	trunk_mesh.radial_segments = 6
	var leaf_mesh := CylinderMesh.new()
	leaf_mesh.top_radius = 0
	leaf_mesh.bottom_radius = 1.9
	leaf_mesh.height = 4.5
	leaf_mesh.radial_segments = 7
	var top_mesh := CylinderMesh.new()
	top_mesh.top_radius = 0
	top_mesh.bottom_radius = 1.5
	top_mesh.height = 3.8
	top_mesh.radial_segments = 7
	Geometry.instances(forest, trunk_mesh, trunks, Color("79634c"), 0)
	Geometry.instances(forest, leaf_mesh, leaves, Color("486f56"), 0)
	Geometry.instances(forest, top_mesh, tops, Color("608469"), 0)
	var label: Label3D = Geometry.label(forest, title.to_upper(), Vector3(0, 16, 0), Color("d5e3b9"), 42)
	label.visibility_range_begin = 220.0
	label.no_depth_test = true
