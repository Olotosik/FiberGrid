extends Node2D
## Ruch na mapie: auta na drogach i pociag na torach. Sam wyglad, bez wplywu na gre.

const Iso := preload("res://view/iso.gd")
const MapData := preload("res://world/map_data.gd")
const SPEED := [19.0, 16.0, 13.0, 10.5, 6.5]
const WIDTH := [9.0, 8.0, 7.0, 5.6, 3.6]
## Szansa, ze auto pojawi sie na drodze danej klasy.
const SHARE := [1.0, 0.9, 0.75, 0.5, 0.08]
## Lekko powiekszone, zeby bylo je widac na telefonie.
const CAR_SCALE := 1.35
const TRAIN_SCALE := 1.15
const MAX_CARS := 42
const MIN_ZOOM := 0.95
const LOOK_M := 5.0
const PAINT := [Color("e9ebec"), Color("b9bec3"), Color("5a5f66"), Color("33363b"), Color("2f5fa8"), Color("b23a33"), Color("7c2f2c"), Color("3f6b52"), Color("c9b99a"), Color("d9a53a")]
const KINDS := [["hatch", 34, 4.0], ["sedan", 26, 4.6], ["suv", 20, 4.6], ["dostawczy", 9, 5.6], ["ciezarowka", 5, 8.2], ["autobus", 3, 11.0], ["traktor", 3, 4.2]]
const TRAIN_EVERY_S := 75.0
const TRAIN_SPEED := 21.0
const STOP_S := 7.0

var planner: RefCounted
var enabled := true
var cars: Array = []
var train: Dictionary = {}
var rail := PackedVector2Array()
var rail_len := 0.0
var rail_acc := PackedFloat32Array()
var stations: Array = []
var _cross: Dictionary = {}
var _at_node: Dictionary = {}
var _cut: Dictionary = {}
var _tex: Texture2D
var _lights := Node2D.new()
var _night := 0.0
var _wait := 12.0
var _view := Rect2()
var _spawn_t := 0.0
var _zoom := 1.0
var _fade := 0.0
var _east := true


func setup(p: RefCounted) -> void:
	planner = p
	_tex = load("res://data/art/ruch.png")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/art/ruch.json"))
	for k in d.s:
		var v: Array = d.s[k]
		_cut[k] = [Rect2(v[0], v[1], v[2], v[3]), Vector2(v[4], v[5]), Vector2(v[2], v[3]) / float(v[6])]
	for i in planner.edges.size():
		var e: Dictionary = planner.edges[i]
		for n in [e.a, e.b]:
			if not _at_node.has(n):
				_at_node[n] = []
			_at_node[n].append(i)
	var r = MapData.read_file("rail.bin")
	if r != null:
		rail = MapData.to_points(r.p)
		rail_acc.append(0.0)
		for i in range(1, rail.size()):
			rail_acc.append(rail_acc[i - 1] + rail[i].distance_to(rail[i - 1]))
		rail_len = rail_acc[rail_acc.size() - 1]
		stations = r.s
		for c in r.c:
			var i := int(c[0])
			if not _cross.has(i):
				_cross[i] = []
			_cross[i].append([float(c[1]), float(c[2])])
	var m := ShaderMaterial.new()
	m.shader = preload("res://view/traffic.gdshader")
	material = m
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var glow := CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_lights.material = glow
	_lights.draw.connect(_draw_lights)
	add_child(_lights)


func set_night(v: float) -> void:
	_night = v
	material.set_shader_parameter("night", v)


## view: widok w jednostkach sceny. dt juz uwzglednia pauze i predkosc gry.
func update(dt: float, view: Rect2, zoom: float) -> void:
	if planner == null:
		return
	var show := enabled and zoom >= MIN_ZOOM
	_fade = move_toward(_fade, 1.0 if show else 0.0, 0.05)
	visible = _fade > 0.0
	if not visible:
		cars.clear()
	_zoom = zoom
	_view = view
	if dt > 0.0:
		_tick_train(dt)
		if visible:
			_spawn_t -= dt
			_tick_cars(minf(dt, 0.2))
	if visible:
		queue_redraw()
		_lights.visible = _night > 0.25
		if _lights.visible:
			_lights.queue_redraw()


# --- auta ---

func wanted() -> int:
	var area := _view.size.x * _view.size.y / 260000.0
	return int(clampf(area * 36.0, 6.0, MAX_CARS) * lerpf(1.0, 0.55, _night))


