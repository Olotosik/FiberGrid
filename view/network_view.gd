extends Node2D
## Rysuje siec: kable z animowanym swiatlem, urzadzenia, ekipy i miejsca awarii. Tylko czyta stan gry.

const Iso := preload("res://view/iso.gd")
const Shapes := preload("res://view/shapes.gd")
const Builder := preload("res://view/chunk_builder.gd")
const B := preload("res://core/balance.gd")
const FiberShader := preload("res://view/fiber.gdshader")

const TINT := {
	"ok": Color(0.16, 0.93, 1.0), "reroute": Color(1.0, 0.72, 0.15), "weak": Color(1.0, 0.62, 0.2),
	"bad": Color(1.0, 0.25, 0.22), "cut": Color(1.0, 0.18, 0.2), "dark": Color(0.72, 0.2, 0.24),
	"standby": Color(0.95, 0.75, 0.3, 0.6), "building": Color(1.0, 0.86, 0.35),
}
const CREW_VAN := {"aerial": "vc", "ground": "va", "service": "vb"}

var sim: RefCounted
var map: RefCounted
var _edges: Dictionary = {}
var _materials: Dictionary = {}
var _trenches := Node2D.new()
var _poles := Node2D.new()
var _cables := Node2D.new()
var _devices := Node2D.new()
var _actors := Node2D.new()
var _zoom := 1.0
var _time := 0.0
## Material mapy: slupy stawiane przez gracza wygladaja jak te z mapy.
var map_material: ShaderMaterial
var ghost := {}
## Podswietlone slupy przy wieszaniu mufy: Array [pozycja].
var pole_marks: Array = []
var _angles: Dictionary = {}
var _delta := 0.0


func setup(simulation: RefCounted, map_data: RefCounted) -> void:
	sim = simulation
	map = map_data
	for n in [_trenches, _poles, _cables, _devices, _actors]:
		add_child(n)
	_devices.draw.connect(_draw_devices)
	_actors.draw.connect(_draw_actors)
	sim.graph.topology_changed.connect(refresh)
	sim.edge_added.connect(func(_id: int) -> void: refresh())
	sim.edge_removed.connect(_drop_edge)
	refresh()


func _drop_edge(id: int) -> void:
	if _edges.has(id):
		for n in _edges[id].nodes:
			n.queue_free()
		_edges.erase(id)


func refresh() -> void:
	for id in _edges.keys():
		if not sim.graph.edges.has(id):
			_drop_edge(id)
	for e in sim.graph.edges.values():
		if not _edges.has(e.id) or _edges[e.id].flow != e.flow:
			_drop_edge(e.id)
			_make_edge(e)
		var v: Dictionary = _edges[e.id]
		if v.signal != e.signal:
			v.signal = e.signal
			v.cable.material = _material(e.signal, v.drop, e.medium == B.Medium.BURIED, e.id, v.length)
	_devices.queue_redraw()


func _material(signal_name: String, drop: bool, buried: bool, edge_id: int, length: float) -> ShaderMaterial:
	var building := signal_name == "building"
	var key: Variant = [signal_name, drop, buried, edge_id if building else 0]
	if not building and _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = FiberShader
	m.set_shader_parameter("tint", TINT[signal_name])
	m.set_shader_parameter("dash", 1.0 if buried or signal_name in ["standby", "building"] else 0.0)
	m.set_shader_parameter("speed", 0.0 if signal_name in ["cut", "dark", "standby", "building", "bad"] else 30.0)
	m.set_shader_parameter("glow", 0.35 if signal_name in ["dark", "standby"] else 1.0)
	m.set_shader_parameter("length_m", length)
	m.set_shader_parameter("progress", 0.0 if building else 1.0)
	m.set_meta("drop", drop)
	_set_width(m)
	if not building:
		_materials[key] = m
	return m


func _set_width(m: ShaderMaterial) -> void:
	var px := 5.5 if m.get_meta("drop") else 9.0
	m.set_shader_parameter("half_width", maxf(px / _zoom, 0.55 if m.get_meta("drop") else 0.9))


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


