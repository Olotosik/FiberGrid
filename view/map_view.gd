extends Node2D
## Strumieniowanie kafli wokol kamery, zamglenie zablokowanych obszarow i nastroj mapy.

const Iso := preload("res://view/iso.gd")
const Builder := preload("res://view/chunk_builder.gd")
const Sprites := preload("res://view/sprites.gd")
const Traffic := preload("res://view/traffic.gd")
const MapData := preload("res://world/map_data.gd")
const OBJECT_ZOOM := 0.75
const MAX_LOADED := 90
## Tyle pamieci moga zajac obrazki kafli; niewidoczne ponad ten limit znikaja.
const MAX_ART_MB := 280.0
## Ponizej tego przyblizenia wystarcza obrazki w polowie rozmiaru.
const FULL_ART_ZOOM := 2.6

var map: MapData
var material_map := ShaderMaterial.new()
var _ground := Node2D.new()
var _objects := Node2D.new()
var _fog := Node2D.new()
var traffic := Traffic.new()
var _smoke := Node2D.new()
var _smoke_mat := ShaderMaterial.new()
var _smoke_quad := QuadMesh.new()
var _loaded: Dictionary = {}
var _tasks: Dictionary = {}
var _results: Array = []
var _mutex := Mutex.new()
var _art_tasks: Dictionary = {}
var _art_ready: Array = []
var _small_art := false
## Domy ze sniegiem na dachach.
var winter := false
var _season := -1
## Kafle do narysowania od nowa, bo zmienil sie etap budowy domu.
var _redo: Dictionary = {}
var _fog_nodes: Dictionary = {}
var _tick := 0
var pending := 0
## Ile dymi z kominow (zima 1).
var smoke := 0.0
var models: Dictionary = {}
signal models_changed
var _mood: Dictionary = {}
var _consent := Node2D.new()
var _cover := Node2D.new()
var _cover_state: Dictionary = {}
var holidays := preload("res://view/holidays.gd").new()
var consents: RefCounted
## Filtr zgod wlaczony przez gracza oraz dzialki aktualnie planowanej trasy.
var show_consents := false:
	set(v):
		show_consents = v
		_consent.queue_redraw()
var route_parcels: Array = []
var route_medium := 0


func setup(m: MapData) -> void:
	map = m
	material_map.shader = preload("res://view/map.gdshader")
	Sprites.load_table()
	for i in Sprites.pages.size():
		material_map.set_shader_parameter("atlas" + (str(i) if i > 0 else ""), Sprites.pages[i][0])
		material_map.set_shader_parameter("mask" + (str(i) if i > 0 else ""), Sprites.pages[i][1])
	for n in [_ground, _consent, traffic, _objects, _smoke, holidays, _fog]:
		add_child(n)
	# Kafle z domami maja rosnacy z_index, a dym jest nad wszystkimi.
	_smoke.z_index = 190
	_smoke.visible = false
	holidays.map = m
	holidays.z_index = 192
	_smoke_mat.shader = preload("res://view/smoke.gdshader")
	_smoke_quad.size = Vector2(19.0, 21.0)
	# Wylot komina wypada w lewym dolnym rogu prostokata, bo wiatr wieje w prawo.
	_smoke_quad.center_offset = Vector3(5.7, -10.5, 0.0)
	_consent.draw.connect(_draw_consents)
	add_child(_cover)
	_cover.z_index = 195
	_cover.draw.connect(_draw_coverage)


func add_fog(index: int) -> void:
	var holder := Node2D.new()
	for q in map.regions[index].polys:
		var p := Polygon2D.new()
		p.polygon = Iso.path(q.points)
		p.color = Color(0.09, 0.14, 0.2, 0.62)
		holder.add_child(p)
		var l := Line2D.new()
		l.points = p.polygon
		l.closed = true
		l.width = 3.0
		l.default_color = Color(0.75, 0.85, 0.95, 0.35)
		holder.add_child(l)
	_fog.add_child(holder)
	_fog_nodes[index] = holder


func clear_fog(index: int) -> void:
	if not _fog_nodes.has(index):
		return
	var n: Node2D = _fog_nodes[index]
	_fog_nodes.erase(index)
	var t := create_tween()
	t.tween_property(n, "modulate:a", 0.0, 1.2)
	t.tween_callback(n.queue_free)


func _exit_tree() -> void:
	for id in _tasks.values() + _art_tasks.values():
		WorkerThreadPool.wait_for_task_completion(id)


