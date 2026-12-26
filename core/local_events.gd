extends RefCounted
## Wydarzenia z okolicy: przez chwile klienci w poblizu potrzebuja duzo wiecej internetu.
## Za utrzymanie jakosci jest nagroda, za wpadke nie ma kary poza niezadowoleniem klientow.

const B := preload("res://core/balance.gd")

signal announced(event: Dictionary)
signal started(event: Dictionary)
signal finished(event: Dictionary)

## hours: kiedy moze sie zaczac, seasons: 0 wiosna, 1 lato, 2 jesien, 3 zima.
const TYPES := {
	"match": {"places": ["Stadion"], "title": "Mecz na stadionie", "hours": [15.0, 19.0], "seasons": [0, 1, 2], "boost": 1.9,
		"text": "Kibice wrzucają filmy, a reszta ogląda transmisję w domu."},
	"school": {"places": ["Szkoła"], "title": "Lekcje zdalne", "hours": [7.5, 12.0], "seasons": [0, 2, 3], "boost": 1.8,
		"text": "Szkoła uczy dziś przez internet. W wielu domach naraz trwają lekcje wideo."},
	"harvest": {"places": ["Park", "Dom kultury"], "title": "Dożynki", "hours": [12.0, 18.0], "seasons": [2], "boost": 1.7,
		"text": "Święto plonów z transmisją na żywo. Cała okolica ogląda wieńce i koncert."},
	"fete": {"places": ["Straż pożarna"], "title": "Festyn strażacki", "hours": [11.0, 18.0], "seasons": [1], "boost": 1.7,
		"text": "Pokazy, muzyka i loteria. Strażacy nadają wszystko na żywo."},
	"carols": {"places": ["Kościół"], "title": "Kolędowanie", "hours": [15.0, 20.0], "seasons": [3], "boost": 1.6,
		"text": "Koncert kolęd leci w internecie. Oglądają go także ci, którzy zostali w domu."},
}

var current: Dictionary = {}
var next_at: float = B.EVENT_FIRST_S
var rng := RandomNumberGenerator.new()


## sim: symulacja z polami time_s, subscribers, graph, world.
func tick(dt: float, sim: RefCounted) -> void:
	if current.is_empty():
		if sim.time_s >= next_at:
			_try_announce(sim)
		return
	if current.phase == "soon":
		if sim.time_s >= current.starts:
			_begin(sim)
		return
	var over := {}
	for n in sim.graph.nodes.values():
		if n.kind in [B.Kind.HUB, B.Kind.POP] and sim.incidents.is_overloaded(n.id):
			over.merge(sim.graph.subtree(n.id))
	for id in current.nodes:
		if sim.graph.nodes.has(id):
			current.total += dt
			if sim.graph.nodes[id].online and not over.has(id):
				current.good += dt
	if sim.time_s >= current.ends:
		_end(sim)


func quality() -> float:
	return current.good / current.total if not current.is_empty() and current.total > 0.0 else 1.0


func reward_for(units: int) -> float:
	return clampf(units * B.EVENT_PAY_PER_CLIENT, B.EVENT_PAY_MIN, B.EVENT_PAY_MAX)


func _try_announce(sim: RefCounted) -> void:
	if sim.world == null or not "pois" in sim.world:
		return
	next_at = sim.time_s + 6.0
	# Impreza ze zlecenia wystarczy, druga naraz robilaby zamieszanie.
	if sim.orders.current.get("kind", "") == "fete":
		return
	var found: Array = []
	for key in TYPES:
		var t: Dictionary = TYPES[key]
		var h: float = sim.hour()
		if not sim.season() in t.seasons or h < t.hours[0] or h > t.hours[1]:
			continue
		for p in sim.world.pois:
			if p.name in t.places:
				var near := _audience(sim, p.pos)
				if near.units >= B.EVENT_MIN_CLIENTS:
					found.append([key, p, near])
	if not found.is_empty():
		var f: Array = found[rng.randi() % found.size()]
		open(f[0], f[1], f[2], sim.time_s)


func open(key: String, place: Dictionary, near: Dictionary, now: float) -> void:
	current = {
		"type": key, "place": place.name, "x": place.pos.x, "y": place.pos.y, "phase": "soon",
		"starts": now + B.EVENT_NOTICE_S, "ends": now + B.EVENT_NOTICE_S + B.EVENT_S,
		"nodes": near.nodes, "units": near.units, "good": 0.0, "total": 0.0,
	}
	announced.emit(current)


func _audience(sim: RefCounted, pos: Vector2) -> Dictionary:
	var out := {"nodes": [], "units": 0}
	for id in sim.subscribers:
		var s: Dictionary = sim.subscribers[id]
		if sim.graph.nodes.has(s.node) and sim.graph.nodes[s.node].pos.distance_to(pos) < B.EVENT_RANGE_M:
			out.nodes.append(s.node)
			out.units += s.units
	return out


func _begin(sim: RefCounted) -> void:
	var a := _audience(sim, Vector2(current.x, current.y))
	current.nodes = a.nodes
	current.units = a.units
	current.phase = "on"
	current.ends = sim.time_s + B.EVENT_S
	_set_boost(sim, TYPES[current.type].boost)
	started.emit(current)


func _end(sim: RefCounted) -> void:
	var e := current
	e["quality"] = quality()
	e["success"] = e.total > 0.0 and e.quality >= B.EVENT_GOAL
	e["reward"] = reward_for(e.units) if e.success else 0.0
	_set_boost(sim, 1.0)
	current = {}
	next_at = sim.time_s + rng.randf_range(B.EVENT_EVERY_S[0], B.EVENT_EVERY_S[1])
	finished.emit(e)


func _set_boost(sim: RefCounted, k: float) -> void:
	sim.graph.boost = {}
	if k != 1.0:
		for id in current.nodes:
			sim.graph.boost[id] = k
	sim.graph.recompute()


func to_dict() -> Dictionary:
	return {"next": next_at, "current": current}


func from_dict(d: Dictionary, sim: RefCounted) -> void:
	next_at = float(d.get("next", sim.time_s + 60.0))
	current = d.get("current", {}).duplicate()
	sim.graph.boost = {}
	if current.is_empty():
		return
	if not TYPES.has(current.get("type", "")):
		current = {}
		return
	current.nodes = (current.nodes as Array).map(func(v: Variant) -> int: return int(v))
	current.units = int(current.units)
	if current.phase == "on":
		for id in current.nodes:
			sim.graph.boost[id] = TYPES[current.type].boost
