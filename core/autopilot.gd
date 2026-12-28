extends RefCounted
## Autopilot: komputerowy gracz. Uzywa tylko tych samych akcji co czlowiek (te same ceny, zgody i kolejki ekip).
## Co kilka sekund gry robi jedna rzecz i zapisuje, dlaczego. Zadnych premii ani podgladania przyszlosci.

const B := preload("res://core/balance.gd")
const Coverage := preload("res://core/coverage.gd")
const Consents := preload("res://core/consent_service.gd")
const Orders := preload("res://core/orders.gd")
const Maintenance := preload("res://core/maintenance.gd")
const Staff := preload("res://core/staff.gd")

const THINK_S := 3.0
const KEEP := 150
const Learner := preload("res://core/learner.gd")

signal acted(entry: Dictionary)
## Gra doszla do miesiaca, w ktorym porownuje sie wyniki.
signal scored(points: float)

var sim: RefCounted
var planner: RefCounted
var on := true
## Od najnowszej: {time, text, why, pos (Vector2 albo INF), icon}
var log: Array = []
var goal := "Rozglądam się"
var counts: Dictionary = {}
## Wyniki na koniec kazdego miesiaca, do strojenia cen (results_text).
var months: Array = []
var _month := 0
## Ustawienia decyzji, ktore stroi nauka (core/learner.gd).
var tune: Dictionary = Learner.defaults()
## Zestaw, ktorym gra: {id, change, repeat} i czy gracz nie przejal gry (wtedy wynik sie nie liczy).
var entry: Dictionary = {}
var clean_run := true
var judged := false
var rng := RandomNumberGenerator.new()
var _t := 0.0
## Rozpoczeta budowa, ktora czeka na zgody albo pieniadze.
var _plan: Dictionary = {}
var _ban: Dictionary = {}
var _cover: Dictionary = {}
var _old := true
var _cover_at := -1e9
var _wanted: Dictionary = {}
var _fed: Array = []
## Gra na ekranie: mysli po kawalku. W treningu liczy sie tylko czas calosci.
var smooth := false
var _left: Array = []
var _sources_at := -1
var _next: Dictionary = {}
var _uncovered: Array = []
## Rozbudowa, na ktora brakuje pieniedzy: wtedy odklada na nia zamiast wydawac na wieksze rzeczy.
var _saving := 0.0
## Centrala jest na granicy przepustowosci: zadnych nowych klientow, dopoki nie urosnie.
var _choked := false


func _init(simulation: RefCounted, route_planner: RefCounted) -> void:
	sim = simulation
	planner = route_planner
	rng.randomize()
	sim.graph.topology_changed.connect(func() -> void: _old = true)
	sim.client_connected.connect(func(_id: int) -> void: _old = true)
	sim.region_unlocked.connect(func(_i: int) -> void: _old = true)


func tick(dt: float) -> void:
	_t += dt
	if sim.month() != _month:
		if _month != 0:
			_note_month()
			if not judged and sim.month() > Learner.JUDGE_MONTH:
				judged = true
				if clean_run and not entry.is_empty():
					scored.emit(Learner.score(sim))
		_month = sim.month()
	if not on or sim.over:
		_left = []
		return
	if not _left.is_empty():
		_think_on()
		return
	# Wieksza firma ma wiecej rak do pracy, inaczej duza siec roslaby tak samo wolno jak mala.
	if _t < maxf(0.8, THINK_S / (1.0 + sim.client_units / 700.0)):
		return
	_t = 0.0
	if smooth:
		_check_load()
		_left = _steps()
		_think_on()
		return
	think()


func _note_month() -> void:
	var part := [0.0, 0.0, 0.0, 0.0, 0.0, sim.serve_month]
	for c in sim.subscribers.values():
		part[3 if c.has("big") else 2 if c.has("flats") else 1 if c.kind >= 2 else 0] += sim.internet_price(c)
		part[4] += sim.services_price(c)
	var waiting := 0
	for t in B.CREW_NAME:
		waiting += sim.jobs.workload(t).waiting
	months.append([_month, int(sim.money), int(sim.income_month), int(sim.upkeep_month), sim.client_units, sim.level, sim.count_nodes([B.Kind.HUB]), sim.count_nodes([B.Kind.POP]),
		sim.count_nodes([B.Kind.SPLIT8, B.Kind.SPLIT16]), sim.unlocked.size(), int(sim.satisfaction), sim.jobs.crews.size(), waiting] + part.map(func(v: float) -> int: return int(v)) + [int(on)])


## Tekst do skopiowania: tabela miesiecy, liczniki i ostatnie decyzje.
func results_text() -> String:
	var out := "FiberGrid Autopilot, zasady %d, tryb %s, miesiąc %d, cel gry: %s\n" % [Learner.RULES, "trudny" if sim.mode == B.Mode.HARD else "spokojny", sim.month(), "miesiąc %d" % sim.finished_month if sim.finished_month > 0 else "jeszcze nie"]
	out += "mies;kasa;przychod;koszty;klienci;poziom;hub;pop;mufy;obszary;zadow;ekipy;kolejka;domy;firmy;bloki;duzi;tv_tel;obsluga;autopilot\n"
	for m in months:
		out += ";".join(m.map(func(v: Variant) -> String: return str(int(v)))) + "\n"
	out += "akcje: %s\nteraz: %s\n" % [JSON.stringify(counts), goal]
	for e in log.slice(0, 30):
		out += "%s | %s | %s\n" % [e.time, e.text, e.why]
	return out


func _steps() -> Array:
	return [_first_hub, _disaster, _incidents, _big_moves, _continue_plan, _flats, _contracts, _orders, _connect, _skills, _upgrades, _crews, _shop, _expand, _new_hub, _new_region, _campaign, _care, _rival]


## Na ekranie jedna mysl rozklada sie na kilka klatek, zeby obraz sie nie zacinal.
func _think_on() -> void:
	var from := Time.get_ticks_usec()
	while not _left.is_empty():
		if (_left.pop_front() as Callable).call():
			_left = []
		# Przy duzym tempie kolejna mysl juz czeka, wiec na te jest wiecej czasu w klatce.
		if Time.get_ticks_usec() - from > (3000 if _t < THINK_S * 0.5 else 7000):
			return


