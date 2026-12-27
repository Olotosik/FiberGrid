extends RefCounted
## Starzenie sie linii glownych i przeglady. e.wear: 0 nowa, 1 calkiem zuzyta. Przylacza domow sie nie starzeja.

const B := preload("res://core/balance.gd")

## Serwisant sam robi przeglady, gdy nie ma awarii.
var auto := false
## Gracz dowiedzial sie juz o starzeniu, wiec okno Ekipy pokazuje stan sieci.
var told := false
var _t := 0.0


static func ages(e: Dictionary, graph: RefCounted) -> bool:
	return e.state != 0 and graph.nodes[e.b].kind != B.Kind.CLIENT


static func condition(e: Dictionary) -> float:
	return 1.0 - e.wear


## Ile razy czesciej psuje sie linia w tym stanie.
static func risk(e: Dictionary) -> float:
	return lerpf(1.0, B.WEAR_RISK, clampf((e.wear - 0.5) * 2.0, 0.0, 1.0))


## Linie, ktore odswiezy przeglad przy tym urzadzeniu.
func lines_at(node: int, graph: RefCounted) -> Array:
	return graph.adjacency[node].filter(func(id: int) -> bool: return ages(graph.edges[id], graph)) if graph.adjacency.has(node) else []


func node_condition(node: int, graph: RefCounted) -> float:
	var worst := 1.0
	for id in lines_at(node, graph):
		worst = minf(worst, condition(graph.edges[id]))
	return worst


func cost(node: int, graph: RefCounted) -> int:
	var m := 0.0
	for id in lines_at(node, graph):
		m += graph.edges[id].length
	return int(ceilf((B.REVIEW_COST + B.REVIEW_COST_M * m) / 10.0)) * 10


func work_s(node: int, graph: RefCounted) -> float:
	var m := 0.0
	for id in lines_at(node, graph):
		m += graph.edges[id].length
	return clampf(B.REVIEW_WORK_S + m / 30.0, B.REVIEW_WORK_S, 45.0)


## {average: sredni stan wazony dlugoscia, weak: ile linii ponizej progu, factor: o ile czesciej cos sie psuje}
func summary(graph: RefCounted) -> Dictionary:
	var m := 0.0
	var sum := 0.0
	var risky := 0.0
	var weak := 0
	for e in graph.edges.values():
		if ages(e, graph):
			m += e.length
			sum += e.length * condition(e)
			risky += e.length * risk(e)
			weak += int(condition(e) < B.WEAR_NOTICE)
	return {"average": sum / m if m > 0.0 else 1.0, "weak": weak, "factor": risky / m if m > 0.0 else 1.0}


func tick(dt: float, sim: RefCounted) -> void:
	_t += dt
	if _t < 2.0:
		return
	var step := _t / B.MONTH_S
	_t = 0.0
	var graph: RefCounted = sim.graph
	var notice := false
	for e in graph.edges.values():
		if ages(e, graph) and e.state == 1:
			e.wear = minf(1.0, e.wear + sim.skills.mult("wear", 0.7) * step * 0.5 / (B.WEAR_HALF_MONTHS[sim.mode] * (B.WEAR_BURIED if e.medium == B.Medium.BURIED else 1.0)))
			notice = notice or condition(e) < B.WEAR_NOTICE
	if notice and not told:
		told = true
		sim.message.emit("Najstarsze linie mają już swoje lata. Wyślij serwisanta na przegląd w oknie Ekipy.", "warn")
	if auto and sim.jobs.idle_count("service") > 0 and sim.incidents.active.values().all(func(i: Dictionary) -> bool: return i.dispatched):
		var next := weakest(sim, 1)
		if not next.is_empty() and sim.money >= cost(next[0], graph) * 3.0:
			order(next[0], sim)


## Urzadzenia, przy ktorych przeglad da najwiecej. Kazda slaba linia liczy sie raz.
func weakest(sim: RefCounted, most: int) -> Array:
	var graph: RefCounted = sim.graph
	var covered := {}
	for j in reviews(sim.jobs):
		for id in lines_at(j, graph):
			covered[id] = true
	var out: Array = []
	while out.size() < most:
		var best := 0
		var top := 0.0
		for n in graph.nodes:
			var gain := 0.0
			for id in lines_at(n, graph):
				var e: Dictionary = graph.edges[id]
				if not covered.has(id) and condition(e) < B.WEAR_NOTICE and e.state == 1:
					gain += e.wear * (30.0 + e.length)
			if gain > top:
				top = gain
				best = n
		if best == 0:
			break
		out.append(best)
		for id in lines_at(best, graph):
			covered[id] = true
	return out


func reviews(jobs: RefCounted) -> Array:
	var out: Array = []
	for j in jobs.queue + jobs.crews.map(func(c: Dictionary) -> Dictionary: return c.job):
		if not j.is_empty() and j.kind == "review":
			out.append(j.ref)
	return out


func can_order(node: int, sim: RefCounted) -> bool:
	return sim.graph.nodes.has(node) and not lines_at(node, sim.graph).is_empty() and sim.jobs.find("review", node).is_empty()


func order(node: int, sim: RefCounted) -> bool:
	if not can_order(node, sim) or not sim.spend(cost(node, sim.graph), "Przegląd linii"):
		return false
	sim.jobs.add_job("service", "review", node, sim.graph.nodes[node].pos, work_s(node, sim.graph))
	return true


func done(node: int, sim: RefCounted) -> void:
	if not sim.graph.nodes.has(node):
		return
	for id in lines_at(node, sim.graph):
		if sim.graph.edges[id].state == 1:
			sim.graph.edges[id].wear = 0.0
	sim.add_xp(4)


func to_dict() -> Dictionary:
	return {"auto": auto, "told": told}


func from_dict(d: Dictionary) -> void:
	auto = bool(d.get("auto", false))
	told = bool(d.get("told", false))
