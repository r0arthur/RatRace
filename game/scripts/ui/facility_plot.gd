extends Control

var cases: Array = []
const COLORS: Array[Color] = [Color("8dabb7"), Color("66dbc0"), Color("f3b46f")]

func _ready() -> void:
	custom_minimum_size = Vector2(700, 190)
	mouse_filter = Control.MOUSE_FILTER_PASS

func _draw() -> void:
	var area := Rect2(40, 12, maxf(1, size.x - 62), maxf(1, size.y - 36))
	for percent: int in [0, 25, 50, 75, 100]:
		var y: float = area.end.y - area.size.y * percent / 100.0
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), Color("314b57"))
		draw_string(ThemeDB.fallback_font, Vector2(3, y + 4), str(percent), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("9bb0b6"))
	for index: int in range(cases.size()):
		var samples: Array = cases[index].samples
		for metric: String in ["plant_capacity_pct", "hospital_capacity_pct"]:
			var points := PackedVector2Array()
			for sample: Dictionary in samples:
				points.append(Vector2(area.position.x + area.size.x * float(sample.minute) / float(cases[index].horizon_minutes), area.end.y - area.size.y * float(sample[metric]) / 100))
			if points.size() < 2: continue
			if metric == "plant_capacity_pct": draw_polyline(points, COLORS[index], 2.5, true)
			else:
				for at: int in range(1, points.size()): draw_dashed_line(points[at - 1], points[at], COLORS[index].lightened(0.2), 1.5, 4, true)
	draw_string(ThemeDB.fallback_font, Vector2(area.position.x, size.y - 3), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("9bb0b6"))
	draw_string(ThemeDB.fallback_font, Vector2(area.end.x - 100, size.y - 3), "32 logical minutes", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("9bb0b6"))

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseMotion or cases.is_empty(): return
	var minute: int = clampi(roundi((event.position.x - 40) / maxf(1, size.x - 62) * 32), 0, 32)
	var lines: Array[String] = ["Minute %d" % minute]
	for experiment: Dictionary in cases:
		var reading: Dictionary = experiment.samples[minute]
		lines.append("%s: plant %d%% / hospital %d%%" % [experiment.variant.replace("_", " "), reading.plant_capacity_pct, reading.hospital_capacity_pct])
	tooltip_text = "\n".join(lines)
