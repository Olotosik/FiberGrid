extends RefCounted
## Zamienia dane kafla na dwie siatki trojkatow (teren i obiekty). Dziala w watku roboczym.

const Iso := preload("res://view/iso.gd")
const MapData := preload("res://world/map_data.gd")
const Sprites := preload("res://view/sprites.gd")

const AREA_COLOR := [Color("e2dc9c"), Color("b9d38a"), Color("a9cd7c"), Color("c9c9c6"), Color("7fb069"),
	Color("5fb3dc"), Color("9ed07a"), Color("c98263"), Color("6fb84e")]
const AREA_SNOW := [0.95, 0.9, 0.9, 0.7, 0.8, 0.35, 0.9, 0.5, 0.9]
const AREA_AUTUMN := [0.35, 0.3, 0.12, 0.0, 0.45, 0.0, 0.15, 0.0, 0.05]
const GRASS := Color("a4ca78")
const ROAD_W := [9.0, 8.0, 7.0, 5.6, 3.6, 2.6, 3.2]
const ROAD_COLOR := [Color("5b626b"), Color("626971"), Color("6a7078"), Color("747a82"), Color("a39d90"),
	Color("c3ab7f"), Color("5d5650")]
const WALLS := [Color("f3e6c8"), Color("efe9dd"), Color("e8d3a4"), Color("d9c7ae"), Color("c98a6b"), Color("f0dcc0")]
const ROOFS := [Color("b5533c"), Color("a3452f"), Color("55606b"), Color("414b57"), Color("8a5a3c"), Color("6d3f33")]
## Nawierzchnie: asfalt, kostka, zwir, bieznia, kort, boisko zielone, piasek, murawa, murawa w pasy, niebieska.
const YARD_COLOR := [Color("8f959b"), Color("cbc7bd"), Color("cfc0a1"), Color("7d828c"), Color("c4605a"), Color("6fae93"),
	Color("e3d3a6"), Color("7dbb58"), Color("72b04e"), Color("6fa3cf")]
const YARD_SNOW := [0.35, 0.45, 0.6, 0.6, 0.6, 0.6, 0.7, 0.9, 0.9, 0.4]
const PLANTS := [Color("5f9a3f"), Color("7fb04a"), Color("4a8538"), Color("93b85c")]
const BLOOM := [Color("e2574c"), Color("f2c14e"), Color("f4f0e6"), Color("c66bb0"), Color("e88b3c")]
const FENCE_COLOR := [Color("8c989c"), Color("a87c4f"), Color("4f7d3a"), Color("5b5550"), Color("4a5258")]
const FENCE_H := [1.35, 1.15, 1.6, 1.3, 1.3]
## Numer strony w UV dla obrazka wlasnego kafla (patrz map.gdshader).
const NEAR_SHEET := 4
const GLASS := Color("4b6b86")

var verts := PackedVector2Array()
var cols := PackedColorArray()
var uvs := PackedVector2Array()
## Domy narysowane obrazkiem: numer budynku -> [model, miejsce, skala]. Noca swieca w nich okna klientow.
var models: Dictionary = {}
var _origin := Vector2.ZERO
## Domy z obrazka tego kafla: {size, s: {numer: wycinek}}.
var _near: Dictionary = {}
## Odcinki rzek i potokow kafla, zeby posadzic przy nich wierzby.
var _streams: Array = []


## sites: budowy nowych domow na tym kaflu (MapData.sites_in_chunk).
func build(c: Vector2i, chunk_m: float, sites: Array = [], cleared: Array = []) -> Dictionary:
	var d = MapData.read_file("chunks/%d_%d.bin" % [c.x, c.y])
	if d == null:
		return {}
	_add_sites(d, sites)
	if not cleared.is_empty():
		_clear_trees(d, cleared)
	_origin = Iso.at(Vector2(c) * chunk_m)
	_ground(d, c, chunk_m)
	var ground := _take()
	_near = Sprites.read_near(c)
	_objects(d)
	return {"ground": ground, "objects": _take(), "models": models, "near": _near, "lookup": MapData.parse_lookup(d)}


