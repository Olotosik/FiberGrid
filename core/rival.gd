extends RefCounted
## Konkurencyjna firma. Dziala tylko w trybie trudnym: zajmuje wolne domy, podbiera klientow, ktorzy za dlugo czekaja,
## i zabiera niezadowolonych. Kazdy jej dom mozna odzyskac oferta albo dobra opinia.

const B := preload("res://core/balance.gd")

signal changed
signal entered

const NAME := "TurboKret"

var active := false
## id klienta -> {until: koniec umowy, try_at: kiedy znow mozna zlozyc oferte}
var homes: Dictionary = {}
var next_at := 0.0
var promo_until := 0.0
var next_promo := 0.0
var taken := 0
var won := 0
var rng := RandomNumberGenerator.new()


func tick(_dt: float, sim: RefCounted) -> void:
	if sim.mode != B.Mode.HARD or sim.world == null:
		return
	if not active:
		if sim.time_s >= B.RIVAL_START_S and sim.client_units >= B.RIVAL_MIN_CLIENTS:
			active = true
			next_at = sim.time_s + B.RIVAL_EVERY_S
			next_promo = sim.time_s + B.RIVAL_PROMO_EVERY_S
			entered.emit()
			sim.message.emit("Do okolicy wchodzi %s, konkurencyjna firma. Nie każ klientom długo czekać." % NAME, "warn")
		return
	if sim.time_s >= next_promo:
		next_promo = sim.time_s + B.RIVAL_PROMO_EVERY_S * rng.randf_range(0.8, 1.3)
		promo_until = sim.time_s + B.RIVAL_PROMO_S
		sim.message.emit("%s ruszył z promocją. Przez chwilę zgłosi się do Ciebie mniej chętnych, chyba że odpowiesz reklamą." % NAME, "warn")
		changed.emit()
	if sim.time_s < next_at:
		return
	next_at = sim.time_s + B.RIVAL_EVERY_S * rng.randf_range(0.7, 1.3)
	_end_contracts(sim)
	if not _take_waiting(sim) and not _take_unhappy(sim):
		_grow(sim)


func promo(sim: RefCounted) -> bool:
	return active and sim.time_s < promo_until


## Ile wolniej zglaszaja sie chetni. Wlasna kampania znosi promocje konkurencji.
func demand_factor(sim: RefCounted) -> float:
	return B.RIVAL_PROMO_DEMAND if promo(sim) and sim.time_s >= sim.campaign_until else 1.0


func cap(sim: RefCounted) -> int:
	var all := 0
	for r in sim.unlocked:
		all += sim.region_buildings(r)
	return int(all * B.RIVAL_MAX_SHARE)


func _add(id: int, sim: RefCounted) -> void:
	homes[id] = {"until": sim.time_s + B.RIVAL_CONTRACT_MONTHS * B.MONTH_S * rng.randf_range(0.8, 1.3), "try_at": 0.0}
	changed.emit()


## Gracz odmowil zlecenia: bierze je konkurencja i zyskuje jednego klienta.
func grow_by_order(sim: RefCounted) -> void:
	sim.message.emit("%s wziął zlecenie, którego nie chciałeś." % NAME, "warn")
	_grow(sim)


func _take_waiting(sim: RefCounted) -> bool:
	var late: Array = sim.requests.keys().filter(func(id: int) -> bool:
		var r: Dictionary = sim.requests[id]
		return not r.free and sim.world.clients[id].kind == 0 and B.REQUEST_LIFETIME_S - (r.expires - sim.time_s) > B.RIVAL_WAIT_S)
	if late.is_empty() or rng.randf() > B.RIVAL_TAKE_CHANCE:
		return false
	var id: int = late[rng.randi() % late.size()]
	sim.requests.erase(id)
	_add(id, sim)
	taken += 1
	sim.requests_changed.emit()
	sim.message.emit("%s podebrał klienta, który za długo czekał na podłączenie." % NAME, "bad")
	return true


func _take_unhappy(sim: RefCounted) -> bool:
	var sad: Array = sim.subscribers.keys().filter(func(id: int) -> bool:
		var s: Dictionary = sim.subscribers[id]
		return s.kind == 0 and not s.has("flats") and not s.has("big") and s.sat < B.RIVAL_SAD_BELOW)
	if sad.is_empty() or rng.randf() > B.RIVAL_TAKE_CHANCE:
		return false
	var id: int = sad[rng.randi() % sad.size()]
	sim.lose_client(id, "Niezadowolony klient przeszedł do firmy %s." % NAME)
	_add(id, sim)
	taken += 1
	return true