func think() -> bool:
	_check_load()
	for step in _steps():
		if step.call():
			return true
	return false


func _say(kind: String, text: String, why: String, pos := Vector2.INF, icon := "check") -> bool:
	var h: float = sim.hour()
	var e := {"time": "mies. %d, %02d:%02d" % [sim.month(), int(h), int(fposmod(h, 1.0) * 60.0)], "text": text, "why": why, "pos": pos, "icon": icon, "kind": kind}
	log.push_front(e)
	log.resize(mini(log.size(), KEEP))
	counts[kind] = int(counts.get(kind, 0)) + 1
	acted.emit(e)
	return true


## Tyle zostaje na koncie na naprawy i pensje.
func reserve() -> float:
	return tune.reserve_start * (1.0 if sim.client_units < 40 else 0.5) + maxf(0.0, sim.upkeep_month) * tune.reserve_costs


func _free_money() -> float:
	return sim.money - reserve()


func _due(key: String, every: float) -> bool:
	if sim.time_s < float(_next.get(key, 0.0)):
		return false
	_next[key] = sim.time_s + every
	return true


func _banned(key: Variant) -> bool:
	return sim.time_s < float(_ban.get(key, 0.0))


func _block(key: Variant, time := 200.0) -> void:
	_ban[key] = sim.time_s + time


func _sources() -> Array:
	if _sources_at != sim.graph.version:
		_sources_at = sim.graph.version
		_fed = _find_sources()
	return _fed


func _find_sources() -> Array:
	return sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind != B.Kind.CLIENT and n.online and sim.graph.ports_free(n.id) > 0)


func _refresh() -> void:
	# Zasieg zmienia sie powoli, a liczy dlugo.
	if not _cover.is_empty() and sim.time_s < _cover_at + (15.0 if _old else 60.0):
		return
	_cover_at = sim.time_s
	_old = false
	_cover = Coverage.compute(sim)
	_uncovered = _cover.state.keys().filter(func(id: int) -> bool: return _cover.state[id] == 0 and not sim.pending.has(id) and not sim.rival.homes.has(id))


# --- trasy i zgody ---

func _own(points: Array) -> Array:
	var out: Array = []
	for p in points:
		var d: Dictionary = sim.world.parcel_at(p)
		if not d.is_empty():
			out.append(d.id)
	return out


func _routes(a: Vector2, b: Vector2, drop: bool, own: Array, refused: Array) -> Array:
	var out: Array = []
	var media: Array = [] if sim.world.buried_only(a) or sim.world.buried_only(b) else [B.Medium.AERIAL]
	if sim.level >= B.BURIED_LEVEL and (media.is_empty() or a.distance_to(b) < 60.0):
		media.append(B.Medium.BURIED)
	for m in media:
		var r: Dictionary = planner.along_roads(a, b, m, drop, own, refused)
		if not r.is_empty():
			out.append(r)
		if a.distance_to(b) < 900.0:
			out.append(planner.direct(a, b, m, drop, own))
	return out


## Najtansza trasa. Kazda brakujaca zgoda liczy sie jak koszt, a odmowa jak odszkodowanie.
func _route(a: Vector2, b: Vector2, drop: bool, own: Array, longest: float, refused: Array = [], buried := false) -> Dictionary:
	var best := {}
	var low := INF
	for r in _routes(a, b, drop, own, refused):
		if r.length > longest or buried and r.medium != B.Medium.BURIED:
			continue
		var c: float = sim.route_cost(r)
		for p in sim.consents.missing(r.parcels, r.medium):
			c += float(Consents.compensation(p, r.medium)) + 300.0 if sim.consents.is_refused(p, r.medium) else 120.0
		if c < low:
			low = c
			best = r
	return best


func _start(p: Dictionary) -> bool:
	p.merge({"until": sim.time_s + 240.0, "extra": 0.0, "refused": []}, false)
	_plan = p
	return _continue_plan()


func _drop_plan(time := 200.0) -> bool:
	_block(_plan.key, time)
	_plan = {}
	return false


func _still_valid(p: Dictionary) -> bool:
	if sim.time_s > p.until or not sim.graph.nodes.has(p.a) or sim.graph.ports_free(p.a) < 1 and p.type != "rebuild":
		return false
	match p.type:
		"client":
			return sim.requests.has(p.id)
		"big":
			return sim.contracts.offers.has(p.id) and sim.contracts.offers[p.id].state == "signed"
		"order":
			return not sim.orders.current.is_empty() and sim.orders.current.id == p.id and sim.orders.current.state == "work"
		"rebuild":
			return sim.graph.edges.has(p.id) and sim.can_rebuild(p.id)
		"backup":
			return sim.graph.nodes.has(p.id)
	return true


func _continue_plan() -> bool:
	if _plan.is_empty():
		return false
	var p := _plan
	if not _still_valid(p):
		return _drop_plan(60.0)
	var r: Dictionary = p.route
	var missing: Array = sim.consents.missing(r.parcels, r.medium)
	if not missing.is_empty():
		return _consent(p, missing[0])
	var cost: float = sim.route_cost(r) + p.extra
	if p.type == "rebuild":
		cost = sim.rebuild_cost(p.id, r)
	if sim.money < cost + 200.0 and _saving > 0.0 and p.type in ["node", "client"]:
		return _drop_plan(60.0)
	if sim.money < cost + 200.0:
		goal = "Odkładam %s na: %s" % [B.money_text(cost), p.name]
		return false
	_plan = {}
	var a: Dictionary = sim.graph.nodes[p.a]
	var done := 0
	var icon: String = p.get("icon", "cable")
	match p.type:
		"client":
			done = sim.connect_client(p.id, p.a, r)
		"big":
			done = sim.connect_big(p.id, p.a, r)
		"order":
			done = sim.orders.connect_place(p.a, r, sim)
		"backup":
			done = sim.build_edge(p.a, p.id, r)
		"rebuild":
			done = sim.rebuild_cable(p.id, p.a, r)
		"node":
			var n: int = sim.place_node(p.kind, p.pos, p.region)
			if n != 0:
				done = sim.build_edge(p.a, n, r)
				if done == 0:
					sim.remove_device(n)
	if done == 0:
		_block(p.key)
		return false
	_wanted.erase(p.get("home", 0))
	return _say(p.type, p.name, "%s Kabel z %s, %d m za %s." % [p.why, a.name, int(r.length), B.money_text(cost)], p.pos, icon)