## HUB i POP sa rysowane nad mapa, wiec drzewo stojace za nimi wygladaloby, jakby roslo z dachu.
func _clear_trees(d: Dictionary, cleared: Array) -> void:
	var keep: Array = []
	for i in range(0, d.t.size(), 3):
		var p := Iso.at(Vector2(d.t[i], d.t[i + 1]) * 0.1)
		if not cleared.any(func(q: Vector2) -> bool:
				var e := p - Iso.at(q)
				return absf(e.x) < 17.0 and e.y > -19.0 and e.y < 10.0):
			keep.append_array([d.t[i], d.t[i + 1], d.t[i + 2]])
	d.t = keep


func _add_sites(d: Dictionary, sites: Array) -> void:
	for s in sites:
		var done: bool = s[1] == 2
		# Obrazki etapow maja numery id + 1 (fundamenty) i id + 2 (mury).
		d.b.append([s[0] if done else s[0] + 1 + s[1], s[6], (4 if s[6] == 1 else 1) if s[1] > 0 else 0, [], s[3], s[2]])
		if not d.has("v"):
			d.v = []
		d.v.append([1 if done else 2] + s[4])
		var keep: Array = []
		var plot := MapData.to_points(s[3])
		var way := MapData.to_points(s[4])
		var area: PackedVector2Array = Geometry2D.offset_polygon(plot, 3.5)[0]
		for i in range(0, d.t.size(), 3):
			var p := Vector2(d.t[i], d.t[i + 1]) * 0.1
			if not Geometry2D.is_point_in_polygon(p, area) and not Geometry2D.is_point_in_polygon(p, way):
				keep.append_array([d.t[i], d.t[i + 1], d.t[i + 2]])
		d.t = keep
		for p in d.p:
			if str(p[0]) == s[5]:
				p[1] = int(p[1]) | 4


func _take() -> Array:
	if verts.is_empty():
		return []
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_TEX_UV] = uvs
	verts = PackedVector2Array()
	cols = PackedColorArray()
	uvs = PackedVector2Array()
	return a


func tri(a: Vector2, b: Vector2, c: Vector2, col: Color, uv := Vector2.ZERO) -> void:
	verts.append(a - _origin)
	verts.append(b - _origin)
	verts.append(c - _origin)
	for i in 3:
		cols.append(col)
		uvs.append(uv)


## Obrazek z atlasu. Punkt "at" to srodek podstawy modelu w ukladzie sceny.
func sprite(name: String, at: Vector2, scale: float, tint: Color, wall := 0) -> void:
	var s: Array = Sprites.table[name]
	_picture(s, int(s[3]), Sprites.pages[s[3]][2], at, scale, tint, wall)


func _picture(s: Array, sheet: int, size: Vector2, at: Vector2, scale: float, tint: Color, wall: int) -> void:
	var p: Vector2 = at + s[1] * scale - _origin
	var e: Vector2 = p + s[2] * scale
	var r: Rect2 = s[0]
	# UV.x mowi tez, z ktorej strony atlasu czytac.
	var page := Vector2(2 + 2 * sheet, 0)
	var u := page + r.position / size
	var v := page + r.end / size
	verts.append_array([p, Vector2(e.x, p.y), e, p, e, Vector2(p.x, e.y)])
	uvs.append_array([u, Vector2(v.x, u.y), v, u, v, Vector2(u.x, v.y)])
	tint.a = wall / 7.0
	for i in 6:
		cols.append(tint)


func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color, uv := Vector2.ZERO) -> void:
	tri(a, b, c, col, uv)
	tri(a, c, d, col, uv)


func poly(p: PackedVector2Array, col: Color, uv := Vector2.ZERO) -> void:
	var idx := Geometry2D.triangulate_polygon(p)
	for i in range(0, idx.size(), 3):
		tri(p[idx[i]], p[idx[i + 1]], p[idx[i + 2]], col, uv)


func strip(p: PackedVector2Array, half: float, col: Color, uv := Vector2.ZERO, extend := 0.0) -> void:
	var n := p.size()
	if n < 2:
		return
	var la := Vector2.ZERO
	var ra := Vector2.ZERO
	for i in n:
		var d0 := (p[i] - p[i - 1]).normalized() if i > 0 else Vector2.ZERO
		var d1 := (p[i + 1] - p[i]).normalized() if i < n - 1 else Vector2.ZERO
		var dir := d0 + d1
		if dir.length_squared() < 0.01:
			dir = d1 if i < n - 1 else d0
		dir = dir.normalized()
		var nn := Vector2(-dir.y, dir.x)
		var ref := d1 if i < n - 1 else d0
		var m := half / maxf(0.55, absf(nn.dot(Vector2(-ref.y, ref.x))))
		var q := p[i]
		if i == 0:
			q -= dir * extend
		elif i == n - 1:
			q += dir * extend
		var l := Iso.at(q + nn * m)
		var r := Iso.at(q - nn * m)
		if i > 0:
			quad(la, l, r, ra, col, uv)
		la = l
		ra = r