func _tick_cars(dt: float) -> void:
	var keep := _view.grow(70.0)
	for i in range(cars.size() - 1, -1, -1):
		var c: Dictionary = cars[i]
		c.a = move_toward(c.a, 0.0 if c.end else 1.0, dt * 1.6)
		if c.end and c.a <= 0.0 or not keep.has_point(Iso.at(c.p)):
			cars.remove_at(i)
	var full := cars.is_empty()
	if cars.size() < wanted() and (_spawn_t <= 0.0 or full):
		_spawn_t = 0.12
		for i in 90 if full else 8:
			_spawn(keep, full)
	var lanes := {}
	for c in cars:
		var key := [c.e, c.fwd]
		if not lanes.has(key):
			lanes[key] = []
		lanes[key].append(c)
	for c in cars:
		_drive(c, dt, lanes[[c.e, c.fwd]])


func _spawn(area: Rect2, anywhere: bool) -> void:
	if cars.size() >= wanted():
		return
	var spot := area.position + Vector2(randf(), randf()) * area.size
	if not anywhere:
		# Nowe auta wjezdzaja zza krawedzi ekranu.
		match randi() % 4:
			0: spot.x = area.position.x + 8.0
			1: spot.x = area.end.x - 8.0
			2: spot.y = area.position.y + 8.0
			3: spot.y = area.end.y - 8.0
	var near: Dictionary = planner.nearest_road(Iso.to_world(spot), 90.0, 4)
	if near.is_empty():
		return
	var e: Dictionary = planner.edges[near.edge]
	var on: Vector2 = Iso.at(near.point)
	if randf() > SHARE[e.cls] or e.len < 12.0 or not area.has_point(on) or not anywhere and _view.grow(6.0).has_point(on):
		return
	for c in cars:
		if c.p.distance_to(near.point) < 18.0:
			return
	var kind := _pick_kind(e.cls)
	var fwd := randf() < 0.5
	var c := {"e": near.edge, "fwd": fwd, "s": near.along if fwd else e.len - near.along, "p": Vector2.ZERO, "v": SPEED[e.cls] * 0.8, "h": 0.0,
		"k": kind[0], "len": kind[2] * CAR_SCALE, "col": PAINT[randi() % PAINT.size()], "a": 0.0, "end": false, "mood": randf_range(0.82, 1.1)}
	if c.k == "traktor":
		c.col = [Color("b23a33"), Color("2f5fa8"), Color("c7682c")][randi() % 3]
	elif c.k == "autobus":
		c.col = [Color("d9a53a"), Color("4f86c0"), Color("e9ebec")][randi() % 3]
	var here := _lane(c, c.s)
	c.p = here[0]
	c.h = here[1].angle()
	cars.append(c)


func _pick_kind(cls: int) -> Array:
	var sum := 0
	for k in KINDS:
		sum += k[1]
	for t in 6:
		var r := randi() % sum
		for k in KINDS:
			r -= k[1]
			if r < 0:
				# Ciezarowki i autobusy trzymaja sie wiekszych drog, traktory bocznych.
				if k[0] in ["ciezarowka", "autobus"] and cls > 2 or k[0] == "traktor" and (cls == 0 or _night > 0.5):
					break
				return k
	return KINDS[0]


## Punkt prawego pasa w odleglosci s od poczatku jazdy po krawedzi: [punkt, kierunek].
func _lane(c: Dictionary, s: float) -> Array:
	var e: Dictionary = planner.edges[c.e]
	var p: PackedVector2Array = e.path
	var at: float = clampf(s if c.fwd else e.len - s, 0.0, e.len)
	var q := p[p.size() - 1]
	var d := p[p.size() - 1] - p[p.size() - 2]
	for i in range(1, p.size()):
		var l := p[i - 1].distance_to(p[i])
		if at <= l and l > 0.0:
			d = p[i] - p[i - 1]
			q = p[i - 1] + d * (at / l)
			break
		at -= l
	d = d.normalized() * (1.0 if c.fwd else -1.0)
	return [q + Vector2(-d.y, d.x) * WIDTH[e.cls] * (0.23 if e.cls < 4 else 0.12), d]


