extends RefCounted
## Wyznaczanie tras kabli i dojazdow ekip po prawdziwej sieci drog.

const B := preload("res://core/balance.gd")
const MapData := preload("res://world/map_data.gd")
const CELL := 128.0
const CLASS_WEIGHT := [1.0, 1.0, 1.0, 1.0, 1.35, 1.6]
const PRIVATE_CLASS := 4

var map: MapData
var nodes := PackedVector2Array()
## {a, b, cls, len, miss, region, path}
var edges: Array = []
var _astar := AStar2D.new()
var _between: Dictionary = {}
var _grid: Dictionary = {}
var _parcels_of_edge: Dictionary = {}


func _init(m: MapData) -> void:
	map = m


func load_all() -> bool:
	var d = MapData.read_file("roads.bin")
	if d == null:
		return false
	nodes.resize(d.n.size())
	_astar.reserve_space(d.n.size())
	for i in d.n.size():
		nodes[i] = Vector2(d.n[i][0], d.n[i][1]) * 0.1
		_astar.add_point(i, nodes[i])
	for i in d.e.size():
		var r: Array = d.e[i]
		var e := {"a": int(r[0]), "b": int(r[1]), "cls": int(r[2]), "len": r[3] * 0.1, "miss": int(r[4]),
			"region": int(r[5]), "path": MapData.to_points(r[6])}
		edges.append(e)
		if e.a != e.b:
			var key := _key(e.a, e.b)
			if not _between.has(key) or _weight(edges[_between[key]]) > _weight(e):
				_between[key] = i
			_astar.connect_points(e.a, e.b)
		var p: PackedVector2Array = e.path
		var cells := {}
		for k in range(1, p.size()):
			var steps := int(p[k - 1].distance_to(p[k]) / 40.0) + 1
			for s in steps + 1:
				cells[Vector2i(p[k - 1].lerp(p[k], float(s) / steps) / CELL)] = true
		for c in cells:
			if not _grid.has(c):
				_grid[c] = PackedInt32Array()
			_grid[c].append(i)
	return true


func _key(a: int, b: int) -> int:
	return mini(a, b) * 100000 + maxi(a, b)


func _weight(e: Dictionary) -> float:
	return e.len * CLASS_WEIGHT[e.cls]


## Najblizszy punkt drogi: {edge, along, point, dist} albo {}.
func nearest_road(pos: Vector2, max_dist: float, max_class := 5) -> Dictionary:
	var best := {}
	var bd := max_dist
	var a := Vector2i((pos - Vector2(max_dist, max_dist)) / CELL)
	var b := Vector2i((pos + Vector2(max_dist, max_dist)) / CELL)
	var seen := {}
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			for i in _grid.get(Vector2i(x, y), PackedInt32Array()):
				if seen.has(i):
					continue
				seen[i] = true
				var e: Dictionary = edges[i]
				if e.cls > max_class:
					continue
				var acc := 0.0
				var p: PackedVector2Array = e.path
				for k in range(1, p.size()):
					var q := Geometry2D.get_closest_point_to_segment(pos, p[k - 1], p[k])
					var d := q.distance_to(pos)
					if d < bd:
						bd = d
						best = {"edge": i, "along": acc + p[k - 1].distance_to(q), "point": q, "dist": d}
					acc += p[k - 1].distance_to(p[k])
	return best


static func slice(p: PackedVector2Array, from: float, to: float) -> PackedVector2Array:
	var rev := from > to
	var lo := minf(from, to)
	var hi := maxf(from, to)
	var out := PackedVector2Array()
	var acc := 0.0
	for k in range(1, p.size()):
		var d := p[k - 1].distance_to(p[k])
		if d <= 0.0:
			continue
		if acc + d >= lo and acc <= hi:
			var s := p[k - 1].lerp(p[k], clampf((lo - acc) / d, 0.0, 1.0))
			var t := p[k - 1].lerp(p[k], clampf((hi - acc) / d, 0.0, 1.0))
			_append(out, s)
			_append(out, t)
		acc += d
	if rev:
		out.reverse()
	return out


static func _append(p: PackedVector2Array, v: Vector2) -> void:
	if p.is_empty() or p[p.size() - 1].distance_squared_to(v) > 0.01:
		p.append(v)


static func _join(p: PackedVector2Array, q: PackedVector2Array) -> void:
	for v in q:
		_append(p, v)