## Wywolywane co klatke z prostokatem widoku w jednostkach sceny.
func update_view(view: Rect2, zoom: float) -> void:
	_objects.visible = zoom >= OBJECT_ZOOM
	_smoke.visible = smoke > 0.01 and zoom >= 1.15
	if _smoke.visible:
		_smoke_mat.set_shader_parameter("amount", smoke * clampf((zoom - 1.15) * 3.0, 0.0, 1.0))
	_small_art = zoom < FULL_ART_ZOOM
	_tick += 1
	_collect()
	_collect_art()
	holidays.update(_loaded, zoom)
	if _tick % 6 != 1:
		return
	var g := view.grow(60.0)
	var corners := [g.position, g.end, Vector2(g.position.x, g.end.y), Vector2(g.end.x, g.position.y)]
	var r := Rect2(Iso.to_world(corners[0]), Vector2.ZERO)
	for c in corners:
		r = r.expand(Iso.to_world(c))
	var a := Vector2i((r.position / map.chunk_m).floor()).clamp(Vector2i.ZERO, map.grid_size - Vector2i.ONE)
	var b := Vector2i((r.end / map.chunk_m).floor()).clamp(Vector2i.ZERO, map.grid_size - Vector2i.ONE)
	var want: Array = []
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			var c := Vector2i(x, y)
			var s := map.chunk_m
			var o := Iso.at(Vector2(c) * s)
			if g.intersects(Rect2(o + Vector2(-s * Iso.KX, -40), Vector2(s * 2.0 * Iso.KX, s + 40))):
				want.append(c)
	var mid := Iso.to_world(view.get_center()) / map.chunk_m - Vector2(0.5, 0.5)
	want.sort_custom(func(p: Vector2i, q: Vector2i) -> bool:
		return mid.distance_squared_to(Vector2(p)) < mid.distance_squared_to(Vector2(q)))
	pending = 0
	for c in _redo.keys():
		if not _tasks.has(c) and _tasks.size() < 3:
			_redo.erase(c)
			if _loaded.has(c):
				_start(c)
	for c in want:
		if _loaded.has(c):
			_loaded[c].seen = _tick
			if _objects.visible:
				_want_art(c)
			continue
		pending += 1
		if not _tasks.has(c) and _tasks.size() < 3:
			_start(c)
	_trim_art()
	if _loaded.size() > MAX_LOADED:
		var old := _loaded.keys().filter(func(c: Vector2i) -> bool: return _loaded[c].seen < _tick)
		old.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return _loaded[p].seen < _loaded[q].seen)
		for c in old.slice(0, _loaded.size() - MAX_LOADED):
			_drop_art(c)
			for n in _loaded[c].nodes:
				n.queue_free()
			_loaded.erase(c)


func loaded_count() -> int:
	return _loaded.size()


func refresh(c: Vector2i) -> void:
	_redo[c] = true


func _start(c: Vector2i) -> void:
	_tasks[c] = WorkerThreadPool.add_task(_work.bind(c, map.sites_in_chunk(c), map.cleared_near(c)), false, "kafel")


func _work(c: Vector2i, sites: Array, cleared: Array) -> void:
	var data := Builder.new().build(c, map.chunk_m, sites, cleared)
	_mutex.lock()
	_results.append([c, data])
	_mutex.unlock()


func _collect() -> void:
	_mutex.lock()
	var item: Array = _results.pop_front() if not _results.is_empty() else []
	_mutex.unlock()
	if item.is_empty():
		return
	var c: Vector2i = item[0]
	WorkerThreadPool.wait_for_task_completion(_tasks[c])
	_tasks.erase(c)
	if item[1].has("lookup"):
		map.store_lookup(c, item[1].lookup)
		if show_consents:
			_consent.queue_redraw()
	var near: Dictionary = item[1].get("near", {})
	if not item[1].get("models", {}).is_empty():
		models.merge(item[1].models)
		models_changed.emit()
	var old: Dictionary = _loaded.get(c, {})
	var nodes: Array = []
	var art_node: MeshInstance2D = null
	for pair in [["ground", _ground], ["objects", _objects]]:
		var arrays: Array = item[1].get(pair[0], [])
		if arrays.is_empty():
			continue
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var n := MeshInstance2D.new()
		n.mesh = mesh
		n.material = material_map
		n.position = Iso.at(Vector2(c) * map.chunk_m)
		n.z_index = c.x + c.y if pair[0] == "objects" else 0
		pair[1].add_child(n)
		n.modulate.a = 0.0
		if pair[0] == "objects" and not near.is_empty():
			# Domy pokaza sie razem z obrazkiem kafla.
			n.visible = false
			n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			art_node = n
		else:
			if old.is_empty():
				n.create_tween().tween_property(n, "modulate:a", 1.0, 0.3)
		nodes.append(n)
	var now := {"nodes": nodes, "seen": _tick, "near": near if art_node != null else {}, "art": art_node, "has_art": false, "small": false, "winter": false, "mb": 0.0}
	if not old.is_empty():
		# Podmiana bez migniecia: nowe siatki przejmuja wczytany juz obrazek.
		if old.has_art and art_node != null:
			art_node.visible = true
			art_node.texture = old.art.texture
			now.merge({"has_art": true, "small": old.small, "winter": old.winter, "mb": old.mb}, true)
		for n in nodes:
			n.modulate.a = 1.0
		for n in old.nodes:
			n.queue_free()
		_drop_smoke(old)
	_loaded[c] = now
	if now.has_art:
		_add_smoke(c)


