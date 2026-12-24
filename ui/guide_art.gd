extends Control
## Ilustracje samouczka. Uzywaja tych samych bryl, ktore widac na mapie.

const S := preload("res://ui/style.gd")
const Shapes := preload("res://view/shapes.gd")
const Iso := preload("res://view/iso.gd")
const Icon := preload("res://ui/icon.gd")

var page := "flow"
var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	draw_style_box(S.box(Color("86ad5c"), 12, Color.TRANSPARENT, 0), Rect2(Vector2.ZERO, size))
	match page:
		"flow":
			_cable([Vector2(0.16, 0.62), Vector2(0.5, 0.62)], S.CYAN, 5.0)
			for y in [0.24, 0.52, 0.8]:
				_cable([Vector2(0.5, 0.62), Vector2(0.82, y)], S.CYAN, 3.0)
				_house(Vector2(0.84, y + 0.06), 2.6)
			_at(Vector2(0.16, 0.74), 4.0, func() -> void: Shapes.hub(self, Vector2.ZERO, 1, S.CYAN))
			_at(Vector2(0.5, 0.86), 7.0, func() -> void: Shapes.splitter(self, Vector2.ZERO, S.CYAN, false))
			_tag(Vector2(0.16, 0.92), "HUB")
			_tag(Vector2(0.33, 0.45), "kabel")
			_tag(Vector2(0.5, 0.2), "mufa")
		"hub":
			for i in 4:
				_cable([Vector2(0.5, 0.62), Vector2(0.12 if i < 2 else 0.88, 0.2 if i % 2 == 0 else 0.86)], S.CYAN, 4.0)
			_at(Vector2(0.5, 0.8), 5.6, func() -> void: Shapes.hub(self, Vector2.ZERO, 1, S.CYAN))
			_tag(Vector2(0.5, 0.93), "4 porty = 4 kable")
		"cable":
			var y := 0.34
			for x in [0.08, 0.27, 0.46]:
				var p := Vector2(x, y) * size
				draw_line(p + Vector2(0, -6), p + Vector2(0, 74), Color("6a4e38"), 6.0)
				draw_line(p + Vector2(-14, 4), p + Vector2(14, 4), Color("5d4431"), 4.0)
			for x in [0.08, 0.27]:
				var pts: Array = []
				for i in 13:
					var k := i / 12.0
					pts.append(Vector2(x + 0.19 * k, y + 0.14 * 4.0 * k * (1.0 - k)))
				_cable(pts, S.CYAN, 4.0, x * size.x)
			draw_style_box(S.box(Color("7a5a3c"), 8, Color.TRANSPARENT, 0), Rect2(Vector2(0.56, 0.62) * size, Vector2(0.38, 0.2) * size))
			_cable([Vector2(0.57, 0.72), Vector2(0.93, 0.72)], S.CYAN, 4.0)
			_at(Vector2(0.75, 0.62), 5.0, func() -> void: Shapes.excavator(self, Vector2.ZERO, _t))
			_tag(Vector2(0.27, 0.88), "po słupach: tanio")
			_tag(Vector2(0.75, 0.93), "przekop: drożej")
		"splitters":
			for side in 2:
				var n := 8 if side == 0 else 16
				var cx := 0.2 if side == 0 else 0.66
				_cable([Vector2(cx - 0.14, 0.5), Vector2(cx, 0.5)], S.CYAN, 5.0)
				for i in n:
					var e := Vector2(cx + 0.17, 0.1 + 0.74 * i / (n - 1.0))
					_cable([Vector2(cx, 0.5), e], S.CYAN, 2.5 if side == 0 else 1.8)
					draw_circle(e * size, 6.0 if side == 0 else 4.0, Color("b5533c"), true, -1.0, true)
				_at(Vector2(cx, 0.72), 6.5, func() -> void: Shapes.splitter(self, Vector2.ZERO, S.CYAN, side == 1))
				_tag(Vector2(cx, 0.93), "1:%d · %s dB" % [n, "10,5" if side == 0 else "13,8"])
		"block":
			_cable([Vector2(0.05, 0.86), Vector2(0.38, 0.86)], S.CYAN, 5.0)
			var o := Vector2(0.36, 0.1) * size
			var w := Vector2(0.3 * size.x, 0.62 * size.y)
			draw_style_box(S.box(Color("ece5d6"), 4, Color("8d9298"), 0), Rect2(o, w))
			draw_rect(Rect2(o + Vector2(0, w.y), Vector2(w.x, 0.22 * size.y)), Color("7d766b"))
			for f in 4:
				for k in 3:
					var on: bool = fposmod(_t * 0.8, 14.0) > f * 3 + k
					draw_rect(Rect2(o + Vector2(16 + k * (w.x - 20) / 3.0, 10 + f * w.y / 4.0), Vector2(w.x / 3.0 - 26, w.y / 4.0 - 18)), S.CYAN if on else Color("4b6b86"))
			var cab := o + Vector2(w.x * 0.5 - 22, w.y + 4)
			draw_style_box(S.box(S.NAVY, 4, S.CYAN, 0), Rect2(cab, Vector2(44, 0.22 * size.y - 8)))
			for k in 3:
				draw_line(cab + Vector2(8, 11 + k * 11), cab + Vector2(36, 11 + k * 11), S.CYAN, 3.0)
			_tag(Vector2(0.82, 0.84), "szafa w piwnicy")
			_tag(Vector2(0.82, 0.3), "12 mieszkań")
		"pop":
			_cable([Vector2(0.1, 0.6), Vector2(0.5, 0.6)], S.AMBER, 4.0)
			_cable([Vector2(0.5, 0.6), Vector2(0.92, 0.6)], S.CYAN, 6.0)
			_at(Vector2(0.1, 0.72), 3.4, func() -> void: Shapes.hub(self, Vector2.ZERO, 1, S.CYAN))
			_at(Vector2(0.5, 0.76), 7.0, func() -> void: Shapes.pop(self, Vector2.ZERO, 1, S.CYAN))
			_house(Vector2(0.9, 0.64), 3.2)
			_tag(Vector2(0.29, 0.86), "sygnał słabnie")
			_tag(Vector2(0.72, 0.86), "znów pełna moc")
		"signal":
			var rows := [[S.CYAN, "wszystko działa"], [S.AMBER, "słaby sygnał albo trasa zapasowa"], [S.RED, "awaria"]]
			for i in 3:
				var y := 0.2 + i * 0.3
				_cable([Vector2(0.06, y), Vector2(0.4, y)], rows[i][0], 6.0 if i < 2 else 5.0, 0.0, i < 2)
				draw_string(S.F_SEMI, Vector2(0.45, y) * size + Vector2(0, 8), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, S.NAVY)
		"rest":
			var items := [["crew", "Ekipy"], ["tv", "Usługi"], ["ads", "Reklama"], ["consent", "Zgody"], ["map", "Obszary"]]
			for i in 5:
				var c := Vector2(0.1 + i * 0.2, 0.42) * size
				draw_circle(c, 44, S.NAVY, true, -1.0, true)
				Icon.paint(self, items[i][0], c - Vector2(27, 27), 54.0 / 24.0, S.CYAN)
				_tag(Vector2(0.1 + i * 0.2, 0.84), items[i][1])


