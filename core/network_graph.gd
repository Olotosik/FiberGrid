extends RefCounted
## Graf sieci: wezly, krawedzie, tlumienie, porty i przepustowosc.
## Czyste dane i obliczenia. Nie wie nic o rysowaniu ani o interfejsie.

const B := preload("res://core/balance.gd")

signal topology_changed

enum EdgeState { BUILDING, OK, CUT }

var nodes: Dictionary = {}
var edges: Dictionary = {}
var adjacency: Dictionary = {}
var next_id := 1
## Premie z drzewka rozwoju (core/skills.gd).
var extra_db := 0.0
var cap_mult := 1.0
## Zapotrzebowanie klientow w Mbps: id wezla klienta -> Mbps.
var demand: Dictionary = {}
## Mnoznik ruchu od pory dnia i osobne mnozniki wezlow podczas wydarzen.
var usage := 1.0
var boost: Dictionary = {}
## Kolejnosc odwiedzania wezlow z ostatniej propagacji (od centrali w dol).
var _order: Array = []
## Rosnie przy kazdej zmianie ukladu albo sygnalu. Widok i autopilot trzymaja przy nim swoje podreczne listy.
var version := 0
## Stacje POP, ktore przy ostatnim przeliczeniu wzmacnialy jakas mufe.
var boosting: Dictionary = {}


func add_node(kind: int, pos: Vector2, props: Dictionary = {}) -> int:
	var id := next_id
	next_id += 1
	var n := {"id": id, "kind": kind, "pos": pos, "level": 1, "ref": 0, "region": -1, "name": "",
		"weight": 1, "block": false, "down": false, "big": false}
	n.merge(props, true)
	_reset_signal(n)
	nodes[id] = n
	adjacency[id] = []
	return id


func add_edge(a: int, b: int, medium: int, path: PackedVector2Array, props: Dictionary = {}) -> int:
	var id := next_id
	next_id += 1
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	var e := {
		"id": id, "a": a, "b": b, "medium": medium, "path": path, "length": length,
		"state": EdgeState.BUILDING, "standby": false, "activated": false, "parked": false,
		"poles": 0, "own_poles": 0, "cut_at": 0.5, "splice_db": 0.0, "replaces": 0, "wear": 0.0,
	}
	e.merge(props, true)
	e["signal"] = "building"
	e["flow"] = 1
	e["load"] = 0.0
	edges[id] = e
	adjacency[a].append(id)
	adjacency[b].append(id)
	return id


func remove_edge(id: int) -> void:
	if not edges.has(id):
		return
	var e: Dictionary = edges[id]
	adjacency[e.a].erase(id)
	adjacency[e.b].erase(id)
	edges.erase(id)


func remove_node(id: int) -> void:
	for eid in (adjacency.get(id, []) as Array).duplicate():
		remove_edge(eid)
	nodes.erase(id)
	adjacency.erase(id)
	demand.erase(id)


func other_end(edge: Dictionary, node_id: int) -> int:
	return edge.b if edge.a == node_id else edge.a


# --- porty ---

func ports_total(node: Dictionary) -> int:
	match int(node.kind):
		B.Kind.HUB:
			return B.HUB_PORTS[node.level - 1]
		B.Kind.POP:
			return B.POP_PORTS[node.level - 1]
		B.Kind.SPLIT8, B.Kind.SPLIT16:
			return B.SPLIT_PORTS[int(node.kind)]
	return 0


func ports_used(id: int) -> int:
	var c := 0
	for eid in adjacency[id]:
		var e: Dictionary = edges[eid]
		if e.a == id and not (e.replaces != 0 and edges.has(e.replaces) and edges[e.replaces].a == id):
			c += 1
	return c


func ports_free(id: int) -> int:
	return ports_total(nodes[id]) - ports_used(id)


func inputs_used(id: int) -> int:
	var c := 0
	for eid in adjacency[id]:
		if edges[eid].b == id and edges[eid].replaces == 0:
			c += 1
	return c


func budget_db() -> float:
	return B.OPTICAL_BUDGET_DB + extra_db


