extends RefCounted
## Mapa zasiegu: ktore domy da sie podlaczyc do istniejacych muf.

const B := preload("res://core/balance.gd")
enum { NONE, WEAK, GOOD }
## Przylacze biegnie po slupach, wiec jest dluzsze niz linia prosta.
const DETOUR := 1.25


## {state: {id: 0..2}, count: [poza zasiegiem, slabo, dobrze], own: klienci, regions: {obszar: [..]}}
static func compute(sim: RefCounted) -> Dictionary:
	var out := {"state": {}, "count": [0, 0, 0], "own": 0, "regions": {}}
	var w: RefCounted = sim.world
	var best: Dictionary = {}
	for n in sim.graph.nodes.values():
		if not n.online or not B.SPLIT_PORTS.has(int(n.kind)):
			continue
		var free: bool = sim.graph.ports_used(n.id) < sim.graph.ports_total(n)
		for id in w.clients_near(n.pos, B.MAX_DROP_M / DETOUR):
			var margin: float = sim.graph.predict_margin(n.id, n.pos.distance_to(w.clients[id].pos) * DETOUR)
			if margin >= 0.0:
				best[id] = maxi(best.get(id, NONE), GOOD if free and margin >= B.WEAK_MARGIN_DB else WEAK)
	for id in w.clients:
		var r: int = w.clients[id].region
		if not r in sim.unlocked:
			continue
		if sim.subscribers.has(id):
			out.own += 1
			continue
		var s: int = best.get(id, NONE)
		out.state[id] = s
		out.count[s] += 1
		if not out.regions.has(r):
			out.regions[r] = [0, 0, 0]
		out.regions[r][s] += 1
	return out
