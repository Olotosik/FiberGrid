extends Control
## Znaczniki nad mapa: zgloszenia, stan domow, podpisy urzadzen, awarie, nazwy miejscowosci, postep prac.

const S := preload("res://ui/style.gd")
const Icon := preload("res://ui/icon.gd")
const Iso := preload("res://view/iso.gd")
const B := preload("res://core/balance.gd")
const LocalEvents := preload("res://core/local_events.gd")
const Orders := preload("res://core/orders.gd")

## Kolor konkurencji na mapie i w kartach.
const RIVAL := Color("9a3f86")

var sim: RefCounted
var map: RefCounted
var cam_pos := Vector2.ZERO
var zoom := 1.0
var preview := PackedVector2Array()
var preview_ok := true
var picked := 0
var picked_cable := 0
var net: Node2D
## Wolne dzialki pod HUB, widoczne przy wybranym narzedziu.
var plots: Array = []
## Urzadzenia od najwazniejszych, odswiezane razem z siecia (graph.version).
var _devices: Array = []
var _listed := -1
## Wezly wyroznione razem z kablami; pusty slownik: bez wyroznienia.
var focus_nodes := {}
var focus_on := false
var preview_to := ""
var _taken: Array = []
var hidden_incident := 0
var _t := 0.0
var _floats: Array = []
var _boxes: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func to_screen(world: Vector2, h := 0.0) -> Vector2:
	return (Iso.at(world, h) - cam_pos) * zoom + size * 0.5


func float_text(world: Vector2, text: String, color: Color) -> void:
	if _floats.size() < 24:
		_floats.append({"pos": world, "text": text, "color": color, "t": 0.0})


func _process(delta: float) -> void:
	_t += delta
	for f in _floats:
		f.t += delta
	_floats = _floats.filter(func(f: Dictionary) -> bool: return f.t < 1.8)
	queue_redraw()


