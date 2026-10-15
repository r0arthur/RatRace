@tool
extends Node3D

const Layout = preload("res://scripts/world/city_layout.gd")
const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Site = preload("res://scripts/world/regional_site.gd")
const Person = preload("res://scripts/world/regional_person.gd")
const Vehicle = preload("res://scripts/world/transit_vehicle.gd")
var _staff_index := 0

func _ready() -> void:
	for index: int in range(Layout.CITY_CENTERS.size()):
		var center: Vector3 = Layout.CITY_CENTERS[index]
		var city_name: String = Layout.CITY_NAMES[index]
		_police(city_name, center + Vector3(-62, 0, 94))
		if index == 1:
			_pair(city_name, Vector3(36, 0, -151), Vector3(-66, 0, -151), false)
		else:
			_pair(city_name, center + Vector3(-22, 0, 86), center + Vector3(22, 0, 86))
		if index >= 3:
			_site("mall-" + city_name.to_lower(), city_name + " Shopping Centre", 9, center + Vector3(22, 0, 54), city_name)
	_pair("Pinehaven", Vector3(-58, 0, -202), Vector3(58, 0, -202))
	_pair("Riverbend Village", Vector3(-92, 0, -347), Vector3(-40, 0, -347))
	_pair("Hillstead Village", Vector3(30, 0, -348), Vector3(86, 0, -348))
	_police("Pinehaven", Vector3(68, 0, -242))
	_police("Riverbend Village", Vector3(-92, 0, -375))
	_police("Hillstead Village", Vector3(100, 0, -375))

func _police(community: String, at: Vector3) -> void:
	var view: Node3D = _site("police-" + community.to_lower().replace(" ", "-"), community + " Police Office", 21, at, community)
	if not Engine.is_editor_hint():
		_staff(view, "Police officer", 0, Color("375f7e"))
		_staff(view, "Police community patrol", 0, Color("375f7e"), 5)

func add_community(community: String, security_at: Vector3, fire_at: Vector3, police_at: Vector3) -> void:
	_pair(community, security_at, fire_at)
	_police(community, police_at)

func _pair(community: String, security_at: Vector3, fire_at: Vector3, add_security: bool = true) -> void:
	var id: String = community.to_lower().replace(" ", "-")
	if add_security:
		var security: Node3D = _site("security-" + id, community + " Security Office", 6, security_at, community)
		if not Engine.is_editor_hint():
			_staff(security, "Security officer", 0, Color("345f7c"))
	var fire: Node3D = _site("fire-" + id, community + " Fire Station", 11, fire_at, community)
	if Engine.is_editor_hint():
		return
	_staff(fire, "Firefighter", 2, Color("b39c59"))
	_staff(fire, "Fire service crew", 4, Color("ae815b"), 5)
	var actor := Node3D.new()
	actor.set_script(Vehicle)
	actor.set("vehicle_kind", 4)
	actor.set("speed", 8)
	actor.set("route_name", community + " / FIRE SERVICE")
	var start: Vector3 = fire_at + Vector3(0, 0.15, 10)
	var turn: float = 18.0 if community == "Riverbend Village" else -18.0
	# A short repeatable service route stays within each community's land.
	actor.set("route", PackedVector3Array([start, start + Vector3(0, 0, 6), start + Vector3(turn, 0, 6), start + Vector3(turn, 0, 16), start + Vector3(0, 0, 16), start + Vector3(0, 0, 6)]))
	add_child(actor)
	if community not in Layout.CITY_NAMES or community == "RatRace":
		Geometry.box(self, Vector3(30, 0.045, 6), fire_at + Vector3(-8, 0.08, 21), Color("68726b"))

func _site(id: String, title: String, kind: int, at: Vector3, community: String) -> Node3D:
	var site := Node3D.new()
	site.set_script(Site)
	site.set("entity_id", id)
	site.set("site_name", title)
	site.set("site_kind", kind)
	site.set("community", community)
	site.set("footprint", Vector2(26, 20) if kind == 11 else Vector2(20, 16))
	site.set("description", "Fire service station serving " + community + ", with crew, engine bays and a local fire engine route." if kind == 11 else ("Shopping centre serving " + community + "." if kind == 9 else "Security office serving " + community + ", with uniformed personnel and local patrols."))
	if kind == 21:
		site.set("description", "Police office serving " + community + ", with officers, community patrols and a public front desk.")
	site.position = at
	add_child(site)
	return site

func _staff(site: Node3D, role: String, activity: int, uniform: Color, offset: float = 0) -> void:
	var actor := CharacterBody3D.new()
	actor.set_script(Person)
	actor.set("entity_id", "service-person-%02d" % _staff_index)
	actor.set("person_name", "Crew %02d" % (_staff_index + 1))
	actor.set("role", role)
	actor.set("activity_kind", activity)
	actor.set("uniform", uniform)
	var start: Vector3 = site.position + Vector3(-5 + offset, 0.2, 13)
	actor.position = start
	actor.set("route", PackedVector3Array([start, start + Vector3(8, 0, 0), start + Vector3(8, 0, 2), start + Vector3(0, 0, 2)]))
	add_child(actor)
	_staff_index += 1
