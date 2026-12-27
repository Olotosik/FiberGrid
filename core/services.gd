extends RefCounted
## Telewizja i telefon: dodatkowe uslugi na tej samej sieci.
## Klient z dzialajacym laczem i dobrym zadowoleniem sam domawia usluge, a niezadowolony z niej rezygnuje.
## Liczba uslug siedzi w abonencie: s.tv = [ile, ile, ile] i s.tel tak samo (w bloku to suma mieszkan).

const B := preload("res://core/balance.gd")

signal sold(client: int, kind: String, package: int)

const KINDS := ["tel", "tv"]

## Uruchomione uslugi.
var owned := {"tv": false, "tel": false}
var rng := RandomNumberGenerator.new()
var _t := 10.0


static func count(s: Dictionary, kind: String) -> int:
	var c := 0
	for v in s.get(kind, []):
		c += v
	return c


static func income_of(s: Dictionary) -> float:
	var sum := 0.0
	for kind in KINDS:
		var list: Array = s.get(kind, [])
		for i in list.size():
			sum += list[i] * B.SERVICES[kind].packages[i].price
	return sum


## Oplaty dla nadawcow i operatorow, czesc ceny uslugi.
static func fees_of(s: Dictionary) -> float:
	var sum := 0.0
	for kind in KINDS:
		var list: Array = s.get(kind, [])
		for i in list.size():
			sum += list[i] * B.SERVICES[kind].packages[i].price * B.SERVICES[kind].fee
	return sum


static func demand_mbps(s: Dictionary) -> float:
	return count(s, "tv") * B.TV_MBPS


func buy(kind: String, sim: RefCounted) -> bool:
	var d: Dictionary = B.SERVICES[kind]
	if owned[kind]:
		return false
	if sim.level < d.level:
		sim.message.emit("%s odblokujesz na poziomie %d." % [d.name, d.level], "bad")
		return false
	if not sim.spend(d.cost, d.name):
		return false
	owned[kind] = true
	sim.history.note(kind, "Start usługi: " + d.name.to_lower(), sim)
	_t = 4.0
	sim.add_xp(40)
	sim.refresh_economy()
	return true


func upkeep() -> float:
	var u := 0.0
	for kind in KINDS:
		if owned[kind]:
			u += B.SERVICES[kind].upkeep
	return u


## Suma po wszystkich klientach: {units: [..], income, fees}.
func totals(kind: String, subscribers: Dictionary) -> Dictionary:
	var units := [0, 0, 0]
	var income := 0.0
	for s in subscribers.values():
		var list: Array = s.get(kind, [])
		for i in list.size():
			units[i] += list[i]
			income += list[i] * B.SERVICES[kind].packages[i].price
	return {"units": units, "income": income, "fees": income * B.SERVICES[kind].fee}


func tick(dt: float, sim: RefCounted) -> void:
	if not owned.tv and not owned.tel or sim.subscribers.is_empty():
		return
	_t -= dt * (2.0 if sim.time_s < sim.campaign_until else 1.0)
	if _t > 0.0:
		return
	_t = maxf(1.5, B.SERVICE_EVERY_S / (1.0 + sim.client_units / 25.0)) * rng.randf_range(0.6, 1.4)
	var ids: Array = sim.subscribers.keys()
	var id: int = ids[rng.randi() % ids.size()]
	var s: Dictionary = sim.subscribers[id]
	if s.has("big"):
		return
	var open: Array = KINDS.filter(func(k: String) -> bool: return owned[k])
	var kind: String = open[rng.randi() % open.size()]
	if s.sat < B.SERVICE_QUIT_BELOW:
		_quit(s, kind, sim)
	elif s.sat >= B.SERVICE_WANT_FROM and sim.graph.nodes[s.node].online \
			and count(s, kind) < s.units and _wants(id, kind, count(s, kind)):
		add(id, kind, _roll(kind), sim)


## Nie kazdy chce telewizje. Decyzja klienta jest stala, wiec nie da sie jej wyczekac.
static func _wants(id: int, kind: String, already: int) -> bool:
	return absi(hash("%d.%s.%d" % [id, kind, already])) % 100 < B.SERVICES[kind].share


func _roll(kind: String) -> int:
	var r := rng.randf()
	for i in 3:
		r -= B.SERVICES[kind].packages[i].weight
		if r < 0.0:
			return i
	return 0


func add(id: int, kind: String, package: int, sim: RefCounted) -> void:
	var s: Dictionary = sim.subscribers[id]
	if not s.has(kind):
		s[kind] = [0, 0, 0]
	s[kind][package] += 1
	sim.sync_demand(s)
	sim.mark_dirty()
	sold.emit(id, kind, package)


func _quit(s: Dictionary, kind: String, sim: RefCounted) -> void:
	var list: Array = s.get(kind, [])
	for i in range(list.size() - 1, -1, -1):
		if list[i] > 0:
			list[i] -= 1
			sim.sync_demand(s)
			sim.mark_dirty()
			return


## Po odejsciu mieszkania z bloku uslug nie moze byc wiecej niz mieszkan.
static func trim(s: Dictionary) -> void:
	for kind in KINDS:
		var list: Array = s.get(kind, [])
		var i := 0
		while count(s, kind) > s.units and i < list.size():
			if list[i] > 0:
				list[i] -= 1
			else:
				i += 1


func to_dict() -> Dictionary:
	return owned.duplicate()


func from_dict(d: Dictionary) -> void:
	for kind in KINDS:
		owned[kind] = bool(d.get(kind, false))
