extends RefCounted
## Dostep do danych mapy: odbiorcy, regiony, dzialki i kafle. Jednostka: metr.

const Contracts := preload("res://core/contracts.gd")
const DIR := "res://data/map/"
const CELL := 256.0

var size := Vector2.ZERO
var chunk_m := 512.0
var grid_size := Vector2i.ZERO
var regions: Array = []
var places: Array = []
## Charakterystyczne miejsca: {name, pos, weight}.
var pois: Array = []
## Budynki duzych klientow: id -> nazwa miejsca (szkola, urzad, market...).
var big_places: Dictionary = {}
var attribution := ""
var clients: Dictionary = {}
var _cells: Dictionary = {}
var _by_parcel: Dictionary = {}
var _parcel_cache: Dictionary = {}
var _pole_cache: Dictionary = {}
const CACHE := 110
## Wszystkie poznane dzialki: numer -> dane.
var known: Dictionary = {}
## Slupy, ktorych polozenie jest tylko przyblizone.
var approx_poles: Dictionary = {}
## Gotowe slupy postawione przez gracza (ustawia je symulacja).
var own_poles := PackedVector2Array()
## Puste dzialki pod nowe domy: id -> {pos, parcel, region, color, poly, drive (dm), radius}.
var lots: Dictionary = {}
## Puste dzialki pod centrale: [{pos, region, price, parcels}] (tools/dzialki_hub.py).
var hub_sites: Array = []
## Osiedla: numer -> dzialki budowane razem.
var estates: Dictionary = {}
## Trwajace i skonczone budowy: id dzialki -> etap (0 fundamenty, 1 mury, 2 dom). Ustawia je symulacja.
var sites: Dictionary = {}
## Srodki HUB-ow i stacji POP. Drzewa, ktore wystawalyby zza nich, znikaja (view/chunk_builder.gd).
var cleared: Array = []
## Kafel -> {b: obrysy budynkow, w: woda, l: [linia, polowa szerokosci]}, czyli miejsca, gdzie slup nie stanie.
var _solid_cache: Dictionary = {}


static func read_file(name: String) -> Variant:
	var raw := FileAccess.get_file_as_bytes(DIR + name)
	if raw.is_empty():
		return null
	return JSON.parse_string(raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())