## Jedna sprawa z wlascicielem: prosba, objazd, darmowy internet albo odszkodowanie.
func _consent(p: Dictionary, parcel: String) -> bool:
	var m: int = p.route.medium
	var who := "%s, działka %s" % [Consents.owner_name(parcel), parcel.get_slice(".", 2)]
	if not sim.consents.is_refused(parcel, m):
		var ok: bool = sim.ask_consent(parcel, m)
		return _say("consent", "Pytam o zgodę: " + who, "%s Potrzebne do: %s." % ["Zgoda." if ok else "Odmowa.", p.name.to_lower()], p.pos, "contract")
	if not parcel in p.refused:
		p.refused.append(parcel)
		var a: Dictionary = sim.graph.nodes[p.a]
		var other := _route(a.pos, p.pos, p.route.drop, p.own, p.longest, p.refused, p.type == "rebuild")
		if not other.is_empty() and not parcel in other.parcels:
			p.route = other
			return _say("detour", "Zmieniam trasę kabla", "%s nie zgadza się na kabel. Nowa trasa ma %d m." % [who, int(other.length)], p.pos, "cable")
	var home: int = sim.world.client_on_parcel(parcel)
	if home != 0 and not sim.subscribers.has(home) and not sim.pending.has(home) and sim.world.clients[home].kind == 0:
		sim.offer_free_internet(parcel, m)
		return _say("free", "Proponuję pół roku internetu za darmo", "%s wpuści kabel, a potem zostanie klientem." % who, p.pos, "wifi")
	var pay: int = Consents.compensation(parcel, m)
	if pay <= p.value * tune.compensation and _free_money() > pay:
		p.value -= pay
		sim.pay_compensation(parcel, m)
		return _say("pay", "Płacę odszkodowanie %s" % B.money_text(pay), "%s odmawia, a objazd wyszedłby drożej." % who, p.pos, "money")
	var title: String = p.name
	_drop_plan(300.0)
	return _say("giveup", "Rezygnuję: " + title.to_lower(), "%s odmawia, a odszkodowanie się nie opłaca. Wrócę do tego później." % who, p.pos, "alert")


# --- start ---

func _homes_near(pos: Vector2, radius: float) -> int:
	var c := 0
	for id in sim.world.clients_near(pos, radius):
		if not sim.subscribers.has(id):
			c += 1
	return c


func _hub_site(region: int) -> Dictionary:
	var best := {}
	var top := 0.0
	var hubs: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind == B.Kind.HUB)
	for s in sim.world.hub_sites:
		if s.region != region or hubs.any(func(n: Dictionary) -> bool: return n.pos.distance_to(s.pos) < 60.0):
			continue
		if _banned(s.pos):
			continue
		# Blisko domow na pierwsze przylacza i srodek wiekszej okolicy na pozniej.
		var v: float = _homes_near(s.pos, 160.0) * tune.site_near + _homes_near(s.pos, 420.0) * tune.site_far - s.price / 700.0
		if v > top:
			top = v
			best = s
	return best


func _first_hub() -> bool:
	if sim.count_nodes([B.Kind.HUB]) > 0:
		return false
	var s := _hub_site(sim.unlocked[0])
	return not s.is_empty() and _build_hub(s, "To dobre miejsce na start: %d domów w promieniu 400 m." % _homes_near(s.pos, 400.0))


func _build_hub(s: Dictionary, why: String) -> bool:
	var cost: int = sim.node_cost(B.Kind.HUB) + s.price
	if sim.money < cost or sim.place_node(B.Kind.HUB, s.pos, s.region, s) == 0:
		return false
	return _say("hub", "Stawiam HUB na działce %s" % str(s.parcels[0]).get_slice(".", 2), "%s Działka ze sprzętem kosztuje %s." % [why, B.money_text(cost)], s.pos, "hub")


# --- klopoty ---

func _disaster() -> bool:
	var d: Dictionary = sim.disaster.current
	if d.is_empty():
		return false
	if d.phase == "warn":
		if sim.jobs.idle_count("service") > 0:
			var c: int = sim.disaster.gather(sim)
			return _say("storm", "Wysyłam serwis przed nawałnicą", "Ekipy (%d) poczekają na miejscu i zaczną naprawy od razu." % c, d.pos, d.kind)
		return false
	var best := 0
	var top := -1.0
	for id in d.ids:
		if sim.incidents.active.has(id) and not sim.incidents.active[id].dispatched:
			var w: float = sim.disaster.who_waits(sim.incidents.active[id], sim)[2]
			if w > top:
				top = w
				best = id
	if best == 0 or sim.money < sim.incidents.repair_cost(sim.incidents.active[best]):
		return false
	var i: Dictionary = sim.incidents.active[best]
	var who: Array = sim.disaster.who_waits(i, sim)
	sim.incidents.dispatch(best)
	return _say("repair", "Naprawiam po nawałnicy: " + who[0], "To najważniejsza z pozostałych linii, klienci bez sieci: %d." % who[1], i.pos, "wrench")


func _incidents() -> bool:
	for id in sim.incidents.active:
		var i: Dictionary = sim.incidents.active[id]
		if id in sim.disaster.current.get("ids", []):
			continue
		if i.type == "overload" and sim.graph.nodes.has(i.node) and sim.graph.nodes[i.node].kind in [B.Kind.HUB, B.Kind.POP]:
			var cost: int = sim.upgrade_cost(i.node)
			if cost > 0 and not sim.growing.has(i.node) and _free_money() > cost and _upgrade(i.node, "Węzeł nie nadąża z ruchem, klienci narzekają."):
				return true
		var opt: Dictionary = sim.incidents.reroute_option(id) if _due("reroute%d" % id, 12.0) else {"edge": 0, "gain": 0}
		if opt.edge != 0 and opt.gain >= 3 and sim.money > B.REROUTE_COST + 1500 and sim.incidents.reroute(id):
			return _say("reroute", "Przełączam ruch na linię zapasową", "Klienci (%d) nie muszą czekać na ekipę." % opt.gain, i.pos, "cable")
		# Przeciazenia nie da sie naprawic serwisem, gdy brakuje mocy. Lepiej odlozyc na rozbudowe.
		if i.type == "overload" and _choked:
			continue
		if not i.dispatched and sim.money >= sim.incidents.repair_cost(i) and sim.incidents.dispatch(id):
			return _say("repair", "Wysyłam serwis: " + sim.incidents.TITLE[i.type].to_lower(), "Bez sieci: %d. Naprawa kosztuje %s." % [i.clients, B.money_text(sim.incidents.repair_cost(i))], i.pos, "wrench")
	return false


