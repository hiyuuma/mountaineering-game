extends Control

var db: RefCounted
var expedition: RefCounted
var display_font: Font
var animation_time := 0.0
var title_mode := false
var mountain_id := "fuji"

const INK := Color("dfe7e9")
const MUTED := Color("9aacb6")
const ROUTE := Color("e1bb7a")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func _process(delta: float) -> void:
	animation_time += delta
	queue_redraw()

func _label(at: Vector2, value: String, font_size: int = 14, color: Color = INK) -> void:
	if display_font:
		draw_string(display_font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _draw() -> void:
	if db == null or display_font == null:
		return
	var w := size.x
	var h := size.y
	if w < 240.0 or h < 200.0:
		return
	var weather_id := "clear" if expedition == null else str(expedition.weather())
	var dark := weather_id in ["wind", "blizzard", "thunder"]
	draw_rect(Rect2(Vector2.ZERO, size), Color("111e2b") if dark else Color("172a39"))
	for stripe in range(12):
		var alpha := 0.012 * float(12 - stripe)
		draw_rect(Rect2(0, h * float(stripe) / 12.0, w, h / 12.0 + 1), Color(0.49, 0.61, 0.65, alpha))
	var sun := Vector2(w * 0.76, h * 0.16)
	if weather_id == "clear":
		draw_circle(sun, 25, Color("d6bc8e"))
	var far := PackedVector2Array([Vector2(-40, h * 0.72), Vector2(w * 0.12, h * 0.41), Vector2(w * 0.29, h * 0.60), Vector2(w * 0.55, h * 0.34), Vector2(w * 0.86, h * 0.56), Vector2(w + 30, h * 0.38), Vector2(w + 30, h), Vector2(-40, h)])
	draw_colored_polygon(far, Color("344a57"))
	var middle := PackedVector2Array([Vector2(-40, h * 0.83), Vector2(w * 0.05, h * 0.65), Vector2(w * 0.35, h * 0.45), Vector2(w * 0.57, h * 0.73), Vector2(w * 0.83, h * 0.52), Vector2(w + 30, h * 0.80), Vector2(w + 30, h), Vector2(-40, h)])
	draw_colored_polygon(middle, Color("293e49"))
	var margin := 55.0
	var bottom := h - 105.0
	var top := 116.0
	var data: Dictionary = db.mountain(mountain_id) if expedition == null else expedition.mountain
	var nodes: Array = data.nodes
	var lowest := float(nodes[0].altitude) - 150.0
	var highest := float(nodes[-1].altitude) + 120.0
	var points: Array[Vector2] = []
	for i in range(nodes.size()):
		var x := margin + 40.0 + float(i) / float(nodes.size() - 1) * (w - margin - 160.0)
		var y := bottom - (float(nodes[i].altitude) - lowest) / (highest - lowest) * (bottom - top)
		points.append(Vector2(x, y))
	var mountain_shape := PackedVector2Array([Vector2(-30, h)])
	for point in points:
		mountain_shape.append(point + Vector2(0, 16))
	mountain_shape.append(Vector2(w + 80, bottom + 100))
	mountain_shape.append(Vector2(w + 80, h))
	draw_colored_polygon(mountain_shape, Color("172b34"))
	var peak: Vector2 = points[-1] + Vector2(0, 16)
	draw_colored_polygon(PackedVector2Array([peak, peak + Vector2(-83, 87), peak + Vector2(-49, 76), peak + Vector2(-14, 86), peak + Vector2(17, 62), peak + Vector2(77, 102)]), Color("b5c4c6"))
	_label(Vector2(24, 33), db.text("route_profile"), 14, MUTED)
	_label(Vector2(24, 69), data.name, 27)
	if not title_mode:
		_label(Vector2(24, h - 23), db.text("route_caption"), 13, MUTED)
	var tick := ceili(lowest / 500.0) * 500
	while tick <= int(highest):
		var y := bottom - (float(tick) - lowest) / (highest - lowest) * (bottom - top)
		draw_line(Vector2(50, y), Vector2(w - 20, y), Color(0.6, 0.7, 0.73, 0.12), 1)
		_label(Vector2(7, y + 5), str(tick), 11, MUTED)
		tick += 500
	for i in range(points.size() - 1):
		draw_line(points[i], points[i + 1], ROUTE.darkened(0.35), 2, true)
	var current_index := -1 if expedition == null else int(expedition.state.node)
	for i in range(points.size()):
		var point := points[i]
		var fill := ROUTE if i <= current_index else Color("233b46")
		draw_circle(point, 5, fill)
		draw_arc(point, 6, 0, TAU, 24, ROUTE, 1.4, true)
		var label_at := point + Vector2(-34, -19)
		if i == points.size() - 1:
			label_at.x -= 14
		_label(label_at, nodes[i].name, 14)
		_label(point + Vector2(9, 5), str(int(nodes[i].altitude)) + "m", 11, MUTED)
		if nodes[i].camp:
			var camp := point + Vector2(-19, 20)
			draw_polyline(PackedVector2Array([camp + Vector2(-6, 4), camp + Vector2(0, -6), camp + Vector2(6, 4), camp + Vector2(-6, 4)]), ROUTE, 1.5, true)
		elif nodes[i].get("hut", false):
			draw_rect(Rect2(point + Vector2(-21, 15), Vector2(8, 7)), MUTED, false, 1)
	if expedition != null:
		var position_here: Vector2 = points[int(expedition.state.node)]
		if not expedition.state.edge.is_empty():
			var e: Dictionary = expedition.state.edge
			position_here = points[int(e.a)].lerp(points[int(e.b)], float(e.fraction))
		draw_circle(position_here, 10, Color("f0ead9"))
		draw_circle(position_here, 4, Color("38544f"))
		_label(Vector2(24, h - 70), db.text("route_here") + "  " + expedition.location_name(), 16)
		_label(Vector2(24, h - 47), db.text("current_location", [expedition.clock_text(), expedition.altitude()]), 13, MUTED)
		if expedition.state.summit_time >= 0:
			_label(Vector2(w - 155, 35), db.text("route_summit"), 14, ROUTE)
	if weather_id in ["snow", "blizzard", "wind", "thunder"]:
		var count := 85 if weather_id == "blizzard" else 35
		for i in range(count):
			var speed := 50.0 if weather_id in ["snow", "blizzard"] else 160.0
			var x := fposmod(float(i * 137) - animation_time * speed, w)
			var y := fposmod(float(i * 79) + animation_time * (26.0 if weather_id == "snow" else 40.0), h)
			if weather_id in ["snow", "blizzard"]:
				draw_circle(Vector2(x, y), 1.5, Color(0.85, 0.92, 0.96, 0.4))
			else:
				draw_line(Vector2(x, y), Vector2(x + 21, y - 3), Color(0.8, 0.88, 0.94, 0.22), 1.0, true)