func _ground(d: Dictionary, c: Vector2i, cm: float) -> void:
	var o := Vector2(c) * cm
	quad(Iso.at(o), Iso.at(o + Vector2(cm, 0)), Iso.at(o + Vector2(cm, cm)), Iso.at(o + Vector2(0, cm)), GRASS, Vector2(0.9, 0.15))
	var water: Array = []
	for a in d.a:
		if int(a[0]) in [0, 2]:
			poly(Iso.path(MapData.to_points(a[1])), AREA_COLOR[int(a[0])], Vector2(AREA_SNOW[int(a[0])], AREA_AUTUMN[int(a[0])]))
	for p in d.p:
		if int(p[1]) & 3 == 1:
			_field(str(p[0]), MapData.to_points(p[3]), int(p[1]) & 4 != 0)
	for a in d.a:
		var k := int(a[0])
		if k in [0, 2]:
			continue
		if k == 5:
			water.append(a)
			continue
		poly(Iso.path(MapData.to_points(a[1])), AREA_COLOR[k], Vector2(AREA_SNOW[k], AREA_AUTUMN[k]))
		if k == 8:
			var edge := MapData.to_points(a[1])
			edge.append(edge[0])
			strip(edge, 0.2, Color(1, 1, 1, 0.8), Vector2(0.4, 0))
	for p in d.p:
		if int(p[1]) & 1 == 0:
			continue
		var pts := MapData.to_points(p[3])
		pts.append(pts[0])
		strip(pts, 0.16, Color(0.42, 0.4, 0.26, 0.5), Vector2(0.3, 0.0))
	for w in d.w:
		strip(MapData.to_points(w[1]), w[0] * 0.05 + 0.8, Color("8fae6a"), Vector2(0.8, 0.1), 0.5)
	for a in water:
		poly(Iso.path(MapData.to_points(a[1])), AREA_COLOR[5], Vector2(0.35, 0))
	_yards(d)
	for w in d.w:
		strip(MapData.to_points(w[1]), w[0] * 0.05, AREA_COLOR[5], Vector2(0.3, 0), 0.5)
	var roads: Array = []
	for r in d.r:
		roads.append([int(r[0]), MapData.to_points(r[1])])
	for r in roads:
		if r[0] <= 3:
			strip(r[1], ROAD_W[r[0]] * 0.5 + 1.0, Color("d8d4c6"), Vector2(0.6, 0), 1.0)
	for k in [5, 4, 3, 2, 1, 0, 6]:
		for r in roads:
			if r[0] == k:
				strip(r[1], ROAD_W[k] * 0.5, ROAD_COLOR[k], Vector2(0.35 if k > 3 else 0.12, 0), ROAD_W[k] * 0.35)
	for r in roads:
		if r[0] <= 2:
			_dashes(r[1], Color(0.95, 0.95, 0.9), 0.16, 4.0, 6.0)
		elif r[0] == 6:
			_dashes(r[1], Color("a89f92"), 1.2, 0.5, 1.6)
	for b in d.b:
		if int(b[2]) == 0:
			continue
		var pts := MapData.to_points(b[4])
		var h := 2.0 + minf(float(b[2]), 6.0)
		var sh := PackedVector2Array()
		for v in pts:
			sh.append(Iso.at(v + Vector2(h * 0.55, -h * 0.2)))
		poly(sh, Color(0.1, 0.18, 0.1, 0.22))


