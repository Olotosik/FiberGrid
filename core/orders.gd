extends RefCounted
## Zlecenia specjalne: jednorazowe roboty z terminem i zaplata. Najwyzej jedno naraz, mniej wiecej co 15 minut gry.

const B := preload("res://core/balance.gd")
const Contracts := preload("res://core/contracts.gd")

signal offered(order: Dictionary)
signal changed
## paid: kwota brutto, 0 gdy zlecenie przepadlo.
signal finished(order: Dictionary, paid: float)

## places: miejsca z mapy, na ktorych moze sie odbyc; pay: zaplata netto dla malej i duzej sieci.
const TYPES := {
	"fete": {"title": "Łącze na imprezę", "icon": "party", "pay": [2500.0, 6500.0], "base": 420.0,
		"places": ["Stadion", "Park", "Kościół", "Straż pożarna", "Dom kultury"]},
	"bury": {"title": "Kabel pod ziemię", "icon": "shovel", "pay": [3000.0, 8000.0], "base": 360.0},
	"help": {"title": "Pomoc sąsiedniej sieci", "icon": "crew", "pay": [1200.0, 3200.0], "base": 300.0},
	"wifi": {"title": "Internet na rynku", "icon": "wifi", "pay": [1600.0, 4000.0], "base": 420.0,
		"places": ["Park", "Urząd", "Dom kultury", "Biblioteka"]},
	"backup": {"title": "Zapas dla ważnego miejsca", "icon": "contract", "pay": [8000.0, 32000.0], "base": 540.0},
}
const IMPORTANT := ["Szpital", "Urząd", "Przychodnia", "Ośrodek zdrowia", "Straż pożarna", "Policja", "Bank", "Galeria handlowa", "Zakład"]
## Zmyslone firmy, ktore prosza o pomoc.
const NEIGHBOURS := ["Światłowód Dolina", "Sieć Pod Lasem", "Internet Zakole", "Łącza Kłos"]

## {} albo {id, kind, state: "offer" | "work" | "on", x, y, place, pay, until, total, late, ...}
var current: Dictionary = {}
var next_at := 0.0
var next_id := 1
var last := ""
## Punkty Wi-Fi po skonczonych zleceniach: numery wezlow.
var spots: Array = []
var _slow := 0.0
var rng := RandomNumberGenerator.new()


static func _round(v: float) -> float:
	return snappedf(v, 50.0)


static func gross(o: Dictionary) -> float:
	return snappedf(o.pay * (1.0 + B.VAT) * (0.5 if o.get("late", false) else 1.0), 1.0)


func tick(dt: float, sim: RefCounted) -> void:
	_slow += dt
	if _slow >= 10.0:
		_slow = 0.0
		_cheer(sim)
	if current.is_empty():
		if sim.time_s >= next_at:
			_try_offer(sim)
		return
	match current.state:
		"offer":
			if sim.time_s >= current.until:
				var title: String = TYPES[current.kind].title
				_close(sim)
				sim.message.emit("%s: zlecenie przepadło, nikt nie odpowiedział." % title, "info")
		"work":
			_work(sim)
		"on":
			_serve(dt, sim)


# --- propozycje ---

## Propozycja czeka na odpowiedz. W tym czasie nie przychodza nowe umowy.
func waiting() -> bool:
	return not current.is_empty() and current.state == "offer"

## Zlecenie ma byc odmiana, a nie kolejnym klopotem: czeka, az w sieci zrobi sie spokojniej.
func can_offer(sim: RefCounted) -> bool:
	if sim.level < B.ORDER_LEVEL or sim.client_units < B.ORDER_MIN_CLIENTS or not sim.events.current.is_empty() or sim.incidents.active.size() > 1:
		return false
	if not sim.contracts.offers.is_empty():
		return false
	for t in B.CREW_NAME:
		if sim.jobs.workload(t).busy:
			return false
	return true


func _try_offer(sim: RefCounted) -> void:
	if not can_offer(sim):
		next_at = sim.time_s + 15.0
		return
	if next_at == 0.0:
		next_at = sim.time_s + B.ORDER_FIRST_S
		return
	var kinds: Array = TYPES.keys().filter(func(k: String) -> bool: return k != last)
	while not kinds.is_empty():
		var k: String = kinds[rng.randi() % kinds.size()]
		if offer(k, sim):
			return
		kinds.erase(k)
	if last != "" and offer(last, sim):
		return
	next_at = sim.time_s + 30.0


