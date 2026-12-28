extends Node2D
## Rysuje siec: kable z animowanym swiatlem, urzadzenia, ekipy i miejsca awarii. Tylko czyta stan gry.

const Iso := preload("res://view/iso.gd")
const Shapes := preload("res://view/shapes.gd")
const Builder := preload("res://view/chunk_builder.gd")
const B := preload("res://core/balance.gd")
const Sprites := preload("res://view/sprites.gd")
const LocalEvents := preload("res://core/local_events.gd")
const FiberShader := preload("res://view/fiber.gdshader")

const TINT := {
	"ok": Color(0.16, 0.93, 1.0), "reroute": Color(1.0, 0.72, 0.15), "weak": Color(1.0, 0.62, 0.2),
	"bad": Color(1.0, 0.25, 0.22), "cut": Color(1.0, 0.18, 0.2), "dark": Color(0.72, 0.2, 0.24),
	"standby": Color(0.95, 0.75, 0.3, 0.6), "building": Color(1.0, 0.86, 0.35),
}
## Przylacza domow maja spokojniejszy kolor niz linie glowne.
const DROP_TINT := Color(0.5, 0.7, 1.0, 0.85)
const CREW_VAN := {"aerial": "vc", "ground": "va", "service": "vb"}

var sim: RefCounted
var map: RefCounted
var _edges: Dictionary = {}
var _materials: Dictionary = {}
var _trenches := Node2D.new()
var _poles := Node2D.new()
var _bare: Dictionary = {}
var _masts: Array = []
## Wiazki kabli na wspolnych slupach: [{ids, pos, h}].
var bundles: Array = []
var _lanes_dirty := true
const LANE_PX := 8.0
const LANE_NEAR_M := 5.0
const LANE_CELL := 48.0
var _cables := Node2D.new()
var _devices := Node2D.new()
var _actors := Node2D.new()
var _zoom := 1.0
var _time := 0.0
## Zegar animacji robot: staje na pauzie i przyspiesza razem z gra (najwyzej dwukrotnie).
var speed := 1.0
var _work_t := 0.0
## Material mapy: slupy stawiane przez gracza wygladaja jak te z mapy.
var map_material: ShaderMaterial
## Tryb montera: {hide: awaria ukryta na czas pomiaru, probe: punkt pomiaru, van: pozycja busa albo null, dir}.
var repair := {}
var ghost := {}
## Podswietlone slupy przy wieszaniu mufy: Array [pozycja].
var pole_marks: Array = []
## Wolne dzialki pod HUB (map_data.hub_sites) przy wybranym narzedziu.
var plots: Array = []
## Miejsce -> czy to dzialka pod siedzibe. Przegladanie calej listy w kazdej klatce kosztowalo kilkadziesiat ms.
var _plot_known: Dictionary = {}
var _stale := false
var snow := false:
	set(v):
		if v != snow:
			snow = v
			_devices.queue_redraw()
var _angles: Dictionary = {}
var _delta := 0.0
var _glow := Node2D.new()
var _glow_dirty := true
## Domy z obrazkow (map_view.models).
var models: Dictionary = {}
var night := 0.0
## Wyroznione kable: {} gdy nic, inaczej {edges: {id: true}}. Reszta sieci przygasa.
var focus := {}


func setup(simulation: RefCounted, map_data: RefCounted) -> void:
	sim = simulation
	map = map_data
	for n in [_trenches, _glow, _poles, _cables, _devices, _actors]:
		add_child(n)
	_devices.draw.connect(_draw_devices)
	Sprites.load_table()
	for i in Sprites.pages.size() + 1:
		var g := ShaderMaterial.new()
		g.shader = preload("res://view/glow.gdshader")
		if i < Sprites.pages.size():
			g.set_shader_parameter("mask", Sprites.pages[i][1])
		else:
			g.set_shader_parameter("own_mask", 1.0)
		var n := Node2D.new()
		n.material = g
		n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		n.draw.connect(_draw_glow.bind(i))
		_glow.add_child(n)
	# Kafle z domami maja z_index rosnacy z numerem, okna musza byc nad nimi.
	_glow.z_index = 200
	_actors.draw.connect(_draw_actors)
	_actors.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	Sprites.load_work()
	# Kilka zmian w jednej klatce odswieza widok raz.
	sim.graph.topology_changed.connect(func() -> void: _stale = true)
	sim.edge_added.connect(func(_id: int) -> void: refresh())
	sim.edge_removed.connect(_drop_edge)
	sim.poles_changed.connect(_refresh_masts)
	_refresh_masts()
	refresh()