static func to_points(a: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	p.resize(a.size() >> 1)
	for i in p.size():
		p[i] = Vector2(a[i * 2], a[i * 2 + 1]) * 0.1
	return p


static func bounds(p: PackedVector2Array) -> Rect2:
	var r := Rect2(p[0], Vector2.ZERO)
	for v in p:
		r = r.expand(v)
	return r


func load_all() -> bool:
	var w = read_file("world.bin")
	var cl = read_file("clients.bin")
	if w == null or cl == null:
		return false
	size = Vector2(w.size[0], w.size[1]) * 0.1
	chunk_m = w.chunk * 0.1
	grid_size = Vector2i(int(w.nx), int(w.ny))
	attribution = w.attribution
	for p in w.places:
		places.append({"name": p[0], "pos": Vector2(p[1], p[2]) * 0.1, "type": p[3]})
	for p in w.get("pois", []):
		pois.append({"name": p[0], "pos": Vector2(p[1], p[2]) * 0.1, "weight": int(p[3])})
	for r in w.regions:
		var polys := []
		for q in r.polys:
			var pts := to_points(q)
			polys.append({"points": pts, "rect": bounds(pts)})
		regions.append({"id": r.id, "name": r.name, "cost": int(preload("res://core/balance.gd").REGION_COST.get(r.id, r.cost)), "units": int(r.units),
			"center": Vector2(r.center[0], r.center[1]) * 0.1, "polys": polys})
	for c in cl:
		var d := {"id": int(c[0]), "pos": Vector2(c[1], c[2]) * 0.1, "kind": int(c[3]),
			"units": int(c[4]), "region": int(c[5]), "parcel": str(c[6])}
		clients[d.id] = d
		var key := Vector2i(d.pos / CELL)
		if not _cells.has(key):
			_cells[key] = []
		_cells[key].append(d.id)
		if d.parcel != "" and not _by_parcel.has(d.parcel):
			_by_parcel[d.parcel] = d.id
	for q in read_file("hub.bin") if FileAccess.file_exists(DIR + "hub.bin") else []:
		hub_sites.append({"pos": Vector2(q[0], q[1]) * 0.1, "region": int(q[2]), "price": int(q[3]), "parcels": q[4]})
	for q in read_file("lots.bin") if FileAccess.file_exists(DIR + "lots.bin") else []:
		var poly := to_points(q[6])
		var at := Vector2(q[1], q[2]) * 0.1
		var far := 0.0
		for v in poly:
			far = maxf(far, v.distance_to(at))
		lots[int(q[0])] = {"pos": at, "parcel": str(q[3]), "region": int(q[4]), "color": int(q[5]),
			"raw": q[6], "poly": poly, "drive": q[7], "radius": far, "kind": int(q[8]) if q.size() > 8 else 0,
			"group": int(q[9]) if q.size() > 9 else 0, "order": 0}
		var g: int = lots[int(q[0])].group
		if g != 0:
			if not estates.has(g):
				estates[g] = []
			lots[int(q[0])].order = estates[g].size()
			estates[g].append(int(q[0]))
	for p in pois:
		if not Contracts.PLACES.has(p.name):
			continue
		var best := 0
		var bd := 45.0
		for id in clients_near(p.pos, bd):
			var dist: float = clients[id].pos.distance_to(p.pos)
			if clients[id].kind >= 2 and not big_places.has(id) and dist < bd:
				bd = dist
				best = id
		if best != 0:
			big_places[best] = p.name
	for id in clients:
		if clients[id].kind == 3 and not big_places.has(id):
			big_places[id] = "Zakład"
	return true


# --- nowe domy ---

func set_site(id: int, stage: int) -> void:
	sites[id] = stage
	if stage < 2 or clients.has(id):
		return
	var l: Dictionary = lots[id]
	clients[id] = {"id": id, "pos": l.pos, "kind": l.kind, "units": 12 if l.kind == 1 else 1, "region": l.region, "parcel": l.parcel, "lot": true}
	var key := Vector2i(l.pos / CELL)
	if not _cells.has(key):
		_cells[key] = []
	_cells[key].append(id)
	if not _by_parcel.has(l.parcel):
		_by_parcel[l.parcel] = id


func clear_sites() -> void:
	for id in sites:
		if clients.has(id):
			clients.erase(id)
			_cells[Vector2i(lots[id].pos / CELL)].erase(id)
			if _by_parcel.get(lots[id].parcel, 0) == id:
				_by_parcel.erase(lots[id].parcel)
	sites = {}


func site_at(pos: Vector2, dist: float) -> int:
	for id in sites:
		if lots[id].pos.distance_to(pos) <= dist:
			return id
	return 0


## Budowy na kaflu dla rysowania: [id, etap, kolor dachu, obrys dm, podjazd dm, dzialka, rodzaj].
func sites_in_chunk(c: Vector2i) -> Array:
	var out: Array = []
	for id in sites:
		var l: Dictionary = lots[id]
		if Vector2i(l.pos / chunk_m) == c:
			out.append([id, sites[id], l.color, l.raw, l.drive, l.parcel, l.kind])
	return out


func cleared_near(c: Vector2i) -> Array:
	var r := Rect2(Vector2(c) * chunk_m, Vector2(chunk_m, chunk_m)).grow(40.0)
	return cleared.filter(func(p: Vector2) -> bool: return r.has_point(p))


## Ustawia nowa liste i zwraca kafle do przerysowania.
func set_cleared(list: Array) -> Array:
	var out := {}
	for p in list + cleared:
		if (p in list) != (p in cleared):
			for d in [Vector2(-28, -28), Vector2(28, -28), Vector2(-28, 28), Vector2(28, 28)]:
				out[Vector2i(((p + d) / chunk_m).floor())] = true
	cleared = list
	return out.keys()


## Najblizsza wolna dzialka pod centrale. used: miejsca juz zajete.
func hub_site_near(pos: Vector2, dist: float, unlocked: Array, used := []) -> Dictionary:
	var best := {}
	var bd := dist
	for s in hub_sites:
		var d: float = s.pos.distance_to(pos)
		if d < bd and s.region in unlocked and not used.any(func(p: Vector2) -> bool: return p.distance_to(s.pos) < 30.0):
			bd = d
			best = s
	return best


## Czy w poblizu plynie rzeka albo potok.
func water_near(pos: Vector2, dist: float) -> bool:
	for x in [-dist, dist]:
		for y in [-dist, dist]:
			var c := Vector2i(((pos + Vector2(x, y)) / chunk_m).floor())
			parcels_in_chunk(c)
			for q in _solid_cache.get(c, {}).get("w", []):
				var ring: PackedVector2Array = q.duplicate()
				ring.append(q[0])
				if Geometry2D.is_point_in_polygon(pos, q) or _line_distance(pos, ring) < dist:
					return true
			for l in _solid_cache.get(c, {}).get("l", []):
				if l[1] != 2.6 and _line_distance(pos, l[0]) < dist + l[1]:
					return true
	return false


## Nowy dom w tym punkcie: kabel tylko w ziemi.
func buried_only(pos: Vector2) -> bool:
	var id := site_at(pos, 0.5)
	return id != 0 and clients.has(id)


func clients_near(pos: Vector2, radius: float) -> Array:
	var out: Array = []
	var a := Vector2i((pos - Vector2(radius, radius)) / CELL)
	var b := Vector2i((pos + Vector2(radius, radius)) / CELL)
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			for id in _cells.get(Vector2i(x, y), []):
				if clients[id].pos.distance_squared_to(pos) <= radius * radius:
					out.append(id)
	return out


func nearest_client(pos: Vector2, radius: float) -> int:
	var best := 0
	var bd := radius * radius
	for id in clients_near(pos, radius):
		var d: float = clients[id].pos.distance_squared_to(pos)
		if d <= bd:
			bd = d
			best = id
	return best


func client_on_parcel(parcel: String) -> int:
	return _by_parcel.get(parcel, 0)


func region_at(pos: Vector2) -> int:
	for i in regions.size():
		for q in regions[i].polys:
			if q.rect.has_point(pos) and Geometry2D.is_point_in_polygon(pos, q.points):
				return i
	return -1


## Dzialki kafla: Array slownikow {id, public, points, rect}.
## Czy kafle wokol punktu sa juz wczytane.
func is_known(pos: Vector2, reach: float) -> bool:
	for x in [-reach, reach]:
		for y in [-reach, reach]:
			if not _parcel_cache.has(Vector2i(((pos + Vector2(x, y)) / chunk_m).floor())):
				return false
	return true


func parcels_in_chunk(c: Vector2i) -> Array:
	if not _parcel_cache.has(c):
		var d = null
		if c.x >= 0 and c.y >= 0 and c.x < grid_size.x and c.y < grid_size.y:
			d = read_file("chunks/%d_%d.bin" % [c.x, c.y])
		store_lookup(c, parse_lookup(d))
	return _parcel_cache[c]


## Zamienia surowy kafel na dzialki i slupy. Bezpieczne w watku roboczym.
static func parse_lookup(d: Variant) -> Array:
	var out: Array = []
	var poles := PackedVector2Array()
	var approx := {}
	if d != null:
		for p in d.p:
			var pts := to_points(p[3])
			out.append({"id": str(p[0]), "public": (int(p[1]) & 2) != 0, "points": pts, "rect": bounds(pts)})
		for i in range(0, d.s.size(), 3):
			poles.append(Vector2(d.s[i], d.s[i + 1]) * 0.1)
			if int(d.s[i + 2]) == 0:
				approx[poles[poles.size() - 1]] = true
	return [out, poles, approx, _parse_solid(d)]


static func _parse_solid(d: Variant) -> Dictionary:
	var s := {"b": [], "w": [], "l": []}
	if d == null:
		return s
	for b in d.b:
		if b[4].size() >= 6:
			s.b.append(to_points(b[4]))
	for a in d.a:
		if int(a[0]) == 5 and a[1].size() >= 6:
			s.w.append(to_points(a[1]))
	for w in d.w:
		s.l.append([to_points(w[1]), w[0] * 0.05 + 0.6])
	for r in d.r:
		if int(r[0]) == 6:
			s.l.append([to_points(r[1]), 2.6])
	return s


static func _line_distance(p: Vector2, line: PackedVector2Array) -> float:
	var best := INF
	for i in range(1, line.size()):
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])))
	return best


