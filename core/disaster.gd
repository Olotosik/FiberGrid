extends RefCounted
## Wielka awaria: wichura albo powodz zrywa kilka linii w jednej okolicy. Wczesniej jest ostrzezenie.

const B := preload("res://core/balance.gd")

const TITLE := {"wind": "Wielka wichura", "flood": "Powódź"}

signal warned
signal struck
signal ended(result: Dictionary)

## {} albo {kind, phase: "warn" | "hit", pos, region, until, ids: [awarie], total, clients, cost, limit}
var current: Dictionary = {}
var next_at := 0.0
var rng := RandomNumberGenerator.new()


func tick(_dt: float, sim: RefCounted) -> void:
	if current.is_empty():
		if sim.client_units < B.DISASTER_MIN_CLIENTS:
			return
		if next_at == 0.0:
			next_at = sim.time_s + rng.randf_range(B.DISASTER_FIRST_S[0], B.DISASTER_FIRST_S[1])
		elif sim.time_s >= next_at:
			if not warn(sim):
				next_at = sim.time_s + 60.0
		return
	if current.phase == "warn":
		if sim.time_s >= current.until:
			strike(sim)
		return
	current.ids = current.ids.filter(func(id: int) -> bool: return sim.incidents.active.has(id))
	if current.ids.is_empty():
		_finish(sim)


func _main_lines(sim: RefCounted) -> Array:
	return sim.graph.edges.values().filter(func(e: Dictionary) -> bool: return e.state == 1 and e.length >= 15.0 and sim.graph.nodes[e.b].kind != B.Kind.CLIENT)


static func _middle(e: Dictionary) -> Vector2:
	return e.path[e.path.size() / 2] if e.path.size() > 2 else (e.path[0] + e.path[e.path.size() - 1]) * 0.5


## Wybiera okolice i oglasza ostrzezenie. Powodz tylko przy wodzie i nie zima.
func warn(sim: RefCounted) -> bool:
	var lines := _main_lines(sim)
	if lines.size() < 4:
		return false
	var kind := "wind"
	var at := Vector2.INF
	if sim.season() != 3 and sim.world != null and rng.randf() < 0.45:
		for i in 24:
			var p := _middle(lines[rng.randi() % lines.size()])
			if sim.world.water_near(p, B.FLOOD_REACH_M):
				at = p
				kind = "flood"
				break
	if at == Vector2.INF:
		var air := lines.filter(func(e: Dictionary) -> bool: return e.medium == B.Medium.AERIAL)
		if air.size() < 3:
			return false
		at = _middle(air[rng.randi() % air.size()])
	current = {"kind": kind, "phase": "warn", "pos": at, "region": sim.world.region_at(at) if sim.world != null else 0, "until": sim.time_s + B.DISASTER_WARN_S,
		"ids": [], "total": 0, "clients": 0, "cost": 0.0, "limit": 0.0}
	warned.emit()
	return true


## Sciaga wolne ekipy serwisowe na miejsce, zeby po uderzeniu zaczely od razu.
func gather(sim: RefCounted) -> int:
	var c := 0
	for i in sim.jobs.idle_count("service"):
		sim.jobs.add_job("service", "guard", 0, current.pos + Vector2.from_angle(i * 2.0) * 12.0, B.DISASTER_WARN_S * 2.0)
		c += 1
	return c


func strike(sim: RefCounted) -> void:
	sim.jobs.cancel("guard", 0)
	var flood: bool = current.kind == "flood"
	var at: Vector2 = current.pos
	var lines: Array = sim.graph.edges.values().filter(func(e: Dictionary) -> bool:
		return e.state == 1 and e.length >= 15.0 and (flood or e.medium == B.Medium.AERIAL) and _middle(e).distance_to(at) < B.DISASTER_REACH_M)
	lines.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _middle(a).distance_to(at) * (1.0 if sim.graph.nodes[a.b].kind != B.Kind.CLIENT else 1.7) < _middle(b).distance_to(at) * (1.0 if sim.graph.nodes[b.b].kind != B.Kind.CLIENT else 1.7))
	var share: Array = B.DISASTER_LINES[sim.mode]
	var many := clampi(roundi(sim.client_units / 40.0), share[0], share[1])
	var before: int = sim.graph.online_clients()
	sim.incidents.quiet = true
	for e in lines.slice(0, many):
		if sim.graph.edges[e.id].state != 1:
			continue
		var i: Dictionary = sim.incidents.start_cut(e.id, "line_break" if e.medium == B.Medium.AERIAL else "flood")
		current.ids.append(i.id)
		current.cost += sim.incidents.repair_cost(i)
	sim.incidents.quiet = false
	current.phase = "hit"
	current.total = current.ids.size()
	current.clients = before - sim.graph.online_clients()
	current.limit = B.DISASTER_TIME_S + current.total * B.DISASTER_TIME_LINE_S
	current.until = sim.time_s + current.limit
	if current.total == 0:
		current = {}
		next_at = sim.time_s + rng.randf_range(B.DISASTER_EVERY_S[0], B.DISASTER_EVERY_S[1])
		return
	sim.force_weather("rain" if flood else "blizzard" if sim.season() == 3 else "storm", 90.0)
	struck.emit()


