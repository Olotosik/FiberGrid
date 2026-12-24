extends Control
## Tryb montera: pomiar, przygotowanie wlokna i spaw. Sama kontrolka, bez wplywu na stan gry.
## Kroki: measure, drive, strip, cut, align, arc, done.

const S := preload("res://ui/style.gd")

signal step_changed
signal probe_moved(meters: float)
signal finished(loss_db: float)

var step := "measure"
var note := ""
var length := 100.0
var cut_at := 50.0
var cursor := 0.0
var loss := 0.0
var holding := false
var vibrate := true
var _t := 0.0
var _strip := 0.0
var _angle := 0.0
var _swing := 0.0
var _cut_error := 0.0
var _off := Vector2.ZERO
var _touching := false
var _heat := 0.0
var _drag := false


func setup(length_m: float, cut_m: float) -> void:
	length = maxf(length_m, 1.0)
	cut_at = cut_m
	cursor = length * 0.1
	custom_minimum_size = Vector2(0, 250)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP


func go(next: String, text := "") -> void:
	step = next
	note = text
	match next:
		"strip":
			_strip = 0.0
			_heat = 0.0
		"cut":
			_swing = 0.0
		"align":
			_off = Vector2(76, (1.0 if randf() < 0.5 else -1.0) * randf_range(38, 60))
			_touching = false
	step_changed.emit()


## Czy kursor stoi dosc blisko przerwy.
func on_target() -> bool:
	return absf(cursor - cut_at) <= maxf(length * 0.035, 3.0)


## Glowny przycisk pod polem. Kroki measure i done obsluguje okno.
func act() -> void:
	match step:
		"cut":
			_cut_error = absf(_angle)
			var how := "Idealne cięcie." if _cut_error < 4.0 else ("Może być." if _cut_error < 12.0 else "Krzywo, spaw będzie słabszy.")
			go("align", how + " Przeciągnij prawe włókno do lewego.")
		"align":
			if _touching:
				go("arc")
			else:
				note = "Jeszcze się nie stykają. Dosuń prawe włókno."
				step_changed.emit()


func hold(on: bool) -> void:
	if step != "arc":
		return
	if on:
		holding = true
	elif holding:
		holding = false
		_weld()


func _weld() -> void:
	if _heat < 0.55:
		_heat = 0.0
		note = "Za zimno, włókna się nie stopiły. Przytrzymaj dłużej."
		step_changed.emit()
	elif _heat > 0.93:
		go("strip", "Za gorąco, włókno się przepaliło. Przygotuj je od nowa.")
	else:
		loss = splice_loss(_off.y, _cut_error, _heat)
		go("done")
		finished.emit(loss)


## Strata spawu w dB: przesuniecie wlokien, krzywe ciecie i temperatura.
static func splice_loss(offset: float, cut_error: float, heat: float) -> float:
	return 0.02 + minf(0.14, absf(offset) * 0.012) + minf(0.12, maxf(0.0, cut_error - 3.0) * 0.006) \
		+ maxf(0.0, absf(heat - 0.75) - 0.08) * 0.6


func _process(delta: float) -> void:
	_t += delta
	if step == "cut":
		_swing += delta
		_angle = sin(_swing * 2.1) * 26.0
	elif step == "arc" and holding:
		_heat += delta * 0.42
		if _heat >= 1.0:
			holding = false
			_weld()
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
		if e.pressed and step == "measure":
			_set_cursor(e.position.x)
		elif e.pressed and step == "cut":
			act()
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		match step:
			"measure":
				_set_cursor(e.position.x)
			"strip":
				_strip = clampf(_strip + maxf(0.0, e.relative.x) / (size.x * 0.6), 0.0, 1.0)
				if _strip >= 1.0:
					go("cut")
			"align":
				_off.x = clampf(_off.x + e.relative.x * 0.7, 0.0, 120.0)
				_off.y = clampf(_off.y + e.relative.y * 0.7, -90.0, 90.0)
				var now := _off.x < 9.0 and absf(_off.y) < 9.0
				if now and not _touching and vibrate:
					Input.vibrate_handheld(25)
				_touching = now
		accept_event()


func _set_cursor(x: float) -> void:
	cursor = clampf((x - 40.0) / (size.x - 62.0), 0.0, 1.0) * length
	probe_moved.emit(cursor)


# --- rysowanie ---