func capacity_gbps(node: Dictionary) -> float:
	match int(node.kind):
		B.Kind.HUB:
			return B.HUB_CAPACITY_GBPS[node.level - 1] * cap_mult
		B.Kind.POP:
			return B.POP_CAPACITY_GBPS[node.level - 1] * cap_mult
	return INF


## Ustala kierunek i role nowego polaczenia.
## Zwraca {ok, a, b, standby} albo {ok = false, reason}.
func link_plan(x: int, y: int) -> Dictionary:
	if x == y or not nodes.has(x) or not nodes.has(y):
		return {"ok": false, "reason": "Wybierz dwa różne węzły."}
	for eid in adjacency[x]:
		if other_end(edges[eid], x) == y:
			return {"ok": false, "reason": "Te węzły są już połączone."}
	var kx: int = nodes[x].kind
	var ky: int = nodes[y].kind
	if kx == B.Kind.CLIENT or ky == B.Kind.CLIENT:
		var client := x if kx == B.Kind.CLIENT else y
		var source := y if client == x else x
		# Blok i duzy klient moga miec dwa kable i laczyc sie prosto z centrala.
		var block: bool = nodes[client].block or nodes[client].big
		if nodes[source].kind == B.Kind.CLIENT:
			return {"ok": false, "reason": "Budynków nie łączy się ze sobą."}
		if not block and not B.SPLIT_PORTS.has(int(nodes[source].kind)):
			return {"ok": false, "reason": "Dom podłącza się do mufy na słupie."}
		var inputs := inputs_used(client)
		if inputs > (1 if block else 0):
			return {"ok": false, "reason": "Budynek ma już przyłącze."}
		if ports_free(source) < 1:
			return {"ok": false, "reason": "%s nie ma wolnych portów." % B.KIND_NAME[int(nodes[source].kind)]}
		if inputs > 0 and not has_feed(source):
			return {"ok": false, "reason": "Linia zapasowa musi wychodzić z działającego węzła."}
		# Drugi kabel jest linia zapasowa.
		return {"ok": true, "a": source, "b": client, "standby": inputs > 0}
	if kx == B.Kind.HUB and ky == B.Kind.HUB:
		return {"ok": false, "reason": "Central nie łączy się ze sobą."}
	var fed_x := has_feed(x)
	var fed_y := has_feed(y)
	if not fed_x and not fed_y:
		return {"ok": false, "reason": "Żaden z węzłów nie jest połączony z centralą."}
	if fed_x != fed_y:
		var src := x if fed_x else y
		var dst := y if fed_x else x
		if ports_free(src) < 1:
			return {"ok": false, "reason": "%s nie ma wolnych portów." % B.KIND_NAME[int(nodes[src].kind)]}
		return {"ok": true, "a": src, "b": dst, "standby": false}
	# Oba wezly maja zasilanie: powstaje petla, wiec linia jest rezerwowa.
	for pair in [[x, y], [y, x]]:
		var s: int = pair[0]
		var d: int = pair[1]
		if ports_free(s) > 0 and nodes[d].kind != B.Kind.HUB and inputs_used(d) < 2:
			return {"ok": true, "a": s, "b": d, "standby": true}
	return {"ok": false, "reason": "Brak wolnego portu albo wejścia zapasowego."}


## Czy wezel ma docelowe polaczenie z centrala (takze w budowie lub chwilowo przeciete).
func has_feed(id: int) -> bool:
	var seen := {id: true}
	var stack := [id]
	while not stack.is_empty():
		var n: int = stack.pop_back()
		if nodes[n].kind == B.Kind.HUB:
			return true
		for eid in adjacency[n]:
			var e: Dictionary = edges[eid]
			if e.standby:
				continue
			var o := other_end(e, n)
			if not seen.has(o):
				seen[o] = true
				stack.append(o)
	return false


# --- optyka ---

static func edge_loss_db(length_m: float) -> float:
	return length_m / 1000.0 * B.FIBER_DB_PER_KM \
		+ ceilf(length_m / B.SPLICE_EVERY_M) * B.SPLICE_DB + B.CONNECTOR_DB