## Uklada zlecenie danego rodzaju. Zwraca false, gdy w tej chwili nie ma do niego warunkow.
func offer(kind: String, sim: RefCounted) -> bool:
	var o: Dictionary = {}
	match kind:
		"fete", "wifi":
			o = _find_place(kind, sim)
		"bury":
			o = _find_line(sim)
		"help":
			o = _find_break(sim)
		"backup":
			o = _find_important(sim)
	if o.is_empty():
		return false
	var span: Array = TYPES[kind].pay
	var size: float = o.get("size", clampf((sim.client_units - B.ORDER_MIN_CLIENTS) / 400.0, 0.0, 1.0))
	var pay := lerpf(span[0], span[1], size) * rng.randf_range(0.92, 1.08) + float(o.get("cost", 0.0))
	o.merge({"id": next_id, "kind": kind, "state": "offer", "pay": snappedf(pay, 100.0), "until": sim.time_s + B.ORDER_OFFER_S,
		"total": TYPES[kind].base + float(o.get("work", 0.0)) * 1.6, "late": false}, true)
	o.erase("size")
	o.erase("cost")
	o.erase("work")
	next_id += 1
	last = kind
	next_at = sim.time_s + rng.randf_range(B.ORDER_EVERY_S[0], B.ORDER_EVERY_S[1])
	current = o
	offered.emit(o)
	changed.emit()
	return true


## Wezly, z ktorych da sie pociagnac dodatkowe lacze w to miejsce, od najblizszego.
static func sources(pos: Vector2, sim: RefCounted, skip: Array = []) -> Array:
	var near: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool:
		var d: float = n.pos.distance_to(pos)
		return n.kind != B.Kind.CLIENT and n.online and d <= B.ORDER_REACH_M and not n.id in skip \
			and sim.graph.ports_free(n.id) > 0 and sim.graph.predict_margin(n.id, d * 1.3) > 0.0)
	near.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.pos.distance_to(pos) < q.pos.distance_to(pos))
	return near


func _find_place(kind: String, sim: RefCounted) -> Dictionary:
	var found: Array = sim.world.pois.filter(func(p: Dictionary) -> bool:
		return p.name in TYPES[kind].places and sim.world.region_at(p.pos) in sim.unlocked \
			and not spots.any(func(id: int) -> bool: return sim.graph.nodes.has(id) and sim.graph.nodes[id].pos.distance_to(p.pos) < 90.0))
	for i in mini(found.size(), 12):
		var p: Dictionary = found.pop_at(rng.randi() % found.size())
		var near := sources(p.pos, sim)
		if near.is_empty() or near[0].pos.distance_to(p.pos) > B.ORDER_NEAR_M:
			continue
		var at := _free_spot(p, 13.0 if kind == "fete" else 2.5, sim)
		if at == Vector2.INF:
			continue
		var len_m: float = near[0].pos.distance_to(at) * 1.3
		return {"x": at.x, "y": at.y, "place": p.name, "node": 0, "good": 0.0, "time": 0.0, "work": clampf(len_m / B.HANG_MPS, B.HANG_MIN_S, B.HANG_MAX_S),
			"est": _round(len_m * B.CABLE_COST_M[B.Medium.AERIAL]), "cost": len_m * B.CABLE_COST_M[B.Medium.AERIAL] * (B.SALVAGE if kind == "fete" else 1.0)}
	return {}


## Wolny kawalek ziemi przy miejscu z mapy, z dala od scian, torow i wody.
func _free_spot(p: Dictionary, room: float, sim: RefCounted) -> Vector2:
	for r in ([0.0] if p.name in ["Stadion", "Park"] else []) + [16.0, 22.0, 29.0, 37.0, 46.0, 60.0, 75.0]:
		for i in (1 if r == 0.0 else 10):
			var at: Vector2 = p.pos + Vector2.from_angle(i * TAU / 10.0 + 0.7) * r
			if sim.world.obstacle_at(at, room) != "" or not sim.world.nearest_pole(at, room).is_empty():
				continue
			# Przed scena stoi publicznosc, wiec tam tez musi byc sucho i pusto.
			if room > 4.0 and _crowd_blocked(at + CROWD, sim):
				continue
			if sim.graph.nodes.values().any(func(n: Dictionary) -> bool: return n.pos.distance_to(at) < 14.0 + room):
				continue
			return at
	return Vector2.INF


