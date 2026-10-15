@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Site = preload("res://scripts/world/regional_site.gd")
const Person = preload("res://scripts/world/regional_person.gd")

const SITES: Array[Dictionary] = [
	{"id":"ot-energy", "name":"Seabrook Renewable Energy Centre", "kind":19, "sector":"Energy", "at":Vector3(-528,0,-135), "size":Vector2(34,26)},
	{"id":"ot-water", "name":"District Municipal Water Control", "kind":1, "sector":"Water", "at":Vector3(-88,0,-192), "size":Vector2(28,26)},
	{"id":"ot-wastewater", "name":"Municipal Wastewater Works", "kind":1, "sector":"Wastewater", "at":Vector3(-87,0,-221), "size":Vector2(26,24)},
	{"id":"ot-telecom", "name":"Northgate Telecom Control", "kind":2, "sector":"Telecommunications", "at":Vector3(-92,0,-616), "size":Vector2(20,18)},
	{"id":"ot-manufacturing", "name":"Eastport Industrial Automation", "kind":3, "sector":"Manufacturing", "at":Vector3(506,0,-134), "size":Vector2(32,28)},
	{"id":"ot-food", "name":"Country Food Processing Cooperative", "kind":3, "sector":"Food processing", "at":Vector3(50,0,-330), "size":Vector2(30,28)},
	{"id":"ot-health", "name":"Meridian Medical Utility Campus", "kind":13, "sector":"Healthcare", "at":Vector3(337,0,-137), "size":Vector2(30,22)},
	{"id":"ot-pharma", "name":"Eastport Pharmaceutical Manufacturing", "kind":3, "sector":"Pharmaceuticals", "at":Vector3(512,0,-230), "size":Vector2(32,28)},
	{"id":"ot-oil", "name":"Seabrook Refinery and Tank Farm", "kind":12, "sector":"Oil and gas", "at":Vector3(-624,0,-168), "size":Vector2(34,30)},
	{"id":"ot-mining", "name":"Seabrook Mineral Processing", "kind":20, "sector":"Mining", "at":Vector3(-624,0,-229), "size":Vector2(28,28)},
	{"id":"ot-port", "name":"Eastport Freight Control Terminal", "kind":17, "sector":"Ports and logistics", "at":Vector3(510,0,-178), "size":Vector2(32,28)},
	{"id":"ot-rail", "name":"Northgate Rail Operations Centre", "kind":16, "sector":"Rail and transit", "at":Vector3(-92,0,-570), "size":Vector2(24,24)},
	{"id":"ot-aviation", "name":"Eastport Regional Airfield", "kind":18, "sector":"Aviation", "at":Vector3(615,0,-176), "size":Vector2(64,80)},
	{"id":"ot-agriculture", "name":"Pinehaven Agricultural Cooperative", "kind":15, "sector":"Agriculture", "at":Vector3(58,0,-286), "size":Vector2(50,34)},
	{"id":"ot-waste", "name":"Seabrook Recycling and Waste Centre", "kind":14, "sector":"Waste and recycling", "at":Vector3(-512,0,-190), "size":Vector2(30,28)},
	{"id":"ot-data", "name":"Northgate Data Centre Utilities", "kind":16, "sector":"Data centres", "at":Vector3(92,0,-558), "size":Vector2(24,24)},
	{"id":"ot-heating", "name":"Harbor District Heating Utility", "kind":12, "sector":"District heating", "at":Vector3(-235,0,-142), "size":Vector2(30,26)},
	{"id":"ot-buildings", "name":"Government Building Automation Centre", "kind":16, "sector":"Building automation", "at":Vector3(-18,0,-178), "size":Vector2(24,22)},
	{"id":"ot-roads", "name":"Regional Road and Traffic Control", "kind":16, "sector":"Road transport", "at":Vector3(92,0,-605), "size":Vector2(24,22)},
]

func _ready() -> void:
	# Industrial hinterlands extend the two new coastal cities northward.
	for x: float in [-568.0, 568.0]:
		Geometry.box(self, Vector3(224, 0.6, 140), Vector3(x, -0.3, -182), Color("87988c"), true)
		Geometry.box(self, Vector3(8, 0.06, 138), Vector3(x, 0.05, -182), Color("4f636a"))
		Geometry.box(self, Vector3(180, 0.06, 7), Vector3(x, 0.05, -119), Color("4f636a"))
	var index := 0
	for data: Dictionary in SITES:
		var site := Node3D.new()
		site.set_script(Site)
		site.set("entity_id", data.id)
		site.set("site_name", data.name)
		site.set("site_kind", data.kind)
		site.set("ot_sector", data.sector)
		site.set("footprint", data.size)
		site.set("description", "Fictional " + data.sector.to_lower() + " infrastructure with local control equipment, field cabinets and a sector-specific exterior. Synthetic OT / ICS inspection site.")
		site.position = data.at
		add_child(site)
		if not Engine.is_editor_hint():
			_operator(site, index)
		index += 1

func _operator(site: Node3D, index: int) -> void:
	var actor := CharacterBody3D.new()
	actor.set_script(Person)
	actor.set("entity_id", "ot-operator-%02d" % index)
	actor.set("person_name", "Operator %02d" % (index + 1))
	actor.set("role", site.get("ot_sector") + " technician")
	actor.set("activity_kind", 2)
	actor.set("uniform", Color("8da89b"))
	var footprint: Vector2 = site.get("footprint")
	var start: Vector3 = site.position + Vector3(-4, 0.2, footprint.y / 2 + 5)
	actor.position = start
	actor.set("route", PackedVector3Array([start, start + Vector3(8, 0, 0), start + Vector3(8, 0, 3), start + Vector3(0, 0, 3)]))
	add_child(actor)
