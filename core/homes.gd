extends RefCounted
## Budowy nowych domow na pustych dzialkach (tools/lots.py). Rzadkie. Gotowy dom zglasza sie po internet,
## a przylacze da sie do niego zrobic tylko w ziemi.

const B := preload("res://core/balance.gd")
const STAGE_NAME := ["Fundamenty", "Mury i więźba", "Gotowy dom"]

## Etap budowy sie zmienil.
signal changed(id: int)

## Numer dzialki -> czas rozpoczecia budowy. Gotowe domy tez tu zostaja.
var sites: Dictionary = {}
var rng := RandomNumberGenerator.new()
var _wait := B.HOME_FIRST_S
var _lots: Dictionary = {}


func tick(dt: float, sim: RefCounted) -> void:
	if sim.world == null or sim.world.lots.is_empty():
		return
	for id in sites:
		var now := stage(id, sim.time_s)
		if now != sim.world.sites.get(id, now):
			sim.world.set_site(id, now)
			changed.emit(id)
			if now == 2:
				_finish(id, sim)
	if sim.level < B.BURIED_LEVEL or sim.subscribers.size() < B.HOME_MIN_CLIENTS:
		return
	_wait -= dt
	if _wait <= 0.0:
		_wait = B.HOME_EVERY_S * rng.randf_range(8.0 / 9.0, 10.0 / 9.0)
		begin(pick(sim), sim)


func stage(id: int, now: float) -> int:
	var k: float = (now - sites[id]) / build_s(id)
	return 0 if k < 0.4 else (1 if k < 1.0 else 2)


## Czas budowy: osiedle konczy sie dom po domu, blok trwa najdluzej.
func build_s(id: int) -> float:
	var lot: Dictionary = _lots[id]
	if lot.kind == 1:
		return B.BLOCK_BUILD_S
	return B.HOME_BUILD_S if lot.group == 0 else B.ESTATE_BUILD_S + lot.order * B.ESTATE_STEP_S


func left_s(id: int, now: float) -> float:
	return maxf(0.0, sites[id] + build_s(id) - now)


## Rusza budowa na dzialce, a jesli nalezy do osiedla, to na wszystkich jego dzialkach.
func begin(id: int, sim: RefCounted) -> bool:
	_lots = sim.world.lots
	if id == 0 or sites.has(id):
		return false
	var lot: Dictionary = _lots[id]
	for k in sim.world.estates[lot.group] if lot.group != 0 else [id]:
		sites[k] = sim.time_s
		sim.world.set_site(k, 0)
		changed.emit(k)
	var what := "budowa bloku" if lot.kind == 1 else "budowa osiedla, %d domów" % sim.world.estates[lot.group].size() if lot.group != 0 else "budowa nowego domu"
	sim.message.emit("%s: rusza %s." % [sim.world.regions[lot.region].name, what], "good")
	return true


## Pusta dzialka w odblokowanym obszarze, najchetniej tam, gdzie gracz ma juz siec. 0: brak miejsca.
func pick(sim: RefCounted) -> int:
	var roll := rng.randf()
	var want := "block" if roll < B.BLOCK_CHANCE else ("estate" if roll < B.BLOCK_CHANCE + B.ESTATE_CHANCE else "home")
	var id := pick_kind(want, sim)
	return id if id != 0 or want == "home" else pick_kind("home", sim)


## want: home, estate albo block.
func pick_kind(want: String, sim: RefCounted) -> int:
	var lots: Dictionary = sim.world.lots
	var free: Array = lots.keys().filter(func(id: int) -> bool:
		var l: Dictionary = lots[id]
		var is_kind: bool = l.kind == 1 if want == "block" else l.kind == 0 and (l.group == id if want == "estate" else l.group == 0)
		return is_kind and not sites.has(id) and l.region in sim.unlocked)
	free = free.filter(func(id: int) -> bool:
		return not (sim.world.estates[id] if want == "estate" else [id]).any(func(k: int) -> bool: return in_use(k, sim)))
	if free.is_empty():
		return 0
	var net: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind != B.Kind.CLIENT)
	var close := free.filter(func(id: int) -> bool:
		return net.any(func(n: Dictionary) -> bool: return n.pos.distance_to(sim.world.lots[id].pos) < B.HOME_NEAR_M))
	if not close.is_empty() and rng.randf() < 0.75:
		free = close
	return free[rng.randi() % free.size()]


## Czy na miejscu domu stoi juz slup, urzadzenie albo biegnie kabel gracza.
func in_use(id: int, sim: RefCounted) -> bool:
	var lot: Dictionary = sim.world.lots[id]
	var reach: float = lot.radius + 3.0
	for n in sim.graph.nodes.values():
		if n.kind == B.Kind.HUB and n.pos.distance_to(lot.pos) < lot.radius + B.HUB_HALF_M * 1.4:
			return true
	for p in sim.poles.values():
		if p.pos.distance_to(lot.pos) < reach:
			return true
	for n in sim.graph.nodes.values():
		if n.pos.distance_to(lot.pos) < reach:
			return true
	for e in sim.graph.edges.values():
		for i in range(1, e.path.size()):
			if Geometry2D.get_closest_point_to_segment(lot.pos, e.path[i - 1], e.path[i]).distance_to(lot.pos) < reach:
				return true
	return false


func _finish(id: int, sim: RefCounted) -> void:
	sim.add_request(id, sim._random_plan(), false)
	sim.requests[id].expires = sim.time_s + B.REQUEST_LIFETIME_S * 2.0
	if _lots[id].kind == 1:
		sim.message.emit("Nowy blok gotowy, 12 mieszkań. Doprowadź do niego jeden kabel w ziemi.", "good")
	elif _lots[id].group == 0 or _lots[id].order == 0:
		sim.message.emit("Nowy dom gotowy. Właściciel chce internet, przyłącze tylko w ziemi.", "good")
	else:
		sim.message.emit("Osiedle rośnie: kolejny dom czeka na internet.", "good")


func to_dict() -> Dictionary:
	return {"wait": _wait, "sites": sites.keys().map(func(id: int) -> Array: return [str(id), sites[id]])}


func from_dict(d: Dictionary, sim: RefCounted) -> void:
	_wait = float(d.get("wait", B.HOME_FIRST_S))
	sites = {}
	if sim.world == null:
		return
	_lots = sim.world.lots
	sim.world.clear_sites()
	for a in d.get("sites", []):
		var id := int(str(a[0]))
		if sim.world.lots.has(id):
			sites[id] = float(a[1])
			sim.world.set_site(id, stage(id, float(sim.time_s)))
