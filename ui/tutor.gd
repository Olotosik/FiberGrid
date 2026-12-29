extends Control
## Samouczek w trakcie gry: jedno polecenie na raz, strzalka na mapie i ramka wokol przycisku.
## Potem krotkie podpowiedzi, gdy cos dzieje sie pierwszy raz. Stan jest w zapisie gry (sim.lesson).

const S := preload("res://ui/style.gd")
const B := preload("res://core/balance.gd")
const STEPS := 6
const TITLES := ["", "Postaw centralę", "Powieś mufę", "Połącz kablem", "Poczekaj na ekipę", "Podłącz pierwszy dom", "Masz klienta"]
## Okna na srodku ekranu, przy ktorych samouczek sie chowa.
const HIDE := ["guide", "news", "settings", "confirm", "transfer", "repair", "summary", "start", "bankrupt", "pilot", "training"]
const TIPS := {
	"incident": ["Pierwsza awaria", "Kabel albo urządzenie przestało działać i część klientów nie ma internetu. Dotknij awarii i wyślij ekipę serwisową. Im dłużej to trwa, tym bardziej spada zadowolenie."],
	"consent": ["Potrzebna zgoda sąsiada", "Kabel idzie nad cudzą działką. Zapytaj właściciela w oknie trasy. Gdy odmówi, możesz dać odszkodowanie albo poszukać objazdu."],
	"ports": ["Skończyły się porty", "Jedna z muf nie przyjmie już więcej domów. Powieś obok następną albo dotknij pełnej mufy i zamontuj większy splitter."],
	"signal": ["Słaby sygnał", "Światło słabnie na każdej kolejnej mufie i na długim kablu. Postaw w pobliżu stację POP albo poprowadź osobny kabel prosto z HUB-a."],
	"block": ["Zgłosił się blok", "Do bloku prowadzisz jeden kabel, a w piwnicy staje szafa. Potem dotykasz bloku i wysyłasz ekipę do kolejnych mieszkań."],
	"big": ["Umowa z dużym klientem", "Fioletowa teczka to szkoła, urząd albo zakład. Płaci dużo więcej niż dom, ale chce osobnego kabla. Dotknij teczki i sprawdź warunki."],
	"crew": ["Ekipa nie nadąża", "Zlecenia czekają w kolejce, więc budowa się wydłuża. W menu Ekipy zatrudnisz kolejną osobę. Pamiętaj, że pensję płacisz co miesiąc."],
	"skill": ["Punkt rozwoju", "Za każdy poziom firmy dostajesz ulepszenie, na przykład tańszy kabel albo szybsze naprawy. Wybierz pierwsze."],
	"region": ["Stać Cię na nowy obszar", "Nowa miejscowość to nowi klienci. Zostaw sobie jeszcze pieniądze na HUB i pierwsze mufy, bo tam zaczynasz budowę od zera."],
}

var game: Node
var sim: RefCounted
## Na co teraz pokazuje samouczek: przycisk (Control), miejsce na mapie (Vector2) albo nic.
var target: Variant = null
var tip := ""
var _panel := PanelContainer.new()
var _title: Label
var _text: Label
var _why: Label
var _skip: Button
var _show: Button
var _next: Button
var _t := 0.0
var _acc := 0.0
var _quiet := 0.0
var _spots := {}
var _last := ""
var _point: Control
var _point_t := 0.0


func setup(g: Node) -> void:
	game = g
	sim = g.sim
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", S.box(Color(S.NAVY, 0.97), 14, S.AMBER, 13))
	_panel.visible = false
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	_title = S.label("", 20, S.AMBER, S.F_BOLD)
	_skip = S.button("Pomiń samouczek", stop, 42)
	_skip.add_theme_font_size_override("font_size", 17)
	v.add_child(S.row([S.icon("help", 26, S.AMBER), _title, S.spacer(), _skip], 8))
	_text = S.wrap("", 23, S.TEXT)
	v.add_child(_text)
	_why = S.wrap("", 19, S.MUTED)
	v.add_child(_why)
	_show = S.button("Pokaż", func() -> void:
		var what := tip
		_close_tip()
		show_me(what), 54)
	_next = S.button("Rozumiem", _on_next, 54)
	S.tint_button(_next, Color("e7a21f"), Color("1b1404"))
	for b in [_show, _next]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(S.row([_show, _next], 10))


