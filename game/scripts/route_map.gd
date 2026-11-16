extends Control

const BACKGROUNDS := {
	"fuji": preload("res://assets/backgrounds/fuji.jpg"),
	"hotaka": preload("res://assets/backgrounds/hotaka.jpg"),
	"k2": preload("res://assets/backgrounds/k2.jpg")
}
const INK := Color("e5ecee")
const MUTED := Color("aabac3")
const ROUTE := Color("e1bb7a")

var db: RefCounted
var expedition: RefCounted
var display_font: Font
var animation_time := 0.0
var title_mode := false
var mountain_id := "fuji"
var label_bounds: Array[Rect2] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func _process(delta: float) -> void:
	animation_time += delta
	queue_redraw()

func background_id() -> String:
	return mountain_id if expedition == null else str(expedition.mountain.id)

func _label(at: Vector2, value: String, font_size: int = 14, color: Color = INK) -> void:
	draw_string_outline(display_font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color("101e29"))
	draw_string(display_font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _particles(weather_id: String) -> void:
	if weather_id not in ["snow", "blizzard", "wind", "thunder"]:
		return
	var count := 85 if weather_id == "blizzard" else 35
	for i in range(count):
		var speed := 50.0 if weather_id in ["snow", "blizzard"] else 160.0
		var x := fposmod(float(i * 137) - animation_time * speed, size.x)
		var y := fposmod(float(i * 79) + animation_time * (26.0 if weather_id == "snow" else 40.0), size.y)
		if weather_id in ["snow", "blizzard"]:
			draw_circle(Vector2(x, y), 1.5, Color(0.85, 0.92, 0.96, 0.42))
		elif weather_id == "thunder":
			draw_line(Vector2(x, y), Vector2(x - 6, y + 19), Color(0.7, 0.83, 0.94, 0.35), 1.0, true)
		else:
			draw_line(Vector2(x, y), Vector2(x + 21, y - 3), Color(0.8, 0.88, 0.94, 0.25), 1.0, true)

func _draw() -> void:
	label_bounds.clear()
	if db == null or display_font == null or size.x < 240 or size.y < 200:
		return
	var w := size.x
	var h := size.y
	var data: Dictionary = db.mountain(mountain_id) if expedition == null else expedition.mountain
	var weather_id := "clear" if expedition == null else str(expedition.weather())
	var texture: Texture2D = BACKGROUNDS[background_id()]
	var source_size := texture.get_size()
	var scale_factor := maxf(w / source_size.x, h / source_size.y)
	var cropped := size / scale_factor
	draw_texture_rect_region(texture, Rect2(Vector2.ZERO, size), Rect2((source_size - cropped) / 2.0, cropped))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.08, 0.12, 0.64 if weather_id in ["wind", "blizzard", "thunder"] else 0.5))
	# Weather is behind every route marker and label, including in the snow.
	_particles(weather_id)
	var compact := h < 340
	var top := 122.0 if not compact else 105.0
	var bottom := h - (126.0 if not compact else 55.0)
	var nodes: Array = data.nodes
	var lowest := float(nodes[0].altitude) - 150.0
	var highest := float(nodes[-1].altitude) + 120.0
	var points: Array[Vector2] = []
	for i in range(nodes.size()):
		var x := 70.0 + float(i) / float(nodes.size() - 1) * (w - 115.0)
		var y := bottom - (float(nodes[i].altitude) - lowest) / (highest - lowest) * (bottom - top)
		points.append(Vector2(x, y))
	if not compact:
		var tick := ceili(lowest / 500.0) * 500
		while tick <= int(highest):
			var y := bottom - (float(tick) - lowest) / (highest - lowest) * (bottom - top)
			draw_line(Vector2(48, y), Vector2(w - 20, y), Color(0.65, 0.75, 0.8, 0.17), 1)
			_label(Vector2(7, y + 5), str(tick), 10, MUTED)
			tick += 500
	for i in range(points.size() - 1):
		draw_line(points[i], points[i + 1], Color("101e29"), 7, true)
		draw_line(points[i], points[i + 1], ROUTE, 2, true)
	var current_index := -1 if expedition == null else int(expedition.state.node)
	for i in range(points.size()):
		var point := points[i]
		draw_circle(point, 6, Color("182e3a"))
		draw_circle(point, 4, ROUTE if i <= current_index else INK)
		if compact and i != 0 and i != points.size() - 1:
			continue
		var font_size := 12 if nodes.size() > 5 or compact else 14
		var label_size := display_font.get_string_size(nodes[i].name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var label_width := maxf(label_size.x + 12, 70.0)
		var x := clampf(point.x - label_width / 2, 52.0 if not compact else 8.0, w - label_width - 8)
		var y := point.y + 18 if i % 2 == 0 else point.y - 48
		if i == points.size() - 1:
			y = point.y - 48
		var rect := Rect2(x, y, label_width, 36)
		for previous in label_bounds:
			if rect.intersects(previous.grow(3)):
				rect.position.y = previous.end.y + 6
		label_bounds.append(rect)
		draw_rect(rect, Color(0.035, 0.08, 0.12, 0.9))
		_label(rect.position + Vector2(6, 15), nodes[i].name, font_size)
		_label(rect.position + Vector2(6, 30), str(int(nodes[i].altitude)) + "m", 10, MUTED)
		draw_line(point, Vector2(clampf(point.x, rect.position.x, rect.end.x), rect.end.y if rect.end.y < point.y else rect.position.y), Color(0.88, 0.73, 0.48, 0.55), 1, true)
		if nodes[i].camp:
			var camp := point + Vector2(-16, 0)
			draw_polyline(PackedVector2Array([camp + Vector2(-5, 4), camp + Vector2(0, -5), camp + Vector2(5, 4), camp + Vector2(-5, 4)]), ROUTE, 1.5, true)
	if expedition != null:
		var position_here: Vector2 = points[int(expedition.state.node)]
		if not expedition.state.edge.is_empty():
			var e: Dictionary = expedition.state.edge
			position_here = points[int(e.a)].lerp(points[int(e.b)], float(e.fraction))
		draw_circle(position_here, 10, Color("f0ead9"))
		draw_circle(position_here, 4, Color("38544f"))
		if not compact:
			_label(Vector2(24, h - 70), db.text("route_here"), 14)
			_label(Vector2(24, h - 47), db.text("current_location", [expedition.clock_text(), expedition.altitude()]), 12, MUTED)
		if expedition.state.summit_time >= 0:
			_label(Vector2(w - 128, 33), db.text("route_summit"), 13, ROUTE)
	_label(Vector2(24, 33), db.text("route_profile"), 13, MUTED)
	_label(Vector2(24, 69), data.name, 22 if compact else 27)
	if not title_mode and not compact:
		_label(Vector2(24, h - 23), db.text("route_caption"), 12, MUTED)