## Tlumienie dolozone przez przejscie sygnalu przez wezel.
static func pass_loss_db(kind: int) -> float:
	return B.SPLIT_LOSS.get(kind, 0.0)


## Tlumienie miedzy wejsciem wezla a jego wyjsciem do domu albo do nastepnego urzadzenia.
func _out_loss(n: Dictionary, to_client: bool) -> float:
	if n.kind in [B.Kind.HUB, B.Kind.POP]:
		return 0.0
	return _loss_at(n) + float((B.SPLIT_LOSS if to_client else B.CHAIN_LOSS).get(int(n.kind), 0.0))


## Tlumienie na wejsciu wezla. Gdy sygnal jeszcze (albo chwilowo) nie dochodzi, liczy je z ulozonych kabli.
func _loss_at(n: Dictionary, depth := 0) -> float:
	if n.feed != 0 or n.kind == B.Kind.HUB:
		return n.loss
	if depth > 40:
		return 99.0
	if not pops_for(n.id).is_empty():
		return B.CONNECTOR_DB
	for eid in adjacency[n.id]:
		var e: Dictionary = edges[eid]
		if e.b == n.id and not e.standby and e.replaces == 0:
			var up: Dictionary = nodes[e.a]
			var base := 0.0 if up.kind in [B.Kind.HUB, B.Kind.POP] else _loss_at(up, depth + 1) + float(B.CHAIN_LOSS.get(int(up.kind), 0.0))
			return base + edge_loss_db(e.length)
	return 0.0


## Stacje POP wzmacniajace te mufe: stojace blisko albo polaczone z nia kablem.
func pops_for(id: int) -> Array:
	var out: Array = []
	var n: Dictionary = nodes[id]
	if not B.SPLIT_PORTS.has(int(n.kind)):
		return out
	for p in nodes.values():
		if p.kind == B.Kind.POP and not p.down and p.pos.distance_to(n.pos) <= B.POP_RANGE_M:
			out.append(p.id)
	for eid in adjacency[id]:
		var o := other_end(edges[eid], id)
		if nodes[o].kind == B.Kind.POP and not nodes[o].down and is_passable(edges[eid]) and not o in out:
			out.append(o)
	return out


## Mufy, ktore wzmacnia ta stacja POP.
func boosted_by(pop: int, among := nodes.values()) -> Array:
	var out: Array = []
	var p: Dictionary = nodes[pop]
	if p.down:
		return out
	for n in among:
		if (n.kind == B.Kind.SPLIT8 or n.kind == B.Kind.SPLIT16) and n.pos.distance_to(p.pos) <= B.POP_RANGE_M:
			out.append(n.id)
	for eid in adjacency[pop]:
		var o := other_end(edges[eid], pop)
		if B.SPLIT_PORTS.has(int(nodes[o].kind)) and is_passable(edges[eid]) and not o in out:
			out.append(o)
	return out


## Zapas mocy w typowym domu (60 m kabla) podlaczonym do tej mufy.
func house_margin(id: int) -> float:
	return predict_margin(id, 60.0)


## Zapas dla domow, gdy wezel dst dostanie kabel z wezla source.
func margin_after(source: int, length_m: float, dst: int) -> float:
	var d: Dictionary = nodes[dst]
	if d.kind == B.Kind.CLIENT:
		return predict_margin(source, length_m)
	var input := budget_db() - _out_loss(nodes[source], false) - edge_loss_db(length_m)
	if input < 0.0 or d.kind == B.Kind.POP:
		return input
	if not pops_for(dst).is_empty():
		input = budget_db() - B.CONNECTOR_DB
	return input - pass_loss_db(d.kind) - edge_loss_db(60.0)


## Droga sygnalu od centrali do wezla (razem z nim).
func path_from_hub(id: int) -> Array:
	var out := [id]
	while nodes[id].feed != 0 and out.size() < 60:
		id = other_end(edges[nodes[id].feed], id)
		out.push_front(id)
	return out


