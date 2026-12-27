extends RefCounted
## Obrazki modeli z Blendera: jeden atlas, tabela wycinkow i pomocnicze rysowanie.

const ATLAS := preload("res://data/art/atlas.png")
const MASK := preload("res://data/art/mask.png")
const HOUSE_L := [9.1, 11.0, 14.6]
const HOUSE_W := 8.4
const BARN_L := [9.0, 12.0, 17.0]
const BARN_W := 8.0
const SHED_L := [5.6, 8.4]
const SHED_W := 5.0
const ANGLES := 16

static var table: Dictionary = {}
## Strony atlasu: [tekstura, maska, rozmiar]. Zerowa to modele wspolne, dalsze to prawdziwe domy.
static var pages: Array = []
## Numer budynku -> [nazwa w tabeli, srodek podstawy w metrach].
static var real: Dictionary = {}


## Drzewa w czterech porach roku (tools/art/probka/pack_drzewa.py): {size, s}.
static var trees: Dictionary = {}
const SEASONS := ["wiosna", "lato", "jesien", "zima"]


## Wywolac raz z watku glownego, zanim ruszy budowanie kafli.
static func load_table() -> void:
	if not table.is_empty():
		return
	if FileAccess.file_exists("res://data/art/drzewa.json"):
		trees = JSON.parse_string(FileAccess.get_file_as_string("res://data/art/drzewa.json"))
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/art/atlas.json"))
	pages = [[ATLAS, MASK, Vector2(d.size[0], d.size[1])]]
	var t := {}
	for k in d.s:
		var v: Array = d.s[k]
		# Wycinek w pikselach, przesuniecie i rozmiar w metrach gry.
		t[k] = [Rect2(v[0], v[1], v[2], v[3]), Vector2(v[4], v[5]), Vector2(v[2], v[3]) / float(v[6]), 0]
	_load_real(t)
	table = t


## Domy zbudowane z pomiarow laserowych (tools/read_roofs.py, tools/art/domy.py).
static func _load_real(t: Dictionary) -> void:
	if not FileAccess.file_exists("res://data/art/domy.json"):
		return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/art/domy.json"))
	for i in d.sizes.size():
		pages.append([load("res://data/art/domy%d.png" % (i + 1)), load("res://data/art/domy%d_m.png" % (i + 1)),
			Vector2(d.sizes[i][0], d.sizes[i][1])])
	for k in d.s:
		var v: Array = d.s[k]
		var n := "B" + str(k)
		t[n] = [Rect2(v[1], v[2], v[3], v[4]), Vector2(v[5], v[6]), Vector2(v[3], v[4]) / float(v[7]), int(v[0]) + 1]
		real[int(k)] = [n, Vector2(v[8], v[9])]


## Domy z kafli doczytywanych okolicami (tools/art/pack_near.py). Tylko watek glowny:
## nazwa -> [wycinek, przesuniecie, rozmiar, tekstura].
static var near: Dictionary = {}
const NEAR_PATH := "res://data/art/near/%d_%d.bin"
## Zima: ten sam uklad, ale ze sniegiem.
const NEAR_WINTER := "res://data/art/near/%d_%dz.bin"


## Tabela domow kafla bez wczytywania obrazu: {size, s} albo {}.
static func read_near(c: Vector2i) -> Dictionary:
	var f := FileAccess.open(NEAR_PATH % [c.x, c.y], FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_buffer(f.get_32()).get_string_from_utf8())
	return d if d is Dictionary else {}


## Obraz kafla. Wolac z watku pobocznego, bo rozpakowanie trwa.
static func read_near_image(c: Vector2i, small: bool, winter: bool) -> Image:
	var path := NEAR_WINTER % [c.x, c.y]
	if not winter or not FileAccess.file_exists(path):
		path = NEAR_PATH % [c.x, c.y]
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	f.seek(4 + f.get_32())
	var img := Image.new()
	if img.load_webp_from_buffer(f.get_buffer(f.get_length() - f.get_position())) != OK:
		return null
	if small:
		img.shrink_x2()
	img.generate_mipmaps()
	return img


## k: ile razy pomniejszony jest wczytany obraz.
static func near_entry(v: Array, k := 1.0) -> Array:
	return [Rect2(v[0] * k, v[1] * k, v[2] * k, v[3] * k), Vector2(v[4], v[5]), Vector2(v[2], v[3]) / float(v[6])]


## Klatki robot w terenie (tools/art/praca.py) i zlecen specjalnych (zlecenia.py). Trafiaja do tabeli "near", bo maja wlasna teksture.
static func load_work() -> void:
	if near.has("kop0_0") or not FileAccess.file_exists("res://data/art/praca.json"):
		return
	for f in ["praca", "zlecenia", "hub"]:
		if not FileAccess.file_exists("res://data/art/%s.json" % f):
			continue
		var tex: Texture2D = load("res://data/art/%s.png" % f)
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/art/%s.json" % f))
		for k in d.s:
			near[k] = near_entry(d.s[k]) + [tex]


static func draw(ci: CanvasItem, name: String, at: Vector2, scale := 1.0, tint := Color.WHITE) -> void:
	load_table()
	if near.has(name):
		var q: Array = near[name]
		ci.draw_texture_rect_region(q[3], Rect2(at + q[1] * scale, q[2] * scale), q[0], tint)
		return
	var s: Array = table[name]
	ci.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ci.draw_texture_rect_region(pages[s[3]][0], Rect2(at + s[1] * scale, s[2] * scale), s[0], tint)


## Dobiera model do prostokata budynku: [nazwa, skala] albo [] gdy zaden nie pasuje.
static func building(kind: int, floors: int, r: PackedVector2Array) -> Array:
	var e := r[1] - r[0]
	var l := e.length()
	var w := r[1].distance_to(r[2])
	if l < w:
		e = r[2] - r[1]
		var t := l
		l = w
		w = t
	if w < 1.5:
		return []
	var area := l * w
	var prefix := "s"
	var lens: Array = SHED_L
	var width := SHED_W
	if kind == 0:
		if area > 300.0 or floors > 2:
			return []
		prefix = "h2" if floors == 2 else "h1"
		lens = HOUSE_L
		width = HOUSE_W
	elif kind == -2 or kind == -1 and area > 70.0:
		if area > 420.0:
			return []
		prefix = "b"
		lens = BARN_L
		width = BARN_W
	elif kind != -1 and kind != -3 or area > 120.0:
		return []
	var ratio := l / w
	var best := 0
	for i in lens.size():
		if absf(log(lens[i] / width / ratio)) < absf(log(lens[best] / width / ratio)):
			best = i
	if absf(log(lens[best] / width / ratio)) > 0.4:
		return []
	var a := fposmod(atan2(-e.y, e.x) + PI * 0.25, PI)
	return ["%s%d_%d" % [prefix, best, mini(int(a / PI * ANGLES), ANGLES - 1)], sqrt(area / (lens[best] * width))]
