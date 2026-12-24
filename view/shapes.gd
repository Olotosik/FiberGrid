extends RefCounted
## Proste bryly izometryczne rysowane wprost na CanvasItem: urzadzenia sieci, pojazdy, znaczniki.

const Iso := preload("res://view/iso.gd")


static func block(ci: CanvasItem, c: Vector2, half: Vector2, h0: float, h1: float, top: Color, left: Color, right: Color, dir := Vector2.RIGHT) -> void:
	var u := dir.normalized()
	var v := Vector2(-u.y, u.x)
	var p := [c - u * half.x - v * half.y, c + u * half.x - v * half.y, c + u * half.x + v * half.y, c - u * half.x + v * half.y]
	for i in 4:
		var a: Vector2 = p[i]
		var b: Vector2 = p[(i + 1) % 4]
		var e := (b - a).normalized()
		var n := Vector2(e.y, -e.x)
		if n.x + n.y <= 0.02:
			continue
		ci.draw_colored_polygon(PackedVector2Array([Iso.at(a, h0), Iso.at(b, h0), Iso.at(b, h1), Iso.at(a, h1)]),
			left.lerp(right, clampf((n.x - n.y) * 0.7071 * 0.5 + 0.5, 0.0, 1.0)))
	ci.draw_colored_polygon(PackedVector2Array([Iso.at(p[0], h1), Iso.at(p[1], h1), Iso.at(p[2], h1), Iso.at(p[3], h1)]), top)


static func ellipse(ci: CanvasItem, c: Vector2, r: float, col: Color, width := -1.0) -> void:
	var p := PackedVector2Array()
	for i in 33:
		var a := TAU * i / 32.0
		p.append(c + Vector2(cos(a) * r, sin(a) * r * 0.577))
	if width > 0.0:
		ci.draw_polyline(p, col, width, true)
	else:
		p.resize(32)
		ci.draw_colored_polygon(p, col)


static func hub(ci: CanvasItem, w: Vector2, level: int, on: Color) -> void:
	ellipse(ci, Iso.at(w), 15.0, Color(on, 0.18))
	ellipse(ci, Iso.at(w), 15.0, Color(on, 0.7), 0.5)
	block(ci, w, Vector2(8, 8), 0, 1, Color("cfd6db"), Color("aab4bb"), Color("8d989f"))
	var h := 7.0 + level * 1.6
	block(ci, w, Vector2(6.4, 6.4), 1, h, Color("e9eef2"), Color("6fa3bf"), Color("42708e"))
	for f in range(1, int(h / 2.2)):
		var y := 1.0 + f * 2.2
		var a := Iso.at(w + Vector2(-6.4, 6.4), y)
		var b := Iso.at(w + Vector2(6.4, 6.4), y)
		var c := Iso.at(w + Vector2(6.4, -6.4), y)
		ci.draw_polyline(PackedVector2Array([a, b, c]), Color("dfeaf0"), 0.35)
	block(ci, w, Vector2(4.2, 4.2), h, h + 0.6, Color(on, 1).lightened(0.35), Color("d5dde2"), Color("b2bec6"))
	block(ci, w, Vector2(1.9, 1.9), h + 0.6, h + 6.5, Color("5a7183"), Color("33475a"), Color("22323f"))
	for i in 4:
		var y := h + 1.8 + i * 1.2
		ci.draw_line(Iso.at(w + Vector2(-1.5, 1.95), y), Iso.at(w + Vector2(1.5, 1.95), y), on, 0.35)


static func pop(ci: CanvasItem, w: Vector2, level: int, on: Color) -> void:
	ellipse(ci, Iso.at(w), 10.0, Color(on, 0.16))
	ellipse(ci, Iso.at(w), 10.0, Color(on, 0.65), 0.45)
	var h := 5.0 + level
	block(ci, w, Vector2(4.6, 3.4), 0, h, Color("e3e8ec"), Color("b7c3cc"), Color("8fa0ad"))
	block(ci, w, Vector2(3.2, 2.2), h, h + 0.5, Color(on, 1).lightened(0.3), Color("cdd6dc"), Color("aab6be"))
	ci.draw_line(Iso.at(w + Vector2(-3.8, 3.45), h * 0.6), Iso.at(w + Vector2(3.8, 3.45), h * 0.6), on, 0.6)
	ci.draw_line(Iso.at(w, h), Iso.at(w, h + 7), Color("44525e"), 0.4)
	ci.draw_circle(Iso.at(w, h + 7), 0.7, on)


static func splitter(ci: CanvasItem, w: Vector2, on: Color, big: bool) -> void:
	# Mufa kopulkowa na slupie: czarna oslona, pierscien w kolorze sygnalu i zapas kabla.
	ci.draw_line(Iso.at(w), Iso.at(w, 9.0), Color("70543d"), 0.6)
	var c := Iso.at(w, 5.4) + Vector2(-0.9, 0.5)
	var k := 1.2 if big else 1.0
	ellipse(ci, c, 3.0 * k, Color(on, 0.22))
	ci.draw_arc(c + Vector2(0.2, 2.6), 1.15, 0.0, TAU, 20, on, 0.35, true)
	ci.draw_arc(c + Vector2(0.45, 2.75), 0.95, 0.0, TAU, 20, on.darkened(0.25), 0.3, true)
	var body := Color("2a2f34")
	ci.draw_rect(Rect2(c + Vector2(-0.85, -1.9) * k, Vector2(1.7, 2.6) * k), body)
	ci.draw_circle(c + Vector2(0, -1.9) * k, 0.85 * k, body, true, -1.0, true)
	ci.draw_rect(Rect2(c + Vector2(-0.45, -2.0) * k, Vector2(0.3, 2.4) * k), Color("59636c"))
	ci.draw_rect(Rect2(c + Vector2(-1.15, 0.6) * k, Vector2(2.3, 0.7) * k), Color("1a1d20"))
	ci.draw_rect(Rect2(c + Vector2(-0.95, 0.15) * k, Vector2(1.9, 0.45) * k), on)