## Zapas mocy na koncu nowej linii poprowadzonej z wezla source.
func predict_margin(source: int, length_m: float) -> float:
	var n: Dictionary = nodes[source]
	return budget_db() - _out_loss(n, true) - edge_loss_db(length_m)


func is_passable(e: Dictionary) -> bool:
	return e.state == EdgeState.OK and not e.parked and (not e.standby or e.activated)


func _reset_signal(n: Dictionary) -> void:
	n["online"] = false
	n["loss"] = 0.0
	n["margin"] = 0.0
	n["feed"] = 0
	n["load"] = 0.0
	n["rerouted"] = false
	n["clients"] = 0


## Propagacja sygnalu od central (Dijkstra po tlumieniu), potem sumowanie ruchu od lisci w gore.
func recompute() -> void:
	for n in nodes.values():
		_reset_signal(n)
	_order.clear()
	var heap: Array = []
	for n in nodes.values():
		if n.kind == B.Kind.HUB:
			_heap_push(heap, [0.0, n.id, 0, false])
	version += 1
	var boosted := {}
	boosting = {}
	var mufas: Array = nodes.values().filter(func(n: Dictionary) -> bool: return n.kind == B.Kind.SPLIT8 or n.kind == B.Kind.SPLIT16)
	for n in nodes.values():
		if n.kind == B.Kind.POP:
			for id in boosted_by(n.id, mufas):
				boosted[id] = true
				boosting[n.id] = true
	var done := {}
	while not heap.is_empty():
		var item: Array = _heap_pop(heap)
		var id: int = item[1]
		if done.has(id):
			continue
		done[id] = true
		var n: Dictionary = nodes[id]
		n.loss = item[0]
		n.feed = item[2]
		n.rerouted = item[3]
		n.margin = budget_db() - n.loss
		n.online = n.margin >= 0.0 and not n.down
		_order.append(id)
		if not n.online or n.kind == B.Kind.CLIENT:
			continue
		if boosted.has(id):
			n.loss = minf(n.loss, B.CONNECTOR_DB)
			n.margin = budget_db() - n.loss
		for eid in adjacency[id]:
			var e: Dictionary = edges[eid]
			var o := other_end(e, id)
			if done.has(o) or not is_passable(e):
				continue
			var home: bool = nodes[o].kind == B.Kind.CLIENT
			# Prawie wszystkie wezly to domy z jednym kablem. Maja tylko jedna droge, wiec omijaja kolejke.
			if home and adjacency[o].size() == 1:
				done[o] = true
				_light_leaf(n, nodes[o], e)
				_order.append(o)
				continue
			_heap_push(heap, [_out_loss(n, home) + edge_loss_db(e.length) + e.splice_db, o, eid, n.rerouted or e.activated])
	for e in edges.values():
		e.load = 0.0
	for i in range(_order.size() - 1, -1, -1):
		var n: Dictionary = nodes[_order[i]]
		if not n.online:
			continue
		if n.kind == B.Kind.CLIENT:
			n.load = float(demand.get(n.id, 0.0)) / 1000.0 * usage * float(boost.get(n.id, 1.0))
			n.clients = n.weight
		if n.feed != 0:
			var e: Dictionary = edges[n.feed]
			var up: Dictionary = nodes[other_end(e, n.id)]
			e.load = n.load
			e.flow = 1 if e.a == up.id else -1
			up.load += n.load
			up.clients += n.clients
	for e in edges.values():
		e.signal = _edge_signal(e)
	topology_changed.emit()


func _light_leaf(from: Dictionary, n: Dictionary, e: Dictionary) -> void:
	n.loss = _out_loss(from, true) + edge_loss_db(e.length) + e.splice_db
	n.feed = e.id
	n.rerouted = from.rerouted or e.activated
	n.margin = budget_db() - n.loss
	n.online = n.margin >= 0.0 and not n.down


