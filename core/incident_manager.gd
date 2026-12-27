extends RefCounted
## Zdarzenia losowe: koparka, zerwana linia, przeciazony wezel. Naprawa ekipa albo przekierowanie ruchu.

const B := preload("res://core/balance.gd")
const NetworkGraph := preload("res://core/network_graph.gd")
const Maintenance := preload("res://core/maintenance.gd")

signal incident_started(incident: Dictionary)
signal incident_updated(incident: Dictionary)
signal incident_resolved(incident: Dictionary)

const TITLE := {
	"excavator": "Koparka przecięła kabel", "line_break": "Zerwana linia napowietrzna", "overload": "Przeciążony węzeł",
	"snowstorm": "Śnieżyca zerwała linię", "marten": "Kuna przegryzła kabel",
	"cabinet": "Awaria szafy w bloku", "flood": "Woda podmyła kabel",
}

var graph: RefCounted
var jobs: RefCounted
## Callable(kwota: float, opis: String) -> bool; pobiera pieniadze z budzetu gry.
var spend := Callable()
var active: Dictionary = {}
var next_id := 1
var rng := RandomNumberGenerator.new()
var _overload_time: Dictionary = {}
## Wielka awaria otwiera wiele zgloszen naraz: bez osobnych okien i alarmow.
var quiet := false
var rate_mult := 1.0
var _aging := Maintenance.new()
var _age_factor := 1.0
var _age_t := 0.0


func _init(g: RefCounted, j: RefCounted) -> void:
	graph = g
	jobs = j


## ctx: {age: czas gry, clients: liczba klientow, storm: bool, blizzard: bool, frost: bool}
func tick(dt: float, ctx: Dictionary) -> void:
	_check_real_overload(dt)
	if ctx.get("disaster", false) or ctx.age < B.INCIDENT_GRACE_S or ctx.clients < 6 or active.size() >= B.MAX_ACTIVE_INCIDENTS:
		return
	var rate := minf(B.INCIDENT_BASE_RATE + B.INCIDENT_RATE_PER_KM * graph.total_length_km(), B.INCIDENT_MAX_RATE)
	if ctx.storm or ctx.blizzard:
		rate *= 2.2
	_age_t -= dt
	if _age_t <= 0.0:
		_age_t = 5.0
		_age_factor = _aging.summary(graph).factor
	rate *= _age_factor * rate_mult
	if rng.randf() < 1.0 - exp(-rate * dt):
		spawn_random(ctx)


func spawn_random(ctx: Dictionary) -> Dictionary:
	var options: Array = []
	var total := 0.0
	for e in graph.edges.values():
		if e.state != NetworkGraph.EdgeState.OK or e.length < 15.0:
			continue
		var w: float = e.length
		if graph.nodes[e.b].kind == B.Kind.CLIENT:
			w *= 0.12
		else:
			w *= Maintenance.risk(e)
		var type := "excavator"
		if e.medium == B.Medium.AERIAL:
			type = "snowstorm" if ctx.blizzard else "line_break"
			w *= B.STORM_LINE_FACTOR if ctx.storm or ctx.blizzard else 0.7
		elif ctx.frost:
			w *= 0.3
		total += w
		options.append([total, type, e.id])
	for n in graph.nodes.values():
		if n.block and n.online and n.weight > 0:
			total += 22.0
			options.append([total, "cabinet", n.id])
		if B.SPLIT_PORTS.has(int(n.kind)):
			var cables: Array = graph.adjacency[n.id].filter(func(eid: int) -> bool:
				return graph.edges[eid].state == NetworkGraph.EdgeState.OK)
			if not cables.is_empty():
				total += B.MARTEN_WEIGHT
				options.append([total, "marten", cables[rng.randi() % cables.size()]])
		if n.kind in [B.Kind.HUB, B.Kind.POP] and n.load > graph.capacity_gbps(n) * 0.55 and not _node_has_incident(n.id):
			total += 260.0
			options.append([total, "overload", n.id])
	if options.is_empty():
		return {}
	var r := rng.randf() * total
	for o in options:
		if r <= o[0]:
			match o[1]:
				"overload":
					return start_overload(o[2], 1.9)
				"cabinet":
					return start_cabinet(o[2])
			return start_cut(o[2], o[1])
	return {}


func start_cut(edge_id: int, type: String) -> Dictionary:
	var e: Dictionary = graph.edges[edge_id]
	var before: int = graph.online_clients()
	e.state = NetworkGraph.EdgeState.CUT
	e.cut_at = rng.randf_range(0.25, 0.75)
	if type == "marten":
		# Kuna buszuje przy szafce splittera, czyli na koncu kabla.
		e.cut_at = 0.1 if B.SPLIT_PORTS.has(int(graph.nodes[e.a].kind)) else 0.9
	graph.recompute()
	return _open({
		"type": type, "edge": edge_id, "node": 0, "surge": 1.0,
		"pos": jobs.point_at(e.path, e.cut_at), "clients": before - graph.online_clients(),
		"loss_db": snappedf(B.OPTICAL_BUDGET_DB + rng.randf_range(3.0, 9.0), 0.1),
	})


## Szafa serwerowa w piwnicy przestaje dzialac i odcina caly blok.
func start_cabinet(node_id: int) -> Dictionary:
	var n: Dictionary = graph.nodes[node_id]
	n.down = true
	graph.recompute()
	return _open({
		"type": "cabinet", "edge": 0, "node": node_id, "surge": 1.0, "pos": n.pos, "clients": n.weight, "loss_db": 0.0,
	})


func start_overload(node_id: int, surge: float) -> Dictionary:
	var n: Dictionary = graph.nodes[node_id]
	return _open({
		"type": "overload", "edge": 0, "node": node_id, "surge": surge, "pos": n.pos,
		"clients": n.clients, "loss_db": 0.0,
	})