## Srodek publicznosci wzgledem sceny.
const CROWD := Vector2(15, 15)


func _crowd_blocked(c: Vector2, sim: RefCounted) -> bool:
	if sim.world.obstacle_at(c, 6.0) != "":
		return true
	for i in 8:
		if sim.world.obstacle_at(c + Vector2.from_angle(i * TAU / 8.0) * 20.0, 0.5) != "":
			return true
	return false


func _find_line(sim: RefCounted) -> Dictionary:
	var g: RefCounted = sim.graph
	var list: Array = g.edges.values().filter(func(e: Dictionary) -> bool:
		return e.medium == B.Medium.AERIAL and e.length >= 50.0 and e.length <= 260.0 and g.nodes[e.b].kind != B.Kind.CLIENT and sim.can_rebuild(e.id) and e.state == 1)
	# Przekop wzdluz drog bywa dluzszy niz linia na skroty, a zaplata ma pokryc kazdy z nich.
	var e := {}
	var road := 0.0
	for i in mini(8, list.size()):
		var c: Dictionary = list.pop_at(rng.randi() % list.size())
		road = sim.jobs.path_length(sim.jobs._travel_path(g.nodes[c.a].pos, g.nodes[c.b].pos)) * 1.1
		if road <= 400.0:
			e = c
			break
	if e.is_empty():
		return {}
	var len_m := maxf(e.length, road)
	var mid: Vector2 = sim.jobs.point_at(e.path, 0.5)
	return {"x": mid.x, "y": mid.y, "place": "%s → %s" % [g.nodes[e.a].name, g.nodes[e.b].name], "edge": e.id,
		"est": _round(len_m * B.CABLE_COST_M[B.Medium.BURIED]), "cost": len_m * B.CABLE_COST_M[B.Medium.BURIED], "work": clampf(len_m / B.HANG_MPS, B.HANG_MIN_S, B.HANG_MAX_S) * B.DIG_FACTOR}


## Slup cudzej sieci: prawdziwy slup z mapy, na ktorym nie wisi nic gracza.
func _find_break(sim: RefCounted) -> Dictionary:
	var hubs: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind != B.Kind.CLIENT)
	if hubs.is_empty():
		return {}
	var c: Vector2 = hubs[rng.randi() % hubs.size()].pos
	var list: Array = sim.world.poles_in_rect(Rect2(c - Vector2(700, 700), Vector2(1400, 1400)))
	for i in 40:
		if list.is_empty():
			break
		var p: Vector2 = list.pop_at(rng.randi() % list.size())
		if p.distance_to(c) < 160.0 or not sim.world.region_at(p) in sim.unlocked:
			continue
		if sim.graph.nodes.values().any(func(n: Dictionary) -> bool: return n.pos.distance_to(p) < 40.0) or sim.pole_near(p, 5.0) != 0:
			continue
		return {"x": p.x, "y": p.y, "place": NEIGHBOURS[rng.randi() % NEIGHBOURS.size()], "sent": false}
	return {}


func _find_important(sim: RefCounted) -> Dictionary:
	var list: Array = sim.subscribers.keys().filter(func(id: int) -> bool:
		var s: Dictionary = sim.subscribers[id]
		return s.has("big") and s.big.name in IMPORTANT and sim.graph.inputs_used(s.node) < 2 and sim.graph.nodes[s.node].online \
			and not sources(sim.graph.nodes[s.node].pos, sim, linked(s.node, sim)).is_empty())
	if list.is_empty():
		return {}
	var id: int = list[rng.randi() % list.size()]
	var s: Dictionary = sim.subscribers[id]
	var pos: Vector2 = sim.graph.nodes[s.node].pos
	var len_m: float = sources(pos, sim, linked(s.node, sim))[0].pos.distance_to(pos) * 1.3
	return {"x": pos.x, "y": pos.y, "place": s.big.name, "client": id, "size": clampf(s.big.pay / 3500.0, 0.0, 1.0),
		"est": _round(len_m * B.CABLE_COST_M[B.Medium.AERIAL]), "cost": len_m * B.CABLE_COST_M[B.Medium.AERIAL], "work": clampf(len_m / B.HANG_MPS, B.HANG_MIN_S, B.HANG_MAX_S) * B.DIG_FACTOR}