## Gotowe przylacze nowego domu. Reszta sieci sie nie zmienia, wiec wystarczy dolozyc ten jeden wezel.
func attach_home(id: int) -> bool:
	var n: Dictionary = nodes[id]
	if n.kind != B.Kind.CLIENT or n.feed != 0 or adjacency[id].size() != 1:
		return false
	var e: Dictionary = edges[adjacency[id][0]]
	var from: Dictionary = nodes[other_end(e, id)]
	if not is_passable(e) or not from.online:
		return false
	_light_leaf(from, n, e)
	_order.append(id)
	e.flow = 1 if e.a == from.id else -1
	update_home(id)
	e.signal = _edge_signal(e)
	changed()
	return true


## Zmiana ruchu jednego klienta (pakiet, telewizja, nowe mieszkanie): dolicza roznice w gore, az do centrali.
func update_home(id: int) -> void:
	var n: Dictionary = nodes[id]
	if not n.online:
		return
	var more: float = float(demand.get(id, 0.0)) / 1000.0 * usage * float(boost.get(id, 1.0)) - n.load
	var heads: int = n.weight - n.clients
	for i in 100:
		n.load += more
		n.clients += heads
		if n.feed == 0:
			return
		var e: Dictionary = edges[n.feed]
		e.load += more
		n = nodes[other_end(e, n.id)]


## Uklad sie zmienil, ale sygnal w gotowej sieci nie (np. dopiero zaczyna sie budowa kabla).
func changed() -> void:
	version += 1
	topology_changed.emit()


func _edge_signal(e: Dictionary) -> String:
	if e.state == EdgeState.BUILDING:
		return "building"
	if e.state == EdgeState.CUT:
		return "cut"
	if e.parked or (e.standby and not e.activated):
		return "standby"
	for id in [e.a, e.b]:
		var n: Dictionary = nodes[id]
		if n.feed == e.id:
			if not n.online:
				return "bad"
			if n.rerouted:
				return "reroute"
			return "weak" if n.margin < B.WEAK_MARGIN_DB else "ok"
	return "dark"


## Wezly zasilane przez podany wezel (razem z nim).
func subtree(root: int) -> Dictionary:
	var children := {}
	for id in _order:
		var n: Dictionary = nodes[id]
		if n.feed != 0:
			var up := other_end(edges[n.feed], id)
			if not children.has(up):
				children[up] = []
			children[up].append(id)
	var out := {root: true}
	var stack := [root]
	while not stack.is_empty():
		for c in children.get(stack.pop_back(), []):
			out[c] = true
			stack.append(c)
	return out


## Centrala, z ktorej wezel bierze sygnal, albo 0.
func root_of(id: int) -> int:
	for i in nodes.size():
		if not nodes.has(id):
			return 0
		var n: Dictionary = nodes[id]
		if n.kind == B.Kind.HUB:
			return id
		if n.feed == 0:
			return 0
		id = other_end(edges[n.feed], id)
	return 0


func online_clients() -> int:
	var c := 0
	for n in nodes.values():
		if n.kind == B.Kind.CLIENT and n.online:
			c += n.weight
	return c


func total_length_km() -> float:
	var s := 0.0
	for e in edges.values():
		if e.state != EdgeState.BUILDING:
			s += e.length
	return s / 1000.0


# --- przekierowania ---

## Najlepsza linia rezerwowa po przecieciu: ta, ktora przywraca najwiecej klientow.
func best_backup_for_outage() -> Dictionary:
	var before := online_clients()
	var best := {"edge": 0, "gain": 0}
	var tried := false
	for e in edges.values():
		if not e.standby or e.activated or e.state != EdgeState.OK:
			continue
		if nodes[e.a].online == nodes[e.b].online:
			continue
		e.activated = true
		tried = true
		_silent_recompute()
		var gain := online_clients() - before
		e.activated = false
		if gain > best.gain:
			best = {"edge": e.id, "gain": gain}
	if tried:
		_silent_recompute()
	return best


