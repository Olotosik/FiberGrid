extends RefCounted
## Serce gry: tick ekonomii, klienci, zlecenia, pogoda, poziomy i zadania.
## Interfejs i rysowanie tylko czytaja stan i wywoluja metody publiczne.

const B := preload("res://core/balance.gd")
const NetworkGraph := preload("res://core/network_graph.gd")
const JobManager := preload("res://core/job_manager.gd")
const IncidentManager := preload("res://core/incident_manager.gd")
const ConsentService := preload("res://core/consent_service.gd")
const Missions := preload("res://core/missions.gd")

signal message(text: String, tone: String)
signal money_changed(amount: float, reason: String)
signal client_connected(client_id: int)
signal client_lost(client_id: int)
signal requests_changed
signal level_up(level: int)
signal mission_done(mission: Dictionary)
signal region_unlocked(index: int)
signal game_over
signal season_changed(index: int)
signal weather_changed(weather: String)
signal node_added(id: int)
signal edge_added(id: int)
signal edge_removed(id: int)

const STEP := 0.5

var graph := NetworkGraph.new()
var jobs := JobManager.new()
var incidents: IncidentManager
var consents := ConsentService.new()
## Dane swiata: clients (Dictionary id -> dane), clients_near(pos, r), regions (Array).
var world: Object
var rng := RandomNumberGenerator.new()

var mode: int = B.Mode.CALM
var company := "FiberGrid"
var money := 0.0
var xp := 0
var level := 1
var time_s := 0.0
var unlocked: Array = [0]
## id budynku -> {node, plan, sat, units, kind, free_until, name}
var subscribers: Dictionary = {}
## id budynku -> {plan, expires, free}
var requests: Dictionary = {}
## id budynku -> {plan, free}: przylacza w budowie
var pending: Dictionary = {}
var dispatcher := false
var campaign_until := 0.0
var mission_index := 0
var weather := "clear"
var weather_until := 150.0
var debt_s := 0.0
var grant_at := 0.0
var over := false
var stats := {"repairs": 0, "lost": 0, "earned": 0.0, "spent": 0.0, "outages": 0}

var satisfaction := 75.0
var income_month := 0.0
var upkeep_month := 0.0
var client_units := 0
var _acc := 0.0
var _request_t := 3.0
var _slice := 0
var _dirty := true
var _season := 0


func _init() -> void:
	incidents = IncidentManager.new(graph, jobs)
	incidents.spend = spend
	incidents.incident_started.connect(_on_incident_started)
	jobs.job_finished.connect(_on_job_finished)
	graph.topology_changed.connect(func() -> void: _dirty = true)


func start_new(game_mode: int, company_name: String) -> void:
	mode = game_mode
	company = company_name if company_name.strip_edges() != "" else "Moja Sieć"
	money = B.START_MONEY[mode]
	for t in ["aerial", "ground", "service"]:
		jobs.hire(t)


# --- petla czasu ---

func tick(delta: float) -> void:
	if over:
		return
	_acc += delta
	while _acc >= STEP:
		_acc -= STEP
		_step(STEP)


func _step(dt: float) -> void:
	time_s += dt
	jobs.tick(dt)
	_tick_weather()
	incidents.tick(dt, {
		"age": time_s, "clients": subscribers.size(), "storm": weather == "storm",
		"blizzard": weather == "blizzard", "frost": season() == 3,
	})
	if dispatcher:
		_auto_dispatch()
	_tick_requests(dt)
	_tick_satisfaction(dt)
	if _dirty:
		refresh_economy()
	var net := (income_month - upkeep_month) * dt / B.MONTH_S
	money += net
	stats.earned += maxf(0.0, income_month * dt / B.MONTH_S)
	_tick_bankruptcy(dt)
	_tick_missions()


## Czas, ktory uplynal od ostatniego kroku. Widok uzywa go do plynnego ruchu miedzy krokami.
func step_offset() -> float:
	return _acc