## Zaczyna od pierwszego kroku. W trwajacej grze cwiczy sie na nowej mufie i nowym domu.
func begin() -> void:
	sim.lesson = {"on": true, "from": sim.graph.next_id, "clients": sim.client_units + sim.pending.size(), "info": 0, "tips": []}
	_spots = {}
	_last = ""
	tip = ""


func stop() -> void:
	if sim.lesson.get("on", false):
		sim.lesson.on = false
		game.play("tap")
		game.set_option("tutor", false)
		game.hud.toast("Pomoc jest zawsze pod znakiem zapytania.", "info")
	_quiet = 6.0


func _mufas() -> Array:
	return sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return B.SPLIT_PORTS.has(int(n.kind)) and n.id >= int(sim.lesson.from))


## Krok wynika ze stanu gry, wiec nie da sie go zgubic ani po wczytaniu, ani po cofnieciu budowy.
func step() -> int:
	if not sim.lesson.get("on", false):
		return 0
	if sim.count_nodes([B.Kind.HUB]) == 0:
		return 1
	if int(sim.lesson.info) == 0 and sim.client_units + sim.pending.size() <= int(sim.lesson.clients):
		var m := _mufas()
		if m.is_empty():
			return 2
		if not m.any(func(n: Dictionary) -> bool: return n.online):
			return 4 if m.any(func(n: Dictionary) -> bool: return not sim.graph.adjacency[n.id].is_empty()) else 3
	return 5 if sim.client_units <= int(sim.lesson.clients) and int(sim.lesson.info) == 0 else 6


func _process(delta: float) -> void:
	_t += delta
	if not game.playing or game.pilot != null:
		_panel.visible = false
		return
	_point_t -= delta
	_quiet -= delta
	_acc += delta
	if _acc > 0.15:
		_acc = 0.0
		_refresh()
	if _panel.visible:
		var low: float = game.hud.toolbar_top() - 12.0
		var wide := clampf(size.x - 330.0 - 530.0, 460.0, 680.0)
		_panel.custom_minimum_size.x = wide
		_panel.size.x = wide
		_panel.reset_size()
		_panel.position = Vector2(328.0 + (size.x - 330.0 - 530.0 - wide) * 0.5, low - _panel.size.y)
	queue_redraw()


func _refresh() -> void:
	target = null
	var n := step()
	if game.dialogs.kind in HIDE:
		_panel.visible = false
		return
	if n > 0:
		tip = ""
		var d := _lesson(n)
		target = d[2]
		game.hud.hint("")
		_say("Krok %d z %d: %s" % [n, STEPS, TITLES[n]], d[0], d[1], n == 6, false, true)
		return
	if tip == "":
		_find_tip()
	_panel.visible = tip != ""
	if tip != "":
		_say(TIPS[tip][0], TIPS[tip][1], "", true, tip != "consent" and not (tip == "incident" and game.dialogs.kind == "incident"), false)


func _say(title: String, text: String, why: String, next: bool, show: bool, skip: bool) -> void:
	_title.text = title
	_text.text = text
	_why.text = why
	_why.visible = why != ""
	_next.visible = next
	_show.visible = show
	_next.get_parent().visible = next or show
	_skip.visible = skip
	_panel.visible = true


