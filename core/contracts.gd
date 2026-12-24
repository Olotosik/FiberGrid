extends RefCounted
## Duzi klienci: umowy na dedykowane lacze ze szkola, urzedem, marketem albo zakladem.

const B := preload("res://core/balance.gd")

signal offered(id: int)
signal changed

## Nazwa miejsca z mapy -> [ruch w Mb/s, zaplata miesiecznie, czy wymaga linii zapasowej].
const PLACES := {
	"Szkoła": [600, 900, false], "Przedszkole": [200, 450, false], "Urząd": [300, 750, true],
	"Market": [300, 800, false], "Market budowlany": [300, 900, false], "Galeria handlowa": [900, 2200, true],
	"Przychodnia": [300, 800, true], "Ośrodek zdrowia": [300, 800, true], "Szpital": [2000, 3500, true],
	"Straż pożarna": [200, 650, true], "Policja": [200, 700, true], "Bank": [200, 800, true],
	"Dom kultury": [300, 500, false], "Biblioteka": [200, 400, false], "Stacja paliw": [200, 600, false],
	"Hala sportowa": [400, 700, false], "Kino": [500, 900, false], "Skład budowlany": [200, 550, false],
	"Zakład": [800, 1400, true],
}

## id budynku -> {name, mbps, pay, backup, state: "new" | "signed", until}
var offers: Dictionary = {}
var next_at: float = B.BIG_FIRST_S
var rng := RandomNumberGenerator.new()


func tick(dt: float, sim: RefCounted) -> void:
	for id in offers.keys():
		if sim.time_s > offers[id].until and not sim.pending.has(id):
			var o: Dictionary = offers[id]
			offers.erase(id)
			sim.message.emit("%s: oferta wygasła." % o.name if o.state == "new" else "%s nie doczekał się łącza i zrezygnował." % o.name, "bad")
			changed.emit()
	if sim.time_s >= next_at:
		next_at = sim.time_s + 15.0
		if sim.level >= B.BIG_LEVEL and sim.client_units >= B.BIG_MIN_CLIENTS and offers.size() < B.BIG_MAX_OFFERS:
			_spawn(sim)
	for id in sim.subscribers:
		if sim.subscribers[id].has("big"):
			_serve(dt, sim, sim.subscribers[id])


func _spawn(sim: RefCounted) -> void:
	if sim.world == null or not "big_places" in sim.world:
		return
	var free: Array = []
	for id in sim.world.big_places:
		if sim.world.clients[id].region in sim.unlocked and not offers.has(id) and not sim.pending.has(id) \
				and not (sim.subscribers.has(id) and sim.subscribers[id].has("big")):
			free.append(id)
	if free.is_empty():
		return
	offer(free[rng.randi() % free.size()], sim)
	next_at = sim.time_s + rng.randf_range(B.BIG_EVERY_S[0], B.BIG_EVERY_S[1])


func offer(id: int, sim: RefCounted) -> void:
	var name: String = sim.world.big_places[id]
	var p: Array = PLACES[name]
	offers[id] = {"name": name, "mbps": float(p[0]), "pay": snappedf(p[1] * rng.randf_range(0.9, 1.2), 10.0), "backup": bool(p[2]),
		"state": "new", "until": sim.time_s + B.BIG_OFFER_S}
	sim.requests.erase(id)
	offered.emit(id)
	changed.emit()


## Podpisuje umowe. Gdy budynek ma juz zwykly internet, umowa rusza od razu na tym samym kablu.
func accept(id: int, sim: RefCounted) -> bool:
	if not offers.has(id) or offers[id].state != "new":
		return false
	offers[id].state = "signed"
	offers[id].until = sim.time_s + B.BIG_BUILD_S
	if sim.subscribers.has(id):
		start(id, sim.subscribers[id].node, sim)
	changed.emit()
	return true


func decline(id: int) -> void:
	offers.erase(id)
	changed.emit()


