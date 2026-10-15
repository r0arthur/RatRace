extends Node3D

const Person = preload("res://scripts/world/regional_person.gd")
var _assigned: Dictionary = {}
var _visitor_counts: Dictionary = {}

func _ready() -> void:
	call_deferred("_configure")

func _configure() -> void:
	var rooms: Array[Node] = []
	for room: Node in get_tree().get_nodes_in_group("walkable_interiors"):
		if not room.is_in_group("company_rooms"): rooms.append(room)
	var core_indices: Dictionary = {"r-daniel": 0, "r-sarah": 1, "r-ama": 2, "r-michael": 3, "r-maya": 0, "r-owen": 1, "r-abena": 0, "r-jamal": 1}
	for actor: ResidentView in get_tree().get_nodes_in_group("residents"):
		var person: Dictionary = WorldService.get_entity(actor.entity_id)
		for room: WalkableInterior in rooms:
			if room.owner_entity_id == person.get("work_facility_id", ""):
				actor.assign_interior(room, core_indices.get(actor.entity_id, 0))
				_assigned[room.entity_id] = true
	# Existing shoppers and community crews keep their identities and gain
	# workplace visits. Other patrols, outdoor vendors and plant crews continue.
	for actor: Node3D in get_tree().get_nodes_in_group("regional_personnel"):
		var chosen: WalkableInterior
		var distance := 32.0
		for room: WalkableInterior in rooms:
			if room.owner_entity_id.begins_with("WTP") or room.owner_entity_id.begins_with("AIC") or room.owner_entity_id.begins_with("CIV"): continue
			var role: String = actor.role.to_lower()
			var matching := (role.contains("shopper") and room.layout == "Mall") or ((role.contains("police") or role.contains("fire") or role.contains("security") or role.contains("staff") or role.contains("operator") or role.contains("engineer")) and room.layout == "Office") or (role.contains("commuter") and room.owner_entity_id.is_empty())
			var current := actor.global_position.distance_to(room.outside())
			if matching and current < distance:
				chosen = room
				distance = current
		if chosen != null:
			var visitor := chosen.layout == "Mall"
			var station := int(posmod(actor.entity_id.hash(), 4))
			if visitor:
				station = [0, 2, 4, 6, 8][int(_visitor_counts.get(chosen.entity_id, 0)) % 5]
				_visitor_counts[chosen.entity_id] = int(_visitor_counts.get(chosen.entity_id, 0)) + 1
			actor.assign_interior(chosen, station, visitor)
			_assigned[chosen.entity_id] = true
	for room: WalkableInterior in rooms:
		if not _assigned.has(room.entity_id) and room.layout != "Mall":
			_add_person(room, 0, "Resident" if room.layout == "Home" else "Office staff")
		if room.layout == "Mall":
			_add_person(room, 1, "Shop assistant")
			_add_person(room, 3, "Shop assistant")
			if not _assigned.has(room.entity_id):
				_add_person(room, 0, "Shopper", true)
				_add_person(room, 4, "Shopper", true)
				_add_person(room, 8, "Cafe customer", true)
	print("INTERIOR_INVENTORY ", rooms.size(), " walkable rooms, ", get_tree().get_nodes_in_group("regional_personnel").size(), " regional people")

func _add_person(room: WalkableInterior, index: int, job: String, visitor: bool = false) -> void:
	var actor := CharacterBody3D.new()
	actor.set_script(Person)
	actor.entity_id = room.entity_id + "-staff-%d" % index
	actor.person_name = ("Visitor" if visitor else "Staff") + " / " + room.room_name
	actor.role = job
	actor.activity_kind = 1 if visitor else 2
	actor.position = room.outside()
	add_child(actor)
	actor.assign_interior(room, index, visitor)