## Wezly juz polaczone z tym budynkiem: drugi kabel musi isc skad inad.
static func linked(node: int, sim: RefCounted) -> Array:
	return sim.graph.adjacency.get(node, []).map(func(eid: int) -> int: return sim.graph.other_end(sim.graph.edges[eid], node))


# --- decyzje gracza ---

func accept(sim: RefCounted) -> bool:
	if current.is_empty() or current.state != "offer":
		return false
	current.state = "work"
	current.until = sim.time_s + current.total
	changed.emit()
	return true


func decline(sim: RefCounted) -> void:
	if current.is_empty() or current.state != "offer":
		return
	var rival: bool = sim.mode == B.Mode.HARD and sim.rival.active
	_close(sim)
	if rival:
		sim.rival.grow_by_order(sim)


## Rezygnacja z przyjetego zlecenia. W trybie trudnym liczy sie jak niedotrzymany termin.
func resign(sim: RefCounted) -> void:
	if current.is_empty() or current.state == "offer":
		return
	_fail(sim, "Rezygnacja ze zlecenia.")


## Kabel do miejsca zlecenia (impreza, Wi-Fi). Zwraca numer kabla albo 0.
func connect_place(source: int, route: Dictionary, sim: RefCounted) -> int:
	if current.is_empty() or current.state != "work" or not current.kind in ["fete", "wifi"] or current.node != 0:
		return 0
	var pos := Vector2(current.x, current.y)
	var node: int = sim.graph.add_node(B.Kind.CLIENT, pos, {"ref": -int(current.id), "region": sim.world.region_at(pos), "big": true, "weight": 0,
		"name": "Scena" if current.kind == "fete" else "Wi-Fi"})
	var edge: int = sim.build_edge(source, node, route)
	if edge == 0:
		sim.graph.remove_node(node)
		sim.graph.recompute()
		return 0
	current.node = node
	changed.emit()
	return edge


func send_crew(sim: RefCounted) -> bool:
	if current.is_empty() or current.kind != "help" or current.state != "work" or current.sent:
		return false
	current.sent = true
	sim.jobs.add_job("service", "order", int(current.id), Vector2(current.x, current.y), B.ORDER_HELP_WORK_S)
	changed.emit()
	return true


## Ekipa skonczyla naprawe albo gracz zespawal kabel sam.
func helped(id: int, sim: RefCounted) -> void:
	if not current.is_empty() and current.kind == "help" and int(current.id) == id and current.state == "work":
		_succeed(sim)


# --- przebieg ---

func _work(sim: RefCounted) -> void:
	var g: RefCounted = sim.graph
	match current.kind:
		"fete", "wifi":
			if current.node != 0 and not g.nodes.has(current.node):
				current.node = 0
				changed.emit()
			if current.node != 0 and g.nodes[current.node].online:
				current.state = "on"
				current.span = B.ORDER_FETE_S if current.kind == "fete" else B.ORDER_WIFI_MONTHS * B.MONTH_S
				current.until = sim.time_s + current.span
				g.demand[current.node] = B.ORDER_DEMAND_MBPS[current.kind]
				g.recompute()
				sim.message.emit("Impreza ruszyła. Łącze musi wytrzymać do końca." if current.kind == "fete" else "Punkt Wi-Fi działa. Teraz trzeba go utrzymać %d miesiące." % int(B.ORDER_WIFI_MONTHS), "good")
				changed.emit()
				return
		"bury":
			for e in g.edges.values():
				if e.replaces == current.edge:
					current.next = e.id
			if not g.edges.has(current.edge):
				if not g.edges.has(int(current.get("next", 0))):
					_close(sim)
					sim.message.emit("Tej linii już nie ma, więc gmina wycofała zlecenie.", "warn")
					return
				current.edge = int(current.next)
				current.erase("next")
			var line: Dictionary = g.edges[current.edge]
			if line.medium == B.Medium.BURIED and line.state != 0 and line.replaces == 0:
				_succeed(sim)
				return
		"backup":
			if not sim.subscribers.has(current.client) or not sim.subscribers[current.client].has("big"):
				_close(sim)
				sim.message.emit("%s nie jest już Twoim klientem, więc zlecenie wygasło." % current.place, "warn")
				return
			if Contracts.has_backup(sim.subscribers[current.client], g):
				_succeed(sim)
				return
	if sim.time_s < current.until:
		return
	if sim.mode == B.Mode.HARD:
		_fail(sim, "Termin minął.")
	elif not current.late:
		current.late = true
		current.until = sim.time_s + current.total
		sim.message.emit("%s: termin minął. Możesz jeszcze skończyć za połowę zapłaty." % TYPES[current.kind].title, "warn")
		changed.emit()
	else:
		_fail(sim, "Zleceniodawca nie czeka dłużej.")