# --- klienci ---

func _mufa_for(id: int) -> Dictionary:
	var c: Dictionary = sim.world.clients[id]
	var near: Array = _sources().filter(func(n: Dictionary) -> bool:
		return (B.SPLIT_PORTS.has(int(n.kind)) or c.kind == 1) and n.pos.distance_to(c.pos) <= B.MAX_DROP_M and sim.graph.predict_margin(n.id, n.pos.distance_to(c.pos)) >= 0.5)
	near.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.pos.distance_to(c.pos) < q.pos.distance_to(c.pos))
	var best := {}
	var low := INF
	for n in near.slice(0, 4):
		var own := _own([n.pos])
		own.append(c.parcel)
		var r := _route(n.pos, c.pos, true, own, B.MAX_DROP_M)
		if r.is_empty() or sim.graph.predict_margin(n.id, r.length) < 0.0:
			continue
		var cost: float = sim.route_cost(r) + 200.0 * sim.consents.missing(r.parcels, r.medium).size()
		if cost < low:
			low = cost
			best = {"node": n, "route": r, "own": own, "cost": cost}
	return best


func _connect() -> bool:
	if _choked or not _plan.is_empty():
		return false
	var ids: Array = sim.requests.keys()
	ids.sort_custom(func(p: int, q: int) -> bool: return sim.requests[p].expires < sim.requests[q].expires)
	for id in ids:
		if _banned("k%d" % id):
			continue
		var c: Dictionary = sim.world.clients[id]
		var block: bool = c.kind == 1
		var extra: float = B.CABINET_COST[0] if block else 0
		if block and _free_money() < extra + 3000.0:
			continue
		var m := _mufa_for(id)
		var month: float = B.FLAT_PRICE[0] * c.units * 0.6 if block else float(B.PLANS[sim.requests[id].plan].price)
		if m.is_empty() or m.cost > month * tune.payback_home:
			_wanted[id] = sim.requests[id].expires
			_block("k%d" % id, 45.0)
			continue
		var text := "Podłączam blok, mieszkań: %d" % c.units if block else "Podłączam %s, działka %s" % [["dom", "", "firmę", "zakład", "instytucję", "kościół"][clampi(c.kind, 0, 5)], str(c.parcel).get_slice(".", 2)]
		return _start({"type": "client", "key": "k%d" % id, "id": id, "a": m.node.id, "pos": c.pos, "route": m.route, "own": m.own, "longest": B.MAX_DROP_M, "extra": extra,
			"value": month * 14.0, "name": text, "why": "Zapłaci %s miesięcznie." % B.money_text(month) if not block else "Szafa w piwnicy i ok. %s miesięcznie, gdy mieszkańcy się podłączą." % B.money_text(month), "icon": "block" if block else "wifi", "home": id})
	return false


func _flats() -> bool:
	if _choked:
		return false
	for id in sim.subscribers:
		var s: Dictionary = sim.subscribers[id]
		if not s.has("flats") or s.wait.is_empty():
			continue
		var pos: Vector2 = sim.world.clients[id].pos
		var busy: int = sim.flats_going(s)
		if s.units + busy >= sim.cabinet_ports(s):
			var cost: int = sim.cabinet_upgrade_cost(s)
			if cost > 0 and _free_money() > cost * 1.3 and sim.upgrade_cabinet(id):
				return _say("cabinet", "Rozbudowuję szafę w bloku", "Zajęte są wszystkie porty, a czekają następni mieszkańcy. Koszt %s." % B.money_text(cost), pos, "block")
			continue
		# Jeden wyjazd na kilka mieszkan, chyba ze wiecej juz sie nie zglosi.
		if _free_money() > B.FLAT_COST and s.wait.size() >= mini(B.FLAT_WAITING, s.total - s.units - busy):
			var n := 0
			while not s.wait.is_empty() and s.units + sim.flats_going(s) < sim.cabinet_ports(s) and _free_money() > B.FLAT_COST and sim.connect_flat(id):
				n += 1
			if n > 0:
				return _say("flat", "Wysyłam ekipę do bloku, mieszkania: %d" % n, "W tym bloku mam już %d z %d mieszkań." % [s.units, s.total], pos, "block")
	return false


func _near_sources(pos: Vector2, reach: float) -> Array:
	var near: Array = _sources().filter(func(n: Dictionary) -> bool:
		return n.pos.distance_to(pos) <= reach and sim.graph.predict_margin(n.id, n.pos.distance_to(pos) * 1.3) > 0.5)
	near.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.pos.distance_to(pos) < q.pos.distance_to(pos))
	return near.slice(0, 3)


func _line_to(pos: Vector2, own_extra: Array, near: Array) -> Dictionary:
	var best := {}
	var low := INF
	for n in near:
		var own := _own([n.pos, pos]) + own_extra
		var r := _route(n.pos, pos, false, own, 1300.0)
		if not r.is_empty() and sim.graph.predict_margin(n.id, r.length) > 0.0 and sim.route_cost(r) < low:
			low = sim.route_cost(r)
			best = {"node": n, "route": r, "own": own, "cost": low}
	return best