## 0 dzien, 1 noc. Urzadzenia i ekipy lekko ciemnieja, okna klientow swieca.
func set_night(v: float) -> void:
	night = v
	_glow.visible = v > 0.02
	for n in _glow.get_children():
		n.material.set_shader_parameter("night", v)
	var dim := Color.WHITE.lerp(Color(0.62, 0.7, 0.9), v)
	_devices.modulate = dim
	_devices.queue_redraw()
	_actors.modulate = Color.WHITE.lerp(Color(0.8, 0.85, 0.96), v)


func mark_glow() -> void:
	_glow_dirty = true


func _draw_glow(page: int) -> void:
	var ci: Node2D = _glow.get_child(page)
	for id in sim.subscribers:
		if not models.has(id):
			continue
		var sheet: int = Sprites.pages.size() if Sprites.near.has(models[id][0]) else (Sprites.table[models[id][0]][3] if Sprites.table.has(models[id][0]) else -1)
		if sheet != page:
			continue
		var n: Dictionary = sim.graph.nodes[sim.subscribers[id].node]
		if n.online:
			Sprites.draw(ci, models[id][0], models[id][1], models[id][2], TINT.ok)


func _drop_edge(id: int) -> void:
	if _edges.has(id):
		for n in _edges[id].nodes:
			n.queue_free()
		_edges.erase(id)
		_lanes_dirty = true


func refresh() -> void:
	_stale = false
	for id in _edges.keys():
		if not sim.graph.edges.has(id):
			_drop_edge(id)
	for e in sim.graph.edges.values():
		if not _edges.has(e.id) or _edges[e.id].flow != e.flow:
			_drop_edge(e.id)
			_make_edge(e)
		var v: Dictionary = _edges[e.id]
		var dim: bool = not focus.is_empty() and not focus.edges.has(e.id)
		var solo: bool = focus.get("solo", 0) == e.id
		if v.signal != e.signal or v.dim != dim or v.solo != solo:
			v.solo = solo
			v.signal = e.signal
			v.dim = dim
			v.cable.material = _material(e.signal, v.drop, e.medium == B.Medium.BURIED, e.id, v.length, dim, solo)
	if _lanes_dirty:
		_lanes_dirty = false
		_update_lanes()
	_devices.queue_redraw()
	_glow_dirty = true


# --- wiazki ---

## Kable biegnace ta sama trasa dostaja osobne pasy. Kolejnosc trzyma kabel o najnizszym numerze,
## wiec pasy nie zamieniaja sie miejscami na zakretach.
func _update_lanes() -> void:
	var spans: Array = []
	var grid := {}
	for id in _edges:
		var v: Dictionary = _edges[id]
		if v.drop:
			continue
		for i in range(1, v.line.size()):
			var a: Vector2 = v.line[i - 1]
			var b: Vector2 = v.line[i]
			if a.distance_to(b) < 1.0:
				continue
			var s := {"id": id, "i": i - 1, "a": a, "b": b, "dir": (b - a).normalized(), "mid": (a + b) * 0.5, "air": v.air, "with": {id: (b - a).normalized()}}
			var r := Rect2(a, Vector2.ZERO).expand(b).grow(LANE_NEAR_M)
			for x in range(floori(r.position.x / LANE_CELL), floori(r.end.x / LANE_CELL) + 1):
				for y in range(floori(r.position.y / LANE_CELL), floori(r.end.y / LANE_CELL) + 1):
					grid.get_or_add(Vector2i(x, y), []).append(spans.size())
			spans.append(s)
	for s in spans:
		for k in grid.get(Vector2i((s.mid / LANE_CELL).floor()), []):
			var t: Dictionary = spans[k]
			if t.id == s.id or t.air != s.air or absf(s.dir.cross(t.dir)) > 0.3:
				continue
			if Geometry2D.get_closest_point_to_segment(s.mid, t.a, t.b).distance_to(s.mid) < LANE_NEAR_M:
				s.with[t.id] = t.dir
				t.with[s.id] = s.dir
	var lanes := {}
	var groups := {}
	for s in spans:
		var ids: Array = s.with.keys()
		ids.sort()
		var side := 1.0 if s.dir.dot(s.with[ids[0]]) >= 0.0 else -1.0
		lanes.get_or_add(s.id, {})[s.i] = (ids.find(s.id) - (ids.size() - 1) * 0.5) * side
		lanes[s.id]["n%d" % s.i] = ids.size()
		if ids.size() > 1 and s.id == ids[0]:
			groups.get_or_add(ids, []).append(s.mid)
	bundles.clear()
	for ids in groups:
		var mids: Array = groups[ids]
		bundles.append({"ids": ids, "pos": mids[mids.size() / 2], "h": 6.8 if _edges[ids[0]].air else 0.0})
	for id in _edges:
		var v: Dictionary = _edges[id]
		var l: Dictionary = lanes.get(id, {})
		if v.drop or l.hash() == v.lanes:
			continue
		v.lanes = l.hash()
		v.cable.mesh = ArrayMesh.new()
		v.cable.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _fiber_arrays(v.pts, v.spans, l, v.flow < 0)[0])