## Zwraca polecenie, powod i cel strzalki.
func _lesson(n: int) -> Array:
	var kind: String = game.dialogs.kind
	var main: Button = game.dialogs.main_button()
	# Kamera leci do celu raz, gdy gracz wezmie narzedzie do reki.
	var key := "%d%s" % [n, game.tool]
	var fresh := key != _last
	_last = key
	match n:
		1:
			var why := "Centrala to siedziba firmy. Stąd wychodzi cały internet."
			if game.tool != "hub":
				return ["Dotknij przycisku HUB na dole.", why, game.hud.tool_button("hub")]
			if kind == "place":
				return ["Zatwierdź przyciskiem „Postaw”.", why, main]
			var at := _spot("hub", _hub_spot)
			if fresh:
				game.fly_to(at, 2.2)
			return ["Dotknij zielonej działki pod strzałką.", "Obok jest dużo domów, więc szybko znajdziesz klientów.", at]
		2:
			var why := "Mufa rozdziela jeden kabel na 8 domów w pobliżu."
			if game.tool != "mufa":
				return ["Dotknij przycisku Mufa na dole.", why, game.hud.tool_button("mufa")]
			if kind == "place":
				if game.net.ghost.get("ok", false):
					return ["Zatwierdź przyciskiem „Postaw”.", why, main]
				return ["Tu się nie da. Dotknij słupa pod strzałką.", why, _spot("mufa", _mufa_spot)]
			var at := _spot("mufa", _mufa_spot)
			if fresh:
				game.fly_to(at, 2.8)
			return ["Dotknij słupa pod strzałką.", "Mufa zawsze wisi na słupie. Najlepiej tam, gdzie wokół stoi dużo domów.", at]
		3:
			var why := "Bez kabla z centrali mufa nie ma sygnału."
			if kind == "route":
				if main != null and main.disabled:
					return _blocked()
				return ["Zatwierdź trasę przyciskiem „Buduj”.", why, main]
			if game.tool != "cable":
				return ["Dotknij przycisku Kabel na dole.", why, game.hud.tool_button("cable")]
			var a: Vector2 = sim.graph.nodes.values().filter(func(x: Dictionary) -> bool: return x.kind == B.Kind.HUB)[0].pos
			var b: Vector2 = _mufas()[0].pos
			if game._cable_from == 0:
				return ["Dotknij centrali HUB.", "Kabel łączy dwa miejsca: najpierw początek, potem koniec.", a]
			return ["Teraz dotknij mufy.", "Kabel łączy dwa miejsca: najpierw początek, potem koniec.", b]
		4:
			var fast: Variant = game.hud.speed_button() if game.speed < 2.0 else null
			return ["Ekipa wiesza kabel. Pasek na mapie pokazuje, ile zostało.", "Każda budowa trwa. Czas przyspieszysz strzałkami na górze." if fast != null else "Za chwilę mufa się zaświeci i będzie można podłączać domy.", fast]
		5:
			if sim.pending.size() > 0 and sim.client_units + sim.pending.size() > int(sim.lesson.clients):
				return ["Ekipa jedzie podłączyć dom.", "Gdy skończy, klient zacznie płacić co miesiąc.", game.hud.speed_button() if game.speed < 2.0 else null]
			var why := "Pomarańczowa ikona to ktoś, kto chce mieć u Ciebie internet."
			if kind == "route":
				if main != null and main.disabled:
					return _blocked()
				return ["Sprawdź cenę i zatwierdź przyciskiem „Buduj”.", "Na górze okna widać, ile klient będzie płacił co miesiąc.", main]
			var id := _request()
			if id == 0:
				return ["Poczekaj chwilę na zgłoszenie.", why, null]
			var at: Vector2 = sim.world.clients[id].pos
			if fresh or _spots.get("seen", 0) != id:
				_spots.seen = id
				game.fly_to(at, 2.8)
			if kind == "request":
				return ["Ten dom jest za daleko od mufy. Wybierz zgłoszenie pod strzałką.", why, at]
			return ["Dotknij zgłoszenia pod strzałką.", why, at]
	if int(sim.lesson.info) == 0:
		return ["Na górze widzisz kasę, a pod nią zarobek na miesiąc. Obok są klienci, obciążenie sieci i zadowolenie.", "Na początku zarobek jest na minusie, bo płacisz ekipom. Kilka domów to zmieni.", game.hud.money_box()]
	return ["Dalej prowadzą Cię zadania po lewej. Gdy nie wiesz, jak je zrobić, dotknij karty zadania.", "Powtarzasz to samo: mufa przy domach, kabel, zgłoszenia. Za zadania są nagrody.", game.hud.mission_card()]


