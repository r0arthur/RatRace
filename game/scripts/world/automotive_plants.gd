@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Plant = preload("res://scripts/world/automotive_plant.gd")
const Person = preload("res://scripts/world/regional_person.gd")

func _ready() -> void:
	for side: float in [-1.0, 1.0]:
		var center_x: float = side * 568
		Geometry.box(self, Vector3(224, 0.6, 100), Vector3(center_x, -0.3, -300), Color("87988c"), true)
		Geometry.box(self, Vector3(8, 0.06, 100), Vector3(center_x, 0.05, -300), Color("4f636a"))
		Geometry.box(self, Vector3(48, 0.06, 7), Vector3(center_x + side * 24, 0.05, -270), Color("4f636a"))
		var plant := Node3D.new()
		plant.set_script(Plant)
		plant.set("entity_id", "plant-seabrook-auto" if side < 0 else "plant-eastport-auto")
		plant.set("site_name", "Seabrook Motor Works" if side < 0 else "Eastport Electric Vehicle Plant")
		plant.set("site_kind", 3)
		plant.set("ot_sector", "Automotive manufacturing")
		plant.set("community", "Seabrook" if side < 0 else "Eastport")
		plant.set("footprint", Vector2(46, 40))
		plant.set("description", "Fictional car manufacturing plant with walkable assembly bays, robot arms, inspection equipment and circulating car bodies on two conveyors. Production is a scripted visual demonstration; it does not control industrial equipment or alter the world economy.")
		plant.position = Vector3(center_x + side * 44, 0, -296)
		add_child(plant)
		if not Engine.is_editor_hint():
			_workers(plant)

func _workers(plant: Node3D) -> void:
	for index: int in range(4):
		var worker := CharacterBody3D.new()
		worker.set_script(Person)
		worker.set("entity_id", plant.entity_id + "-worker-%d" % index)
		worker.set("person_name", plant.community + " Assembly Technician %d" % (index + 1))
		worker.set("role", "Vehicle manufacturing technician")
		worker.set("activity_kind", 2)
		worker.set("uniform", Color("cfad70"))
		var start: Vector3 = plant.position + Vector3(-3 if index % 2 == 0 else 3, 0.2, -10 + index * 7)
		worker.position = start
		worker.set("route", PackedVector3Array([start, start + Vector3(0, 0, 5)]))
		add_child(worker)