func _contracts() -> bool:
	if _choked:
		return false
	for id in sim.contracts.offers.keys():
		var o: Dictionary = sim.contracts.offers[id]
		if _banned("b%d" % id) or sim.pending.has(id):
			continue
		var c: Dictionary = sim.world.clients[id]
		if o.state == "new" and sim.subscribers.has(id):
			sim.contracts.accept(id, sim)
			return _say("big", "Podpisuję umowę: " + o.name, "Mają już kabel, więc od razu płacą %s miesięcznie." % B.money_text(o.pay), c.pos, "contract")
		if not _plan.is_empty():
			continue
		var m := _line_to(c.pos, [c.parcel], _near_sources(c.pos, B.BIG_MAX_LINE_M))
		if m.is_empty() or m.cost > o.pay * tune.payback_big or m.cost > _free_money() * 0.9:
			_block("b%d" % id, 60.0)
			if o.state == "new" and o.until - sim.time_s < 70.0:
				sim.contracts.decline(id)
				return _say("decline", "Odrzucam ofertę: " + o.name, "Kabel by się nie zwrócił, brakuje na niego pieniędzy albo nie mam w pobliżu wolnego portu.", c.pos, "contract")
			continue
		if o.state == "new":
			sim.contracts.accept(id, sim)
			_say("big", "Podpisuję umowę: " + o.name, "%s miesięcznie, a kabel kosztuje %s." % [B.money_text(o.pay), B.money_text(m.cost)], c.pos, "contract")
		return _start({"type": "big", "key": "b%d" % id, "id": id, "a": m.node.id, "pos": c.pos, "route": m.route, "own": m.own, "longest": 1300.0,
			"value": o.pay * 6.0, "name": "Ciągnę łącze: " + o.name, "why": "Umowa już podpisana.", "icon": "contract"}) or true
	return false


func _orders() -> bool:
	var o: Dictionary = sim.orders.current
	if o.is_empty() or o.state == "on" or not _plan.is_empty() or _banned("o%d" % o.id):
		return false
	var at := Vector2(o.x, o.y)
	var title: String = Orders.TYPES[o.kind].title
	if o.kind == "help":
		if o.state == "offer":
			sim.orders.accept(sim)
		if sim.orders.send_crew(sim):
			return _say("order", title, "Serwis pojedzie, zapłata %s." % B.money_text(Orders.gross(o)), at, "star")
		return false
	var p := {}
	if o.kind == "bury":
		if sim.graph.edges.has(o.edge) and sim.can_rebuild(o.edge) and sim.level >= B.BURIED_LEVEL:
			var e: Dictionary = sim.graph.edges[o.edge]
			var a: Dictionary = sim.graph.nodes[e.a]
			var b: Dictionary = sim.graph.nodes[e.b]
			var own := _own([a.pos, b.pos])
			var r := _route(a.pos, b.pos, false, own, 900.0, [], true)
			if not r.is_empty() and sim.rebuild_cost(o.edge, r) < Orders.gross(o) * 0.95:
				p = {"type": "rebuild", "id": o.edge, "a": e.a, "pos": b.pos, "route": r, "own": own}
	else:
		var skip: Array = []
		var target := 0
		if o.kind == "backup" and sim.subscribers.has(o.client):
			target = sim.subscribers[o.client].node
			at = sim.graph.nodes[target].pos
			skip = Orders.linked(target, sim)
		if o.kind != "backup" or target != 0:
			var m := _line_to(at, [], Orders.sources(at, sim, skip).slice(0, 3))
			if not m.is_empty() and m.cost < Orders.gross(o) * 0.9:
				p = {"type": "backup" if target != 0 else "order", "id": target if target != 0 else o.id, "a": m.node.id, "pos": at, "route": m.route, "own": m.own}
	if p.is_empty() or o.state == "offer" and sim.money < 4000.0 + sim.route_cost(p.route):
		_block("o%d" % o.id, 40.0)
		if o.state != "offer":
			return false
		sim.orders.decline(sim)
		return _say("decline", "Odmawiam: " + title.to_lower(), "Kabel kosztowałby prawie tyle co zapłata albo brakuje mi teraz gotówki.", at, "star")
	if o.state == "offer":
		sim.orders.accept(sim)
	elif o.kind in ["fete", "wifi"] and o.node != 0 or o.kind in ["bury", "backup"] and _banned("done%d" % o.id):
		return false
	_block("done%d" % o.id, 600.0)
	p.merge({"key": "o%d" % o.id, "longest": 1300.0, "value": Orders.gross(o) * 0.4, "name": title, "why": "Zapłata %s." % B.money_text(Orders.gross(o)), "icon": "star"})
	return _start(p) or true


# --- rozwoj ---

func _skills() -> bool:
	if sim.skills.points(sim.level) <= 0:
		return false
	for id in tune.skills:
		if sim.skills.can_take(id, sim.level):
			sim.skills.take(id, sim)
			for b in sim.skills.TREE.values():
				for i in b.items:
					if i[0] == id:
						return _say("skill", "Rozwój firmy: " + i[1], i[2] + ".", Vector2.INF, "tree")
	return false


func _upgrade(id: int, why: String) -> bool:
	var n: Dictionary = sim.graph.nodes[id]
	var cost: int = sim.upgrade_cost(id)
	if not sim.upgrade_node(id):
		return false
	return _say("upgrade", "Rozbudowuję " + n.name, "%s Koszt %s." % [why, B.money_text(cost)], n.pos, "hub")


func _check_load() -> void:
	_choked = false
	for n in sim.graph.nodes.values():
		if n.kind in [B.Kind.HUB, B.Kind.POP] and n.online and n.load > sim.graph.capacity_gbps(n) * 0.8 and sim.upgrade_cost(n.id) > 0:
			_choked = true