static func length_of(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in range(1, p.size()):
		s += p[i - 1].distance_to(p[i])
	return s


## Trasa po drogach: {path, edges, len} miedzy dwoma punktami na drogach.
func _road_path(ra: Dictionary, rb: Dictionary, blocked: Dictionary) -> Dictionary:
	var ea: Dictionary = edges[ra.edge]
	var eb: Dictionary = edges[rb.edge]
	if ra.edge == rb.edge:
		var p := slice(ea.path, ra.along, rb.along)
		return {"path": p, "edges": [[ra.edge, absf(ra.along - rb.along)]]}
	var cut: Array = []
	for i in blocked:
		var e: Dictionary = edges[i]
		if e.a != e.b and _astar.are_points_connected(e.a, e.b) and _between[_key(e.a, e.b)] == i:
			_astar.disconnect_points(e.a, e.b)
			cut.append(e)
	var best := INF
	var out := {}
	var la := length_of(ea.path)
	var lb := length_of(eb.path)
	for sa in [[ea.a, ra.along], [ea.b, la - ra.along]]:
		for sb in [[eb.a, rb.along], [eb.b, lb - rb.along]]:
			var ids := _astar.get_id_path(sa[0], sb[0])
			if ids.is_empty():
				continue
			var total: float = sa[1] * CLASS_WEIGHT[ea.cls] + sb[1] * CLASS_WEIGHT[eb.cls]
			for k in range(1, ids.size()):
				total += _weight(edges[_between[_key(ids[k - 1], ids[k])]])
			if total < best:
				best = total
				out = {"ids": ids, "sa": sa, "sb": sb}
	for e in cut:
		_astar.connect_points(e.a, e.b)
	if out.is_empty():
		return {}
	var path := PackedVector2Array()
	var used: Array = [[ra.edge, out.sa[1]]]
	_join(path, slice(ea.path, ra.along, 0.0 if out.sa[0] == ea.a else la))
	for k in range(1, out.ids.size()):
		var i: int = _between[_key(out.ids[k - 1], out.ids[k])]
		var q: PackedVector2Array = edges[i].path
		if edges[i].a != out.ids[k - 1]:
			q = q.duplicate()
			q.reverse()
		_join(path, q)
		used.append([i, edges[i].len])
	_join(path, slice(eb.path, 0.0 if out.sb[0] == eb.a else lb, rb.along))
	used.append([rb.edge, out.sb[1]])
	return {"path": path, "edges": used}


## Trasa kabla wzdluz drog. own: dzialki, ktorych wlascicieli nie trzeba pytac (np. zamawiajacy klient).
func along_roads(a: Vector2, b: Vector2, medium: int, drop: bool, own: Array = [], refused: Array = []) -> Dictionary:
	var ra := nearest_road(a, 160.0)
	var rb := nearest_road(b, 160.0)
	if ra.is_empty() or rb.is_empty():
		return {}
	var r := _road_path(ra, rb, _edges_on_parcels(refused, a, b))
	if r.is_empty() or r.path.size() < 1:
		return {}
	var path := PackedVector2Array([a])
	_join(path, r.path)
	_append(path, b)
	if path.size() < 2:
		return {}
	var parcels := {}
	for stub in [PackedVector2Array([a, ra.point]), PackedVector2Array([rb.point, b])]:
		for id in map.private_parcels_crossed(stub):
			parcels[id] = true
	var missing := 0.0
	for u in r.edges:
		var e: Dictionary = edges[u[0]]
		missing += e.miss * clampf(u[1] / maxf(e.len, 1.0), 0.0, 1.0)
		if e.cls >= PRIVATE_CLASS and u[1] > 1.0:
			for id in _edge_parcels(u[0]):
				parcels[id] = true
	return _finish(path, medium, drop, parcels, own, int(roundf(missing)), "Wzdłuż dróg")


## Trasa na skroty, przez dzialki.
func direct(a: Vector2, b: Vector2, medium: int, drop: bool, own: Array = []) -> Dictionary:
	var path := PackedVector2Array([a, b])
	var parcels := {}
	for id in map.private_parcels_crossed(path):
		parcels[id] = true
	var poles := 0 if drop and a.distance_to(b) < 60.0 else int(a.distance_to(b) / B.POLE_SPACING_M)
	return _finish(path, medium, drop, parcels, own, poles, "Na skróty")


func _finish(path: PackedVector2Array, medium: int, drop: bool, parcels: Dictionary, own: Array,
		missing: int, label: String) -> Dictionary:
	for id in own:
		parcels.erase(id)
	var length := length_of(path)
	var total := int(length / B.POLE_SPACING_M)
	var aerial := medium == B.Medium.AERIAL
	# Slupy gracza stojace przy trasie zastepuja te, ktore trzeba by dostawic. Dzierzawy za nie nie ma.
	var mine := 0
	if aerial and not map.own_poles.is_empty():
		for p in map.poles_near_path(path, B.POLE_REACH_M):
			mine += int(map.own_poles.has(p[1]))
	var fresh := maxi(0, missing - mine)
	return {
		"path": path, "length": length, "medium": medium, "drop": drop, "parcels": parcels.keys(), "label": label,
		"own_poles": fresh if aerial else 0, "poles": maxi(0, total - maxi(missing, mine)) if aerial and not drop else 0,
	}


func _edge_parcels(i: int) -> Array:
	if not _parcels_of_edge.has(i):
		_parcels_of_edge[i] = map.private_parcels_crossed(edges[i].path)
	return _parcels_of_edge[i]


## Drogi prywatne na dzialkach, ktorych wlasciciele odmowili (szukane w okolicy trasy).
func _edges_on_parcels(refused: Array, a: Vector2, b: Vector2) -> Dictionary:
	var out := {}
	if refused.is_empty():
		return out
	var r := Rect2(a, Vector2.ZERO).expand(b).grow(300.0)
	var c0 := Vector2i(r.position / CELL)
	var c1 := Vector2i(r.end / CELL)
	for x in range(c0.x, c1.x + 1):
		for y in range(c0.y, c1.y + 1):
			for i in _grid.get(Vector2i(x, y), PackedInt32Array()):
				if edges[i].cls < PRIVATE_CLASS or out.has(i):
					continue
				for id in _edge_parcels(i):
					if id in refused:
						out[i] = true
						break
	return out


## Dojazd ekipy; przy braku drogi zwraca pusta tablice (wtedy ekipa jedzie prosto).
func crew_path(a: Vector2, b: Vector2) -> PackedVector2Array:
	var ra := nearest_road(a, 200.0)
	var rb := nearest_road(b, 200.0)
	if ra.is_empty() or rb.is_empty():
		return PackedVector2Array()
	var r := _road_path(ra, rb, {})
	if r.is_empty():
		return PackedVector2Array()
	var path := PackedVector2Array([a])
	_join(path, r.path)
	_append(path, b)
	return path