# --- obrazki kafli z domami ---

func _want_art(c: Vector2i) -> void:
	var l: Dictionary = _loaded[c]
	if l.near.is_empty() or l.has_art and l.winter == winter and (not l.small or _small_art):
		return
	pending += 1
	if _art_tasks.has(c) or _art_tasks.size() >= 2:
		return
	var small := _small_art
	var cold := winter
	_art_tasks[c] = WorkerThreadPool.add_task(func() -> void:
		var img := Sprites.read_near_image(c, small, cold)
		_mutex.lock()
		_art_ready.append([c, img, small, cold])
		_mutex.unlock(), false, "domy")


func _collect_art() -> void:
	_mutex.lock()
	var item: Array = _art_ready.pop_front() if not _art_ready.is_empty() else []
	_mutex.unlock()
	if item.is_empty():
		return
	var c: Vector2i = item[0]
	WorkerThreadPool.wait_for_task_completion(_art_tasks[c])
	_art_tasks.erase(c)
	if not _loaded.has(c):
		return
	var l: Dictionary = _loaded[c]
	if item[3] != winter or l.has_art and l.winter == winter and item[2]:
		return
	if not l.has_art:
		l.art.visible = true
		l.art.create_tween().tween_property(l.art, "modulate:a", 1.0, 0.3)
	l.has_art = true
	l.small = item[2]
	l.winter = item[3]
	if item[1] == null:
		return
	var t := ImageTexture.create_from_image(item[1])
	l.art.texture = t
	l.mb = t.get_width() * t.get_height() * 5.34 / 1048576.0
	for id in l.near.s:
		var e: Array = Sprites.near_entry(l.near.s[id], 0.5 if l.small else 1.0)
		e.append(t)
		Sprites.near["B" + id] = e
	_add_smoke(c)
	models_changed.emit()


## Kominy domow z kafla jako jedna siatka. Uklad wpisu: tools/art/kominy.py.
func _add_smoke(c: Vector2i) -> void:
	var l: Dictionary = _loaded[c]
	_drop_smoke(l)
	var list: Array = []
	for id in l.near.s:
		var e: Array = l.near.s[id]
		# Dzialki pod nowe domy maja obrazki od poczatku, ale dymia dopiero gotowe domy.
		if e.size() > 10 and (int(id) < 98000000000 or map.clients.has(int(id))):
			list.append([int(id), Iso.at(Vector2(e[7], e[8])) + Vector2(e[9], e[10])])
	if list.is_empty():
		return
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_2D
	m.use_custom_data = true
	m.mesh = _smoke_quad
	m.instance_count = list.size()
	for i in list.size():
		var id: int = list[i][0]
		m.set_instance_transform_2d(i, Transform2D(0.0, list[i][1]))
		m.set_instance_custom_data(i, Color(fposmod(id * 0.618034, 1.0), fposmod(id * 0.7548777, 1.0), 0.0))
	var n := MultiMeshInstance2D.new()
	n.multimesh = m
	n.material = _smoke_mat
	_smoke.add_child(n)
	l.smoke = n


func _drop_smoke(l: Dictionary) -> void:
	if l.get("smoke") != null:
		l.smoke.queue_free()
		l.smoke = null


## Pora roku: 0 wiosna, 1 lato, 2 jesien, 3 zima. Domy w sniegu wchodza, gdy ziemia jest juz biala, a wiosna schodza przed odwilza.
## Nastepna pora roku ustawi sie od razu, bez przejscia.
func forget_season() -> void:
	_season = -1


func set_season(s: int, time: float) -> void:
	if s == _season:
		return
	var first := _season < 0
	_season = s
	var t: Texture2D = load("res://data/art/drzewa_%s.webp" % Sprites.SEASONS[s])
	if first:
		winter = s == 3
		material_map.set_shader_parameter("trees_a", t)
		material_map.set_shader_parameter("trees_b", t)
		set_mood("snow", 1.0 if s == 3 else 0.0, time)
	else:
		material_map.set_shader_parameter("trees_b", t)
		var w := create_tween()
		w.tween_method(func(v: float) -> void: material_map.set_shader_parameter("trees_mix", v), 0.0, 1.0, maxf(time, 0.1))
		w.tween_callback(func() -> void:
			material_map.set_shader_parameter("trees_a", t)
			material_map.set_shader_parameter("trees_mix", 0.0))
		if s == 3:
			set_mood("snow", 1.0, time)
			w.tween_callback(func() -> void: winter = _season == 3)
		else:
			winter = false
			create_tween().tween_callback(func() -> void: set_mood("snow", 0.0, time)).set_delay(1.5)
	set_mood("autumn", 0.75 if s == 2 else 0.0, time)