func season() -> int:
	return int(time_s / B.MONTH_S / B.SEASON_MONTHS) % 4


func month() -> int:
	return int(time_s / B.MONTH_S) + 1


func _tick_weather() -> void:
	if season() != _season:
		_season = season()
		season_changed.emit(_season)
	if time_s < weather_until:
		return
	var roll := rng.randf()
	var next := "clear"
	if weather == "clear":
		if roll < 0.16:
			next = "blizzard" if season() == 3 else "storm"
		elif roll < 0.5:
			next = "snow" if season() == 3 else "rain"
	weather_until = time_s + rng.randf_range(80.0, 170.0)
	if next != weather:
		weather = next
		weather_changed.emit(weather)
		if weather == "storm":
			message.emit("Nadchodzi wichura. Linie napowietrzne są zagrożone.", "warn")
		elif weather == "blizzard":
			message.emit("Nadciąga śnieżyca. Mokry śnieg może zerwać linie na słupach.", "warn")


func _auto_dispatch() -> void:
	for i in incidents.active.values():
		if not i.dispatched and i.age > 2.0 and money >= incidents.repair_cost(i) and jobs.idle_count("service") > 0:
			incidents.dispatch(i.id)


func _tick_bankruptcy(dt: float) -> void:
	if mode != B.Mode.HARD:
		if money < B.GRANT_BELOW and income_month - upkeep_month < 600.0 and time_s >= grant_at \
				and count_nodes([B.Kind.HUB]) > 0:
			grant_at = time_s + B.GRANT_COOLDOWN_S
			earn(maxf(B.GRANT, B.GRANT - money), "Dotacja z gminy")
			message.emit("Gmina dopłaca do rozwoju internetu: +%s." % B.money_text(B.GRANT), "good")
		return
	if money < B.BANKRUPT_LIMIT:
		if debt_s == 0.0:
			message.emit("Bank grozi zamknięciem firmy. Masz 3 miesiące na wyjście z długu.", "bad")
		debt_s += dt
		if debt_s >= B.BANKRUPT_MONTHS * B.MONTH_S:
			over = true
			game_over.emit()
	else:
		debt_s = 0.0


func _tick_missions() -> void:
	if mission_index >= Missions.LIST.size():
		return
	var m: Dictionary = Missions.LIST[mission_index]
	if Missions.progress(m.kind, self) >= m.goal:
		mission_index += 1
		earn(m.reward, "Nagroda za zadanie")
		add_xp(25)
		mission_done.emit(m)


func mission() -> Dictionary:
	if mission_index >= Missions.LIST.size():
		return {}
	var m: Dictionary = Missions.LIST[mission_index].duplicate()
	m["now"] = mini(Missions.progress(m.kind, self), m.goal)
	return m


# --- pieniadze i poziomy ---

func spend(amount: float, reason: String) -> bool:
	if money < amount:
		message.emit("Brakuje %s na: %s." % [B.money_text(amount - money), reason.to_lower()], "bad")
		return false
	money -= amount
	stats.spent += amount
	money_changed.emit(-amount, reason)
	return true


func earn(amount: float, reason: String) -> void:
	money += amount
	stats.earned += amount
	money_changed.emit(amount, reason)


func add_xp(v: int) -> void:
	xp += v
	while xp >= B.xp_for_level(level):
		xp -= B.xp_for_level(level)
		level += 1
		level_up.emit(level)


func refresh_economy() -> void:
	_dirty = false
	var inc := 0.0
	var units := 0
	for s in subscribers.values():
		units += s.units
		if graph.nodes[s.node].online and time_s >= s.free_until:
			inc += price_of(s)
	income_month = inc
	client_units = units
	var up: float = jobs.crews.size() * B.CREW_WAGE_MONTH
	for n in graph.nodes.values():
		up += B.NODE_UPKEEP.get(n.kind, 0.0) * n.level
	for e in graph.edges.values():
		up += e.poles * B.POLE_RENT_MONTH
	upkeep_month = up