## Trasy nie da sie jeszcze zatwierdzic.
func _blocked() -> Array:
	var ask: Button = game.dialogs.ask_button()
	if ask != null:
		return ["Zapytaj właściciela działki o zgodę.", "Ta trasa idzie nad cudzą działką. Zwykle się zgadzają.", ask]
	if not "zgód" in game.dialogs.main_button().text:
		return ["Brakuje pieniędzy na tę trasę. Wybierz krótszą.", "Koszt widać przy każdej trasie na górze okna.", null]
	return ["Właściciel odmówił. Dotknij innej trasy na górze okna.", "Możesz też dać odszkodowanie albo wybrać „Znajdź obejście” na dole listy.", null]


func _on_next() -> void:
	game.play("tap")
	if tip != "":
		_close_tip()
		return
	if step() == 6:
		sim.lesson.info = int(sim.lesson.info) + 1
		if sim.lesson.info > 1:
			sim.lesson.on = false
			game.set_option("tutor", false)
			game.save_now()
			_quiet = 20.0
	_refresh()


func _spot(key: String, find: Callable) -> Vector2:
	if not _spots.has(key):
		_spots[key] = find.call()
	return _spots[key]


## Dzialka, na ktora stac gracza, z wieloma domami obok i slupem, do ktorego kabel idzie krotko i bez zgod.
func _hub_spot() -> Vector2:
	var list: Array = []
	for s in sim.world.hub_sites:
		if s.region in sim.unlocked and s.price + sim.node_cost(B.Kind.HUB) <= sim.money * 0.5:
			list.append([sim.world.clients_near(s.pos, 220.0).size() - s.price / 1500.0, s.pos])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for x in list.slice(0, 16):
		if _mufa_near(x[1], 6)[1]:
			return x[1]
	return list[0][1] if not list.is_empty() else sim.world.regions[0].center


func _mufa_spot() -> Vector2:
	return _mufa_near(sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind == B.Kind.HUB)[0].pos, 16)[0]


## [slup, czy kabel z centrali obejdzie sie bez zgod]. Wazne sa domy wokol slupa i odleglosc od centrali.
func _mufa_near(hub: Vector2, tries: int) -> Array:
	var taken: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind != B.Kind.CLIENT).map(func(n: Dictionary) -> Vector2: return n.pos)
	var seen := {}
	var list: Array = []
	for id in sim.world.clients_near(hub, 240.0):
		var pole: Dictionary = sim.world.nearest_pole(sim.world.clients[id].pos, 60.0, taken)
		if pole.is_empty() or seen.has(pole.pos) or not sim.world.region_at(pole.pos) in sim.unlocked:
			continue
		seen[pole.pos] = true
		var homes: int = sim.world.clients_near(pole.pos, 80.0).filter(func(c: int) -> bool: return not sim.subscribers.has(c) and sim.world.clients[c].kind == 0).size()
		if homes >= 3:
			list.append([minf(homes, 9.0) - pole.pos.distance_to(hub) / 40.0, pole.pos])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for x in list.slice(0, tries):
		var own: Array = game._own_parcels([hub, x[1]])
		var r: Dictionary = game.planner.along_roads(hub, x[1], B.Medium.AERIAL, false, own, [])
		if not r.is_empty() and r.length < 380.0 and sim.consents.missing(r.parcels, r.medium).is_empty():
			return [x[1], true]
	return [list[0][1] if not list.is_empty() else hub, false]


