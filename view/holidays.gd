extends Node2D
## Swieta w grudniu: lampki na czesci domow i choinki na rynku w Jasle oraz przy urzedzie w Skolyszynie. Same ozdoby.

const Iso := preload("res://view/iso.gd")
const LIGHTS := "res://data/art/lampki.bin"
const TREES := [Vector2(12564, 2555), Vector2(2678, 2282)]
const TREE_PX := 14.0
const TREE_AT := Vector2(-5.071, -14.214)
const HALF := 0.85
const TREE_K := 1.55
const MIN_ZOOM := 1.7

var map: RefCounted
var amount := 0.0
var _on := false
var _data: Dictionary = {}
var _tiles: Dictionary = {}
var _trees: Array = []
var _mat := ShaderMaterial.new()
var _tint := Color.WHITE
var _dark := 0.0


func _init() -> void:
	_mat.shader = preload("res://view/lights.gdshader")
	visible = false


func set_active(on: bool, time: float) -> void:
	if on == _on:
		return
	_on = on
	if on:
		if _data.is_empty():
			var raw := FileAccess.get_file_as_bytes(LIGHTS)
			var d: Variant = JSON.parse_string(raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()) if not raw.is_empty() else null
			_data = d if d is Dictionary else {}
		if _trees.is_empty():
			for p in TREES:
				_add_tree(p)
		visible = true
	var t := create_tween()
	t.tween_property(self, "amount", 1.0 if on else 0.0, maxf(time, 0.05))
	if not on:
		t.tween_callback(_clear)


func _clear() -> void:
	if _on:
		return
	visible = false
	for c in _tiles.keys():
		drop(c)
	for t in _trees:
		t.queue_free()
	_trees = []


func set_night(v: float) -> void:
	_mat.set_shader_parameter("night", v)
	_dark = v
	_tint = Color.WHITE.lerp(Color(0.62, 0.64, 0.78), v)
	for t in _trees:
		t.get_child(1).modulate = _tint
		t.get_child(0).modulate.a = v


## Wywolywane razem z widokiem mapy. loaded: kafle wczytane przez map_view.
func update(loaded: Dictionary, zoom: float) -> void:
	if not visible:
		return
	modulate.a = clampf((zoom - MIN_ZOOM) * 2.0, 0.0, 1.0)
	_mat.set_shader_parameter("amount", amount)
	_mat.set_shader_parameter("zoom", zoom)
	for t in _trees:
		t.modulate.a = amount
	if modulate.a <= 0.0:
		return
	var made := 0
	for c in loaded:
		if made < 1 and not _tiles.has(c) and loaded[c].has_art and not loaded[c].near.is_empty():
			_tiles[c] = _build(loaded[c].near.s)
			made += 1
	for c in _tiles.keys():
		if not loaded.has(c) or not loaded[c].has_art:
			drop(c)


func drop(c: Vector2i) -> void:
	if _tiles[c] != null:
		_tiles[c].queue_free()
	_tiles.erase(c)


func _build(near: Dictionary) -> MeshInstance2D:
	var v := PackedVector2Array()
	var u := PackedVector2Array()
	var cols := PackedColorArray()
	for id in near:
		# Dom na dzialce pod budowe swieci dopiero, gdy ktos w nim mieszka.
		if not _data.has(id) or int(id) >= 98000000000 and not map.clients.has(int(id)):
			continue
		var d: Array = _data[id]
		var at := Iso.at(Vector2(near[id][7], near[id][8]))
		var col := Color(d[0] / 10.0 + 0.05, fposmod(int(id) * 0.618034, 1.0), 0.0)
		for i in range(1, d.size(), 4):
			_strand(v, u, cols, at + Vector2(d[i], d[i + 1]) * 0.1, at + Vector2(d[i + 2], d[i + 3]) * 0.1, col, i * 0.31)
	return _mesh(v, u, cols, self)


func _strand(v: PackedVector2Array, u: PackedVector2Array, cols: PackedColorArray, a: Vector2, b: Vector2, col: Color, from: float) -> void:
	var l := a.distance_to(b)
	if l < 0.05:
		return
	var n := (b - a).orthogonal() / l * HALF
	v.append_array([a + n, b + n, b - n, a + n, b - n, a - n])
	u.append_array([Vector2(from, 1), Vector2(from + l, 1), Vector2(from + l, -1), Vector2(from, 1), Vector2(from + l, -1), Vector2(from, -1)])
	for i in 6:
		cols.append(col)


func _mesh(v: PackedVector2Array, u: PackedVector2Array, cols: PackedColorArray, parent: Node2D) -> MeshInstance2D:
	if v.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var n := MeshInstance2D.new()
	n.mesh = m
	n.material = _mat
	parent.add_child(n)
	return n


func _add_tree(p: Vector2) -> void:
	var holder := Node2D.new()
	holder.position = Iso.at(p)
	# Cieply blask wokol choinki, widoczny noca.
	var halo := Sprite2D.new()
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([Color(1.0, 0.82, 0.5, 0.55), Color(1.0, 0.72, 0.4, 0.2), Color(1.0, 0.7, 0.4, 0.0)])
	g.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	halo.texture = g
	halo.scale = Vector2(0.72, 0.52)
	halo.position = Vector2(0, -3)
	halo.modulate.a = _dark
	holder.add_child(halo)
	var s := Sprite2D.new()
	s.texture = load("res://data/art/choinka.webp")
	s.centered = false
	s.position = TREE_AT * TREE_K
	s.scale = Vector2.ONE / TREE_PX * TREE_K
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.modulate = _tint
	holder.add_child(s)
	# Lancuch lampek po spirali, tylko od strony kamery.
	var v := PackedVector2Array()
	var u := PackedVector2Array()
	var cols := PackedColorArray()
	var last := Vector2.INF
	var along := 0.0
	for i in 361:
		var t := i / 360.0
		var z := 1.4 + 10.2 * t
		var r := 3.45 * (1.0 - z / 12.6) + 0.1
		var a := t * TAU * 6.0
		var w := Vector2(cos(a), sin(a)) * r
		var q := Vector2((w.x - w.y) * Iso.KX, (w.x + w.y) * 0.5 - z) * TREE_K
		if w.x + w.y < -0.15 * r:
			last = Vector2.INF
			continue
		if last != Vector2.INF:
			_strand(v, u, cols, last, q, Color(0.85, 0.3, 0.0), along)
			along += last.distance_to(q)
		last = q
	_mesh(v, u, cols, holder)
	add_child(holder)
	_trees.append(holder)
