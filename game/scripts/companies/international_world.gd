extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Geography = preload("res://scripts/companies/international_layout.gd")
const Building = preload("res://scripts/companies/company_building.gd")
const Tower = preload("res://scripts/world/city_building.gd")
const Site = preload("res://scripts/world/regional_site.gd")

func _ready() -> void:
	for country: Dictionary in Geography.configuration().countries:
		_build_country(country)
	for city: Dictionary in Geography.configuration().cities:
		_build_city(city)
	for company: Dictionary in Geography.configuration().companies:
		var view := Building.new()
		view.entity_id = company.id
		view.record = company
		view.position = Geography.vector(company.location)
		add_child(view)
	print("COMPANY_WORLD 8 independent campuses in 6 cities / 3 new country islands")

func _build_country(country: Dictionary) -> void:
	var center := Geography.vector(country.center)
	if country.size[0] > 0:
		Geometry.box(self, Vector3(country.size[0], 1, country.size[1]), center - Vector3.UP * 0.5, Color("879c87"), true)
		var country_label := Geometry.label(self, country.name.to_upper(), center + Vector3(0, 9, -float(country.size[1]) / 2 + 35), Color("c8e3d6"), 65)
		country_label.visibility_range_begin = 1800
		country_label.no_depth_test = true
		country_label.pixel_size = 1.3
		var offset := Vector3(220, 0, 180) if country.id == "country-us" else (Vector3(200, 0, 100) if country.id == "country-china" else Vector3(100, 0, 80))
		var village := Node3D.new()
		village.set_script(Site)
		village.entity_id = country.id + "-community"
		village.site_name = country.name + " Community"
		village.site_kind = 8
		village.community = village.site_name
		village.position = center + offset
		add_child(village)
		get_parent().get_node("CommunityServices").add_community(village.site_name, village.position + Vector3(0, 0, 50), village.position + Vector3(36, 0, 50), village.position + Vector3(-36, 0, 50))
		Geometry.box(self, Vector3(country.size[0] - 50, 0.05, 9), center + Vector3(0, 0.07, 30 if country.id == "country-france" else 65), Color("526670"))
		Geometry.box(self, Vector3(9, 0.05, country.size[1] - 45), center + Vector3(-100, 0.07, 0), Color("526670"))
	var dock := Geography.vector(country.dock)
	Geometry.box(self, Vector3(10, 0.4, 40), dock + Vector3(0, -0.2, -15), Color("bdbaa0"), true)
	for side: float in [-1.0, 1.0]:
		Geometry.box(self, Vector3(0.12, 1, 32), dock + Vector3(side * 4.4, 0.5, -15), Color("71979c"))
	Geometry.label(self, country.name + "\nINTERNATIONAL SHIP DOCK / F", dock + Vector3(0, 4, -6), Color("d9e7d5"), 25).visibility_range_end = 120
	var hub := Geography.vector(country.hub)
	Geometry.box(self, Vector3(45, 0.08, 30), hub + Vector3(0, -0.1, 0), Color("718581"))
	Geometry.box(self, Vector3(40, 0.03, 9), hub + Vector3(0, 0, -8), Color("425968"))
	Geometry.box(self, Vector3(18, 0.03, 18), hub + Vector3(0, 0, 9), Color("8da399"))
	Geometry.label(self, "H", hub + Vector3(0, 0.15, 9), Color("e6e4c8"), 70).rotation.x = -PI / 2
	Geometry.label(self, country.name + "\nAIR TERMINAL / F", hub + Vector3(0, 4.5, 0), Color("d9e7d5"), 27).visibility_range_end = 180
	Geometry.security_camera(self, hub + Vector3(16, 3.8, 0), "cctv-" + country.id + "-terminal", country.name + " Air terminal CCTV")

func _build_city(city: Dictionary) -> void:
	var center := Geography.vector(city.center)
	var marker := Node3D.new()
	marker.add_to_group("international_cities")
	marker.set_meta("city_id", city.id)
	marker.position = center
	add_child(marker)
	Geometry.box(marker, Vector3(156, 0.06, 136), Vector3(0, 0.035, 0), Color("a8b7a6"))
	for z: float in [-45.0, 30.0, 80.0]: Geometry.box(marker, Vector3(170, 0.045, 8), Vector3(0, 0.075, z), Color("4d626a"))
	for x: float in [-78.0, 78.0]: Geometry.box(marker, Vector3(8, 0.045, 140), Vector3(x, 0.075, 0), Color("4d626a"))
	Geometry.label(marker, city.name + " / " + city.community, Vector3(0, 6, 31), Color("d5e5d4"), 32).visibility_range_end = 240
	var country := Geography.country(city.country_id)
	Geometry.box(self, Vector3(country.size[0] - 50, 0.045, 8), Vector3(country.center[0], 0.07, center.z + 30), Color("4d626a"))
	for plot: Vector2 in [Vector2(-63, -65), Vector2(0, -65), Vector2(63, -65), Vector2(-63, 22), Vector2(63, 22), Vector2(0, 65)]:
		var tower := Node3D.new()
		tower.set_script(Tower)
		tower.position = Vector3(plot.x, 0, plot.y)
		tower.floors = 12 if plot.x < 0 else 17
		tower.footprint = Vector2(14, 12)
		tower.facade_style = 1 if plot.x < 0 else 0
		tower.tower_name = city.name + " Offices"
		marker.add_child(tower)
	get_parent().get_node("CommunityServices").add_community(city.name, center + Vector3(-35, 0, 54), center + Vector3(55, 0, 55), center + Vector3(-65, 0, 54))