func price_of(s: Dictionary) -> float:
	return B.PLANS[s.plan].price * s.units * B.BUSINESS_FACTOR.get(s.kind, 1.0)


# --- klienci ---

func _tick_requests(dt: float) -> void:
	for id in requests.keys():
		if time_s > requests[id].expires:
			requests.erase(id)
			requests_changed.emit()
	_request_t -= dt * (2.2 if time_s < campaign_until else 1.0) * clampf(satisfaction / 75.0, 0.3, 1.3)
	if _request_t > 0.0:
		return
	_request_t = B.REQUEST_EVERY_S * rng.randf_range(0.6, 1.4) / (1.0 + level * 0.08 + client_units / 120.0)
	if requests.size() < max_requests():
		spawn_request()


func max_requests() -> int:
	return mini(B.MAX_REQUESTS + level + client_units / B.REQUESTS_PER_CLIENTS, B.REQUESTS_CAP)


func spawn_request() -> int:
	var sources: Array = []
	for n in graph.nodes.values():
		if n.kind != B.Kind.CLIENT and n.online:
			sources.append(n)
	if sources.is_empty() or world == null:
		return 0
	for attempt in 4:
		var src: Dictionary = sources[rng.randi() % sources.size()]
		var near: Array = world.clients_near(src.pos, B.REQUEST_RANGE_M * (0.45 if attempt < 2 else 1.0))
		var free := near.filter(func(id: int) -> bool:
			return not subscribers.has(id) and not requests.has(id) and not pending.has(id) \
				and world.clients[id].region in unlocked)
		if free.is_empty():
			continue
		var id: int = free[rng.randi() % free.size()]
		add_request(id, _random_plan(), false)
		return id
	return 0


func add_request(id: int, plan: int, free: bool) -> void:
	requests[id] = {"plan": plan, "expires": time_s + B.REQUEST_LIFETIME_S, "free": free}
	requests_changed.emit()


func _random_plan() -> int:
	var top := 0
	for i in B.PLANS.size():
		if level >= B.PLANS[i].level:
			top = i
	return maxi(rng.randi_range(0, top), rng.randi_range(0, top))


func _tick_satisfaction(dt: float) -> void:
	const PARTS := 4
	_slice = (_slice + 1) % PARTS
	var over_nodes := {}
	for i in incidents.active.values():
		if i.type == "overload" and incidents.is_overloaded(i.node):
			over_nodes.merge(graph.subtree(i.node))
	var sum := 0.0
	var idx := 0
	for id in subscribers.keys():
		var s: Dictionary = subscribers[id]
		idx += 1
		if idx % PARTS == _slice:
			var n: Dictionary = graph.nodes[s.node]
			var d := dt * PARTS
			if not n.online:
				s.sat -= 0.45 * d
			elif over_nodes.has(s.node):
				s.sat -= 0.22 * d
			elif n.margin < B.WEAK_MARGIN_DB:
				s.sat = move_toward(s.sat, 60.0, 0.12 * d)
			else:
				s.sat = move_toward(s.sat, 98.0, 0.14 * d)
			s.sat = maxf(s.sat, 0.0)
			if s.sat < B.CHURN_BELOW and rng.randf() < 0.012 * d:
				lose_client(id)
				continue
			if s.free_until > 0.0 and time_s >= s.free_until:
				s.free_until = 0.0
				_dirty = true
		sum += s.sat
	satisfaction = sum / subscribers.size() if not subscribers.is_empty() else 75.0


func lose_client(id: int) -> void:
	var s: Dictionary = subscribers[id]
	subscribers.erase(id)
	for eid in graph.adjacency[s.node].duplicate():
		incidents.forget_edge(eid)
		graph.remove_edge(eid)
		edge_removed.emit(eid)
	graph.remove_node(s.node)
	graph.recompute()
	stats.lost += 1
	client_lost.emit(id)
	message.emit("Klient zrezygnował z powodu słabej usługi.", "bad")