## Podjazdy, place, boiska i ogrodki odczytane ze zdjec lotniczych (tools/detail_sk.py).
func _yards(d: Dictionary) -> void:
	for q in d.get("v", []):
		var k := int(q[0])
		var pts := MapData.to_points(q.slice(1))
		poly(Iso.path(pts), YARD_COLOR[k], Vector2(YARD_SNOW[k], 0.1 if k in [7, 8] else 0.0))
	for q in d.get("g", []):
		_garden(int(q[0]), MapData.to_points(q.slice(1)))
	for q in d.get("l", []):
		strip(MapData.to_points(q.slice(1)), q[0] * 0.1, Color(1, 1, 1, 0.85), Vector2(0.3, 0))


## Warzywnik (0) to grzadki z zielonymi rzedami, kwiaty (1) to waski klomb.
func _garden(kind: int, p: PackedVector2Array) -> void:
	poly(Iso.path(p), Color("8a6a49") if kind == 0 else Color("7b5c40"), Vector2(0.75, 0))
	if p.size() != 4:
		return
	var a := p[1] - p[0]
	var b := p[3] - p[0]
	if a.length() < b.length():
		var t := a
		a = b
		b = t
	var h := absi(int(p[0].x * 13.0 + p[0].y * 7.0))
	var rows := maxi(2, int(b.length() / 1.1)) if kind == 0 else 1
	var n := maxi(3, int(a.length() / (0.75 if kind == 0 else 0.55)))
	for r in rows:
		var col: Color = PLANTS[(h + r * 5) % PLANTS.size()]
		for i in n:
			var c := p[0] + a * ((i + 0.5) / n) + b * ((r + 0.5) / rows)
			var s := 0.34 if kind == 0 else 0.42
			if kind == 1:
				col = BLOOM[(h + i * 3) % BLOOM.size()]
			var m := Iso.at(c)
			quad(m + Vector2(-s, -0.1), m + Vector2(0, -s * 1.3), m + Vector2(s, -0.1), m + Vector2(0, s * 0.45), Color("5c8a3a") if kind == 1 else col, Vector2(0.8, 0.3))
			if kind == 1:
				quad(m + Vector2(-0.2, -0.4), m + Vector2(0, -0.62), m + Vector2(0.2, -0.4), m + Vector2(0, -0.2), col, Vector2(0.9, 0.6))


## Kawalek ogrodzenia od a do b. Kolejnosc rysowania ustala _objects.
func _fence(style: int, a: Vector2, b: Vector2) -> void:
	var e := b - a
	var l := e.length()
	var dir := e / l
	var n := Vector2(-dir.y, dir.x)
	if n.x + n.y < 0.0:
		n = -n
	if style == 2:
		var h := 1.55 + 0.12 * sin(a.x * 1.7 + a.y)
		var w := n * 0.45
		var g := Color("4f7d3a").lerp(Color("5f8f42"), 0.5 + 0.5 * sin(a.x * 0.9 + a.y * 1.3))
		quad(Iso.at(a + w), Iso.at(b + w), Iso.at(b + w, h), Iso.at(a + w, h), shade(g, n), Vector2(0.15, 0.05))
		var cap := dir if dir.x + dir.y > 0.0 else -dir
		var end := b if dir.x + dir.y > 0.0 else a
		quad(Iso.at(end + w), Iso.at(end - w), Iso.at(end - w, h), Iso.at(end + w, h), shade(g, cap), Vector2(0.15, 0.05))
		quad(Iso.at(a + w, h), Iso.at(b + w, h), Iso.at(b - w, h), Iso.at(a - w, h), g.lightened(0.16), Vector2(0.9, 0.05))
		return
	var col: Color = FENCE_COLOR[style]
	var top: float = FENCE_H[style]
	var lit := shade(col, n)
	if style == 1:
		# Sztachety: deski co 40 cm.
		quad(Iso.at(a, 0.35), Iso.at(b, 0.35), Iso.at(b, 0.47), Iso.at(a, 0.47), lit.darkened(0.2))
		quad(Iso.at(a, 0.85), Iso.at(b, 0.85), Iso.at(b, 0.97), Iso.at(a, 0.97), lit.darkened(0.2))
		var k := maxi(1, int(l / 0.62))
		for i in k:
			var c := a + e * ((i + 0.5) / k)
			quad(Iso.at(c - dir * 0.17, 0.05), Iso.at(c + dir * 0.17, 0.05), Iso.at(c + dir * 0.17, top), Iso.at(c - dir * 0.17, top), lit, Vector2(0.1, 0))
		return
	if style == 3:
		quad(Iso.at(a), Iso.at(b), Iso.at(b, 0.45), Iso.at(a, 0.45), shade(Color("cfc5b4"), n), Vector2(0.15, 0))
	quad(Iso.at(a, 0.1), Iso.at(b, 0.1), Iso.at(b, top), Iso.at(a, top), Color(lit, 0.32 if style == 0 else 0.55), Vector2(0.05, 0))
	quad(Iso.at(a, top - 0.08), Iso.at(b, top - 0.08), Iso.at(b, top), Iso.at(a, top), lit, Vector2(0.5, 0))
	var pw := 0.2 if style == 3 else 0.06
	var post := shade(Color("b9a58c"), n) if style == 3 else lit.darkened(0.12)
	quad(Iso.at(a - dir * pw), Iso.at(a + dir * pw), Iso.at(a + dir * pw, top + 0.1), Iso.at(a - dir * pw, top + 0.1), post, Vector2(0.15, 0))