func _at(rel: Vector2, k: float, paint: Callable) -> void:
	draw_set_transform(rel * size, 0.0, Vector2(k, k))
	paint.call()
	draw_set_transform(Vector2.ZERO)


func _house(rel: Vector2, k: float) -> void:
	_at(rel, k, func() -> void:
		Shapes.block(self, Vector2.ZERO, Vector2(5, 4), 0, 4.5, Color("f3e6c8"), Color("f3e6c8"), Color("cdbd98"))
		var a := Iso.at(Vector2(-5.6, 4.6), 4.2)
		var b := Iso.at(Vector2(5.6, 4.6), 4.2)
		var c := Iso.at(Vector2(5.6, 0), 8.4)
		var d := Iso.at(Vector2(-5.6, 0), 8.4)
		draw_colored_polygon(PackedVector2Array([Iso.at(Vector2(5, 4), 4.4), Iso.at(Vector2(5, -4), 4.4), c]), Color("cdbd98"))
		draw_colored_polygon(PackedVector2Array([a, b, c, d]), Color("b5533c")))


func _tag(rel: Vector2, text: String) -> void:
	var w := S.F_SEMI.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var p := rel * size
	draw_style_box(S.box(Color(S.NAVY, 0.92), 6, Color.TRANSPARENT, 0), Rect2(p - Vector2(w * 0.5 + 9, 15), Vector2(w + 18, 30)))
	draw_string(S.F_SEMI, p + Vector2(-w * 0.5, 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, S.TEXT)


func _cable(rel: Array, col: Color, width: float, start := 0.0, moving := true) -> void:
	var p := PackedVector2Array()
	for v in rel:
		p.append(v * size)
	draw_polyline(p, Color(col.darkened(0.45), 0.5), width + 5.0, true)
	draw_polyline(p, col, width, true)
	if not moving:
		return
	var acc := 0.0
	for i in range(1, p.size()):
		var l := p[i - 1].distance_to(p[i])
		var s := fposmod(_t * 90.0 - start - acc, 80.0)
		while s < l:
			draw_circle(p[i - 1].lerp(p[i], s / l), width * 0.75, Color.WHITE, true, -1.0, true)
			s += 80.0
		acc += l