func _upgrades() -> bool:
	_saving = 0.0
	for n in sim.graph.nodes.values():
		if not n.kind in [B.Kind.HUB, B.Kind.POP] or not n.online or sim.growing.has(n.id):
			continue
		var cost: int = sim.upgrade_cost(n.id)
		if cost == 0:
			continue
		var busy: float = n.load / sim.graph.capacity_gbps(n)
		var full: bool = sim.graph.ports_free(n.id) == 0
		if busy < tune.upgrade_at and not (full and cost < maxf(16000.0, (sim.income_month - sim.upkeep_month) * 6.0)):
			continue
		if _free_money() > cost:
			return _upgrade(n.id, "Obciążenie sięga %d%%." % int(busy * 100.0) if busy >= tune.upgrade_at else "Skończyły się wolne porty na nowe kable.")
		if busy >= tune.upgrade_at or sim.graph.nodes.size() < 60:
			_saving = maxf(_saving, cost)
			goal = "Odkładam %s na rozbudowę: %s" % [B.money_text(cost), n.name]
	# Pelna mufa z chetnymi obok: wiekszy splitter zamiast nowej mufy.
	if sim.level >= B.NODE_LEVEL[B.Kind.SPLIT16] and _free_money() > B.SWAP_SPLITTER_COST and _due("swap", 12.0):
		for n in sim.graph.nodes.values():
			if n.kind == B.Kind.SPLIT8 and n.online and sim.graph.ports_free(n.id) == 0 and sim.graph.house_margin(n.id) > 5.8 and _homes_near(n.pos, 90.0) >= 4:
				if sim.swap_splitter(n.id):
					return _say("swap", "Większy splitter w mufie " + n.name, "Wszystkie porty zajęte, a obok jest jeszcze %d domów bez internetu." % _homes_near(n.pos, 90.0), n.pos, "splitter")
	return false


func _crews() -> bool:
	if not _due("crews", 20.0):
		return false
	for t in ["aerial", "service", "ground"]:
		var w: Dictionary = sim.jobs.workload(t)
		if w.waiting < tune.crew_queue * maxi(1, sim.jobs.count(t)) or w.wait_s < (50.0 if sim.income_month > sim.upkeep_month + 600.0 else 130.0) or sim.jobs.count(t) >= B.CREW_MAX:
			continue
		var best := {}
		for who in sim.candidates(t):
			var cost: int = sim.candidate_cost(t, who)
			if cost < _free_money() * (maxf(0.85, tune.crew_share) if w.wait_s > 110.0 else tune.crew_share) and (best.is_empty() or Staff.level_of(who) > Staff.level_of(best)):
				best = who
		if best.is_empty():
			if w.waiting >= 6 and sim.income_month > sim.upkeep_month:
				_saving = maxf(_saving, sim.hire_cost(t) * 1.2)
				goal = "Odkładam na kolejną osobę: %s nie nadąża" % B.CREW_NAME[t].to_lower()
			continue
		var pay: int = sim.candidate_cost(t, best)
		if sim.hire(t, best):
			return _say("hire", "Zatrudniam: %s" % Staff.full_name(best), "%s ma w kolejce %d zleceń. Koszt %s." % [B.CREW_NAME[t], w.waiting, B.money_text(pay)], sim.jobs.base_pos, "people")
	return false


func _shop() -> bool:
	if _saving > 0.0 and _free_money() < _saving * 1.5:
		return false
	if not sim.dispatcher and sim.level >= B.DISPATCHER_LEVEL and _free_money() > B.DISPATCHER_COST * 2.0 and sim.buy_dispatcher():
		return _say("shop", "Zatrudniam dyspozytora", "Sam wyśle ekipy do awarii, a ja zajmę się budową.", Vector2.INF, "people")
	for k in ["tel", "tv"]:
		var s: Dictionary = B.SERVICES[k]
		if not sim.services.owned[k] and sim.level >= s.level and sim.client_units >= (12 if k == "tel" else 30) and _free_money() > s.cost * tune.shop_spare and sim.services.buy(k, sim):
			return _say("shop", "Kupuję: " + s.title, "Mam %d klientów, część z nich dokupi: %s." % [sim.client_units, s.name.to_lower()], Vector2.INF, "phone" if k == "tel" else "tv")
	return false