func text(p: Vector2, s: String, fs: int, col: Color, font: Font = S.F_BOLD) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var q := p + Vector2(-w * 0.5, fs * 0.36)
	draw_string_outline(font, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(0.05, 0.1, 0.15, 0.85))
	draw_string(font, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _box(bg: Color, radius: int, border: Color) -> StyleBoxFlat:
	var key := [bg, radius, border]
	if not _boxes.has(key):
		_boxes[key] = S.box(bg, radius, border, 0)
	return _boxes[key]


func plate(p: Vector2, s: String, fs: int, bg: Color, col: Color, border := S.LINE) -> void:
	var w := S.F_SEMI.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := Rect2(p - Vector2(w * 0.5 + 9, fs * 0.72), Vector2(w + 18, fs * 1.44))
	draw_style_box(_box(bg, 6, border), r)
	draw_string(S.F_SEMI, p + Vector2(-w * 0.5, fs * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func badge(p: Vector2, icon: String, r: float, bg: Color, fg: Color) -> void:
	draw_circle(p, r + 2.5, Color(1, 1, 1, 0.9), true, -1.0, true)
	draw_circle(p, r, bg, true, -1.0, true)
	Icon.paint(self, icon, p - Vector2(r, r) * 0.68, r * 1.36 / 24.0, fg)


func _draw() -> void:
	if sim == null:
		return
	var screen := Rect2(Vector2.ZERO, size).grow(40.0)
	if preview.size() > 1:
		var pts := PackedVector2Array()
		for v in preview:
			pts.append(to_screen(v))
		draw_polyline(pts, Color(0.03, 0.07, 0.12, 0.75), 11.0, true)
		_dashes(pts, Color.WHITE if preview_ok else Color("ffd34d"))
		var end := pts[pts.size() - 1]
		for r in [15.0 + sin(_t * 4.0) * 2.0, 7.0]:
			draw_arc(end, r, 0.0, TAU, 32, Color.WHITE, 3.5, true)
			draw_arc(pts[0], r, 0.0, TAU, 32, Color.WHITE, 3.5, true)
	if picked_cable != 0 and not focus_on and sim.graph.edges.has(picked_cable):
		var e: Dictionary = sim.graph.edges[picked_cable]
		var line := PackedVector2Array()
		for v in e.path:
			line.append(to_screen(v, 6.5 if e.medium == B.Medium.AERIAL else 0.0))
		draw_polyline(line, Color(1, 1, 1, 0.35 + 0.2 * sin(_t * 4.0)), 13.0, true)
	_taken.clear()
	_draw_places(screen)
	_draw_pois(screen)
	if zoom > 1.0:
		_draw_clients(screen)
	if zoom > 1.6 and net != null and not focus_on:
		_draw_bundles(screen)
	_draw_plots(screen)
	_draw_devices(screen)
	_draw_work(screen)
	_draw_requests(screen)
	_draw_offers()
	_draw_order()
	_draw_incidents(screen)
	_draw_event(screen)
	_draw_disaster(screen)
	for f in _floats:
		var p := to_screen(f.pos, 10.0) - Vector2(0, 30.0 * f.t)
		if screen.has_point(p):
			text(p, f.text, 22, Color(f.color, clampf(2.4 - f.t * 1.4, 0.0, 1.0)))


## Ile kabli wisi razem, a z bliska takze dokad ida.
func _draw_bundles(screen: Rect2) -> void:
	for b in net.bundles:
		var p := to_screen(b.pos, b.h) + Vector2(0, -24)
		if not screen.has_point(p):
			continue
		var t := "%d %s" % [b.ids.size(), S.plural(b.ids.size(), "kabel", "kable", "kabli")]
		if zoom > 3.2:
			var to: Array = b.ids.map(func(id: int) -> String: return sim.graph.nodes[sim.graph.edges[id].b].name)
			t = "%d: %s" % [b.ids.size(), ", ".join(to.slice(0, 4)) + (" +%d" % (to.size() - 4) if to.size() > 4 else "")]
		plate(p, t, 16, Color(S.NAVY, 0.9), S.CYAN)


func _draw_places(screen: Rect2) -> void:
	if zoom < 1.7:
		for pl in map.places:
			var p := to_screen(pl.pos)
			if screen.has_point(p):
				text(p, pl.name, 30 if pl.type != "village" else 23, Color(1, 1, 1, 0.95))
	for i in map.regions.size():
		if i in sim.unlocked:
			continue
		var p := to_screen(map.regions[i].center) + Vector2(0, 46)
		if screen.has_point(p):
			badge(p + Vector2(0, -2), "lock", 19, S.NAVY2, S.AMBER)
			plate(p + Vector2(0, 40), "%s · %s" % [map.regions[i].name, B.money_text(map.regions[i].cost)], 20, Color(S.NAVY, 0.92), S.TEXT)


## Charakterystyczne miejsca: kosciol, szkola, urzad, sklepy.
func _draw_pois(screen: Rect2) -> void:
	for p in map.pois:
		if zoom < [99.0, 4.2, 2.3, 1.5][p.weight]:
			continue
		var q := to_screen(p.pos, 13.0)
		var o: Dictionary = sim.orders.current
		if o.get("kind", "") in ["fete", "wifi"] and o.state != "offer" and p.pos.distance_to(Vector2(o.x, o.y)) < 40.0:
			continue
		# Pod znacznikami klientow i ofert, zeby nazwa byla czytelna.
		if screen.has_point(q) and not sim.contracts.offers.keys().any(func(id: int) -> bool: return offer_point(id).distance_to(q) < 70.0):
			plate(q + Vector2(0, 30), p.name, 16, Color("f7f3e8"), Color("2b3a48"), Color(0.17, 0.23, 0.28, 0.35))


func _draw_clients(screen: Rect2) -> void:
	var r := clampf(zoom * 3.0, 6.0, 13.0)
	for id in sim.rival.homes:
		var q := to_screen(map.clients[id].pos, 11.0)
		if screen.has_point(q):
			if r < 8.0 or focus_on:
				draw_circle(q, r * 0.6, Color(RIVAL, 0.5 if focus_on else 1.0), true, -1.0, true)
			else:
				badge(q, "mole", r, RIVAL, Color.WHITE)
	for id in sim.subscribers:
		var c: Dictionary = map.clients[id]
		var p := to_screen(c.pos, 11.0)
		if not screen.has_point(p):
			continue
		var s: Dictionary = sim.subscribers[id]
		var n: Dictionary = sim.graph.nodes[s.node]
		var col := S.GREEN
		if not n.online:
			col = S.RED
		elif n.rerouted or n.margin < B.WEAK_MARGIN_DB or s.sat < 45.0:
			col = Color("e09a1e")
		if focus_on and not focus_nodes.has(n.id):
			draw_circle(p, 4.0, Color(col, 0.45), true, -1.0, true)
			continue
		if s.has("big"):
			badge(p, "contract" if n.online else "close", maxf(r, 10.0) + 3.0, Color("7a4fc0") if n.online else S.RED, Color.WHITE)
		elif r < 8.0:
			draw_circle(p, r * 0.7, col, true, -1.0, true)
		else:
			badge(p, "wifi" if n.online else "close", r, col, Color.WHITE)
		if s.has("flats"):
			var info := "%d/%d mieszkań" % [s.units, s.total]
			if not s.wait.is_empty():
				info += " · czeka %d" % s.wait.size()
			var iw := S.F_SEMI.get_string_size(info, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 22.0
			_taken.append(Rect2(p + Vector2(-iw * 0.5, -r - 27), Vector2(iw, 27)))
			plate(p + Vector2(0, -r - 14), info, 17, Color(S.NAVY, 0.94), S.AMBER if not s.wait.is_empty() else S.TEXT)


func _draw_devices(screen: Rect2) -> void:
	if _listed != sim.graph.version:
		_listed = sim.graph.version
		_devices = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind != B.Kind.CLIENT)
		_devices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.kind < b.kind)
	var wide := screen.grow(400.0)
	for n in _devices:
		if not wide.has_point(to_screen(n.pos)):
			continue
		var tall: float = {B.Kind.HUB: net.hub_height(n) if net != null else 25.0, B.Kind.POP: 19.0}.get(n.kind, 14.0)
		var p := to_screen(n.pos, tall)
		if not screen.has_point(p):
			continue
		var big: bool = n.kind in [B.Kind.HUB, B.Kind.POP]
		if zoom < 0.9 and not big:
			draw_circle(to_screen(n.pos), 4.0, S.CYAN if n.online else S.RED, true, -1.0, true)
			continue
		var total: int = sim.graph.ports_total(n)
		var used: int = sim.graph.ports_used(n.id)
		var label: String = n.name if big else "%s   %d/%d" % [n.name, used, total]
		var border := S.LINE
		var boosts: bool = n.kind == B.Kind.POP and not n.down and sim.graph.boosting.has(n.id)
		if not n.online and not boosts:
			border = S.RED
		elif picked == n.id:
			border = S.CYAN
		elif used >= total:
			border = S.AMBER
		var fs := 20 if big else 17
		var w := S.F_SEMI.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 22.0
		for up in 4:
			var r := Rect2(p - Vector2(w * 0.5, fs * 0.8), Vector2(w, fs * 1.6))
			if not _taken.any(func(o: Rect2) -> bool: return o.intersects(r)):
				break
			p.y -= 30.0
		_taken.append(Rect2(p - Vector2(w * 0.5, fs * 0.8), Vector2(w, fs * 1.6)))
		var faded: bool = focus_on and not focus_nodes.has(n.id) and picked != n.id
		if faded and not big:
			plate(p, label, fs, Color(S.NAVY, 0.45), Color(S.TEXT, 0.45), Color(border, 0.4))
		else:
			plate(p, label, fs, Color(S.NAVY, 0.92), S.TEXT if n.online or boosts else Color("ff9d97"), border)


func _draw_work(screen: Rect2) -> void:
	for c in sim.jobs.crews:
		if c.state != "work" or not c.job.kind in ["edge", "pole", "flats", "szafa"]:
			continue
		var m: Dictionary = sim.jobs.smooth_state(c, sim.step_offset())
		var p := to_screen(m.pos, 14.0 if c.job.kind == "pole" else 12.0) - Vector2(0, 26 if c.job.kind == "pole" else 14)
		if not screen.has_point(p):
			continue
		var label := "%s  %d%%" % [c.who.first + ": " + ("słup" if c.job.kind == "pole" else "mieszkania" if c.job.kind == "flats" else "szafa" if c.job.kind == "szafa" else "kabel" if c.type == "aerial" else "przekop"), int(m.k * 100)]
		var wide := maxf(160.0, S.F_SEMI.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 22.0)
		var r := Rect2(p - Vector2(wide * 0.5, 24), Vector2(wide, 46))
		draw_style_box(_box(Color(S.NAVY, 0.94), 8, S.LINE), r)
		draw_string(S.F_SEMI, r.position + Vector2(10, 21), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, S.TEXT)
		draw_rect(Rect2(r.position + Vector2(10, 30), Vector2(wide - 20.0, 7)), Color(0, 0, 0, 0.4))
		draw_rect(Rect2(r.position + Vector2(10, 30), Vector2((wide - 20.0) * m.k, 7)), S.AMBER)


func _draw_requests(screen: Rect2) -> void:
	for id in sim.requests:
		var c: Dictionary = map.clients[id]
		var p := to_screen(c.pos, 12.0) - Vector2(0, 15 + sin(_t * 2.4 + id % 7) * 3.5)
		if not screen.has_point(p):
			continue
		var left: float = clampf((sim.requests[id].expires - sim.time_s) / B.REQUEST_LIFETIME_S, 0.0, 1.0)
		var r := 17.0 if zoom > 0.9 else 12.0
		draw_colored_polygon(PackedVector2Array([p + Vector2(-7, r - 3), p + Vector2(7, r - 3), p + Vector2(0, r + 11)]), Color.WHITE)
		badge(p, "wifi", r, S.AMBER if left > 0.25 else Color("f07b3a"), S.NAVY)
		draw_arc(p, r + 1.0, -PI / 2, -PI / 2 + TAU * left, 28, S.NAVY, 3.0, true)
		if zoom > 3.3:
			plate(p + Vector2(0, -r - 16), "Blok, %d mieszkań" % c.units if c.kind == 1 else B.PLANS[sim.requests[id].plan].name, 16, Color(S.NAVY, 0.92), S.TEXT)
	if zoom > 0.9:
		for id in map.sites:
			if map.sites[id] < 2:
				var q := to_screen(map.lots[id].pos, 11.0)
				if screen.has_point(q):
					badge(q, "shovel", 12.0, Color("d9883a"), Color.WHITE)
	for id in sim.pending:
		var p := to_screen(map.clients[id].pos, 12.0)
		if screen.has_point(p):
			badge(p, "crew", 11.0, Color("6f8798"), Color.WHITE)


func _draw_incidents(screen: Rect2) -> void:
	for i in sim.incidents.active.values():
		if i.id == hidden_incident:
			continue
		var p := to_screen(i.pos, 18.0) - Vector2(0, 26)
		if not screen.has_point(p):
			var m := size * 0.5
			var d := p - m
			var k := minf((m.x - 60.0) / maxf(absf(d.x), 1.0), (m.y - 130.0) / maxf(absf(d.y), 1.0))
			p = m + d * k
		badge(p, "alert", 20.0 + sin(_t * 6.0) * 2.0, S.RED, Color.WHITE)
		if i.dispatched:
			var j: Dictionary = sim.jobs.find("incident", i.id)
			if not j.is_empty():
				plate(p + Vector2(0, 38), "Ekipa " + (S.time_text(j.eta) if j.active else "czeka"), 17, Color(S.NAVY, 0.94), S.AMBER)


func _draw_plots(screen: Rect2) -> void:
	for s in plots:
		var p := to_screen(s.pos)
		if screen.has_point(p):
			if zoom < 1.1:
				draw_circle(p, 6.0, Color(0.02, 0.2, 0.08, 0.8), true, -1.0, true)
				draw_circle(p, 4.5, Color(0.35, 0.95, 0.45), true, -1.0, true)
			else:
				plate(p, B.money_text(s.price), 17, Color("14522f"), Color("d6ffe0"), Color(0.4, 0.95, 0.55))


## Okolica, w ktora uderzy albo uderzyl zywiol.
func _draw_disaster(screen: Rect2) -> void:
	var d: Dictionary = sim.disaster.current
	if d.is_empty():
		return
	var ring := PackedVector2Array()
	for i in 65:
		ring.append(to_screen(d.pos + Vector2.from_angle(i * TAU / 64.0) * B.DISASTER_REACH_M))
	draw_polyline(ring, Color(1.0, 0.45, 0.25, 0.55 + 0.2 * sin(_t * 3.0)), 4.0, true)
	if d.phase == "warn":
		var p := to_screen(d.pos)
		if screen.has_point(p):
			badge(p, d.kind, 24.0, Color("b5482a"), Color.WHITE)
			plate(p + Vector2(0, 42), "za " + S.time_text(maxf(0.0, d.until - sim.time_s)), 19, Color(S.NAVY, 0.94), Color("ffd0c4"))


func _draw_event(screen: Rect2) -> void:
	var e: Dictionary = sim.events.current
	if e.is_empty():
		return
	var p := to_screen(Vector2(e.x, e.y), 16.0) - Vector2(0, 22)
	if screen.has_point(p):
		badge(p, "party", 19.0, Color("7a4fc0"), Color.WHITE)
		plate(p + Vector2(0, 36), LocalEvents.TYPES[e.type].title, 18, Color(S.NAVY, 0.94), Color("e2d0ff"))


## Miejsce teczki z oferta. Poza ekranem znacznik trzyma sie krawedzi.
func offer_point(id: int) -> Vector2:
	return _edge_point(to_screen(map.clients[id].pos, 14.0) - Vector2(0, 24))


func order_point() -> Vector2:
	var o: Dictionary = sim.orders.current
	return to_screen(Vector2(o.x, o.y), {"fete": 24.0, "wifi": 17.0}.get(o.kind, 12.0)) - Vector2(0, 62)


func _edge_point(p: Vector2) -> Vector2:
	if Rect2(Vector2.ZERO, size).grow(-20.0).has_point(p):
		return p
	var m := size * 0.5
	var d := p - m
	return m + d * minf((m.x - 60.0) / maxf(absf(d.x), 1.0), (m.y - 140.0) / maxf(absf(d.y), 1.0))


func _draw_offers() -> void:
	for id in sim.contracts.offers:
		if sim.pending.has(id):
			continue
		var o: Dictionary = sim.contracts.offers[id]
		var p := offer_point(id) + Vector2(0, sin(_t * 2.6 + id % 5) * 3.0)
		badge(p, "contract", 21.0, Color("7a4fc0"), Color.WHITE)
		var total := B.BIG_OFFER_S if o.state == "new" else B.BIG_BUILD_S
		draw_arc(p, 23.0, -PI / 2, -PI / 2 + TAU * clampf((o.until - sim.time_s) / total, 0.0, 1.0), 30, S.AMBER, 3.5, true)
		plate(p + Vector2(0, 38), o.name + (" · umowa" if o.state == "new" else " · podłącz"), 17, Color(S.NAVY, 0.94), Color("e2d0ff"))


func _draw_order() -> void:
	var o: Dictionary = sim.orders.current
	if o.is_empty():
		return
	var p := order_point() + Vector2(0, sin(_t * 2.6) * 3.0)
	# Poza ekranem wystarczy przycisk na panelu po lewej.
	if not Rect2(Vector2.ZERO, size).grow(30.0).has_point(p):
		return
	var t: Dictionary = Orders.TYPES[o.kind]
	badge(p, t.icon, 22.0, Color("1f8a6d"), Color.WHITE)
	var total: float = B.ORDER_OFFER_S if o.state == "offer" else o.get("span", o.total) if o.state == "on" else o.total
	draw_arc(p, 24.0, -PI / 2, -PI / 2 + TAU * clampf((o.until - sim.time_s) / total, 0.0, 1.0), 30, S.RED if o.late else S.AMBER, 3.5, true)
	plate(p + Vector2(0, 39), "Zlecenie" if o.state == "offer" else t.title, 17, Color(S.NAVY, 0.94), Color("b9f5de"))


## Przerywana linia plynaca od mufy do domu.
func _dashes(pts: PackedVector2Array, col: Color) -> void:
	const ON := 16.0
	const ALL := 27.0
	var at := -fmod(_t * 30.0, ALL)
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var l := a.distance_to(pts[i])
		if l < 0.01:
			continue
		var d := (pts[i] - a) / l
		var x := at
		while x < l:
			if x + ON > 0.0:
				draw_line(a + d * maxf(x, 0.0), a + d * minf(x + ON, l), col, 5.0, true)
			x += ALL
		at = x - l - (ALL if x - ALL + ON > l else 0.0)