## Zgloszenie, ktore na pewno da sie podlaczyc, najlepiej bez pytania sasiadow. Gdy go nie ma, ktos sie zglasza.
func _request() -> int:
	var now: int = _spots.get("request", 0)
	if now != 0 and sim.requests.has(now):
		return now
	if _t < _spots.get("again", 0.0):
		return 0
	_spots.again = _t + 2.0
	var near: Array = []
	for m in _mufas():
		if m.online:
			near.append_array(sim.world.clients_near(m.pos, B.MAX_DROP_M).filter(func(c: int) -> bool:
				return sim.world.clients[c].kind == 0 and not sim.subscribers.has(c) and not sim.pending.has(c)))
			near.sort_custom(func(a: int, b: int) -> bool: return sim.world.clients[a].pos.distance_to(m.pos) < sim.world.clients[b].pos.distance_to(m.pos))
			break
	var spare := 0
	for id in near.slice(0, 14):
		var list: Array = game._mufa_options(id).list
		if list.is_empty():
			continue
		var v: Dictionary = list[0].vs[game._cheapest(list[0].vs)]
		if sim.consents.missing(v.parcels, v.medium).is_empty():
			spare = id
			break
		if spare == 0:
			spare = id
	if spare != 0 and not sim.requests.has(spare):
		sim.add_request(spare, 0, false)
	_spots.request = spare
	return spare


# --- podpowiedzi ---

func _find_tip() -> void:
	if _quiet > 0.0 or sim.lesson.is_empty() or game.tool != "" and game.dialogs.kind != "route" or not game.dialogs.kind in ["", "incident", "route"]:
		return
	for id in TIPS:
		if not id in sim.lesson.tips and _happens(id):
			tip = id
			sim.lesson.tips.append(id)
			return


func _happens(id: String) -> bool:
	if id == "consent":
		return game.dialogs.kind == "route" and game.dialogs.main_button() != null and "zgód" in game.dialogs.main_button().text
	if game.dialogs.kind == "route":
		return false
	match id:
		"incident":
			return sim.incidents.active.values().any(func(i: Dictionary) -> bool: return i.type != "overload" and not i.dispatched)
		"ports":
			return _full() != 0
		"signal":
			return _weak() != 0
		"block":
			return _block() != 0
		"big":
			return not sim.contracts.offers.is_empty()
		"crew":
			return _busy_crew() != ""
		"skill":
			return sim.skills.points(sim.level) > 0
		"region":
			return sim.unlocked.size() == 1 and sim.client_units >= 40 and sim.money > _next_region_cost() * 1.3
	return false


func _full() -> int:
	for n in sim.graph.nodes.values():
		if B.SPLIT_PORTS.has(int(n.kind)) and n.online and sim.graph.ports_free(n.id) == 0:
			return n.id
	return 0


func _weak() -> int:
	for n in sim.graph.nodes.values():
		if n.kind != B.Kind.HUB and n.online and n.margin < B.WEAK_MARGIN_DB:
			return n.id
	return 0


func _block() -> int:
	for id in sim.requests:
		if sim.world.clients.has(id) and sim.world.clients[id].kind == 1:
			return id
	return 0


func _busy_crew() -> String:
	for type in B.CREW_NAME:
		if sim.jobs.workload(type).busy:
			return type
	return ""


func _next_region_cost() -> float:
	var low := INF
	for i in sim.world.regions.size():
		if not i in sim.unlocked:
			low = minf(low, sim.world.regions[i].cost)
	return low


func _close_tip() -> void:
	tip = ""
	_quiet = 12.0
	_panel.visible = false


## Wskazuje przycisk ramka przez kilka sekund.
func point_at(c: Control) -> void:
	_point = c
	_point_t = 7.0