func _drive(c: Dictionary, dt: float, lane: Array) -> void:
	var e: Dictionary = planner.edges[c.e]
	var goal: float = SPEED[e.cls] * c.mood * (0.45 if c.k == "traktor" else 0.8 if c.k in ["ciezarowka", "autobus"] else 1.0)
	# Zakret przed autem: im ostrzejszy, tym wolniej.
	var ahead := _lane(c, c.s + 9.0)
	goal *= lerpf(1.0, 0.4, clampf(absf(angle_difference(c.h, ahead[1].angle())) / 1.1, 0.0, 1.0))
	for o in lane:
		var gap: float = o.s - c.s
		if o != c and gap > 0.0 and gap < 26.0:
			goal = minf(goal, maxf(0.0, (gap - (o.len + c.len) * 0.5 - 2.5) * 1.1))
	for x in _cross.get(c.e, []):
		var to: float = (x[0] if c.fwd else e.len - x[0]) - c.s
		if to > 1.0 and to < 30.0 and _train_near(x[1]):
			goal = minf(goal, maxf(0.0, (to - 9.0 - c.len * 0.5) * 0.9))
	c.v = move_toward(c.v, goal, (4.5 if goal > c.v else 14.0) * dt)
	# Cel jedzie kawalek przed autem, dzieki temu skrzyzowania wychodza lukiem.
	for t in 6:
		var aim := _lane(c, c.s)
		if aim[0].distance_to(c.p) >= LOOK_M or c.end:
			break
		c.s += LOOK_M * 0.4 if t > 0 else maxf(c.v * dt, 0.3)
		if c.s >= planner.edges[c.e].len:
			_turn(c)
	var aim2: Vector2 = _lane(c, c.s)[0]
	var way: Vector2 = aim2 - c.p
	if way.length() > 0.2 and c.v > 0.05:
		c.p += way.normalized() * minf(c.v * dt, way.length())
		c.h = lerp_angle(c.h, way.angle(), 1.0 - exp(-dt * 7.0))


func _turn(c: Dictionary) -> void:
	var e: Dictionary = planner.edges[c.e]
	var node: int = e.b if c.fwd else e.a
	var dir: Vector2 = _lane(c, e.len)[1]
	var best := -1
	var sum := 0.0
	for i in _at_node[node]:
		var n: Dictionary = planner.edges[i]
		if i == c.e or n.cls > 4 or n.a == n.b or c.k in ["ciezarowka", "autobus"] and n.cls > 3:
			continue
		var out: Dictionary = {"e": i, "fwd": n.a == node}
		var turn := absf(angle_difference(dir.angle(), _lane(out, 0.5)[1].angle()))
		if turn > 2.3:
			continue
		var w: float = SHARE[n.cls] * lerpf(2.2, 0.5, turn / 2.3)
		sum += w
		if randf() * sum < w:
			best = i
	if best < 0:
		c.s = e.len
		c.end = true
		return
	c.s -= e.len
	c.e = best
	c.fwd = planner.edges[best].a == node


# --- pociag ---

func rail_at(s: float) -> Array:
	var i := clampi(rail_acc.bsearch(s), 1, rail.size() - 1)
	var d := rail[i] - rail[i - 1]
	var l := maxf(0.01, rail_acc[i] - rail_acc[i - 1])
	return [rail[i - 1] + d * clampf((s - rail_acc[i - 1]) / l, 0.0, 1.0), d / l]


## Sklad to lista [pojazd, dlugosc z odstepem, odwrocony, kolor].
func start_train(freight: bool, east: bool) -> void:
	var set: Array = []
	if freight:
		set.append(["lokomotywa", 16.4, false, [Color("2f6b45"), Color("a8433a"), Color("2f5f9a")][randi() % 3]])
		var tank := randf() < 0.45
		for i in randi_range(7, 11):
			set.append(["cysterna", 14.0, false, [Color("c9cdd1"), Color("8f979e"), Color("d7cfb8")][randi() % 3]] if tank else ["weglarka", 13.8, false, [Color("7a4632"), Color("5f6a58"), Color("6a3b30")][randi() % 3]])
	else:
		var col: Color = [Color("c8362f"), Color("2f6fb8"), Color("e0a020")][randi() % 3]
		set = [["szynobus", 16.6, false, col], ["szynobus", 16.6, true, col]]
	var len := 0.0
	for w in set:
		w[1] *= TRAIN_SCALE
		len += w[1]
	train = {"set": set, "len": len, "east": east, "s": 0.0, "v": TRAIN_SPEED, "hold": 0.0, "freight": freight, "seen": []}


## Dlugosc toru od zachodu dla punktu oddalonego o d od czola.
func _train_pos(d: float) -> float:
	return train.s - d if train.east else rail_len - train.s + d