func plan_demand_mbps(plan: int, units: int) -> float:
	return B.PLANS[plan].down * B.PEAK_USAGE * units


# --- budowa ---

func count_nodes(kinds: Array) -> int:
	var c := 0
	for n in graph.nodes.values():
		if n.kind in kinds:
			c += 1
	return c


func node_cost(kind: int) -> int:
	var base: int = B.NODE_COST[kind]
	return base * (1 + count_nodes([B.Kind.HUB])) if kind == B.Kind.HUB else base


func place_node(kind: int, pos: Vector2, region: int) -> int:
	if not region in unlocked:
		message.emit("Ten obszar nie jest jeszcze odblokowany.", "bad")
		return 0
	if level < B.NODE_LEVEL[kind]:
		message.emit("%s odblokujesz na poziomie %d." % [B.KIND_NAME[kind], B.NODE_LEVEL[kind]], "bad")
		return 0
	if not spend(node_cost(kind), B.KIND_NAME[kind]):
		return 0
	var first_hub: bool = kind == B.Kind.HUB and count_nodes([B.Kind.HUB]) == 0
	var id := graph.add_node(kind, pos, {
		"region": region, "name": "%s-%02d" % [["HUB", "POP", "S8", "S16"][kind], count_nodes([kind]) + 1],
	})
	if first_hub:
		jobs.base_pos = pos
		for c in jobs.crews:
			c.pos = pos
	graph.recompute()
	add_xp(5)
	node_added.emit(id)
	return id


## Usuwa urzadzenie bez kabli i oddaje polowe ceny.
func remove_unused_node(id: int) -> bool:
	var n: Dictionary = graph.nodes[id]
	if not graph.adjacency[id].is_empty() or n.kind == B.Kind.HUB:
		return false
	graph.remove_node(id)
	graph.recompute()
	earn(B.NODE_COST[n.kind] / 2.0, "Zwrot za sprzęt")
	return true


## Koszt trasy przygotowanej przez planer: {length, medium, poles, own_poles, drop}.
static func route_cost(route: Dictionary) -> int:
	var table: Dictionary = B.DROP_COST_M if route.drop else B.CABLE_COST_M
	var c: float = route.length * table[route.medium]
	if route.medium == B.Medium.AERIAL:
		c += route.own_poles * B.OWN_POLE_COST
	return int(ceilf(c / 10.0) * 10.0)


static func build_time(route: Dictionary) -> float:
	var speed := 11.0 if route.medium == B.Medium.AERIAL else 5.0
	return clampf(route.length / speed, 4.0, 115.0)


func build_edge(x: int, y: int, route: Dictionary) -> int:
	if route.medium == B.Medium.BURIED and level < B.BURIED_LEVEL:
		message.emit("Przekopy odblokujesz na poziomie %d." % B.BURIED_LEVEL, "bad")
		return 0
	var plan := graph.link_plan(x, y)
	if not plan.ok:
		message.emit(plan.reason, "bad")
		return 0
	if not consents.missing(route.parcels, route.medium).is_empty():
		message.emit("Najpierw potrzebna jest zgoda właścicieli działek.", "bad")
		return 0
	if not spend(route_cost(route), "Linia " + B.MEDIUM_NAME[route.medium]):
		return 0
	var path: PackedVector2Array = route.path
	if path[0].distance_squared_to(graph.nodes[plan.a].pos) > path[path.size() - 1].distance_squared_to(graph.nodes[plan.a].pos):
		path = path.duplicate()
		path.reverse()
	var id := graph.add_edge(plan.a, plan.b, route.medium, path, {
		"standby": plan.standby, "poles": route.poles, "own_poles": route.own_poles,
	})
	jobs.add_job("aerial" if route.medium == B.Medium.AERIAL else "ground", "edge", id, path[0], build_time(route), path, not route.drop)
	graph.recompute()
	edge_added.emit(id)
	return id