## Najlepsze odciazenie przeciazonego wezla: przelacza galaz na inna droge zasilania.
func best_backup_for_overload(node_id: int) -> Dictionary:
	var best := {"edge": 0, "park": 0, "gain": 0.0}
	if not nodes.has(node_id):
		return best
	var before: float = nodes[node_id].load
	var online := online_clients()
	var below := subtree(node_id)
	for e in edges.values():
		if not e.standby or e.activated or e.state != EdgeState.OK:
			continue
		if below.has(e.a) == below.has(e.b):
			continue
		var inner: int = e.a if below.has(e.a) else e.b
		if inner == node_id:
			continue
		var feed: int = nodes[inner].feed
		if feed == 0:
			continue
		e.activated = true
		edges[feed].parked = true
		_silent_recompute()
		var gain: float = before - nodes[node_id].load
		if online_clients() < online:
			gain = 0.0
		e.activated = false
		edges[feed].parked = false
		_silent_recompute()
		if gain > best.gain:
			best = {"edge": e.id, "park": feed, "gain": gain}
	return best


func _silent_recompute() -> void:
	set_block_signals(true)
	recompute()
	set_block_signals(false)


# --- kopiec ---

static func _heap_push(h: Array, item: Array) -> void:
	h.append(item)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if h[p][0] <= h[i][0]:
			break
		var t = h[p]
		h[p] = h[i]
		h[i] = t
		i = p


static func _heap_pop(h: Array) -> Array:
	var top: Array = h[0]
	var last = h.pop_back()
	if h.is_empty():
		return top
	h[0] = last
	var i := 0
	while true:
		var l := i * 2 + 1
		if l >= h.size():
			break
		if l + 1 < h.size() and h[l + 1][0] < h[l][0]:
			l += 1
		if h[i][0] <= h[l][0]:
			break
		var t = h[l]
		h[l] = h[i]
		h[i] = t
		i = l
	return top


# --- zapis ---

func to_dict() -> Dictionary:
	var ns := []
	for n in nodes.values():
		ns.append([n.id, n.kind, snappedf(n.pos.x, 0.1), snappedf(n.pos.y, 0.1), n.level, n.ref, n.region, n.name,
			n.weight, int(n.block), int(n.down), int(n.big)])
	var es := []
	for e in edges.values():
		var p := []
		for v in e.path:
			p.append(snappedf(v.x, 0.1))
			p.append(snappedf(v.y, 0.1))
		es.append([e.id, e.a, e.b, e.medium, e.state, int(e.standby), int(e.activated), int(e.parked),
			e.poles, e.own_poles, snappedf(e.cut_at, 0.001), p, snappedf(e.splice_db, 0.001), e.replaces, snappedf(e.wear, 0.0001)])
	return {"next": next_id, "nodes": ns, "edges": es}


func from_dict(d: Dictionary) -> void:
	nodes.clear()
	edges.clear()
	adjacency.clear()
	demand.clear()
	for a in d.nodes:
		next_id = int(a[0])
		add_node(int(a[1]), Vector2(a[2], a[3]),
			{"level": int(a[4]), "ref": int(a[5]), "region": int(a[6]), "name": str(a[7]),
			"weight": int(a[8]) if a.size() > 8 else 1, "block": a.size() > 9 and bool(int(a[9])),
			"down": a.size() > 10 and bool(int(a[10])), "big": a.size() > 11 and bool(int(a[11]))})
	for a in d.edges:
		var path := PackedVector2Array()
		for i in range(0, a[11].size(), 2):
			path.append(Vector2(a[11][i], a[11][i + 1]))
		next_id = int(a[0])
		add_edge(int(a[1]), int(a[2]), int(a[3]), path, {
			"state": int(a[4]), "standby": bool(int(a[5])), "activated": bool(int(a[6])), "parked": bool(int(a[7])),
			"poles": int(a[8]), "own_poles": int(a[9]), "cut_at": float(a[10]),
			"splice_db": float(a[12]) if a.size() > 12 else 0.0,
			"replaces": int(a[13]) if a.size() > 13 else 0,
			"wear": float(a[14]) if a.size() > 14 else 0.0,
		})
	next_id = int(d.next)