## Wiazka najblizej kabla: numery kabli albo pusta tablica.
func bundle_of(id: int, pos: Vector2) -> Array:
	var best: Array = []
	var bd := INF
	for b in bundles:
		if id in b.ids:
			var d := pos.distance_to(b.pos)
			if d < bd:
				bd = d
				best = b.ids
	return best


func _material(signal_name: String, drop: bool, buried: bool, edge_id: int, length: float, dim: bool, solo := false) -> ShaderMaterial:
	var building := signal_name == "building"
	var key: Variant = [signal_name, drop, buried, edge_id if building else 0, dim, solo]
	if not building and _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = FiberShader
	m.set_shader_parameter("tint", DROP_TINT if drop and signal_name == "ok" else TINT[signal_name])
	m.set_shader_parameter("fade", 0.22 if dim else 1.0)
	m.set_shader_parameter("dash", 1.0 if buried or signal_name in ["standby", "building"] else 0.0)
	m.set_shader_parameter("speed", 0.0 if signal_name in ["cut", "dark", "standby", "building", "bad"] else 30.0)
	m.set_shader_parameter("glow", 0.35 if signal_name in ["dark", "standby"] else 1.0)
	# Material jest wspolny dla wielu kabli, wiec dlugosc liczy sie tylko w budowie.
	m.set_shader_parameter("length_m", length if building else 1e6)
	m.set_shader_parameter("progress", 0.0 if building else 1.0)
	m.set_shader_parameter("solo", 1.0 if solo else 0.0)
	m.set_meta("drop", drop)
	_set_width(m)
	if not building:
		_materials[key] = m
	return m


func _set_width(m: ShaderMaterial) -> void:
	var px := 4.6 if m.get_meta("drop") else 10.5
	m.set_shader_parameter("lane_gap", maxf(LANE_PX / _zoom, 0.55))
	m.set_shader_parameter("half_width", maxf(px / _zoom, 0.45 if m.get_meta("drop") else 1.0))


func set_zoom(z: float) -> void:
	if absf(z - _zoom) < 0.01 * _zoom:
		return
	_zoom = z
	for m in _materials.values():
		_set_width(m)
	for v in _edges.values():
		if v.signal == "building":
			_set_width(v.cable.material)
	_poles.visible = z > 0.8


func _node_height(id: int) -> float:
	match int(sim.graph.nodes[id].kind):
		B.Kind.SPLIT8, B.Kind.SPLIT16:
			return 7.2
		B.Kind.CLIENT:
			return 3.4
	return 6.0


## Gotowe slupy gracza. Te w budowie rysuje _draw_devices.
func _refresh_masts() -> void:
	for n in _masts:
		n.queue_free()
	_masts.clear()
	_bare.clear()
	var list: Array = sim.poles.values().filter(func(p: Dictionary) -> bool: return p.ready)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.x + a.pos.y < b.pos.x + b.pos.y)
	if not list.is_empty():
		var bld := Builder.new()
		for p in list:
			bld.sprite("pd", Iso.at(p.pos), 1.0, Color.WHITE)
		var m := _mesh_node(bld._take(), _poles)
		m.material = map_material
		_masts.append(m)
	_devices.queue_redraw()