## Kazda dzialka dostaje lekko inny odcien, a duze pola wygladaja jak uprawy.
func _field(id: String, pts: PackedVector2Array, lawn := false) -> void:
	var h := absi(hash(id))
	var area := 0.0
	for i in pts.size():
		area += pts[i].cross(pts[(i + 1) % pts.size()])
	area = absf(area) * 0.5
	var col: Color
	if area > 2600.0 and not lawn:
		col = [Color(0.93, 0.83, 0.45, 0.62), Color(0.55, 0.74, 0.33, 0.5), Color(0.74, 0.8, 0.42, 0.55),
			Color(0.66, 0.53, 0.36, 0.42), Color(0.5, 0.7, 0.38, 0.45), Color(0.86, 0.84, 0.55, 0.5)][h % 6]
	else:
		col = [Color(0.6, 0.79, 0.4, 0.4), Color(0.7, 0.84, 0.5, 0.4), Color(0.52, 0.72, 0.36, 0.35)][h % 3]
	poly(Iso.path(pts), col, Vector2(0.9, 0.2))


func _dashes(p: PackedVector2Array, col: Color, half: float, on: float, off: float) -> void:
	var t := 0.0
	for i in range(1, p.size()):
		var a := p[i - 1]
		var l := a.distance_to(p[i])
		if l < 0.01:
			continue
		var dir := (p[i] - a) / l
		var n := Vector2(-dir.y, dir.x) * half
		var s := -fposmod(t, on + off)
		while s < l:
			var u := maxf(s, 0.0)
			var v := minf(s + on, l)
			if v > u:
				quad(Iso.at(a + dir * u + n), Iso.at(a + dir * v + n), Iso.at(a + dir * v - n), Iso.at(a + dir * u - n), col)
			s += on + off
		t += l


func _objects(d: Dictionary) -> void:
	for w in d.w:
		var bank := MapData.to_points(w[1])
		for i in range(1, bank.size()):
			_streams.append([bank[i - 1], bank[i]])
	var items: Array = []
	for b in d.b:
		var pts := MapData.to_points(b[4])
		var c := Vector2.ZERO
		for v in pts:
			c += v
		c /= pts.size()
		items.append([c.x + c.y, 0, b, pts, c])
	_sort_wings(items)
	for i in range(0, d.t.size(), 3):
		items.append([(d.t[i] + d.t[i + 1]) * 0.1, 1, Vector2(d.t[i], d.t[i + 1]) * 0.1, int(d.t[i + 2])])
	for i in range(0, d.s.size(), 3):
		items.append([(d.s[i] + d.s[i + 1]) * 0.1, 2, Vector2(d.s[i], d.s[i + 1]) * 0.1])
	for f in d.get("f", []):
		var line := MapData.to_points(f.slice(1))
		for i in range(1, line.size()):
			var span := line[i - 1].distance_to(line[i])
			if span < 0.05:
				continue
			var parts := maxi(1, roundi(span / 2.5))
			for k in parts:
				var a := line[i - 1].lerp(line[i], float(k) / parts)
				var b := line[i - 1].lerp(line[i], float(k + 1) / parts)
				items.append([(a.x + a.y + b.x + b.y) * 0.5, 3, int(f[0]), a, b])
	items.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for it in items:
		match it[1]:
			0:
				_building(it[2], it[3])
			1:
				_tree(it[2], it[3])
			2:
				_pole(it[2])
			3:
				_fence(it[2], it[3], it[4])