func _train_near(at: float) -> bool:
	if train.is_empty():
		return false
	var head := _train_pos(0.0)
	var tail := _train_pos(train.len)
	var reach := 95.0
	if train.east:
		return at > tail - 6.0 and at < head + reach
	return at < tail + 6.0 and at > head - reach


func _tick_train(dt: float) -> void:
	if rail.is_empty():
		return
	if train.is_empty():
		_wait -= dt
		if _wait <= 0.0:
			_wait = TRAIN_EVERY_S * randf_range(0.8, 1.3)
			start_train(randf() < 0.45, _east)
			_east = not _east
		return
	if train.hold > 0.0:
		train.hold -= dt
		train.v = 0.0
		return
	var goal := TRAIN_SPEED * (0.75 if train.freight else 1.0)
	if not train.freight:
		for i in stations.size():
			if i in train.seen:
				continue
			var at: float = stations[i][0] if train.east else rail_len - stations[i][0]
			var to: float = at + train.len * 0.5 - train.s
			if to < 0.6:
				train.seen.append(i)
				if to > -4.0:
					train.hold = STOP_S
			else:
				goal = minf(goal, maxf(0.7, sqrt(2.0 * 1.6 * to)))
	train.v = move_toward(train.v, goal, (1.6 if goal > train.v else 4.0) * dt)
	train.s += train.v * dt
	if train.s > rail_len + train.len:
		train = {}


# --- rysowanie ---

## Obrazek w najblizszym kierunku, dokrecony o brakujacy kat, zeby dluga bryla lezala dokladnie wzdluz drogi.
func _sprite(name: String, dirs: int, at: Vector2, dir: Vector2, col: Color, size: float) -> void:
	var step := TAU / 32.0
	var k := posmod(roundi(dir.angle() / step), 32)
	var from := Iso.at(Vector2.from_angle(k * step)).angle()
	var c: Array = _cut["%s_%d" % [name, k % dirs]]
	draw_set_transform(Iso.at(at), angle_difference(from, Iso.at(dir).angle()), Vector2(size, size))
	draw_texture_rect_region(_tex, Rect2(c[1], c[2]), c[0], Color(col, col.a * _fade))


func _draw() -> void:
	var list: Array = []
	for c in cars:
		list.append([c.p.x + c.p.y, c.k, 32, c.p, Vector2.from_angle(c.h), Color(c.col, c.a), CAR_SCALE])
	if not train.is_empty():
		var d := 0.0
		var box := _view.grow(40.0)
		for w in train.set:
			var s := _train_pos(d + w[1] * 0.5)
			d += w[1]
			if s < 0.0 or s > rail_len:
				continue
			# Wagon opiera sie na dwoch wozkach, wiec jego kierunek to cieciwa toru.
			var a: Vector2 = rail_at(s - 5.0)[0]
			var b: Vector2 = rail_at(s + 5.0)[0]
			var m := (a + b) * 0.5
			if not box.has_point(Iso.at(m)):
				continue
			var dir := (b - a).normalized() * (1.0 if train.east != w[2] else -1.0)
			list.append([m.x + m.y, w[0], 32 if w[0] == "szynobus" else 16, m, dir, w[3], TRAIN_SCALE])
	list.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	for i in list:
		_sprite(i[1], i[2], i[3], i[4], i[5], i[6])
	draw_set_transform(Vector2.ZERO)


func _beam(at: Vector2, dir: Vector2, front: float, reach: float, power: float) -> void:
	if dir.length_squared() < 0.01 or reach < 0.1:
		return
	var n := Vector2(-dir.y, dir.x)
	var a := at + dir * front
	var col := Color(1.0, 0.86, 0.55, power * _night * _fade)
	var off := Color(1.0, 0.86, 0.55, 0.0)
	_lights.draw_polygon(PackedVector2Array([Iso.at(a - n * 0.7), Iso.at(a + n * 0.7), Iso.at(a + dir * reach + n * reach * 0.36), Iso.at(a + dir * reach - n * reach * 0.36)]),
		PackedColorArray([col, col, off, off]))


func _draw_lights() -> void:
	for c in cars:
		_beam(c.p, Vector2.from_angle(c.h), c.len * 0.5, 15.0, 0.6 * c.a)
	if not train.is_empty():
		var s := _train_pos(0.0)
		if s > 0.0 and s < rail_len:
			var r := rail_at(s)
			_beam(r[0], r[1] * (1.0 if train.east else -1.0), 0.0, 40.0, 0.6)