func _make_edge(e: Dictionary) -> void:
	var drop: bool = sim.graph.nodes[e.b].kind == B.Kind.CLIENT
	var pts := PackedVector2Array()
	var nodes: Array = []
	var line := PackedVector2Array(e.path)
	var of := PackedInt32Array()
	if e.medium == B.Medium.AERIAL:
		var supports: Array = [[e.path[0], _node_height(e.a)]]
		var own := PackedVector2Array()
		var last := 0.0
		var chain: Array = map.poles_near_path(e.path, 9.0)
		chain.append([e.length, null])
		var late: Array = sim.poles.values().filter(func(p: Dictionary) -> bool: return p.ready and e.id < p.since).map(func(p: Dictionary) -> Vector2: return p.pos)
		for c in chain:
			if c[1] != null and c[1] in late:
				continue
			var gap: float = c[0] - last
			if c[1] != null and (gap < 20.0 or e.length - c[0] < 9.0):
				continue
			var extra := int(gap / 58.0)
			for k in extra:
				var at: float = last + gap * (k + 1) / (extra + 1)
				var p: Vector2 = sim.jobs.point_at(e.path, at / e.length)
				var q: Vector2 = sim.jobs.point_at(e.path, minf(1.0, (at + 1.0) / e.length))
				var dir := (q - p).normalized()
				p += Vector2(-dir.y, dir.x) * (3.6 if not drop else 0.0)
				own.append(p)
				supports.append([p, 7.7])
			if c[1] != null:
				supports.append([c[1], 7.7])
				last = c[0]
		supports.append([e.path[e.path.size() - 1], _node_height(e.b)])
		line = PackedVector2Array(supports.map(func(x: Array) -> Vector2: return x[0]))
		for i in range(1, supports.size()):
			var a: Vector2 = supports[i - 1][0]
			var b: Vector2 = supports[i][0]
			var span := a.distance_to(b)
			var steps := clampi(int(span / 7.0), 2, 14)
			for s in steps + (1 if i == supports.size() - 1 else 0):
				var t := float(s) / steps
				var h := lerpf(supports[i - 1][1], supports[i][1], t) - minf(span * 0.035, 1.9) * 4.0 * t * (1.0 - t)
				pts.append(Iso.at(a.lerp(b, t), h))
				of.append(i - 1)
		if not own.is_empty():
			var bld := Builder.new()
			for p in own:
				bld.sprite("pd", Iso.at(p), 1.0, Color.WHITE)
			var poles := _mesh_node(bld._take(), _poles)
			poles.material = map_material
			nodes.append(poles)
	else:
		pts = Iso.path(e.path)
		for i in pts.size():
			of.append(mini(i, pts.size() - 2))
		var bld := Builder.new()
		bld.strip(e.path, 0.45 if drop else 0.8, Color(0.36, 0.27, 0.18, 0.6))
		nodes.append(_mesh_node(bld._take(), _trenches))
	if e.flow < 0:
		pts.reverse()
		of.reverse()
	var r := _fiber_arrays(pts)
	var cable := _mesh_node(r[0], _cables)
	nodes.append(cable)
	_edges[e.id] = {"nodes": nodes, "cable": cable, "signal": "", "dim": false, "solo": false, "flow": e.flow, "drop": drop, "length": r[1],
		"pts": pts, "spans": of, "line": line, "air": e.medium == B.Medium.AERIAL, "lanes": 0}
	_lanes_dirty = true


func _mesh_node(arrays: Array, parent: Node2D) -> MeshInstance2D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var n := MeshInstance2D.new()
	n.mesh = mesh
	parent.add_child(n)
	return n


