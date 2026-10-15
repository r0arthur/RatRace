class_name CapacityChart
extends Control

var samples: Array = []
var _hover := -1
const BUFFER := Color("e2be72")
const CARE := Color("65d9b7")
const QUEUE := Color("82b4e8")

func _ready() -> void:
	custom_minimum_size = Vector2(0, 200)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func() -> void:
		_hover = -1
		queue_redraw()
	)

func set_projection(process: Dictionary) -> void:
	visible = not process.is_empty() and CapacityModel.valid_projection(process)
	samples = process.history.duplicate(true) if visible else []
	_hover = -1
	queue_redraw()

func _plot() -> Rect2:
	return Rect2(42, 33, maxf(100, size.x - 58), 116)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not samples.is_empty():
		_hover = clampi(roundi((event.position.x - _plot().position.x) / _plot().size.x * 24), 0, samples.size() - 1)
		queue_redraw()

func _draw() -> void:
	if samples.is_empty(): return
	var font: Font = ThemeDB.fallback_font
	var area: Rect2 = _plot()
	draw_string(font, Vector2(0, 17), "MEASURED HISTORY / hover to inspect a logical minute", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("c3d3d7"))
	for level: int in [0, 50, 100]:
		var y: float = area.end.y - area.size.y * level / 100.0
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), Color("31464f"))
		draw_string(font, Vector2(0, y + 4), str(level), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("91a9b0"))
	for minute: int in [0, 8, 16, 24]:
		draw_string(font, Vector2(area.position.x + area.size.x * minute / 24.0 - 4, area.end.y + 17), str(minute), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("91a9b0"))
	for series: String in ["buffer", "care", "queue"]:
		var points := PackedVector2Array()
		for sample: Dictionary in samples:
			var value: float = float(sample.buffer_units) / 4.0 if series == "buffer" else float(sample.care_capacity_pct) if series == "care" else maxf(float(sample.administration_pending), float(sample.business_pending)) / 8.0
			points.append(Vector2(area.position.x + area.size.x * float(sample.minute) / 24.0, area.end.y - area.size.y * value / 100.0))
		var color: Color = BUFFER if series == "buffer" else CARE if series == "care" else QUEUE
		if points.size() > 1: draw_polyline(points, color, 2.0, true)
		else: draw_circle(points[0], 3, color)
	draw_string(font, Vector2(42, 194), "Buffer / 400 units", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, BUFFER)
	draw_string(font, Vector2(220, 194), "Care / 100%", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, CARE)
	draw_string(font, Vector2(370, 194), "Largest office queue / 800 units", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, QUEUE)
	if _hover >= 0:
		var at: Dictionary = samples[_hover]
		var x: float = area.position.x + area.size.x * _hover / 24.0
		draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), Color("dbe8e3"))
		draw_string(font, Vector2(42, 30), "Minute %d / Buffer %d / Care %d%% / Office queues %d, %d" % [at.minute, at.buffer_units, at.care_capacity_pct, at.administration_pending, at.business_pending], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("e2ece8"))