## Duzy budynek ze skrzydlami ma jeden obrazek i jedna glebokosc. Mniejszy budynek, ktory stoi za jednym
## ze skrzydel, musi byc narysowany przed nim, choc jego srodek wypada blizej kamery.
static func _sort_wings(items: Array) -> void:
	var big := items.filter(func(a: Array) -> bool: return a[3].size() > 4 and _area(a[3]) > 500.0)
	for a in big:
		for b in items:
			if b[0] <= a[0] or _area(b[3]) > 0.4 * _area(a[3]):
				continue
			var from: Vector2 = b[4]
			var to := from + Vector2(45, 45)
			for i in a[3].size():
				if Geometry2D.segment_intersects_segment(from, to, a[3][i], a[3][(i + 1) % a[3].size()]) != null:
					b[0] = a[0] - 0.01
					break


static func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		s += p[i].cross(p[(i + 1) % p.size()])
	return absf(s) * 0.5


static func shade(c: Color, n: Vector2) -> Color:
	# Swiatlo z lewej strony ekranu, czyli od poludniowego zachodu mapy.
	return c.darkened(clampf(0.17 + 0.2 * (n.x - n.y) * 0.7071, 0.0, 0.42))


func _building(b: Array, pts: PackedVector2Array) -> void:
	var id := int(b[0])
	var kind := int(b[1])
	var lv := int(b[2])
	var wall: Color = WALLS[id % WALLS.size()]
	var roof: Color = ROOFS[(id / 7) % ROOFS.size()]
	var hw := 3.1 * lv + (0.6 if kind >= 0 else -0.5)
	if kind == 3:
		wall = Color("c4ccd2")
		hw = 6.5
	elif kind == 5:
		wall = Color("f4ecd8")
		hw = 8.0
	elif kind == -2:
		wall = [Color("a9815a"), Color("9a7350"), Color("b39a7c")][id % 3]
		roof = [Color("6d5a4c"), Color("7c4a38"), Color("77797a")][(id / 7) % 3]
		hw = 3.4
	elif kind == -3:
		wall = Color("cfcbc2")
		roof = Color("8d9298")
		hw = 2.3
	elif kind == -1:
		wall = wall.darkened(0.12)
	# Prawdziwy kolor dachu ze zdjecia lotniczego.
	var photo := int(b[5]) if b.size() > 5 else -1
	if photo >= 0:
		roof = Color8(photo >> 16, (photo >> 8) & 255, photo & 255)
	if not _near.is_empty() and _near.s.has(str(id)):
		var v: Array = _near.s[str(id)]
		var spot := Iso.at(Vector2(v[7], v[8]))
		_picture(Sprites.near_entry(v), NEAR_SHEET, Vector2(_near.size[0], _near.size[1]), spot, 1.0, roof, (id / 3) % 8)
		if kind in [0, 1, 4, 5]:
			models[id] = ["B%d" % id, spot, 1.0]
		return
	if Sprites.real.has(id):
		var own: Array = Sprites.real[id]
		sprite(own[0], Iso.at(own[1]), 1.0, roof, (id / 3) % 8)
		if kind in [0, 1, 4, 5]:
			models[id] = [own[0], Iso.at(own[1]), 1.0]
		return
	var gable: bool = b[3].size() == 8
	var base := MapData.to_points(b[3]) if gable else pts
	if gable:
		var model := Sprites.building(kind, lv, base)
		if not model.is_empty():
			var at := Iso.at((base[0] + base[2]) * 0.5)
			sprite(model[0], at, model[1], roof, (id / 3) % 8)
			if kind == 0:
				models[id] = [model[0], at, model[1]]
			return
	# Cien na ziemi pada w te sama strone, co na obrazkach z Blendera.
	var cast := Vector2(0.62, -0.28) * hw
	var outline := base.duplicate()
	for p in base:
		outline.append(p + cast)
	var hull := Geometry2D.convex_hull(outline)
	hull.remove_at(hull.size() - 1)
	poly(Iso.path(hull), Color(0.1, 0.14, 0.05, 0.42))
	var area := 0.0
	for i in base.size():
		area += base[i].cross(base[(i + 1) % base.size()])
	if area < 0.0:
		base.reverse()
	for i in base.size():
		var p := base[i]
		var q := base[(i + 1) % base.size()]
		var e := q - p
		var l := e.length()
		if l < 0.3:
			continue
		var n := Vector2(e.y, -e.x) / l
		if n.x + n.y <= 0.02:
			continue
		quad(Iso.at(p), Iso.at(q), Iso.at(q, hw), Iso.at(p, hw), shade(wall, n))
		if kind == -2 and l > 5.0:
			_gate(p, q, l, shade(wall.darkened(0.3), n))
		elif kind >= 0 and l > 3.0:
			_windows(p, q, l, hw, lv if kind != 3 else 1, shade(GLASS, n), kind, id)
	if gable:
		_gable(base, hw, wall, roof, kind)
	else:
		var top := Iso.path(base, hw)
		var rc := Color("8d9298") if kind in [1, 2, 4] else (Color("a7b0b6") if kind == 3 else roof.lightened(0.05))
		if photo >= 0:
			rc = roof
		poly(top, rc, Vector2(0.9, 0))
		for i in top.size():
			var a := top[i]
			var e := top[(i + 1) % top.size()]
			var side := (e - a).orthogonal().normalized() * 0.22
			quad(a - side, e - side, e + side, a + side, rc.lightened(0.25), Vector2(0.9, 0))