## Co stoi w tym miejscu: "building", "water", "rail" albo "" (droge sprawdza planer).
func obstacle_at(pos: Vector2, wall: float) -> String:
	for id in sites:
		if lots[id].pos.distance_to(pos) < lots[id].radius + wall + 1.0:
			return "building"
	for x in [-20.0, 20.0]:
		for y in [-20.0, 20.0]:
			var c := Vector2i(((pos + Vector2(x, y)) / chunk_m).floor())
			parcels_in_chunk(c)
			var s: Dictionary = _solid_cache.get(c, {})
			if s.is_empty():
				continue
			for q in s.b:
				if Geometry2D.is_point_in_polygon(pos, q):
					return "building"
				var ring: PackedVector2Array = q.duplicate()
				ring.append(q[0])
				if _line_distance(pos, ring) < wall:
					return "building"
			for q in s.w:
				if Geometry2D.is_point_in_polygon(pos, q):
					return "water"
			for l in s.l:
				if _line_distance(pos, l[0]) < l[1]:
					return "rail" if l[1] == 2.6 else "water"
	return ""


func store_lookup(c: Vector2i, data: Array) -> void:
	if _parcel_cache.size() > CACHE and not _parcel_cache.has(c):
		var oldest: Vector2i = _parcel_cache.keys()[0]
		_parcel_cache.erase(oldest)
		_pole_cache.erase(oldest)
		_solid_cache.erase(oldest)
	_parcel_cache[c] = data[0]
	for p in data[0]:
		known[p.id] = p
	_pole_cache[c] = data[1]
	approx_poles.merge(data[2])
	_solid_cache[c] = data[3]