## spans: numer przesla kazdego punktu, lanes: pas na przesle; back: punkty ida od konca trasy.
func _fiber_arrays(p: PackedVector2Array, spans := PackedInt32Array(), lanes := {}, back := false) -> Array:
	var v := PackedVector2Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var idx := PackedInt32Array()
	var dist := 0.0
	for i in p.size():
		if i > 0:
			dist += p[i - 1].distance_to(p[i])
		var a := p[maxi(i - 1, 0)]
		var b := p[mini(i + 1, p.size() - 1)]
		var n := (b - a).orthogonal().normalized()
		var lane := 0.0
		var slim := 1.0
		if not lanes.is_empty():
			lane = lanes.get(spans[i], 0.0)
			slim = 0.0 if lanes.get("n%d" % spans[i], 1) > 1 else 1.0
			# Na slupie pas przechodzi lagodnie w pas nastepnego przesla.
			var other := i + 1 if back else i - 1
			if other >= 0 and other < p.size() and spans[other] != spans[i]:
				lane = (lane + lanes.get(spans[other], 0.0)) * 0.5
			lane *= -1.0 if back else 1.0
		for s in [1.0, -1.0]:
			v.append(p[i])
			c.append(Color(n.x * s * 0.5 + 0.5, n.y * s * 0.5 + 0.5, clampf(lane / 16.0 + 0.5, 0.0, 1.0), slim))
			u.append(Vector2(dist, s))
		if i > 0:
			var k := i * 2
			idx.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_INDEX] = idx
	return [arr, dist]


func _process(delta: float) -> void:
	if _stale and sim != null:
		refresh()
	_time += delta
	_work_t += delta * minf(speed, 2.0)
	_delta = delta
	if sim == null:
		return
	for c in sim.jobs.crews:
		if c.state == "work" and c.job.kind == "edge" and _edges.has(c.job.ref):
			_edges[c.job.ref].cable.material.set_shader_parameter("progress", sim.jobs.smooth_state(c, sim.step_offset()).k)
	_actors.queue_redraw()
	if _glow_dirty and night > 0.02:
		_glow_dirty = false
		for n in _glow.get_children():
			n.queue_redraw()
	if not ghost.is_empty():
		_devices.queue_redraw()


func set_focus(f: Dictionary) -> void:
	focus = f
	refresh()


func signal_color(n: Dictionary) -> Color:
	if n.kind == B.Kind.POP and not n.down and sim.graph.boosting.has(n.id):
		return TINT.ok
	if not n.online:
		return TINT.bad
	if n.rerouted or n.margin < B.WEAK_MARGIN_DB or B.SPLIT_PORTS.has(int(n.kind)) and sim.graph.house_margin(n.id) < B.WEAK_MARGIN_DB:
		return TINT.reroute
	return TINT.ok


## Promien okregu na mapie: Iso skraca oba kierunki tak, ze kolo o promieniu r ma polowe szerokosci r * 1.2247.
const RANGE_R := B.POP_RANGE_M * 1.2247


## Obrazek siedziby: poziom, rusztowanie w trakcie rozbudowy i wersja zimowa (tools/art/hub.py).
func _hub_sprite(n: Dictionary) -> String:
	var up: bool = sim.growing.has(n.id)
	return "hub%d%d%s" % [n.level + int(up), int(up), "z" if snow else ""]


## Stara gra mogla miec HUB przy drodze, gdzie duza siedziba by sie nie zmiescila.
func _on_plot(pos: Vector2) -> bool:
	if not _plot_known.has(pos):
		_plot_known[pos] = _find_plot(pos)
	return _plot_known[pos]


func _find_plot(pos: Vector2) -> bool:
	return map != null and Sprites.near.has("hub10") and not map.hub_site_near(pos, 1.0, range(map.regions.size())).is_empty()


func hub_height(n: Dictionary) -> float:
	return [14.0, 18.0, 23.0, 30.0, 33.0][clampi(n.level - 1, 0, 4)] if _on_plot(n.pos) else 25.0


func _draw_plots() -> void:
	if plots.is_empty():
		return
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var lines := PackedVector2Array()
	var h := B.HUB_HALF_M
	for s in plots:
		var q: Array = [Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)].map(func(o: Vector2) -> Vector2: return Iso.at(s.pos + o))
		var k := pts.size()
		pts.append_array(PackedVector2Array(q))
		for i in 4:
			cols.append(Color(0.2, 0.95, 0.4, 0.38))
			lines.append_array([q[i], q[(i + 1) % 4]])
		idx.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
	RenderingServer.canvas_item_add_triangle_array(_devices.get_canvas_item(), idx, pts, cols)
	_devices.draw_multiline(lines, Color(0.25, 1.0, 0.45, 0.95), 0.8)