## Nowa mufa tam, gdzie najwiecej domow przypada na zlotowke.
func _expand() -> bool:
	if _choked or not _plan.is_empty() or sim.count_nodes([B.Kind.HUB]) == 0 or not _due("expand", 6.0):
		return false
	if sim.jobs.workload("aerial").waiting > 3 * maxi(1, sim.jobs.count("aerial")):
		goal = "Czekam, aż ekipa słupowa skończy zaległe zlecenia"
		return false
	_refresh()
	for id in _wanted.keys():
		if _wanted[id] < sim.time_s or not sim.requests.has(id):
			_wanted.erase(id)
	var ready: int = _cover.count[2]
	var target := int(tune.ready + minf(sim.client_units * tune.ready_grow, 200.0))
	var spare: float = _free_money() - _saving
	# Swiezo kupiony obszar, w ktorym prawie nikt nie ma jeszcze dokad sie podlaczyc.
	var poor := -1
	for r in sim.unlocked:
		if int(sim.region_units.get(r, 0)) < sim.region_goal(r) + 10 and _cover.regions.get(r, [0, 0, 0])[2] < clampf(25.0 + spare / 4000.0, 25.0, 120.0):
			poor = r
	if poor < 0 and ready >= target and (_wanted.is_empty() or spare < 9000.0) or spare < 1800.0:
		goal = "Czekam na zgłoszenia, w zasięgu mam %d wolnych domów" % ready if spare >= 1800.0 else goal if _saving > 0.0 else "Zbieram pieniądze na kolejną mufę"
		return false
	var fed: Array = _sources()
	if fed.is_empty() or _uncovered.is_empty():
		return false
	var tries: Array = _wanted.keys()
	var pool: Array = _uncovered
	if poor >= 0:
		pool = _uncovered.filter(func(id: int) -> bool: return sim.world.clients[id].region == poor)
		if pool.is_empty():
			pool = _uncovered
	for i in mini(70, pool.size()):
		tries.append(pool[rng.randi() % pool.size()])
	var found: Array = []
	var seen := {}
	var fresh := 0
	for id in tries:
		var c: Dictionary = sim.world.clients[id]
		# Wczytanie nowego kawalka mapy trwa kilkadziesiat ms, wiec najwyzej jeden na raz.
		if not sim.world.is_known(c.pos, 75.0):
			fresh += 1
			if fresh > 1:
				continue
		var pole: Dictionary = sim.world.nearest_pole(c.pos, 75.0)
		if pole.is_empty() or seen.has(pole.pos) or _banned(pole.pos):
			continue
		seen[pole.pos] = true
		var region: int = sim.world.region_at(pole.pos)
		if not region in sim.unlocked:
			continue
		var gain := 0.0
		for h in sim.world.clients_near(pole.pos, 95.0):
			if _cover.state.get(h, 2) == 0:
				gain += minf(sim.world.clients[h].units, 12.0) * 0.5 if sim.world.clients[h].kind == 1 else 1.0
		var kind: int = B.Kind.SPLIT16 if gain > 8.0 and sim.level >= B.NODE_LEVEL[B.Kind.SPLIT16] else B.Kind.SPLIT8
		gain = minf(gain, 14.0 if kind == B.Kind.SPLIT16 else 7.0)
		if _wanted.has(id):
			gain += 2.0
		var src := {}
		var low := INF
		for n in fed:
			var d: float = n.pos.distance_to(pole.pos)
			if d > 750.0 or d < 25.0:
				continue
			var cost: float = d * 1.3 * B.CABLE_COST_M[0] + (260.0 if B.SPLIT_PORTS.has(int(n.kind)) else 0.0) + (400.0 if sim.graph.ports_free(n.id) == 1 else 0.0)
			if cost < low and _house_margin_at(n.id, d * 1.3, kind) >= 2.6:
				low = cost
				src = n
		if src.is_empty():
			continue
		found.append({"score": gain / (low + sim.node_cost(kind) + 300.0), "gain": gain, "pos": pole.pos, "kind": kind, "src": src, "region": region, "home": id if _wanted.has(id) else 0})
	found.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.score > q.score)
	for f in found.slice(0, 3):
		var own := _own([f.src.pos, f.pos])
		var r := _route(f.src.pos, f.pos, false, own, 1100.0)
		if r.is_empty() or _house_margin_at(f.src.id, r.length, f.kind) < 2.0:
			_block(f.pos, 400.0)
			continue
		var cost: float = sim.route_cost(r) + sim.node_cost(f.kind)
		# Zwrot liczony przy polowie domow w zasiegu.
		var months: float = cost / maxf(1.0, f.gain * 0.5 * 52.0)
		if months > tune.payback_node and f.home == 0:
			_block(f.pos, 500.0)
			continue
		if spare < cost:
			goal = "Zbieram %s na nową mufę" % B.money_text(cost)
			return false
		return _start({"type": "node", "key": f.pos, "kind": f.kind, "a": f.src.id, "pos": f.pos, "region": f.region, "route": r, "own": own, "longest": 1100.0, "extra": float(sim.node_cost(f.kind)),
			"value": f.gain * 90.0, "name": "Wieszam mufę %s" % ("1:16" if f.kind == B.Kind.SPLIT16 else "1:8"), "icon": "splitter", "home": f.home,
			"why": ("Czeka tu klient, a w zasięgu jest domów: %d." if f.home != 0 else "W zasięgu będzie nowych domów: %d.") % int(maxf(1.0, f.gain)) + " Zwróci się po ok. %d mies." % ceili(months)})
	return _pop(fed)


## Zapas sygnalu dla domu przy nowej mufie podpietej do wezla src.
func _house_margin_at(src: int, length_m: float, kind: int) -> float:
	var g: RefCounted = sim.graph
	return g.budget_db() - g._out_loss(g.nodes[src], false) - g.edge_loss_db(length_m) - g.pass_loss_db(kind) - g.edge_loss_db(60.0)


## Gdy lancuch muf ma za slaby sygnal na nastepna, POP zaczyna go od nowa.
func _pop(fed: Array) -> bool:
	if sim.level < B.NODE_LEVEL[B.Kind.POP] or _free_money() - _saving < sim.node_cost(B.Kind.POP) * 1.5 or not _due("pop", 60.0):
		return false
	var best := {}
	var top := 14
	var devices: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind != B.Kind.CLIENT)
	for i in 30:
		var id: int = _uncovered[rng.randi() % _uncovered.size()]
		var c: Dictionary = sim.world.clients[id]
		if not c.region in sim.unlocked:
			continue
		var homes := 0
		for h in sim.world.clients_near(c.pos, 300.0):
			homes += int(_cover.state.get(h, 2) == 0)
		if homes <= top:
			continue
		var road: Dictionary = planner.nearest_road(c.pos, 100.0, 4)
		if road.is_empty() or _banned(road.point):
			continue
		var side: Vector2 = (c.pos - road.point).normalized()
		for k in [6.0, -6.0, 11.0, -11.0]:
			var pos: Vector2 = road.point + side * k
			if not sim.world.clients_near(pos, 9.0).is_empty() or devices.any(func(n: Dictionary) -> bool: return n.pos.distance_to(pos) < 15.0):
				continue
			for n in fed:
				var d: float = n.pos.distance_to(pos)
				if d < 1500.0 and (best.is_empty() or homes > best.homes) and sim.graph.budget_db() - sim.graph._out_loss(n, false) - sim.graph.edge_loss_db(d * 1.3) > 1.0:
					best = {"homes": homes, "pos": pos, "src": n, "region": sim.world.region_at(pos), "road": road.point}
					top = homes
			break
	if best.is_empty() or not best.region in sim.unlocked:
		return false
	var own := _own([best.src.pos, best.pos])
	var r := _route(best.src.pos, best.pos, false, own, 2200.0)
	if r.is_empty() or sim.route_cost(r) + sim.node_cost(B.Kind.POP) > _free_money() - _saving:
		_block(best.road, 300.0)
		return false
	return _start({"type": "node", "key": best.road, "kind": B.Kind.POP, "a": best.src.id, "pos": best.pos, "region": best.region, "route": r, "own": own, "longest": 2200.0,
		"extra": float(sim.node_cost(B.Kind.POP)), "value": 4000.0, "name": "Stawiam stację POP", "icon": "pop", "why": "Dalej sygnał jest za słaby, a czeka tam %d domów." % best.homes})


