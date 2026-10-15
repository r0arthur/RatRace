@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Stadium = preload("res://scenes/world/StadiumSite.tscn")
const Construction = preload("res://scenes/world/ConstructionSite.tscn")
const Machine = preload("res://scripts/world/construction_machine.gd")
const Person = preload("res://scripts/world/regional_person.gd")

func _ready() -> void:
	for x: float in [-284.0, 284.0]:
		Geometry.box(self, Vector3(224, 0.6, 200), Vector3(x, -0.3, -350), Color("84977e"), true)
	_road(Vector3(-284, 0, -253), Vector3(8, 0.04, 30))
	_road(Vector3(-240, 0, -260), Vector3(96, 0.04, 7))
	_road(Vector3(-196, 0, -325), Vector3(7, 0.04, 138))
	_road(Vector3(-240, 0, -272), Vector3(96, 0.04, 7))
	_road(Vector3(-284, 0, -278), Vector3(8, 0.04, 16))
	_road(Vector3(284, 0, -345), Vector3(8, 0.04, 190))
	_road(Vector3(300, 0, -268), Vector3(112, 0.04, 7))
	_road(Vector3(356, 0, -305), Vector3(7, 0.04, 82))
	_road(Vector3(320, 0, -346), Vector3(80, 0.04, 7))
	var arena: Node3D = _site(Stadium, "stadium-harbor", "Harbor Arena", "Sports / Stadium", "OPEN / PRACTICE", "Harbor Reach", Vector3(-284, 0, -334), Vector2(134, 114), "Football stadium with terraced seating, a marked pitch, goals, concourse, scoreboard and floodlight towers. Athletes and visitors follow local practice routes; there is no competitive match simulation.")
	var tower_a: Node3D = _tower("build-district-tower", "RatRace Tower Project", "RatRace", Vector3(-48, 0, -405), 11)
	var tower_b: Node3D = _tower("build-meridian-tower", "Meridian Bay Tower Project", "Meridian Bay", Vector3(334, 0, -292), 16)
	var village: Node3D = Construction.instantiate()
	village.set("development_kind", 1)
	_configure(village, "build-brookfield", "Brookfield Community Project", "Community development", "UNDER CONSTRUCTION", "Brookfield", Vector3(284, 0, -390), Vector2(144, 78), "A community being built: eight homes at foundation, frame and wall stages, new roads, utility trenches, material supplies and construction machines. Workers carry supplies and perform scripted building activities. Housing stages stay fixed in this demonstration.")
	add_child(village)
	_machine(village, "crane", 0, Vector3(-60, 0, -18), PackedVector3Array(), 24)
	_machine(village, "excavator-west", 1, Vector3(-64, 0.15, 9))
	_machine(village, "excavator-east", 1, Vector3(64, 0.15, -9), PackedVector3Array(), 58, PI)
	var truck_start := Vector3(1.8, 0.15, 28)
	_machine(village, "delivery", 2, truck_start, PackedVector3Array([truck_start, Vector3(1.8, 0.15, -28)]))
	var dozer_start := Vector3(-45, 0.15, -2)
	_machine(village, "grading", 3, dozer_start, PackedVector3Array([dozer_start, Vector3(45, 0.15, -2)]), 58, PI / 2)
	var services: Node = get_parent().get_node("CommunityServices")
	services.call("add_community", "Brookfield", Vector3(210, 0, -282), Vector3(244, 0, -282), Vector3(356, 0, -332))
	if not Engine.is_editor_hint():
		_tower_workers(tower_a)
		_tower_workers(tower_b)
		for index: int in range(10):
			var at := Vector3(-6 if index % 2 == 0 else 6, 0.2, -26 + index * 5)
			_worker(village, "builder-%02d" % index, "Builder %02d" % (index + 1), "Community construction", at, Vector3(0, 0, 4), true)
		_stadium_people(arena)