## Lacze gotowe: zaczyna sie umowa.
func start(id: int, node: int, sim: RefCounted) -> void:
	var o: Dictionary = offers[id]
	offers.erase(id)
	sim.subscribers[id] = {"node": node, "plan": 0, "sat": 80.0, "units": 1, "kind": sim.world.clients[id].kind, "free_until": 0.0,
		"big": {"name": o.name, "mbps": o.mbps, "pay": o.pay, "backup": o.backup, "down": 0.0,
			"month_end": sim.time_s + B.MONTH_S, "ends": sim.time_s + B.BIG_TERM_MONTHS * B.MONTH_S, "auto": 0}}
	sim.graph.nodes[node].big = true
	sim.graph.demand[node] = o.mbps
	sim.graph.recompute()
	sim.earn(o.pay * B.BIG_SIGN_BONUS, "Premia za umowę: " + o.name)
	sim.add_xp(60)
	sim.message.emit("%s ma łącze od Twojej firmy." % o.name, "good")
	changed.emit()


## Drugi, sprawny kabel do budynku.
static func has_backup(s: Dictionary, graph: RefCounted) -> bool:
	var c := 0
	for eid in graph.adjacency.get(s.node, []):
		if graph.edges[eid].state != 0 and graph.edges[eid].replaces == 0:
			c += 1
	return c > 1


## Ile naprawde placi: bez wymaganej linii zapasowej polowe.
static func pay_of(s: Dictionary, graph: RefCounted) -> float:
	return s.big.pay * (0.5 if s.big.backup and not has_backup(s, graph) else 1.0)


func _serve(dt: float, sim: RefCounted, s: Dictionary) -> void:
	var b: Dictionary = s.big
	var n: Dictionary = sim.graph.nodes[s.node]
	_auto_switch(sim, s, n)
	if not n.online:
		b.down += dt
	if sim.time_s >= b.month_end:
		b.month_end = sim.time_s + B.MONTH_S
		if b.down > B.BIG_DOWN_S and sim.mode == B.Mode.HARD:
			sim.charge(b.pay * B.BIG_FINE, "Kara umowna: " + b.name)
			sim.message.emit("%s nalicza karę: łącze nie działało %d s w tym miesiącu." % [b.name, int(b.down)], "bad")
		b.down = 0.0
	if sim.time_s >= b.ends:
		b.ends = sim.time_s + B.BIG_TERM_MONTHS * B.MONTH_S
		if s.sat >= 70.0:
			b.pay = snappedf(b.pay * 1.1, 10.0)
			sim.message.emit("%s przedłuża umowę i płaci o 10%% więcej." % b.name, "good")
		else:
			b.pay = snappedf(b.pay * 0.85, 10.0)
			sim.message.emit("%s przedłuża umowę, ale za niższą cenę." % b.name, "warn")
		sim.refresh_economy()


## Duzy klient ma wlasny przelacznik: przy awarii sam przechodzi na linie zapasowa i sam wraca.
func _auto_switch(sim: RefCounted, s: Dictionary, n: Dictionary) -> void:
	var g: RefCounted = sim.graph
	var auto: int = int(s.big.auto)
	if auto != 0:
		if not g.edges.has(auto):
			s.big.auto = 0
			return
		for eid in g.adjacency[s.node]:
			var e: Dictionary = g.edges[eid]
			if eid != auto and not e.standby and e.state == 1 and g.nodes[g.other_end(e, s.node)].online and g.nodes[g.other_end(e, s.node)].feed != eid:
				g.edges[auto].activated = false
				s.big.auto = 0
				g.recompute()
				return
		return
	if n.online:
		return
	for eid in g.adjacency[s.node]:
		var e: Dictionary = g.edges[eid]
		if e.standby and not e.activated and e.state == 1 and g.nodes[g.other_end(e, s.node)].online:
			e.activated = true
			s.big.auto = eid
			g.recompute()
			return


func to_dict() -> Dictionary:
	var o := {}
	for id in offers:
		o[str(id)] = offers[id]
	return {"next": next_at, "offers": o}


func from_dict(d: Dictionary, sim: RefCounted) -> void:
	next_at = float(d.get("next", sim.time_s + 90.0))
	offers = {}
	for id in d.get("offers", {}):
		if sim.world == null or sim.world.clients.has(int(id)):
			offers[int(id)] = d.offers[id].duplicate()