## Kto czeka za ta awaria: [etykieta, liczba klientow, waga do sortowania].
func who_waits(inc: Dictionary, sim: RefCounted) -> Array:
	if not sim.graph.edges.has(inc.edge):
		return ["domy", 0, 0.0]
	var big: Array = []
	var firms := 0
	var units := 0
	for id in _behind(inc.edge, sim):
		var s: Dictionary = sim.subscribers[id]
		units += s.units
		if s.has("big"):
			big.append(s.big.name)
		elif s.kind in B.VAT_KINDS:
			firms += 1
	var parts: Array = big.slice(0, 2)
	if firms > 0:
		parts.append("firmy: %d" % firms)
	if units - firms - big.size() > 0:
		parts.append("domy: %d" % (units - firms - big.size()))
	return [", ".join(parts) if not parts.is_empty() else "linia bez klientów", units, units + firms * 3.0 + big.size() * 25.0]


## Klienci, ktorych jedyna droga prowadzi przez te linie (liczone z ukladu kabli, nie z sygnalu).
func _behind(edge: int, sim: RefCounted) -> Array:
	var g: RefCounted = sim.graph
	var out: Array = []
	var stack: Array = [g.edges[edge].b]
	var seen := {g.edges[edge].a: true, g.edges[edge].b: true}
	while not stack.is_empty():
		var n: int = stack.pop_back()
		var node: Dictionary = g.nodes[n]
		if node.kind == B.Kind.CLIENT and sim.subscribers.has(node.ref):
			out.append(node.ref)
		for eid in g.adjacency[n]:
			var e: Dictionary = g.edges[eid]
			if e.a == n and not e.standby and not seen.has(e.b):
				seen[e.b] = true
				stack.append(e.b)
	return out


func _finish(sim: RefCounted) -> void:
	var fast: bool = sim.time_s <= current.until
	var r := {"kind": current.kind, "total": current.total, "fast": fast, "bonus": 0.0, "help": 0.0}
	if fast:
		r.bonus = snappedf(B.DISASTER_BONUS + current.clients * B.DISASTER_BONUS_CLIENT, 100.0)
		sim.earn(r.bonus, "Premia za szybką naprawę")
		for s in sim.subscribers.values():
			s.sat = minf(98.0, s.sat + 4.0)
		var ids: Array = sim.subscribers.keys()
		for i in mini(2, ids.size()):
			sim.reviews.add(ids[rng.randi() % ids.size()], "hero", sim)
	if sim.mode == B.Mode.CALM:
		r.help = snappedf(current.cost * B.DISASTER_HELP, 10.0)
		sim.earn(r.help, "Pomoc gminy po żywiole")
	sim.add_xp(60 if fast else 25)
	sim.history.note("d%d" % sim.month(), "%s: naprawiono %d linii" % [TITLE[current.kind], current.total], sim)
	current = {}
	next_at = sim.time_s + rng.randf_range(B.DISASTER_EVERY_S[0], B.DISASTER_EVERY_S[1])
	ended.emit(r)


func to_dict() -> Dictionary:
	var c := current.duplicate()
	if not c.is_empty():
		c.pos = [c.pos.x, c.pos.y]
	return {"next": next_at, "current": c}


func from_dict(d: Dictionary) -> void:
	next_at = float(d.get("next", 0.0))
	current = {}
	var c: Dictionary = d.get("current", {})
	if not c.is_empty():
		current = {"kind": str(c.kind), "phase": str(c.phase), "pos": Vector2(c.pos[0], c.pos[1]), "region": int(c.region), "until": float(c.until),
			"ids": (c.ids as Array).map(func(v: Variant) -> int: return int(v)), "total": int(c.total), "clients": int(c.clients), "cost": float(c.cost), "limit": float(c.limit)}