func _text(s: String, p: Vector2, fs: int, col: Color, center := true) -> void:
	var w := S.F_SEMI.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := clampf(p.x - (w * 0.5 if center else 0.0), 4.0, maxf(4.0, size.x - w - 4.0))
	draw_string(S.F_SEMI, Vector2(x, p.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _fiber(x0: float, x1: float, y: float, r: float, core: Color) -> void:
	if x1 <= x0:
		return
	draw_rect(Rect2(x0, y - r, x1 - x0, r * 2.0), Color("8fc7de"))
	draw_rect(Rect2(x0, y - r, x1 - x0, r * 0.5), Color("c9ecf8"))
	draw_rect(Rect2(x0, y + r * 0.6, x1 - x0, r * 0.4), Color("5d9ab5"))
	draw_rect(Rect2(x0, y - r * 0.13, x1 - x0, r * 0.26), core)


func _draw() -> void:
	draw_style_box(S.box(Color("0c171f"), 10, S.LINE, 0), Rect2(Vector2.ZERO, size))
	match step:
		"measure":
			_draw_trace()
		"drive":
			_text("Jadę na miejsce…", size * 0.5 + Vector2(0, 8), 28, S.TEXT)
		"strip":
			_draw_strip()
		"cut":
			_draw_cut()
		"align", "arc", "done":
			_draw_weld()


## Wykres z miernika: sygnal lekko opada z odlegloscia, w miejscu przerwy blysk i spadek do szumu.
func _draw_trace() -> void:
	var y0 := 44.0
	var y1 := size.y - 40.0
	var w := size.x - 62.0
	var tick := 1.0
	for v in [2, 5, 10, 20, 50, 100, 200, 500, 1000]:
		if length / v <= 6.5:
			tick = v
			break
	var m := 0.0
	while m <= length:
		var x := 40.0 + m / length * w
		draw_line(Vector2(x, y0 - 6), Vector2(x, y1 + 4), Color("1f3747"), 1.0)
		_text("%d m" % int(m), Vector2(x, size.y - 14), 16, S.MUTED)
		m += tick
	var p := PackedVector2Array()
	var k := cut_at / length
	for i in 301:
		var u := i / 300.0
		var v := 0.12 + u * 0.2
		if u > k * 0.55:
			v += 0.05
		if u < 0.015:
			v -= 0.1 * (1.0 - u / 0.015)
		if absf(u - k) < 0.009:
			v -= 0.17 * (1.0 - absf(u - k) / 0.009)
		if u > k + 0.007:
			v = 0.93 + 0.05 * sin(i * 3.7 + _t * 12.0) * sin(i * 1.3)
		p.append(Vector2(40.0 + u * w, lerpf(y0, y1, v)))
	draw_polyline(p, S.CYAN, 2.6, true)
	var c := 40.0 + cursor / length * w
	var h := (y0 + y1) * 0.5
	draw_line(Vector2(c, y0 - 10), Vector2(c, y1 + 6), S.AMBER, 2.5, true)
	draw_circle(Vector2(c, h), 17.0, S.AMBER, true, -1.0, true)
	for s in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([Vector2(c + s * 11, h), Vector2(c + s * 4, h - 6), Vector2(c + s * 4, h + 6)]), S.NAVY)
	_text("%d m" % roundi(cursor), Vector2(c, 27), 22, S.AMBER)


func _draw_strip() -> void:
	var cy := size.y * 0.5
	var a := size.x * 0.16
	var b := size.x * 0.76
	var x := lerpf(a, b, _strip)
	var r := 30.0
	draw_rect(Rect2(0, cy - r * 2.0, a, r * 4.0), Color("22282e"))
	_fiber(a, b, cy, r * 0.5, S.CYAN)
	draw_rect(Rect2(x, cy - r, b + r - x, r * 2.0), Color("e8b52c"))
	draw_rect(Rect2(x, cy - r, b + r - x, r * 0.45), Color("ffd766"))
	for s in [-1.0, 1.0]:
		draw_polyline(PackedVector2Array([Vector2(x, cy + s * r * 1.05), Vector2(x - r * 0.7, cy + s * r * 1.9),
			Vector2(x - r * 0.2, cy + s * r * 3.7)]), Color("ff5b4d"), r * 0.5, true)
	if _strip < 0.05:
		var k := fposmod(_t * 1.3, 1.0) * 30.0
		var q := Vector2(x + r * 1.5 + k, cy - r * 1.35)
		draw_line(q, q + Vector2(80, 0), S.TEXT, 3.0, true)
		draw_polyline(PackedVector2Array([q + Vector2(70, -8), q + Vector2(80, 0), q + Vector2(70, 8)]), S.TEXT, 3.0, true)


func _draw_cut() -> void:
	var c := size * 0.5
	var l := size.y * 0.37
	_fiber(0, size.x, c.y, 34.0, S.CYAN)
	var good := absf(_angle) < 4.5
	draw_colored_polygon(PackedVector2Array([c, c + Vector2(-0.09, -1).normalized() * l * 1.2, c + Vector2(0.09, -1).normalized() * l * 1.2]), Color(S.GREEN, 0.35))
	draw_set_transform(c, deg_to_rad(_angle))
	var col := S.GREEN if good else Color("e6edf1")
	draw_colored_polygon(PackedVector2Array([Vector2(-4, -l), Vector2(4, -l), Vector2(4, l * 0.9), Vector2(0, l * 1.15), Vector2(-4, l * 0.9)]), col)
	draw_rect(Rect2(-10, -l * 1.2, 20, l * 0.42), Color("c0392b"))
	draw_set_transform(Vector2.ZERO)
	_text("%d°" % roundi(90.0 + _angle), Vector2(size.x - 40, 34), 26, col)


func _draw_weld() -> void:
	var c := size * 0.5
	var r := 42.0
	var gap := _off.x if step == "align" else 0.0
	var dy := 0.0 if step == "done" else _off.y
	var lit := _touching or step != "align"
	draw_rect(Rect2(0, c.y + r + 14, c.x * 0.55, 10), Color("33434f"))
	draw_rect(Rect2(c.x * 1.45, c.y + r + 14, c.x * 0.55, 10), Color("33434f"))
	_fiber(0, c.x - gap * 0.5, c.y, r, S.CYAN)
	_fiber(c.x + gap * 0.5, size.x, c.y + dy, r, S.CYAN if lit else Color("c0443e"))
	if step == "align":
		draw_rect(Rect2(c.x - 4, c.y - r - 6, size.x, r * 2.0 + 12), S.GREEN if _touching else S.AMBER, false, 2.0)
		_text("Stykają się" if _touching else "Przeciągnij to włókno", Vector2(c.x * 1.5, maxf(24.0, c.y + dy - r - 14)), 20, S.GREEN if _touching else S.TEXT)
	elif step == "arc":
		if _heat > 0.03:
			for i in 9:
				draw_circle(c, (r * 2.0 * _heat + 14.0) * (1.0 - i / 9.0), Color(1.0, 0.55 + i * 0.05, 0.2 + i * 0.08, 0.13), true, -1.0, true)
		if holding:
			for col in [Color("b48cff"), Color.WHITE]:
				var p := PackedVector2Array([Vector2(c.x, c.y - r - 24)])
				for j in range(1, 8):
					p.append(Vector2(c.x + randf_range(-9, 9), c.y - r - 24 + (r * 2.0 + 48) * j / 8.0))
				p.append(Vector2(c.x, c.y + r + 24))
				draw_polyline(p, col, 5.0 if col != Color.WHITE else 2.0, true)
		for s in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, s * (r + 22)), c + Vector2(-10, s * (r + 56)), c + Vector2(10, s * (r + 56))]), Color("7d8b96"))
		var bar := Rect2(20, size.y - 24, size.x - 40, 13)
		draw_rect(bar, S.NAVY3)
		draw_rect(Rect2(bar.position.x + bar.size.x * 0.67, bar.position.y, bar.size.x * 0.16, bar.size.y), S.GREEN)
		draw_rect(Rect2(bar.position.x + bar.size.x * 0.93, bar.position.y, bar.size.x * 0.07, bar.size.y), S.RED)
		draw_rect(Rect2(bar.position.x + bar.size.x * _heat - 2, bar.position.y - 5, 5, bar.size.y + 10), Color.WHITE)
	else:
		draw_rect(Rect2(fposmod(_t * 260.0, size.x + 120.0) - 120.0, c.y - r * 0.13, 120, r * 0.26), Color(1, 1, 1, 0.85))
		_text(("%.2f dB" % loss).replace(".", ","), Vector2(c.x, c.y - r - 18), 32, S.GREEN if loss < 0.1 else S.AMBER)
