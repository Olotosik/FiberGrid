extends Control
## Prosty wykres miesiecy: linia (klienci) albo slupki (zarobek). Dotkniecie pokazuje wartosc z danego miesiaca.

const S := preload("res://ui/style.gd")
const LEFT := 58.0
const BOTTOM := 26.0
const TOP := 12.0

## [[miesiac, wartosc]]
var points: Array = []
var bars := false
var color := S.CYAN
## Wartosc -> napis w dymku.
var format := func(v: float) -> String: return str(roundi(v))
var _pick := -1


func _init() -> void:
	custom_minimum_size = Vector2(300, 210)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS


func _gui_input(e: InputEvent) -> void:
	if points.is_empty():
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT or e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var w := (size.x - LEFT - 8.0) / points.size()
		_pick = clampi(int((e.position.x - LEFT) / w), 0, points.size() - 1)
		queue_redraw()


## Okragly krok siatki: 1, 2, 5 razy potega dziesieciu.
static func nice_step(span: float) -> float:
	var raw := maxf(span, 1.0) / 3.0
	var p := pow(10.0, floorf(log(raw) / log(10.0)))
	for k in [1.0, 2.0, 5.0, 10.0]:
		if raw <= k * p:
			return maxf(1.0, k * p)
	return maxf(1.0, 10.0 * p)


static func short(v: float) -> String:
	if absf(v) >= 1000000.0:
		return ("%.1f mln" % (v / 1000000.0)).replace(".", ",").replace(",0 ", " ")
	if absf(v) >= 1000.0:
		return ("%.1f tys." % (v / 1000.0)).replace(".", ",").replace(",0 ", " ")
	return str(roundi(v))


func _draw() -> void:
	if points.is_empty():
		return
	var lo := 0.0
	var hi := 1.0
	for p in points:
		lo = minf(lo, p[1])
		hi = maxf(hi, p[1])
	var step := nice_step(hi - lo)
	lo = floorf(lo / step) * step
	hi = ceilf(hi / step) * step
	var area := Rect2(LEFT, TOP, size.x - LEFT - 8.0, size.y - TOP - BOTTOM)
	var y_of := func(v: float) -> float: return area.end.y - (v - lo) / (hi - lo) * area.size.y
	var g := lo
	while g <= hi + step * 0.1:
		var y: float = y_of.call(g)
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), Color(S.LINE, 0.9 if absf(g) < 0.01 else 0.4), 1.0)
		draw_string(S.F_MED, Vector2(0, y + 6), short(g), HORIZONTAL_ALIGNMENT_RIGHT, LEFT - 8, 16, S.MUTED)
		g += step
	var w := area.size.x / points.size()
	var every := maxi(1, ceili(points.size() / 6.0))
	for i in points.size():
		if i % every == 0:
			draw_string(S.F_MED, Vector2(area.position.x + w * (i + 0.5) - 30, size.y - 5), str(points[i][0]), HORIZONTAL_ALIGNMENT_CENTER, 60, 16, S.MUTED)
	if bars:
		var bw := clampf(w * 0.72, 1.5, 34.0)
		for i in points.size():
			var v: float = points[i][1]
			var a: float = y_of.call(maxf(v, 0.0))
			var b: float = y_of.call(minf(v, 0.0))
			var c: Color = color if v >= 0.0 else S.RED
			draw_rect(Rect2(area.position.x + w * (i + 0.5) - bw / 2, a, bw, maxf(b - a, 1.0)), c.lightened(0.25) if i == _pick else c)
	else:
		var line := PackedVector2Array()
		for i in points.size():
			line.append(Vector2(area.position.x + w * (i + 0.5), y_of.call(points[i][1])))
		if line.size() > 1:
			for i in line.size() - 1:
				var base: float = area.end.y
				if minf(line[i].y, line[i + 1].y) < base - 0.5:
					draw_primitive(PackedVector2Array([line[i], line[i + 1], Vector2(line[i + 1].x, base + 0.6), Vector2(line[i].x, base + 0.6)]), PackedColorArray([Color(color, 0.22), Color(color, 0.22), Color(color, 0.03), Color(color, 0.03)]), PackedVector2Array())
			draw_polyline(line, color, 3.0, true)
		draw_circle(line[-1], 5.0, color)
	if _pick >= 0 and _pick < points.size():
		var x := area.position.x + w * (_pick + 0.5)
		var y: float = y_of.call(points[_pick][1])
		draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), Color(S.TEXT, 0.35), 1.0)
		if not bars:
			draw_circle(Vector2(x, y), 6.0, S.TEXT)
		var t := "mies. %d: %s" % [points[_pick][0], format.call(points[_pick][1])]
		var tw := S.F_SEMI.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 20
		var at := Vector2(clampf(x - tw / 2, 0, size.x - tw), 0)
		draw_style_box(S.box(S.NAVY3, 6, S.LINE, 0), Rect2(at, Vector2(tw, 30)))
		draw_string(S.F_SEMI, at + Vector2(10, 21), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, S.TEXT)