func set_smoke(v: float, time := 4.0) -> void:
	create_tween().tween_property(self, "smoke", v, time)


func _drop_art(c: Vector2i) -> void:
	var l: Dictionary = _loaded[c]
	if not l.has_art:
		return
	_drop_smoke(l)
	l.has_art = false
	l.mb = 0.0
	l.art.texture = null
	l.art.visible = false
	l.art.modulate.a = 0.0
	for id in l.near.s:
		Sprites.near.erase("B" + id)
	models_changed.emit()


func _trim_art() -> void:
	var held := _loaded.keys().filter(func(c: Vector2i) -> bool: return _loaded[c].has_art)
	var total := 0.0
	for c in held:
		total += _loaded[c].mb
	if total <= MAX_ART_MB:
		return
	held.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return _loaded[p].seen < _loaded[q].seen)
	for c in held:
		if total <= MAX_ART_MB:
			return
		if _loaded[c].seen < _tick:
			total -= _loaded[c].mb
			_drop_art(c)


func snowy() -> bool:
	return _mood.get("snow", 0.0) > 0.5


func set_mood(key: String, value: float, time := 1.2) -> void:
	var from: float = _mood.get(key, 0.0)
	_mood[key] = value
	create_tween().tween_method(func(v: float) -> void: _set_mood(key, v), from, value, time)


func _set_mood(key: String, v: float) -> void:
	material_map.set_shader_parameter(key, v)
	if key == "emergency":
		traffic.material.set_shader_parameter(key, v)


func set_night(v: float) -> void:
	traffic.set_night(v)
	holidays.set_night(v)
	_smoke_mat.set_shader_parameter("night", v)
	_smoke_mat.set_shader_parameter("share", lerpf(0.35, 0.6, v))
	material_map.set_shader_parameter("night", v)


func set_consents(c: RefCounted) -> void:
	consents = c
	consents.changed.connect(_consent.queue_redraw)


func set_route(parcels: Array, medium: int) -> void:
	route_parcels = parcels
	route_medium = medium
	_consent.queue_redraw()


## Zielony: zgoda, czerwony: odmowa, zolty: dzialka na trasie, ktorej wlasciciela trzeba zapytac.
func _draw_consents() -> void:
	if consents == null:
		return
	if show_consents:
		for id in consents.records:
			if not id in route_parcels:
				var r: Dictionary = consents.records[id]
				_paint_parcel(id, _consent_color(r.s == "yes", r.s == "no", int(r.m)))
	for id in route_parcels:
		_paint_parcel(id, _consent_color(consents.has_consent(id, route_medium), consents.is_refused(id, route_medium), route_medium))


## Mapa zasiegu: {id domu: 0 poza zasiegiem, 1 slabo, 2 dobrze}; pusty slownik chowa ja.
func set_coverage(states: Dictionary) -> void:
	_cover_state = states
	_cover.queue_redraw()


func _draw_coverage() -> void:
	if _cover_state.is_empty():
		return
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for id in _cover_state:
		var c := Iso.at(map.clients[id].pos, 5.0)
		for ring in [[6.4, Color(0.04, 0.08, 0.12, 0.75)], [5.0, [Color("e0423c"), Color("f5b82e"), Color("35c75a")][_cover_state[id]]]]:
			var k := pts.size()
			for i in 8:
				pts.append(c + Vector2.from_angle(i * TAU / 8.0) * ring[0])
				cols.append(ring[1])
			for i in range(1, 7):
				idx.append_array([k, k + i, k + i + 1])
	RenderingServer.canvas_item_add_triangle_array(_cover.get_canvas_item(), idx, pts, cols)


func _consent_color(yes: bool, no: bool, medium: int) -> Color:
	if yes:
		return Color(0.1, 0.78, 0.3) if medium == 1 else Color(0.35, 0.95, 0.4)
	return Color(0.95, 0.2, 0.18) if no else Color(1.0, 0.75, 0.15)


func _paint_parcel(id: String, col: Color) -> void:
	if not map.known.has(id):
		return
	var pts := Iso.path(map.known[id].points)
	if not Geometry2D.triangulate_polygon(pts).is_empty():
		_consent.draw_colored_polygon(pts, Color(col, 0.62 if col.r > 0.9 and col.g < 0.5 else 0.42))
	pts.append(pts[0])
	_consent.draw_polyline(pts, Color(col, 0.95), 1.1)