## Impreza trwa albo punkt Wi-Fi jest na probie: liczy sie, jaka czesc czasu lacze dzialalo.
func _serve(dt: float, sim: RefCounted) -> void:
	var n: Dictionary = sim.graph.nodes.get(current.node, {})
	current.time += dt
	if not n.is_empty() and n.online:
		current.good += dt
	if n.is_empty() or sim.time_s >= current.until:
		var q := quality()
		if n.is_empty() or q < B.ORDER_GOAL * 0.6:
			_fail(sim, "Łącze za długo nie działało.")
			return
		if q < B.ORDER_GOAL:
			current.late = true
		_succeed(sim)


func quality() -> float:
	return current.good / current.time if current.get("time", 0.0) > 0.0 else 1.0


func _succeed(sim: RefCounted) -> void:
	var o := current
	var pay := gross(o)
	sim.stats.orders += 1
	if o.kind == "wifi":
		spots.append(int(o.node))
	_close(sim, o.kind == "wifi")
	sim.earn(pay, "Zlecenie: " + TYPES[o.kind].title)
	sim.add_xp(50)
	finished.emit(o, pay)


func _fail(sim: RefCounted, why: String) -> void:
	var o := current
	_close(sim)
	if sim.mode == B.Mode.HARD:
		for s in sim.subscribers.values():
			s.sat = maxf(0.0, s.sat - B.ORDER_FAIL_SAT)
	sim.message.emit("%s %s: bez zapłaty%s." % [why, TYPES[o.kind].title, ", a klienci o tym mówią" if sim.mode == B.Mode.HARD else ""], "bad")
	finished.emit(o, 0.0)


## Konczy zlecenie i sprzata po nim: tymczasowy kabel wraca do magazynu, a gracz dostaje zwrot za material.
func _close(sim: RefCounted, keep := false) -> void:
	var o := current
	current = {}
	next_at = maxf(next_at, sim.time_s + B.ORDER_GAP_S)
	if o.kind == "help":
		sim.jobs.cancel("order", int(o.id))
	var node: int = int(o.get("node", 0))
	if node != 0 and not keep and sim.graph.nodes.has(node):
		for eid in sim.graph.adjacency[node].duplicate():
			if sim.graph.edges.has(eid):
				sim.remove_cable(eid)
		if sim.graph.nodes.has(node):
			sim.graph.remove_node(node)
			sim.graph.recompute()
	changed.emit()


## Dzialajacy punkt Wi-Fi poprawia nastroj klientow w okolicy.
func _cheer(sim: RefCounted) -> void:
	spots = spots.filter(func(id: int) -> bool: return sim.graph.nodes.has(id))
	var on: Array = spots.duplicate()
	if not current.is_empty() and current.kind == "wifi" and current.state == "on":
		on.append(current.node)
	for id in on:
		if not sim.graph.nodes.has(id) or not sim.graph.nodes[id].online:
			continue
		var at: Vector2 = sim.graph.nodes[id].pos
		for s in sim.subscribers.values():
			if s.sat < 100.0 and sim.graph.nodes[s.node].pos.distance_to(at) < B.ORDER_WIFI_RANGE_M:
				s.sat = minf(100.0, s.sat + 0.6)


func to_dict() -> Dictionary:
	return {"next": next_at, "id": next_id, "last": last, "spots": spots, "current": current}


func from_dict(d: Dictionary, sim: RefCounted) -> void:
	next_at = float(d.get("next", 0.0))
	next_id = int(d.get("id", 1))
	last = str(d.get("last", ""))
	spots = (d.get("spots", []) as Array).map(func(v: Variant) -> int: return int(v))
	current = (d.get("current", {}) as Dictionary).duplicate()
	if current.is_empty():
		return
	if not TYPES.has(current.get("kind", "")):
		current = {}
		return
	for k in ["id", "node", "edge", "next", "client"]:
		if current.has(k):
			current[k] = int(current[k])
	for id in spots + ([current.node] if current.state == "on" else []):
		if sim.graph.nodes.has(id):
			sim.graph.demand[id] = B.ORDER_DEMAND_MBPS[current.kind if id == current.get("node", 0) else "wifi"]