func connect_client(client_id: int, splitter: int, route: Dictionary) -> int:
	if not requests.has(client_id):
		message.emit("To zgłoszenie już wygasło.", "bad")
		return 0
	var c: Dictionary = world.clients[client_id]
	var node := graph.add_node(B.Kind.CLIENT, c.pos, {"ref": client_id, "region": c.region})
	var edge := build_edge(splitter, node, route)
	if edge == 0:
		graph.remove_node(node)
		graph.recompute()
		return 0
	pending[client_id] = requests[client_id]
	requests.erase(client_id)
	requests_changed.emit()
	node_added.emit(node)
	return edge


func _on_job_finished(job: Dictionary) -> void:
	if job.kind == "incident":
		if incidents.active.has(job.ref):
			stats.repairs += 1
			add_xp(15)
			incidents.on_repaired(job.ref)
		return
	if not graph.edges.has(job.ref):
		return
	var e: Dictionary = graph.edges[job.ref]
	e.state = NetworkGraph.EdgeState.OK
	var n: Dictionary = graph.nodes[e.b]
	if n.kind == B.Kind.CLIENT and pending.has(n.ref):
		_activate_client(n)
	else:
		add_xp(4)
		if e.standby:
			message.emit("Linia zapasowa gotowa. Użyjesz jej przy awarii.", "good")
	graph.recompute()


func _activate_client(n: Dictionary) -> void:
	var c: Dictionary = world.clients[n.ref]
	var p: Dictionary = pending[n.ref]
	pending.erase(n.ref)
	var units: int = maxi(1, int(roundf(c.units * 0.6))) if c.kind == 1 else 1
	subscribers[n.ref] = {
		"node": n.id, "plan": int(p.plan), "sat": 78.0, "units": units, "kind": c.kind,
		"free_until": time_s + B.FREE_MONTHS * B.MONTH_S if p.free else 0.0,
	}
	graph.demand[n.id] = plan_demand_mbps(p.plan, units)
	earn(B.ACTIVATION_FEE * units, "Aktywacja")
	add_xp(mini(10 * units, 60))
	client_connected.emit(n.ref)


# --- zgody ---

func ask_consent(parcel: String, medium: int) -> bool:
	return consents.ask(parcel, medium, satisfaction, time_s)


func pay_compensation(parcel: String, medium: int) -> bool:
	if not spend(ConsentService.compensation(parcel, medium), "Odszkodowanie za działkę " + parcel.get_slice(".", 2)):
		return false
	consents.grant(parcel, medium)
	return true


## Wlasciciel zgadza sie w zamian za darmowy internet. Wymaga budynku na jego dzialce.
func offer_free_internet(parcel: String, medium: int) -> bool:
	var id: int = world.client_on_parcel(parcel)
	if id == 0:
		return false
	if subscribers.has(id):
		subscribers[id].free_until = maxf(subscribers[id].free_until, time_s) + B.FREE_MONTHS * B.MONTH_S
		_dirty = true
	elif pending.has(id):
		pending[id].free = true
	elif requests.has(id):
		requests[id].free = true
	else:
		add_request(id, 0, true)
		requests[id].expires = time_s + B.REQUEST_LIFETIME_S * 4.0
	consents.grant(parcel, medium)
	return true


# --- rozwoj ---

func upgrade_cost(node_id: int) -> int:
	var n: Dictionary = graph.nodes[node_id]
	var table: Array = B.HUB_UPGRADE_COST if n.kind == B.Kind.HUB else B.POP_UPGRADE_COST
	if not n.kind in [B.Kind.HUB, B.Kind.POP] or n.level >= table.size():
		return 0
	return table[n.level]


func upgrade_node(node_id: int) -> bool:
	var cost := upgrade_cost(node_id)
	if cost == 0 or not spend(cost, "Rozbudowa " + graph.nodes[node_id].name):
		return false
	graph.nodes[node_id].level += 1
	add_xp(30)
	graph.recompute()
	return true


