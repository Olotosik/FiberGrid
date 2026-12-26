extends RefCounted
## Proste bryly izometryczne rysowane wprost na CanvasItem: urzadzenia sieci, pojazdy, znaczniki.

const Iso := preload("res://view/iso.gd")
const Sprites := preload("res://view/sprites.gd")


static func block(ci: CanvasItem, c: Vector2, half: Vector2, h0: float, h1: float, top: Color, left: Color, right: Color, dir := Vector2.RIGHT) -> void:
	var u := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	if half.x < 0.01 or half.y < 0.01:
		return
	var v := Vector2(-u.y, u.x)
	var p := [c - u * half.x - v * half.y, c + u * half.x - v * half.y, c + u * half.x + v * half.y, c - u * half.x + v * half.y]
	for i in 4:
		var a: Vector2 = p[i]
		var b: Vector2 = p[(i + 1) % 4]
		var e := (b - a).normalized()
		var n := Vector2(e.y, -e.x)
		if n.x + n.y <= 0.02 or h1 - h0 < 0.01:
			continue
		ci.draw_colored_polygon(PackedVector2Array([Iso.at(a, h0), Iso.at(b, h0), Iso.at(b, h1), Iso.at(a, h1)]),
			left.lerp(right, clampf((n.x - n.y) * 0.7071 * 0.5 + 0.5, 0.0, 1.0)))
	ci.draw_colored_polygon(PackedVector2Array([Iso.at(p[0], h1), Iso.at(p[1], h1), Iso.at(p[2], h1), Iso.at(p[3], h1)]), top)


static func ellipse(ci: CanvasItem, c: Vector2, r: float, col: Color, width := -1.0) -> void:
	if r < 0.01:
		return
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
	ellipse(ci, Iso.at(w), 17.0, Color(on, 0.2))
	ellipse(ci, Iso.at(w), 17.0, Color(on, 0.8), 0.6)
	Sprites.draw(ci, "hub%d" % clampi(level, 1, 3), Iso.at(w), 0.95)


static func pop(ci: CanvasItem, w: Vector2, _level: int, on: Color) -> void:
	ellipse(ci, Iso.at(w), 10.5, Color(on, 0.2))
	ellipse(ci, Iso.at(w), 10.5, Color(on, 0.75), 0.5)
	Sprites.draw(ci, "pop", Iso.at(w), 0.95)
	ci.draw_circle(Iso.at(w + Vector2(2.47, -0.57), 11.6), 0.5, on, true, -1.0, true)


static func splitter(ci: CanvasItem, w: Vector2, on: Color, big: bool) -> void:
	# Mufa kopulkowa na slupie. Pierscien na oslonie i plama na ziemi pokazuja stan sygnalu.
	ellipse(ci, Iso.at(w), 2.6, Color(on, 0.3))
	ellipse(ci, Iso.at(w), 2.6, Color(on, 0.85), 0.3)
	Sprites.draw(ci, "m16" if big else "m8", Iso.at(w))
	var k := 3.2 if big else 2.6
	var c := Iso.at(w + Vector2(0.1, 0.75), (4.7 if big else 5.0) + 0.09 * k)
	var p := PackedVector2Array()
	for i in 17:
		var a := PI * i / 16.0
		p.append(c + Vector2(cos(a), sin(a) * 0.577) * 0.285 * k)
	ci.draw_polyline(p, on, 0.075 * k, true)


static func van(ci: CanvasItem, w: Vector2, dir: Vector2, model: String, scale := 1.0) -> void:
	Sprites.draw(ci, "%s_%d" % [model, posmod(roundi(-dir.angle() / (TAU / 16.0)), 16)], Iso.at(w), scale * 1.25)


## Kopanie rowu pod kabel: line to odcinek trasy, ktory jest teraz otwarty (koniec = miejsce lyzki), dir: kierunek robot.
static func digging(ci: CanvasItem, line: PackedVector2Array, dir: Vector2, t: float, scale: float) -> void:
	var p := Iso.path(line)
	var side := Vector2(-dir.y, dir.x)
	var n := line.size()
	# Urobek po jednej stronie rowu, w stalych miejscach trasy.
	for i in range(0, n - 1):
		var r := (0.55 + 0.25 * fposmod(line[i].x * 0.37 + line[i].y * 0.61, 1.0)) * scale
		var c := Iso.at(line[i] - side * 1.3 * scale)
		ellipse(ci, c + Vector2(0.3, 0.25), r * 1.25, Color(0, 0, 0, 0.18))
		ellipse(ci, c, r * 1.15, Color("5f4229"))
		ellipse(ci, c + Vector2(-0.1, -0.28), r * 0.72, Color("7d5a3a"))
	if n > 1:
		ci.draw_polyline(p, Color("7a5a3c"), 0.85 * scale, true)
		ci.draw_polyline(p, Color("2f2015"), 0.55 * scale, true)
		ci.draw_polyline(p.slice(0, maxi(2, n / 2)), Color("f08a2c"), 0.17 * scale, true)
	var a := posmod(roundi((-dir).angle() / (TAU / 16.0)), 16)
	var rig := func() -> void:
		Sprites.draw(ci, "kop%d_%d" % [int(t * 6.0) % 10, a], Iso.at(line[n - 1] + dir * 3.2 * scale), scale)
	var man := func() -> void:
		Sprites.draw(ci, "rob%d" % (int(t * 7.0) % 6), Iso.at(line[0] + side * 0.8 * scale - Vector2(0.9, 0) * scale), scale)
	# Kto stoi blizej kamery, tego rysujemy na koncu.
	if dir.x + dir.y > 0.0:
		man.call()
		rig.call()
	else:
		rig.call()
		man.call()


## Koparka z obrazkow: lyzka schodzi do wykopu i wraca. Wykop wypada w miejscu przecietego kabla.
static func excavator(ci: CanvasItem, w: Vector2, t: float) -> void:
	Sprites.load_table()
	if Sprites.table.has("B99000020"):
		var k := roundi(absf(fposmod(t * 1.7, 6.0) - 3.0))
		Sprites.draw(ci, "B%d" % (99000020 + k), Iso.at(w - Vector2(7.1, 2.6)))
		return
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


## Punkt Wi-Fi z falami zasiegu.
static func hotspot(ci: CanvasItem, w: Vector2, on: bool, t: float) -> void:
	if on:
		for k in 2:
			var f := fposmod(t * 0.45 + k * 0.5, 1.0)
			ellipse(ci, Iso.at(w), 3.0 + 11.0 * f, Color(0.3, 0.85, 1.0, (1.0 - f) * 0.55), 0.5)
	Sprites.draw(ci, "hot0", Iso.at(w), 1.7)


## Kuna szarpie kabel przy szafce.
static func marten(ci: CanvasItem, w: Vector2, t: float) -> void:
	Sprites.load_table()
	if Sprites.table.has("B99000030"):
		var c0 := Iso.at(w + Vector2(7, 7))
		ellipse(ci, c0, 13.0, Color(1.0, 0.93, 0.78, 0.45))
		ellipse(ci, c0, 9.0, Color(1.0, 0.95, 0.84, 0.5))
		Sprites.draw(ci, "B%d" % (99000030 + int(t * 2.6) % 2), c0, 1.6)
		return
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