func _tower(id: String, title: String, community: String, at: Vector3, floors: int) -> Node3D:
	var site: Node3D = Construction.instantiate()
	site.set("frame_floors", floors)
	_configure(site, id, title, "Tower construction", "UNDER CONSTRUCTION", community, at, Vector2(36, 36), "Tower being built with an unfinished concrete frame, partially installed facade, scaffolding and crews working at ground and scaffold levels. A crane lifts materials, an excavator works beside the foundation and a truck delivers supplies. Construction stages stay fixed during the demonstration.")
	add_child(site)
	_machine(site, "crane", 0, Vector3(-14, 0, -10), PackedVector3Array(), floors * 3 + 20)
	_machine(site, "excavator", 1, Vector3(-13, 0.15, 3))
	var start := Vector3(-6, 0.15, 14)
	_machine(site, "delivery", 2, start, PackedVector3Array([start, Vector3(6, 0.15, 14)]), 58, PI / 2)
	return site

func _site(scene: PackedScene, id: String, title: String, category: String, status: String, community: String, at: Vector3, size: Vector2, description: String) -> Node3D:
	var site: Node3D = scene.instantiate()
	_configure(site, id, title, category, status, community, at, size, description)
	add_child(site)
	return site

func _configure(site: Node3D, id: String, title: String, category: String, status: String, community: String, at: Vector3, size: Vector2, description: String) -> void:
	site.set("entity_id", id)
	site.set("site_name", title)
	site.set("category", category)
	site.set("status", status)
	site.set("community", community)
	site.set("footprint", size)
	site.set("description", description)
	site.position = at

func _machine(site: Node3D, suffix: String, kind: int, at: Vector3, path: PackedVector3Array = PackedVector3Array(), height: float = 58, yaw: float = 0) -> void:
	var machine := Node3D.new()
	machine.set_script(Machine)
	machine.set("entity_id", "machine-" + site.get("entity_id") + "-" + suffix)
	machine.set("machine_name", ["Tower crane", "Excavator", "Material delivery truck", "Bulldozer"][kind])
	machine.set("site_id", site.get("entity_id"))
	machine.set("machine_kind", kind)
	machine.set("mast_height", height)
	machine.set("route", path)
	machine.position = at
	machine.rotation.y = yaw
	site.add_child(machine)

func _tower_workers(site: Node3D) -> void:
	for index: int in range(4):
		_worker(site, "ground-%d" % index, "Builder %d" % (index + 1), "Tower construction", Vector3(-5 + index * 3, 0.2, 16), Vector3(0, 0, -2), true)
	for index: int in range(2):
		_worker(site, "scaffold-%d" % index, "Scaffold crew %d" % (index + 1), "Installing facade", Vector3(12.3, 6.3 + index * 6, -5), Vector3(0, 0, 8), true)

func _stadium_people(site: Node3D) -> void:
	for index: int in range(6):
		var start := Vector3(-25 + index * 10, 0.2, -8 if index % 2 == 0 else 8)
		_worker(site, "athlete-%d" % index, "Athlete %d" % (index + 1), "Football practice", start, Vector3(8, 0, 4), false, Color("589ab2") if index % 2 == 0 else Color("c99c68"), 0)
	for index: int in range(4):
		_worker(site, "visitor-%d" % index, "Visitor %d" % (index + 1), "Stadium visitor", Vector3(-5 + index * 3, 0.2, 50), Vector3(0, 0, -10), false, Color("849da0"), 4)

func _worker(site: Node3D, suffix: String, title: String, job: String, local_at: Vector3, direction: Vector3, construction: bool, uniform: Color = Color("cfaa60"), activity: int = 2) -> void:
	var actor := CharacterBody3D.new()
	actor.set_script(Person)
	actor.set("entity_id", site.get("entity_id") + "-" + suffix)
	actor.set("person_name", title)
	actor.set("role", job)
	actor.set("uniform", uniform)
	actor.set("activity_kind", activity)
	var start: Vector3 = site.position + local_at
	actor.position = start
	actor.set("route", PackedVector3Array([start, start + direction]))
	if construction:
		actor.add_to_group("construction_workers")
		if local_at.y > 2:
			actor.add_to_group("scaffold_workers")
	else:
		actor.add_to_group("stadium_people")
	add_child(actor)

func _road(at: Vector3, size: Vector3) -> void:
	Geometry.box(self, size, at + Vector3.UP * 0.05, Color("536569"))