## Wrota stodoly na dluzszej scianie.
func _gate(p: Vector2, q: Vector2, l: float, col: Color) -> void:
	var d := (q - p) / l
	var c := (p + q) * 0.5
	var w := minf(1.6, l * 0.25)
	quad(Iso.at(c - d * w), Iso.at(c + d * w), Iso.at(c + d * w, 2.6), Iso.at(c - d * w, 2.6), col)
	var a := Iso.at(c)
	quad(a + Vector2(-0.07, 0), a + Vector2(0.07, 0), a + Vector2(0.07, -2.6), a + Vector2(-0.07, -2.6), col.darkened(0.35))


func _windows(p: Vector2, q: Vector2, l: float, hw: float, lv: int, col: Color, kind: int, id: int) -> void:
	var n := clampi(int(l / (3.4 if kind != 3 else 6.0)), 1, 9)
	var w := 0.62 if kind != 3 else 1.6
	var fh := hw / lv
	var d := (q - p) / l
	for f in lv:
		for i in n:
			var c := p + d * (l * (i + 0.5) / n)
			var a := Iso.at(c - d * w)
			var b := Iso.at(c + d * w)
			var lo := Vector2(0, -(f * fh + fh * 0.36))
			var hi := Vector2(0, -(f * fh + fh * 0.78))
			quad(a + lo, b + lo, b + hi, a + hi, col, Vector2(-1, fposmod((id * 7 + f * 3 + i) * 0.6180339, 1.0)))


func _gable(r: PackedVector2Array, hw: float, wall: Color, roof: Color, kind: int) -> void:
	if r[0].distance_to(r[1]) < r[1].distance_to(r[2]):
		r = PackedVector2Array([r[1], r[2], r[3], r[0]])
	var wid := r[1].distance_to(r[2])
	var hr := clampf(wid * 0.42, 1.2, 5.5) * (1.6 if kind == 5 else 1.0)
	var along := (r[1] - r[0]).normalized()
	var m0 := (r[3] + r[0]) * 0.5
	var m1 := (r[1] + r[2]) * 0.5
	for g in [[r[1], r[2], m1, along], [r[3], r[0], m0, -along]]:
		if g[3].x + g[3].y > 0.02:
			tri(Iso.at(g[0], hw), Iso.at(g[1], hw), Iso.at(g[2], hw + hr), shade(wall, g[3]))
	var out := (r[1] - r[2]).normalized()
	var o := along * 0.5
	var s := out * 0.5
	var slopes := [
		[r[0] - o + s, r[1] + o + s, out], [r[3] - o - s, r[2] + o - s, -out],
	]
	if out.x + out.y > 0.0:
		slopes.reverse()
	for k in slopes:
		var c := shade(roof, k[2]).lightened(0.06)
		quad(Iso.at(k[0], hw - 0.3), Iso.at(k[1], hw - 0.3), Iso.at(m1 + o, hw + hr), Iso.at(m0 - o, hw + hr), c, Vector2(0.95, 0))
	if kind == 0:
		var ch := m0.lerp(m1, 0.28)
		var y := hw + hr
		var a := Iso.at(ch, y - 0.6)
		quad(a + Vector2(-0.55, 0), a + Vector2(0, 0.3), a + Vector2(0, -1.5), a + Vector2(-0.55, -1.8), Color("9c5a45"))
		quad(a + Vector2(0, 0.3), a + Vector2(0.55, 0), a + Vector2(0.55, -1.8), a + Vector2(0, -1.5), Color("7f4636"))
	elif kind == 5:
		var t := Iso.at(m1, hw)
		quad(t + Vector2(-1.6, 0), t + Vector2(1.6, 0), t + Vector2(1.6, -9), t + Vector2(-1.6, -9), Color("e6dcc4"))
		tri(t + Vector2(-2.1, -9), t + Vector2(2.1, -9), t + Vector2(0, -19), Color("4a5560"), Vector2(0.6, 0))