## Druga centrala: w nowym obszarze albo w okolicy, do ktorej kable by nie siegnely.
func _new_hub() -> bool:
	if not _plan.is_empty() or sim.count_nodes([B.Kind.HUB]) == 0 or not _due("hub", 30.0):
		return false
	for r in sim.unlocked:
		if sim.graph.nodes.values().any(func(n: Dictionary) -> bool: return n.kind in [B.Kind.HUB, B.Kind.POP] and sim.world.region_at(n.pos) == r):
			continue
		var s := _hub_site(r)
		if s.is_empty():
			continue
		var cost: int = sim.node_cost(B.Kind.HUB) + s.price
		if _free_money() > cost + 4000.0:
			return _build_hub(s, "%s nie ma jeszcze mojej centrali." % sim.world.regions[r].name)
		_saving = maxf(_saving, cost + 4000.0)
		goal = "Odkładam %s na HUB: %s" % [B.money_text(cost), sim.world.regions[r].name]
		return false
	if _free_money() - _saving < sim.node_cost(B.Kind.HUB) * 2.5 + tune.hub_spare:
		return false
	_refresh()
	var best := {}
	var top := int(tune.hub_homes)
	var nodes: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind != B.Kind.CLIENT)
	for i in 60:
		var s: Dictionary = sim.world.hub_sites[rng.randi() % sim.world.hub_sites.size()]
		if not s.region in sim.unlocked or nodes.any(func(n: Dictionary) -> bool: return n.pos.distance_to(s.pos) < 420.0):
			continue
		var homes := 0
		for h in sim.world.clients_near(s.pos, 420.0):
			homes += int(_cover.state.get(h, 2) == 0)
		if homes > top:
			top = homes
			best = s
	if best.is_empty():
		return false
	return _build_hub(best, "Kable tu nie sięgają, a w okolicy jest %d domów bez internetu." % top)


## Rozwinieta firma nie czeka z obszarem i reklama, az skoncza sie drobne prace.
func _big_moves() -> bool:
	return sim.client_units >= 300 and (_new_region() or _campaign())


func _new_region() -> bool:
	if not _due("region", 20.0):
		return false
	var pick := -1
	for i in sim.world.regions.size():
		if not i in sim.unlocked and (pick < 0 or sim.world.regions[i].cost < sim.world.regions[pick].cost):
			pick = i
	if pick < 0:
		return false
	var r: Dictionary = sim.world.regions[pick]
	var need: float = r.cost + sim.node_cost(B.Kind.HUB) + tune.region_spare + r.cost * 0.05
	# Odkladanie na pracownika nie moze w nieskonczonosc blokowac nowego obszaru.
	if _free_money() - _saving < need:
		if _saving == 0.0 and (_cover.is_empty() or _cover.count[0] < 60):
			goal = "Odkładam %s na nowy obszar: %s" % [B.money_text(need), r.name]
		return false
	if not sim.unlock_region(pick):
		return false
	return _say("region", "Kupuję obszar: " + r.name, "Do podłączenia jest tam lokali: %d. Koszt %s." % [r.units, B.money_text(r.cost)], r.center, "map")


func _campaign() -> bool:
	if _choked or sim.time_s < sim.campaign_until or not _due("ads", 25.0) or _cover.is_empty():
		return false
	# Najpierw obszar, ktoremu najwiecej brakuje do celu, a jest tam juz gdzie podlaczac.
	var local := -1
	var lack := 0
	for r in sim.unlocked:
		var miss: int = sim.region_goal(r) - int(sim.region_units.get(r, 0))
		if miss > lack and _cover.regions.get(r, [0, 0, 0])[2] >= 10:
			lack = miss
			local = r
	if sim.unlocked.size() > 1 and local >= 0 and sim.campaign_cost(local) <= (_free_money() - _saving) * tune.ads_share and sim.start_campaign(local):
		return _say("ads", "Reklama: " + sim.world.regions[local].name, "Do celu gry brakuje tam klientów: %d. Koszt %s." % [lack, B.money_text(sim.campaign_cost(local))], sim.world.regions[local].center, "ads")
	var cost: int = sim.campaign_cost()
	var waiting: int = sim.open_requests()
	if _cover.count[2] < 10 or waiting > sim.max_requests() / 2 or cost > (_free_money() - _saving) * tune.ads_share or not sim.start_campaign():
		return false
	return _say("ads", "Zamawiam reklamę", "Mam wolne miejsca dla %d domów, a czeka tylko %d zgłoszeń. Koszt %s." % [_cover.count[2], waiting, B.money_text(cost)], Vector2.INF, "ads")


func _care() -> bool:
	if _choked or not _due("care", 25.0) or sim.maintenance.reviews(sim.jobs).size() >= 2:
		return false
	for n in sim.maintenance.weakest(sim, 1):
		var cost: int = sim.maintenance.cost(n, sim.graph)
		if _free_money() > cost * 2.0 and sim.maintenance.order(n, sim):
			return _say("care", "Zamawiam przegląd linii: " + sim.graph.nodes[n].name, "Kable się tu zestarzały i częściej się psują. Koszt %s." % B.money_text(cost), sim.graph.nodes[n].pos, "wrench")
	return false


func _rival() -> bool:
	if sim.rival.homes.is_empty() or _free_money() < 6000.0 or not _due("rival", 40.0):
		return false
	for id in sim.rival.homes.keys():
		if sim.rival.can_offer(sim, id):
			var ok: bool = sim.rival.offer(sim, id)
			return _say("rival", "Odbijam klienta konkurencji", "Przyjął ofertę." if ok else "Został przy konkurencji, spróbuję za miesiąc.", sim.world.clients[id].pos, "contract")
	return false


func to_dict() -> Dictionary:
	return {"tune": tune, "entry": entry, "clean": clean_run, "judged": judged, "counts": counts, "months": months, "log": log.slice(0, 40).map(func(e: Dictionary) -> Dictionary:
		var c := e.duplicate()
		c.pos = [] if e.pos == Vector2.INF else [e.pos.x, e.pos.y]
		return c)}


func from_dict(d: Dictionary) -> void:
	counts = d.get("counts", {})
	tune = Learner.clean(d.get("tune", {}))
	entry = d.get("entry", {})
	clean_run = d.get("clean", true)
	judged = d.get("judged", false)
	months = d.get("months", [])
	log = d.get("log", []).map(func(e: Dictionary) -> Dictionary:
		var c := e.duplicate()
		c.pos = Vector2.INF if e.pos.is_empty() else Vector2(e.pos[0], e.pos[1])
		return c)