func _draw_devices() -> void:
	_draw_plots()
	for id in focus.get("pops", []):
		if sim.graph.nodes.has(id):
			Shapes.ellipse(_devices, Iso.at(sim.graph.nodes[id].pos), RANGE_R, Color(TINT.ok, 0.08))
			Shapes.ellipse(_devices, Iso.at(sim.graph.nodes[id].pos), RANGE_R, Color(TINT.ok, 0.8), 0.8)
	var list: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind != B.Kind.CLIENT)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.x + a.pos.y < b.pos.x + b.pos.y)
	for n in list:
		if n.kind in [B.Kind.SPLIT8, B.Kind.SPLIT16] and _needs_pole(n):
			_devices.draw_line(Iso.at(n.pos), Iso.at(n.pos, 8.4), Color("70503a"), 0.42)
		if n.kind == B.Kind.HUB and _on_plot(n.pos):
			var look := _hub_sprite(n)
			Sprites.draw(_devices, look, Iso.at(n.pos))
			var lit := "n" + look.trim_suffix("z")
			if night > 0.02 and Sprites.near.has(lit):
				Sprites.draw(_devices, lit, Iso.at(n.pos), 1.0, Color(1.7, 1.5, 1.15, night * 0.9))
			continue
		_draw_device(n.kind, n.pos, n.level, signal_color(n))
	for id in sim.poles:
		var p: Dictionary = sim.poles[id]
		if not p.ready and not _being_raised(id):
			_devices.draw_dashed_line(Iso.at(p.pos), Iso.at(p.pos, 8.4), Color(1.0, 0.8, 0.3, 0.9), 0.5, 1.2)
			Shapes.ellipse(_devices, Iso.at(p.pos), 2.4, Color(1.0, 0.8, 0.3, 0.5))
	for p in pole_marks:
		Shapes.ellipse(_devices, Iso.at(p), 3.2, Color(1.0, 0.75, 0.2, 0.55), 0.7)
		_devices.draw_line(Iso.at(p), Iso.at(p, 8.4), Color(1.0, 0.8, 0.3), 0.55)
	if not ghost.is_empty():
		var col := Color(0.4, 1.0, 0.6) if ghost.ok else Color(1.0, 0.35, 0.3)
		if ghost.kind == B.Kind.POP:
			Shapes.ellipse(_devices, Iso.at(ghost.pos), RANGE_R, Color(col, 0.1))
			Shapes.ellipse(_devices, Iso.at(ghost.pos), RANGE_R, Color(col, 0.9), 1.0)
		Shapes.ellipse(_devices, Iso.at(ghost.pos), 11.0 + sin(_time * 5.0), Color(col, 0.35))
		if ghost.kind == B.Kind.HUB and _on_plot(ghost.pos):
			Sprites.draw(_devices, "hub10z" if snow else "hub10", Iso.at(ghost.pos), 1.0, Color(0.8, 1.0, 0.85, 0.85))
			return
		if ghost.kind < 0:
			_devices.draw_line(Iso.at(ghost.pos), Iso.at(ghost.pos, 8.6), col, 0.8)
			_devices.draw_line(Iso.at(ghost.pos, 8.0) - Vector2(1.6, 0), Iso.at(ghost.pos, 8.0) + Vector2(1.6, 0), col, 0.6)
			return
		_draw_device(ghost.kind, ghost.pos, 1, col)


func _being_raised(id: int) -> bool:
	return sim.jobs.crews.any(func(c: Dictionary) -> bool: return c.state == "work" and c.job.kind == "pole" and c.job.ref == id)


## Mufa ze starszego zapisu moze wisiec tam, gdzie mapa nie ma juz slupa. Wtedy rysujemy go razem z nia.
func _needs_pole(n: Dictionary) -> bool:
	if not _bare.has(n.id):
		_bare[n.id] = map.nearest_pole(n.pos, 2.5).is_empty()
	return _bare[n.id]


func _draw_device(kind: int, pos: Vector2, level: int, col: Color) -> void:
	match kind:
		B.Kind.HUB:
			Shapes.hub(_devices, pos, level, col)
		B.Kind.POP:
			Shapes.pop(_devices, pos, level, col)
		_:
			Shapes.splitter(_devices, pos, col, kind == B.Kind.SPLIT16)


