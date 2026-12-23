extends Node2D
## Strumieniowanie kafli wokol kamery, zamglenie zablokowanych obszarow i nastroj mapy.

const Iso := preload("res://view/iso.gd")
const Builder := preload("res://view/chunk_builder.gd")
const MapData := preload("res://world/map_data.gd")
const OBJECT_ZOOM := 0.75
const MAX_LOADED := 90

var map: MapData
var material_map := ShaderMaterial.new()
var _ground := Node2D.new()
var _objects := Node2D.new()
var _fog := Node2D.new()
var _loaded: Dictionary = {}
var _tasks: Dictionary = {}
var _results: Array = []
var _mutex := Mutex.new()
var _fog_nodes: Dictionary = {}
var _tick := 0
var pending := 0
var _mood: Dictionary = {}


func setup(m: MapData) -> void:
	map = m
	material_map.shader = preload("res://view/map.gdshader")
	for n in [_ground, _objects, _fog]:
		add_child(n)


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
	for id in _tasks.values():
		WorkerThreadPool.wait_for_task_completion(id)


## Wywolywane co klatke z prostokatem widoku w jednostkach sceny.
func update_view(view: Rect2, zoom: float) -> void:
	_objects.visible = zoom >= OBJECT_ZOOM
	_tick += 1
	_collect()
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
	for c in want:
		if _loaded.has(c):
			_loaded[c].seen = _tick
			continue
		pending += 1
		if not _tasks.has(c) and _tasks.size() < 3:
			_tasks[c] = WorkerThreadPool.add_task(_work.bind(c), false, "kafel")
	if _loaded.size() > MAX_LOADED:
		var old := _loaded.keys().filter(func(c: Vector2i) -> bool: return _loaded[c].seen < _tick)
		old.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return _loaded[p].seen < _loaded[q].seen)
		for c in old.slice(0, _loaded.size() - MAX_LOADED):
			for n in _loaded[c].nodes:
				n.queue_free()
			_loaded.erase(c)


func _work(c: Vector2i) -> void:
	var data := Builder.new().build(c, map.chunk_m)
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
	var nodes: Array = []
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
		nodes.append(n)
	_loaded[c] = {"nodes": nodes, "seen": _tick}


func set_mood(key: String, value: float, time := 1.2) -> void:
	var from: float = _mood.get(key, 0.0)
	_mood[key] = value
	create_tween().tween_method(func(v: float) -> void: material_map.set_shader_parameter(key, v), from, value, time)