## „Pokaz” w podpowiedzi i w karcie zadania: leci do miejsca albo wskazuje przycisk.
func show_me(what: String) -> void:
	game.play("tap")
	game.dialogs.close()
	match what:
		"hub", "mufa", "cable", "pop":
			point_at(game.hud.tool_button(what))
		"splitters":
			point_at(game.hud.tool_button("mufa"))
		"backups":
			point_at(game.hud.tool_button("cable"))
		"pops":
			point_at(game.hud.tool_button("pop"))
		"incident", "repairs":
			for i in sim.incidents.active.values():
				game.open_incident(i.id, true)
				return
			game.hud.toast("Teraz nic nie jest zepsute. Gdy coś padnie, alarm pojawi się po lewej.", "info")
		"ports", "signal":
			var id := _full() if what == "ports" else _weak()
			if id != 0:
				game.fly_to(sim.graph.nodes[id].pos, 3.0)
				game.markers.picked = id
				game.dialogs.node(id)
		"block", "flats":
			var mine: Array = sim.subscribers.keys().filter(func(c: int) -> bool: return sim.subscribers[c].has("flats"))
			var id: int = mine[0] if what == "flats" and not mine.is_empty() else _block()
			if id == 0:
				var at: Vector2 = game.screen_to_world(size * 0.5)
				var all: Array = sim.world.clients.values().filter(func(c: Dictionary) -> bool: return c.kind == 1 and c.region in sim.unlocked)
				all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.distance_to(at) < b.pos.distance_to(at))
				id = all[0].id if not all.is_empty() else 0
			if id != 0:
				game.fly_to(sim.world.clients[id].pos, 3.0)
				if sim.requests.has(id):
					game.open_request(id)
				elif sim.subscribers.has(id):
					game.dialogs.client(id)
				else:
					game.hud.toast("Powieś mufę przy tym bloku. Gdy będzie blisko, mieszkańcy się zgłoszą.", "info")
		"big":
			for id in sim.contracts.offers:
				game.fly_to(sim.world.clients[id].pos, 2.6)
				game.dialogs.offer(id)
				return
			game.hud.toast("Teraz nikt nie czeka z umową. Wypatruj fioletowej teczki.", "info")
		"clients":
			for id in sim.requests:
				if sim.world.clients.has(id) and not game._mufa_options(id).list.is_empty():
					game.fly_to(sim.world.clients[id].pos, 2.8)
					game.open_request(id)
					return
			game.hud.toast("Nikt nie czeka przy wolnej mufie. Powieś następną tam, gdzie są domy.", "info")
			point_at(game.hud.tool_button("mufa"))
		"crew":
			game.dialogs.crews()
		"skill":
			game.dialogs.skills()
		"tv":
			game.dialogs.services()
		"region", "regions":
			game.dialogs.regions()
		"covered":
			game.dialogs.ads()
		"income":
			game.dialogs.stats()


# --- strzalka i ramka ---

func _draw() -> void:
	if game == null or not game.playing:
		return
	var what: Variant = target if _panel.visible else null
	if what == null and _point_t > 0.0 and not game.dialogs.kind in HIDE:
		what = _point
	if typeof(what) == TYPE_OBJECT and not is_instance_valid(what):
		return
	if what is Control:
		if not what.is_visible_in_tree():
			return
		var pulse := 0.5 + 0.5 * sin(_t * 5.0)
		var r: Rect2 = what.get_global_rect().grow(4.0 + 3.0 * pulse)
		draw_style_box(S.box(Color(S.AMBER, 0.10 + 0.10 * pulse), 14, S.AMBER, 0), r)
		var up: bool = r.position.y > 90.0
		_arrow(Vector2(r.get_center().x, r.position.y - 6.0 if up else r.end.y + 6.0), up)
	elif what is Vector2:
		var p: Vector2 = game.markers.to_screen(what)
		draw_arc(p, 20.0 + 4.0 * sin(_t * 5.0), 0.0, TAU, 40, S.AMBER, 4.0, true)
		_arrow(p - Vector2(0, 26), true)


func _arrow(tip_at: Vector2, down: bool) -> void:
	var s := 1.0 if down else -1.0
	var p := tip_at - Vector2(0, (4.0 + 7.0 * absf(sin(_t * 3.5))) * s)
	var pts := PackedVector2Array()
	for q in [Vector2(0, 0), Vector2(20, -22), Vector2(8, -22), Vector2(8, -46), Vector2(-8, -46), Vector2(-8, -22), Vector2(-20, -22)]:
		pts.append(p + Vector2(q.x, q.y * s))
	draw_colored_polygon(pts, S.AMBER)
	pts.append(pts[0])
	draw_polyline(pts, Color(0.1, 0.07, 0.0, 0.9), 2.5, true)