func _draw_actors() -> void:
	var s := clampf(4.6 / _zoom, 1.25, 7.0)
	if not sim.events.current.is_empty():
		_draw_event(sim.events.current)
	_draw_orders()
	if not repair.is_empty():
		_draw_repair(s)
	for i in sim.incidents.active.values():
		if repair.get("hide", 0) == i.id:
			continue
		var c := Iso.at(i.pos)
		var wave := fposmod(_time * 0.8, 1.0)
		for k in 3:
			var w := fposmod(wave + k / 3.0, 1.0)
			Shapes.ellipse(_actors, c, (8.0 + 30.0 * w) * maxf(1.0, s * 0.6), Color(1.0, 0.2, 0.2, (1.0 - w) * 0.75), 2.2 / _zoom)
		Shapes.ellipse(_actors, c, 13.0, Color(1.0, 0.15, 0.12, 0.16 + 0.08 * sin(_time * 6.0)))
		match i.type:
			"excavator":
				Shapes.excavator(_actors, i.pos, _time)
			"marten":
				Shapes.marten(_actors, i.pos, _time)
			"line_break", "snowstorm":
				Shapes.fallen_line(_actors, i.pos, i.type == "snowstorm")
			"flood":
				Shapes.ellipse(_actors, c, 9.0, Color(0.36, 0.42, 0.4, 0.75))
				Shapes.ellipse(_actors, c, 5.0 + 2.0 * sin(_time * 2.0), Color(0.75, 0.85, 0.85, 0.5), 0.3)
	for c in sim.jobs.crews:
		if c.state == "idle":
			continue
		var m: Dictionary = sim.jobs.smooth_state(c, sim.step_offset())
		# Skret pojazdu narasta stopniowo, zamiast przeskakiwac na zakretach.
		var want: float = m.dir.angle()
		var now: float = lerp_angle(_angles.get(c.id, want), want, 1.0 - exp(-_delta * 9.0))
		_angles[c.id] = now
		if c.state == "work" and _zoom >= WORK_ZOOM and _draw_work(c, m):
			continue
		Shapes.van(_actors, m.pos, Vector2.from_angle(now), CREW_VAN[c.type], s)


## Od tego przyblizenia widac cale stanowisko pracy, dalej sam samochod.
const WORK_ZOOM := 1.5
const TRENCH_M := 11.0


## Kopanie rowu i stawianie slupa. Zwraca false, gdy to zlecenie nie ma wlasnej animacji.
func _draw_work(c: Dictionary, m: Dictionary) -> bool:
	if c.job.kind == "pole":
		Sprites.draw(_actors, "slup%d" % clampi(int(m.k * 30.0), 0, 29), Iso.at(c.job.pos), 1.2)
		return true
	if c.job.kind != "edge" or c.type != "ground" or c.job.path.size() < 2:
		return false
	var path: PackedVector2Array = c.job.path
	var length: float = sim.jobs.path_length(path)
	var at: float = length * m.k
	var line := PackedVector2Array()
	var from := maxf(0.0, at - TRENCH_M)
	# Punkty co 1.4 m w stalych miejscach trasy, zeby urobek nie jechal razem z koparka.
	line.append(sim.jobs.point_at(path, from / length))
	var step := ceilf(from / 1.4) * 1.4 + 0.01
	while step < at:
		line.append(sim.jobs.point_at(path, step / length))
		step += 1.4
	line.append(m.pos)
	var dir: Vector2 = Vector2.from_angle(_angles[c.id])
	# Samochod stoi obok trasy, kawalek od wezla, zeby nie parkowac na HUB-ie.
	var spot := minf(16.0, length * 0.5) / length
	var stand: Vector2 = sim.jobs.point_at(path, spot)
	var along: Vector2 = (sim.jobs.point_at(path, minf(1.0, spot + 2.0 / length)) - sim.jobs.point_at(path, maxf(0.0, spot - 2.0 / length))).normalized()
	Shapes.van(_actors, stand + Vector2(-along.y, along.x) * 4.5, along, CREW_VAN[c.type], 1.1)
	Shapes.digging(_actors, line, dir, _work_t, clampf(6.5 / _zoom, 1.5, 2.3))
	return true