## Siec konkurencji rosnie skupiskami: najchetniej przy domach, ktore juz ma.
func _grow(sim: RefCounted) -> void:
	if homes.size() >= cap(sim):
		return
	var spots: Array = homes.keys().filter(func(id: int) -> bool: return sim.world.clients.has(id))
	var near: Array = []
	if not spots.is_empty() and rng.randf() < 0.8:
		near = _free(sim, sim.world.clients[spots[rng.randi() % spots.size()]].pos, 120.0)
	if near.is_empty():
		var hubs: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind != B.Kind.CLIENT)
		if hubs.is_empty():
			return
		near = _free(sim, hubs[rng.randi() % hubs.size()].pos + Vector2.from_angle(rng.randf() * TAU) * 260.0, 200.0)
	if not near.is_empty():
		_add(near[rng.randi() % near.size()], sim)


func _free(sim: RefCounted, pos: Vector2, reach: float) -> Array:
	return sim.world.clients_near(pos, reach).filter(func(id: int) -> bool:
		return sim.world.clients[id].kind == 0 and sim.world.clients[id].region in sim.unlocked and not homes.has(id) and not sim.subscribers.has(id) \
			and not sim.requests.has(id) and not sim.pending.has(id) and not sim.contracts.offers.has(id))


## Koniec umowy: gdy gracz ma dobra opinie i mufe w poblizu, klient sam sie zglasza.
func _end_contracts(sim: RefCounted) -> void:
	for id in homes.keys():
		var h: Dictionary = homes[id]
		if sim.time_s < h.until:
			continue
		if sim.satisfaction >= B.RIVAL_LOYAL_ABOVE and in_reach(sim, id) and sim.open_requests() < sim.max_requests() and rng.randf() < 0.5:
			homes.erase(id)
			won += 1
			sim.add_request(id, sim._random_plan(), false)
			sim.message.emit("Klient firmy %s nie przedłużył z nią umowy i zgłosił się do Ciebie." % NAME, "good")
			changed.emit()
			return
		h.until = sim.time_s + B.RIVAL_CONTRACT_MONTHS * B.MONTH_S


func in_reach(sim: RefCounted, id: int) -> bool:
	var pos: Vector2 = sim.world.clients[id].pos
	return sim.graph.nodes.values().any(func(n: Dictionary) -> bool:
		return B.SPLIT_PORTS.has(int(n.kind)) and n.online and n.pos.distance_to(pos) <= B.MAX_DROP_M)


## Szansa, ze klient przyjmie oferte. Zalezy od zadowolenia Twoich klientow i konca umowy.
func chance(sim: RefCounted, id: int) -> float:
	var c: float = 0.2 + clampf((sim.satisfaction - 50.0) / 100.0, 0.0, 0.45)
	if homes[id].until - sim.time_s < B.MONTH_S:
		c += 0.2
	if promo(sim):
		c -= 0.15
	return clampf(c, 0.05, 0.85)


func can_offer(sim: RefCounted, id: int) -> bool:
	return homes.has(id) and sim.time_s >= homes[id].try_at and in_reach(sim, id) and sim.money >= B.RIVAL_OFFER_COST


func offer(sim: RefCounted, id: int) -> bool:
	if not can_offer(sim, id) or not sim.spend(B.RIVAL_OFFER_COST, "Oferta dla klienta"):
		return false
	if rng.randf() >= chance(sim, id):
		homes[id].try_at = sim.time_s + B.MONTH_S
		sim.message.emit("Klient został przy firmie %s. Możesz spróbować ponownie za miesiąc." % NAME, "bad")
		changed.emit()
		return false
	homes.erase(id)
	won += 1
	sim.add_request(id, sim._random_plan(), false)
	sim.message.emit("Klient przyjął ofertę. Teraz go podłącz, zanim się rozmyśli.", "good")
	changed.emit()
	return true


func to_dict() -> Dictionary:
	var h := []
	for id in homes:
		h.append([id, homes[id].until, homes[id].try_at])
	return {"active": active, "homes": h, "next": next_at, "promo": promo_until, "next_promo": next_promo, "taken": taken, "won": won}


func from_dict(d: Dictionary, sim: RefCounted) -> void:
	homes = {}
	active = bool(d.get("active", false)) and sim.mode == B.Mode.HARD
	next_at = float(d.get("next", 0.0))
	promo_until = float(d.get("promo", 0.0))
	next_promo = float(d.get("next_promo", 0.0))
	taken = int(d.get("taken", 0))
	won = int(d.get("won", 0))
	for a in d.get("homes", []):
		var id := int(a[0])
		if active and not sim.subscribers.has(id) and (sim.world == null or sim.world.clients.has(id)):
			homes[id] = {"until": float(a[1]), "try_at": float(a[2])}