static func van(ci: CanvasItem, w: Vector2, dir: Vector2, col: Color, scale := 1.0) -> void:
	var u := dir.normalized() if dir.length_squared() > 0.0 else Vector2.RIGHT
	ellipse(ci, Iso.at(w), 4.4 * scale, Color(0, 0, 0, 0.18))
	var dark := col.darkened(0.3)
	var front := w + u * 2.3 * scale
	var back := w - u * 0.9 * scale
	var parts := [
		func() -> void: block(ci, back, Vector2(2.6, 1.55) * scale, 0.5 * scale, 4.0 * scale, col.lightened(0.18), col, dark, u),
		func() -> void:
			block(ci, front, Vector2(1.1, 1.5) * scale, 0.5 * scale, 1.9 * scale, col, col, dark, u)
			block(ci, front - u * 0.35 * scale, Vector2(0.7, 1.4) * scale, 1.9 * scale, 3.2 * scale, col.lightened(0.1), Color("3c5870"), Color("2a4053"), u),
	]
	if u.x + u.y < 0.0:
		parts.reverse()
	for p in parts:
		p.call()
	ci.draw_circle(Iso.at(back, 4.5 * scale), 0.5 * scale, Color("ffb52e"))


static func excavator(ci: CanvasItem, w: Vector2, t: float) -> void:
	var y := Color("f2b51d")
	var c := w + Vector2(-5, -5)
	ellipse(ci, Iso.at(w), 5.5, Color("6b4c32"))
	ellipse(ci, Iso.at(w) + Vector2(0, 0.6), 3.6, Color("3e2a1c"))
	block(ci, c, Vector2(3.0, 0.8), 0, 1.2, Color("3a3f45"), Color("2b2f34"), Color("202327"))
	block(ci, c + Vector2(-2.4, 2.4), Vector2(3.0, 0.8), 0, 1.2, Color("3a3f45"), Color("2b2f34"), Color("202327"))
	block(ci, c + Vector2(-1.2, 1.2), Vector2(2.4, 2.0), 1.2, 3.4, y.lightened(0.2), y, y.darkened(0.3))
	block(ci, c + Vector2(-1.0, 0.4), Vector2(1.0, 1.0), 3.4, 5.4, Color("ffd65c"), Color("4b6b86"), Color("35506a"))
	var a := Iso.at(c, 3.2)
	var k := sin(t * 2.0) * 0.8
	var b := Iso.at(c + Vector2(2.6, 2.6), 8.0 + k)
	var e := Iso.at(w + Vector2(0.4, 0.4), 1.4 + k)
	ci.draw_polyline(PackedVector2Array([a, b, e]), y.darkened(0.15), 1.1, true)
	ci.draw_circle(e, 0.9, Color("4a4f55"))


static func marten(ci: CanvasItem, w: Vector2, t: float) -> void:
	ci.draw_set_transform(Iso.at(w + Vector2(5, 5)), 0.0, Vector2(1.7, 1.7))
	ellipse(ci, Vector2(-0.6, 0.2), 6.4, Color(1.0, 0.93, 0.78, 0.8))
	var c := Vector2(sin(t * 3.0) * 0.4, 0)
	var f := Color("7a4a2b")
	ci.draw_polyline(PackedVector2Array([c + Vector2(-2.6, -1.2), c + Vector2(-4.4, -2.6 - sin(t * 5.0) * 0.5), c + Vector2(-5.4, -2.0)]), f.darkened(0.2), 1.1, true)
	for x in [-2.0, -1.2, 1.0, 1.7]:
		ci.draw_line(c + Vector2(x, -0.8), c + Vector2(x, 0.4), f.darkened(0.35), 0.55)
	ci.draw_line(c + Vector2(-2.2, -1.5), c + Vector2(1.8, -1.7), f, 2.0, true)
	ci.draw_circle(c + Vector2(-2.2, -1.5), 1.0, f)
	ci.draw_circle(c + Vector2(2.7, -2.6), 1.25, f)
	ci.draw_circle(c + Vector2(2.1, -3.7), 0.45, f)
	ci.draw_circle(c + Vector2(3.0, -3.8), 0.45, f)
	ci.draw_circle(c + Vector2(2.2, -1.5), 0.75, Color("f3dfa8"))
	ci.draw_circle(c + Vector2(3.1, -2.8), 0.22, Color.BLACK)
	ci.draw_circle(c + Vector2(3.95, -2.4), 0.25, Color("2a1a10"))
	ci.draw_set_transform(Vector2.ZERO)


static func fallen_line(ci: CanvasItem, w: Vector2, snow: bool) -> void:
	var c := Iso.at(w)
	ci.draw_line(c, c + Vector2(5.5, -5.0), Color("70543d"), 0.9, true)
	ci.draw_line(c + Vector2(4.2, -5.4), c + Vector2(6.2, -3.4), Color("5d4431"), 0.6, true)
	ci.draw_polyline(PackedVector2Array([c + Vector2(5.5, -5), c + Vector2(8, -1), c + Vector2(6, 1), c + Vector2(9, 2)]), Color("2c3136"), 0.45, true)
	if snow:
		ellipse(ci, c, 3.4, Color(0.95, 0.97, 1.0, 0.95))
		ci.draw_line(c + Vector2(0.6, -1.4), c + Vector2(5.2, -5.6), Color(1, 1, 1, 0.95), 0.7, true)