## Scena imprezy, punkty Wi-Fi i zerwana linia sasiada.
func _draw_orders() -> void:
	for id in sim.orders.spots:
		if sim.graph.nodes.has(id):
			Shapes.hotspot(_actors, sim.graph.nodes[id].pos, sim.graph.nodes[id].online, _time)
	var o: Dictionary = sim.orders.current
	if o.is_empty():
		return
	var at := Vector2(o.x, o.y)
	match o.kind:
		"fete":
			if o.state != "offer":
				if o.state == "on":
					_draw_event({"x": at.x + 15.0, "y": at.y + 15.0, "phase": "on", "type": "fete"})
				Sprites.draw(_actors, "scena%d" % (int(_time * 2.0) % 2 if o.state == "on" else 0), Iso.at(at), 1.5)
		"wifi":
			if o.state != "offer":
				Shapes.hotspot(_actors, at, o.state == "on" and sim.graph.nodes.has(o.node) and sim.graph.nodes[o.node].online, _time)
		"help":
			if repair.get("hide_order", false):
				return
			var wave := fposmod(_time * 0.8, 1.0)
			Shapes.ellipse(_actors, Iso.at(at), 6.0 + 16.0 * wave, Color(1.0, 0.75, 0.2, (1.0 - wave) * 0.7), 1.4 / _zoom + 0.3)
			Shapes.fallen_line(_actors, at, false)


## Miejsce wydarzenia: kolorowy krag, ludzie, a noca swiatla.
func _draw_event(e: Dictionary) -> void:
	var w := Vector2(e.x, e.y)
	var on: bool = e.phase == "on"
	var c := Iso.at(w)
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)
	Shapes.ellipse(_actors, c, 27.0, Color(0.73, 0.5, 1.0, 0.13 + 0.07 * pulse))
	Shapes.ellipse(_actors, c, 27.0, Color(0.8, 0.62, 1.0, 0.9), 0.7)
	if night > 0.05:
		Shapes.ellipse(_actors, c, 24.0, Color(1.0, 0.9, 0.62, 0.3 * night))
	const COAT := [Color("d9483b"), Color("2f8fd0"), Color("f0b429"), Color("f4f1e8"), Color("4d9a50"), Color("8a5bc0"), Color("e0803a")]
	var people: Array = []
	for i in 34 if on else 12:
		var a := i * 2.399 + sin(_time * 0.25 + i) * 0.12
		var r := 5.0 + 17.0 * sqrt((i + 0.5) / 34.0)
		people.append([w + Vector2(cos(a), sin(a)) * r, i])
	people.sort_custom(func(p: Array, q: Array) -> bool: return p[0].x + p[0].y < q[0].x + q[0].y)
	for p in people:
		var hop := absf(sin(_time * 5.0 + p[1] * 1.7)) * (0.7 if on and p[1] % 3 == 0 else 0.0)
		var f: Vector2 = Iso.at(p[0], hop)
		Shapes.ellipse(_actors, Iso.at(p[0]), 0.7, Color(0, 0, 0, 0.25))
		_actors.draw_line(f, f + Vector2(0, -1.5), COAT[p[1] % COAT.size()], 0.95)
		_actors.draw_circle(f + Vector2(0, -2.1), 0.48, Color("f0c9a4"), true, -1.0, true)
	if on and e.type != "school":
		# Konfetti nad glowami.
		for i in 26:
			var t := fposmod(_time * 0.35 + i * 0.137, 1.0)
			var q := c + Vector2(sin(i * 12.9 + _time) * 20.0, -20.0 + 18.0 * t + cos(i * 7.1) * 6.0)
			_actors.draw_rect(Rect2(q, Vector2(0.8, 0.8)), Color(COAT[i % COAT.size()], 1.0 - t))


func _draw_repair(s: float) -> void:
	if repair.get("probe") != null:
		var p := Iso.at(repair.probe)
		var k := maxf(1.0, 3.0 / _zoom)
		Shapes.ellipse(_actors, p, (6.0 + sin(_time * 5.0)) * k, Color("ffbe3d"), 1.0 * k)
		_actors.draw_line(p, p + Vector2(0, -15) * k, Color("ffbe3d"), 1.0 * k, true)
		_actors.draw_circle(p + Vector2(0, -16) * k, 2.6 * k, Color("ffbe3d"), true, -1.0, true)
	if repair.get("van") != null:
		Shapes.van(_actors, repair.van, repair.dir, "vb", s)