func hire_cost(type: String) -> int:
	return int(B.CREW_HIRE_COST[type] * pow(1.7, jobs.count(type) - 1))


func hire(type: String) -> bool:
	if jobs.count(type) >= B.CREW_MAX or not spend(hire_cost(type), B.CREW_NAME[type]):
		return false
	jobs.hire(type)
	_dirty = true
	return true


func buy_dispatcher() -> bool:
	if dispatcher:
		return false
	if level < B.DISPATCHER_LEVEL:
		message.emit("Dyspozytora odblokujesz na poziomie %d." % B.DISPATCHER_LEVEL, "bad")
		return false
	dispatcher = spend(B.DISPATCHER_COST, "Dyspozytor")
	return dispatcher


func start_campaign() -> bool:
	if time_s < campaign_until:
		message.emit("Kampania już trwa.", "warn")
		return false
	if not spend(B.CAMPAIGN_COST * level, "Kampania reklamowa"):
		return false
	campaign_until = time_s + B.CAMPAIGN_S
	return true


func unlock_region(index: int) -> bool:
	if index in unlocked or not spend(world.regions[index].cost, "Obszar: " + world.regions[index].name):
		return false
	unlocked.append(index)
	add_xp(150)
	region_unlocked.emit(index)
	return true


func _on_incident_started(inc: Dictionary) -> void:
	stats.outages += 1
	message.emit(IncidentManager.TITLE[inc.type], "bad")


# --- zapis ---

func to_dict() -> Dictionary:
	return {
		"mode": mode, "company": company, "money": money, "xp": xp, "level": level, "time": time_s,
		"unlocked": unlocked, "subs": _keys_out(subscribers), "requests": _keys_out(requests),
		"pending": _keys_out(pending), "dispatcher": dispatcher, "campaign": campaign_until,
		"mission": mission_index, "weather": weather, "weather_until": weather_until, "debt": debt_s, "grant": grant_at,
		"over": over, "stats": stats, "graph": graph.to_dict(), "jobs": jobs.to_dict(),
		"incidents": incidents.to_dict(), "consents": consents.records,
	}


func _keys_out(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[str(k)] = d[k]
	return out


func _keys_in(d: Dictionary, ints: Array) -> Dictionary:
	var out := {}
	for k in d:
		var v: Dictionary = d[k].duplicate()
		for f in ints:
			if v.has(f):
				v[f] = int(v[f])
		out[int(k)] = v
	return out


func from_dict(d: Dictionary) -> void:
	mode = int(d.mode)
	company = str(d.company)
	money = float(d.money)
	xp = int(d.xp)
	level = int(d.level)
	time_s = float(d.time)
	unlocked = (d.unlocked as Array).map(func(v: Variant) -> int: return int(v))
	subscribers = _keys_in(d.subs, ["node", "plan", "units", "kind"])
	requests = _keys_in(d.requests, ["plan"])
	pending = _keys_in(d.pending, ["plan"])
	dispatcher = bool(d.dispatcher)
	campaign_until = float(d.campaign)
	mission_index = int(d.mission)
	weather = str(d.weather)
	weather_until = float(d.weather_until)
	debt_s = float(d.debt)
	grant_at = float(d.get("grant", 0.0))
	over = bool(d.over)
	for k in d.stats:
		stats[k] = d.stats[k] if k in ["earned", "spent"] else int(d.stats[k])
	graph.from_dict(d.graph)
	for s in subscribers.values():
		graph.demand[s.node] = plan_demand_mbps(s.plan, s.units)
	incidents.from_dict(d.incidents)
	jobs.from_dict(d.jobs, graph)
	consents.records = {}
	for p in d.consents:
		var r: Dictionary = d.consents[p]
		consents.records[p] = {"s": str(r.s), "m": int(r.m), "until": float(r.until), "tries": int(r.tries)}
	_season = season()
	graph.recompute()
	refresh_economy()