func parcel_at(pos: Vector2) -> Dictionary:
	for p in parcels_in_chunk(Vector2i(pos / chunk_m)):
		if p.rect.has_point(pos) and Geometry2D.is_point_in_polygon(pos, p.points):
			return p
	return {}


## Prywatne dzialki przeciete lamana (przynajmniej 1 m wewnatrz dzialki).
func private_parcels_crossed(path: PackedVector2Array) -> Array:
	var inside: Dictionary = {}
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var r := Rect2(a, Vector2.ZERO).expand(b).grow(0.1)
		var c0 := Vector2i(r.position / chunk_m)
		var c1 := Vector2i(r.end / chunk_m)
		var seen := {}
		for x in range(c0.x, c1.x + 1):
			for y in range(c0.y, c1.y + 1):
				for p in parcels_in_chunk(Vector2i(x, y)):
					if p.public or seen.has(p.id) or not p.rect.intersects(r):
						continue
					seen[p.id] = true
					var len_in := 0.0
					for part in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), p.points):
						for k in range(1, part.size()):
							len_in += part[k - 1].distance_to(part[k])
					if len_in > 0.0:
						inside[p.id] = inside.get(p.id, 0.0) + len_in
	var out: Array = []
	for id in inside:
		if inside[id] >= 1.0:
			out.append(id)
	return out


## Istniejace slupy przy trasie, uporzadkowane wzdluz niej: Array [odleglosc, pozycja].
func poles_near_path(path: PackedVector2Array, max_dist: float) -> Array:
	var out: Array = []
	var seen := {}
	var acc := 0.0
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var r := Rect2(a, Vector2.ZERO).expand(b).grow(max_dist)
		var c0 := Vector2i(r.position / chunk_m)
		var c1 := Vector2i(r.end / chunk_m)
		for x in range(c0.x, c1.x + 1):
			for y in range(c0.y, c1.y + 1):
				parcels_in_chunk(Vector2i(x, y))
				for p in _pole_cache.get(Vector2i(x, y), PackedVector2Array()) + own_poles:
					if seen.has(p) or not r.has_point(p):
						continue
					var q := Geometry2D.get_closest_point_to_segment(p, a, b)
					if q.distance_to(p) <= max_dist:
						seen[p] = true
						out.append([acc + a.distance_to(q), p])
		acc += a.distance_to(b)
	out.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	return out


## Najblizszy istniejacy slup: {pos, exact, dist} albo {}. exact mowi, czy polozenie pochodzi z pomiaru.
func nearest_pole(pos: Vector2, max_dist: float, taken: Array = []) -> Dictionary:
	var best := {}
	var bd := max_dist
	var a := Vector2i(((pos - Vector2(max_dist, max_dist)) / chunk_m).floor())
	var b := Vector2i(((pos + Vector2(max_dist, max_dist)) / chunk_m).floor())
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			parcels_in_chunk(Vector2i(x, y))
			for p in _pole_cache.get(Vector2i(x, y), PackedVector2Array()):
				var d: float = p.distance_to(pos)
				if d <= bd and not taken.any(func(t: Vector2) -> bool: return t.distance_to(p) < 2.0):
					bd = d
					best = {"pos": p, "exact": not approx_poles.has(p), "own": false, "dist": d}
	for p in own_poles:
		var d: float = p.distance_to(pos)
		if d <= bd and not taken.any(func(t: Vector2) -> bool: return t.distance_to(p) < 2.0):
			bd = d
			best = {"pos": p, "exact": true, "own": true, "dist": d}
	return best


func poles_in_rect(r: Rect2) -> Array:
	var out: Array = []
	for c in _pole_cache:
		if r.intersects(Rect2(Vector2(c) * chunk_m, Vector2(chunk_m, chunk_m))):
			for p in _pole_cache[c]:
				if r.has_point(p):
					out.append(p)
	for p in own_poles:
		if r.has_point(p):
			out.append(p)
	return out