func _open(data: Dictionary) -> Dictionary:
	var inc := {"id": next_id, "age": 0.0, "dispatched": false, "rerouted": [], "parked": []}
	inc.merge(data)
	next_id += 1
	active[inc.id] = inc
	incident_started.emit(inc)
	return inc


func _node_has_incident(node_id: int) -> bool:
	for i in active.values():
		if i.node == node_id:
			return true
	return false


func _check_real_overload(dt: float) -> void:
	for i in active.values():
		i.age += dt
		if i.type == "overload" and not is_overloaded(i.node):
			resolve(i.id)
	for n in graph.nodes.values():
		if not n.kind in [B.Kind.HUB, B.Kind.POP]:
			continue
		if n.load > graph.capacity_gbps(n) and not _node_has_incident(n.id):
			_overload_time[n.id] = float(_overload_time.get(n.id, 0.0)) + dt
			if _overload_time[n.id] > 12.0:
				_overload_time.erase(n.id)
				start_overload(n.id, 1.0)
		elif float(_overload_time.get(n.id, 0.0)) > 0.0:
			_overload_time.erase(n.id)


func surge_of(node_id: int) -> float:
	for i in active.values():
		if i.node == node_id:
			return i.surge
	return 1.0


func is_overloaded(node_id: int) -> bool:
	if not graph.nodes.has(node_id):
		return false
	var n: Dictionary = graph.nodes[node_id]
	return n.load * surge_of(node_id) > graph.capacity_gbps(n)


func repair_cost(inc: Dictionary) -> int:
	return B.REPAIR_COST[inc.type]


func repair_time(inc: Dictionary) -> float:
	return {"excavator": 42.0, "line_break": 26.0, "snowstorm": 34.0, "marten": 16.0, "cabinet": 24.0, "overload": 18.0, "flood": 34.0}[inc.type]


func dispatch(id: int) -> bool:
	if not active.has(id) or active[id].dispatched:
		return false
	var inc: Dictionary = active[id]
	if not spend.call(float(repair_cost(inc)), "Naprawa: " + TITLE[inc.type]):
		return false
	inc.dispatched = true
	jobs.add_job("service", "incident", id, inc.pos, repair_time(inc))
	incident_updated.emit(inc)
	return true


func reroute_option(id: int) -> Dictionary:
	if not active.has(id):
		return {"edge": 0, "gain": 0}
	var inc: Dictionary = active[id]
	if inc.type == "cabinet":
		return {"edge": 0, "gain": 0}
	if inc.type == "overload":
		return graph.best_backup_for_overload(inc.node)
	if not inc.rerouted.is_empty():
		return {"edge": 0, "gain": 0}
	return graph.best_backup_for_outage()


func reroute(id: int) -> bool:
	var opt := reroute_option(id)
	if opt.edge == 0 or not spend.call(float(B.REROUTE_COST), "Przekierowanie ruchu"):
		return false
	var inc: Dictionary = active[id]
	graph.edges[opt.edge].activated = true
	inc.rerouted.append(opt.edge)
	if opt.get("park", 0) != 0:
		graph.edges[opt.park].parked = true
		inc.parked.append(opt.park)
	graph.recompute()
	incident_updated.emit(inc)
	return true


func on_repaired(id: int) -> void:
	if not active.has(id):
		return
	var inc: Dictionary = active[id]
	inc.surge = minf(inc.surge, 1.0)
	resolve(id)


func resolve(id: int) -> void:
	if not active.has(id):
		return
	var inc: Dictionary = active[id]
	active.erase(id)
	jobs.cancel("incident", id)
	if graph.edges.has(inc.edge):
		graph.edges[inc.edge].state = NetworkGraph.EdgeState.OK
		graph.edges[inc.edge].wear *= B.WEAR_REPAIRED
	if inc.type == "cabinet" and graph.nodes.has(inc.node):
		graph.nodes[inc.node].down = false
	# Po naprawie przeciecia ruch wraca na trase podstawowa. Odciazenie wezla zostaje na stale.
	if inc.type != "overload":
		for eid in inc.rerouted:
			if graph.edges.has(eid):
				graph.edges[eid].activated = false
	else:
		for i in inc.rerouted.size():
			_swap_roles(inc.rerouted[i], inc.parked[i])
	graph.recompute()
	incident_resolved.emit(inc)


## Linia rezerwowa staje sie podstawowa, a dawna podstawowa rezerwa.
func _swap_roles(backup: int, primary: int) -> void:
	if not graph.edges.has(backup) or not graph.edges.has(primary):
		return
	graph.edges[backup].standby = false
	graph.edges[backup].activated = false
	graph.edges[primary].standby = true
	graph.edges[primary].parked = false


## Usuwa awarie dotyczace skasowanej krawedzi.
func forget_edge(edge_id: int) -> void:
	for i in active.values():
		if i.edge == edge_id:
			active.erase(i.id)
			jobs.cancel("incident", i.id)
			incident_resolved.emit(i)


func to_dict() -> Dictionary:
	var out := []
	for i in active.values():
		var d: Dictionary = i.duplicate(true)
		d.pos = [i.pos.x, i.pos.y]
		out.append(d)
	return {"next": next_id, "active": out}


func from_dict(d: Dictionary) -> void:
	active.clear()
	next_id = int(d.next)
	for raw in d.active:
		var i: Dictionary = raw.duplicate(true)
		for k in ["id", "edge", "node", "clients"]:
			i[k] = int(i[k])
		i.rerouted = i.rerouted.map(func(v: Variant) -> int: return int(v))
		i.parked = i.parked.map(func(v: Variant) -> int: return int(v))
		i.pos = Vector2(raw.pos[0], raw.pos[1])
		active[i.id] = i