func _make_edge(e: Dictionary) -> void:
	var drop: bool = sim.graph.nodes[e.b].kind == B.Kind.CLIENT
	var pts := PackedVector2Array()
	var nodes: Array = []
	if e.medium == B.Medium.AERIAL:
		var supports: Array = [[e.path[0], _node_height(e.a)]]
		var own := PackedVector2Array()
		var last := 0.0
		var chain: Array = map.poles_near_path(e.path, 9.0)
		chain.append([e.length, null])
		for c in chain:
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
		for i in range(1, supports.size()):
			var a: Vector2 = supports[i - 1][0]
			var b: Vector2 = supports[i][0]
			var span := a.distance_to(b)
			var steps := clampi(int(span / 7.0), 2, 14)
			for s in steps + (1 if i == supports.size() - 1 else 0):
				var t := float(s) / steps
				var h := lerpf(supports[i - 1][1], supports[i][1], t) - minf(span * 0.035, 1.9) * 4.0 * t * (1.0 - t)
				pts.append(Iso.at(a.lerp(b, t), h))
		if not own.is_empty():
			var bld := Builder.new()
			for p in own:
				bld.sprite("pd", Iso.at(p), 1.0, Color.WHITE)
			var poles := _mesh_node(bld._take(), _poles)
			poles.material = map_material
			nodes.append(poles)
	else:
		pts = Iso.path(e.path)
		var bld := Builder.new()
		bld.strip(e.path, 0.45 if drop else 0.8, Color(0.36, 0.27, 0.18, 0.6))
		nodes.append(_mesh_node(bld._take(), _trenches))
	if e.flow < 0:
		pts.reverse()
	var r := _fiber_arrays(pts)
	var cable := _mesh_node(r[0], _cables)
	nodes.append(cable)
	_edges[e.id] = {"nodes": nodes, "cable": cable, "signal": "", "flow": e.flow, "drop": drop, "length": r[1]}


func _mesh_node(arrays: Array, parent: Node2D) -> MeshInstance2D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var n := MeshInstance2D.new()
	n.mesh = mesh
	parent.add_child(n)
	return n


func _fiber_arrays(p: PackedVector2Array) -> Array:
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
		for s in [1.0, -1.0]:
			v.append(p[i])
			c.append(Color(n.x * s * 0.5 + 0.5, n.y * s * 0.5 + 0.5, 0, 1))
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
	_time += delta
	_delta = delta
	if sim == null:
		return
	for c in sim.jobs.crews:
		if c.state == "work" and c.job.kind == "edge" and _edges.has(c.job.ref):
			_edges[c.job.ref].cable.material.set_shader_parameter("progress", sim.jobs.smooth_state(c, sim.step_offset()).k)
	_actors.queue_redraw()
	if not ghost.is_empty():
		_devices.queue_redraw()


func signal_color(n: Dictionary) -> Color:
	if not n.online:
		return TINT.bad
	if n.rerouted or n.margin < B.WEAK_MARGIN_DB:
		return TINT.reroute
	return TINT.ok


func _draw_devices() -> void:
	var list: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind != B.Kind.CLIENT)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.x + a.pos.y < b.pos.x + b.pos.y)
	for n in list:
		_draw_device(n.kind, n.pos, n.level, signal_color(n))
	for p in pole_marks:
		Shapes.ellipse(_devices, Iso.at(p), 3.2, Color(1.0, 0.75, 0.2, 0.55), 0.7)
		_devices.draw_line(Iso.at(p), Iso.at(p, 8.4), Color(1.0, 0.8, 0.3), 0.55)
	if not ghost.is_empty():
		var col := Color(0.4, 1.0, 0.6) if ghost.ok else Color(1.0, 0.35, 0.3)
		Shapes.ellipse(_devices, Iso.at(ghost.pos), 11.0 + sin(_time * 5.0), Color(col, 0.35))
		_draw_device(ghost.kind, ghost.pos, 1, col)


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
	for i in sim.incidents.active.values():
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
	for c in sim.jobs.crews:
		if c.state == "idle":
			continue
		var m: Dictionary = sim.jobs.smooth_state(c, sim.step_offset())
		# Skret pojazdu narasta stopniowo, zamiast przeskakiwac na zakretach.
		var want: float = m.dir.angle()
		var now: float = lerp_angle(_angles.get(c.id, want), want, 1.0 - exp(-_delta * 9.0))
		_angles[c.id] = now
		Shapes.van(_actors, m.pos, Vector2.from_angle(now), CREW_VAN[c.type], s)