## Gatunek zalezy od miejsca: nad woda wierzby, male to krzewy, reszta wedlug skupisk po kilkadziesiat metrow.
func _new_tree(p: Vector2, type: int, s: float) -> void:
	var h := absi(hash(Vector2i(p * 10.0)))
	var name := ""
	var k := s
	if type == 1:
		name = ["swierk", "sosna", "swierk"][h % 3]
		k = s * 0.95
	elif type == 2:
		name = "jablon"
		k = s * 1.15
	elif s < 0.7:
		name = ["krzew", "krzew", "kwiat", "tuja"][h % 4]
		k = s * 1.7
	else:
		var grove := absi(hash(Vector2i((p / 45.0).floor())))
		name = ["lipa", "klon", "brzoza", "lipa", "klon", "brzoza", "swierk", "topola"][(grove if h % 5 < 3 else h / 7) % 8]
		k = s * 1.02
		for w in _streams:
			if Geometry2D.get_closest_point_to_segment(p, w[0], w[1]).distance_squared_to(p) < 64.0:
				name = "wierzba" if h % 3 else "krzew"
				k = s * (1.1 if h % 3 else 1.5)
				break
	name += "_%d" % (h / 11 % 2)
	if not Sprites.trees.s.has(name):
		return
	var v: Array = Sprites.trees.s[name]
	var size := Vector2(Sprites.trees.size[0], Sprites.trees.size[1])
	var at: Vector2 = Iso.at(p) + Vector2(v[4], v[5]) * k - _origin
	var e: Vector2 = at + Vector2(v[2], v[3]) / float(v[6]) * k
	var u := Vector2(v[0], v[1]) / size + Vector2(20, 0)
	var t := Vector2(v[0] + v[2], v[1] + v[3]) / size + Vector2(20, 0)
	verts.append_array([at, Vector2(e.x, at.y), e, at, e, Vector2(at.x, e.y)])
	uvs.append_array([u, Vector2(t.x, u.y), t, u, t, Vector2(u.x, t.y)])
	var g := 0.92 + 0.12 * float(h % 101) / 100.0
	for i in 6:
		cols.append(Color(g * 1.32, g * 1.22, g * 0.98, 1.0))


func _tree(p: Vector2, type: int) -> void:
	var h := fposmod(p.x * 7.13 + p.y * 3.7, 1.0)
	var s := 0.8 + 0.5 * h
	if type >= 10:
		s = clampf(int(type / 10) * 0.1, 0.55, 1.5)
		type = type % 10
	if not Sprites.trees.is_empty():
		_new_tree(p, type, s)
		return
	var pick := int(h * 97.0)
	var tint := Color(0.86, 0.9, 0.8).lerp(Color(1.0, 0.97, 0.86), h)
	if type == 1:
		sprite("c%d" % (pick % 2), Iso.at(p), s * 0.95, tint)
	elif type == 2:
		sprite("o%d" % (pick % 2), Iso.at(p), s, tint)
	elif s < 0.7:
		sprite("k%d" % (pick % 2), Iso.at(p), s * 1.5, tint)
	else:
		sprite("t%d" % (pick % 4), Iso.at(p), s * 0.95, tint)


func _pole(p: Vector2) -> void:
	sprite("pd" if int(p.x + p.y) % 3 else "pb", Iso.at(p), 1.0, Color.WHITE)
