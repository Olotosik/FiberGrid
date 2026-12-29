extends RefCounted
## Serce gry: tick ekonomii, klienci, zlecenia, pogoda, poziomy i zadania.
## Interfejs i rysowanie tylko czytaja stan i wywoluja metody publiczne.

const B := preload("res://core/balance.gd")
const NetworkGraph := preload("res://core/network_graph.gd")
const JobManager := preload("res://core/job_manager.gd")
const IncidentManager := preload("res://core/incident_manager.gd")
const ConsentService := preload("res://core/consent_service.gd")
const Contracts := preload("res://core/contracts.gd")
const LocalEvents := preload("res://core/local_events.gd")
const Staff := preload("res://core/staff.gd")
const Services := preload("res://core/services.gd")
const Orders := preload("res://core/orders.gd")
const Rival := preload("res://core/rival.gd")
const Homes := preload("res://core/homes.gd")
const Achievements := preload("res://core/achievements.gd")
const History := preload("res://core/history.gd")
const Maintenance := preload("res://core/maintenance.gd")
const Skills := preload("res://core/skills.gd")
const Reviews := preload("res://core/reviews.gd")
const Disaster := preload("res://core/disaster.gd")
const Missions := preload("res://core/missions.gd")

signal message(text: String, tone: String)
signal money_changed(amount: float, reason: String)
signal client_connected(client_id: int)
signal client_lost(client_id: int)
signal requests_changed
signal level_up(level: int)
signal hub_grown(id: int)
signal mission_done(mission: Dictionary)
signal region_unlocked(index: int)
signal game_over
signal season_changed(index: int)
signal weather_changed(weather: String)
signal node_added(id: int)
signal edge_added(id: int)
signal edge_removed(id: int)
signal flats_changed(building: int)
## Klienci sa juz we wszystkich obszarach.
signal finished
signal poles_changed

const STEP := 0.5

var graph := NetworkGraph.new()
var jobs := JobManager.new()
## Slupy postawione przez gracza: id -> {pos, ready, since}. Korzystaja z nich kable o numerze od since wzwyz.
var poles: Dictionary = {}
var _next_pole := 1
var incidents: IncidentManager
var events := LocalEvents.new()
var contracts := Contracts.new()
var services := Services.new()
var orders := Orders.new()
var rival := Rival.new()
var homes := Homes.new()
var achievements := Achievements.new()
var history := History.new()
var maintenance := Maintenance.new()
var skills := Skills.new()
var reviews := Reviews.new()
var disaster := Disaster.new()
## Rozbudowy siedziby w toku: id wezla -> [koniec, czas trwania].
var growing: Dictionary = {}
## Cena kabla po premii z drzewka (jedna gra naraz, wiec wspolna dla wyliczen kosztu trasy).
static var cable_factor := 1.0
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
## Obszar, w ktorym trwa reklama, albo -1 dla calej sieci.
var campaign_region := -1
## Stan samouczka (ui/tutor.gd). Pusty w starych zapisach i u Autopilota.
var lesson := {}
var mission_index := 0
var weather := "clear"
var weather_until := 150.0
var debt_s := 0.0
var grant_at := 0.0
var over := false
## Zwrot po ostatniej poprawce mapy (0, gdy nic sie nie zmienilo).
var map_refund := 0.0
var stats := {"repairs": 0, "lost": 0, "earned": 0.0, "spent": 0.0, "outages": 0, "self_repairs": 0, "perfect": 0, "events_won": 0, "orders": 0}
## Miesiac, w ktorym gracz osiagnal cel gry (0: jeszcze nie).
var finished_month := 0

var satisfaction := 75.0
var income_month := 0.0
var upkeep_month := 0.0
var client_units := 0
## Klienci i budynki w kazdym obszarze.
var region_units: Dictionary = {}
var _region_subs: Dictionary = {}
var _region_total: Dictionary = {}
var _acc := 0.0
var _request_t := 3.0
var _slice := 0
var _flat_t := 6.0
var _economy_wait := 0.0
## Obsluga klientow i lacze do internetu, czesc upkeep_month.
var serve_month := 0.0
var _dirty := true
var _season := 0


func _init() -> void:
	cable_factor = 1.0
	incidents = IncidentManager.new(graph, jobs)
	incidents.spend = spend
	jobs.promoted.connect(func(_c: Dictionary) -> void: _dirty = true)
	incidents.incident_started.connect(_on_incident_started)
	jobs.job_finished.connect(_on_job_finished)
	events.finished.connect(_on_event_finished)
	graph.topology_changed.connect(func() -> void: _dirty = true)
	client_connected.connect(func(id: int) -> void:
		history.client(id, self)
		if reviews.rng.randf() < 0.3:
			reviews.add(id, "new", self))


func start_new(game_mode: int, company_name: String) -> void:
	mode = game_mode
	company = company_name if company_name.strip_edges() != "" else "Moja Sieć"
	money = B.START_MONEY[mode]
	for t in ["aerial", "ground", "service"]:
		jobs.hire(t)
	_sync_poles()
	homes.from_dict({}, self)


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
	_tick_usage()
	events.tick(dt, self)
	contracts.tick(dt, self)
	services.tick(dt, self)
	orders.tick(dt, self)
	rival.tick(dt, self)
	homes.tick(dt, self)
	if not learning():
		incidents.tick(dt, {
			"age": time_s, "clients": subscribers.size(), "storm": weather == "storm",
			"blizzard": weather == "blizzard", "frost": season() == 3, "disaster": disaster.current.get("phase", "") == "hit",
		})
	if dispatcher:
		_auto_dispatch()
	maintenance.tick(dt, self)
	disaster.tick(dt, self)
	reviews.tick(dt, self)
	_tick_growing()
	_tick_requests(dt)
	_tick_satisfaction(dt)
	# Przy duzej sieci przeliczenie trwa, a kilka zlotych roznicy przez 2 s nikomu nie zaszkodzi.
	_economy_wait -= dt
	if _dirty and (subscribers.size() < 300 or _economy_wait <= 0.0):
		_economy_wait = clampf(subscribers.size() / 250.0, 1.5, 6.0)
		refresh_economy()
	var net := (income_month - upkeep_month) * dt / B.MONTH_S
	money += net
	stats.earned += maxf(0.0, income_month * dt / B.MONTH_S)
	_tick_bankruptcy(dt)
	_tick_missions()
	achievements.tick(dt, self)
	_tick_finish()
	history.tick(dt, self)


## Pierwsze kroki samouczka: bez awarii, a zgloszenia nie przepadaja.
func learning() -> bool:
	return lesson.get("on", false) and subscribers.size() < 5


## Czas, ktory uplynal od ostatniego kroku. Widok uzywa go do plynnego ruchu miedzy krokami.
func step_offset() -> float:
	return _acc


## Godzina na zegarze gry, 0-24.
func hour() -> float:
	var p := fmod(time_s, B.MONTH_S) / B.MONTH_S
	var h := 7.0 + 13.0 * p / B.DAY_SHARE if p < B.DAY_SHARE else 20.0 + 11.0 * (p - B.DAY_SHARE) / (1.0 - B.DAY_SHARE)
	return fmod(h, 24.0)


## 0 w dzien, 1 w srodku nocy, plynnie o swicie i zmierzchu.
func darkness() -> float:
	var h := hour()
	return smoothstep(18.8, 20.6, h) if h > 12.0 else 1.0 - smoothstep(5.2, 7.0, h)


func _tick_usage() -> void:
	var h := hour()
	var u := 1.0
	for r in B.USAGE_BY_HOUR:
		if h >= r[0]:
			u = r[1]
	if u != graph.usage:
		graph.usage = u
		graph.recompute()


func _on_event_finished(e: Dictionary) -> void:
	if e.success:
		stats.events_won += 1
		earn(e.reward, "Premia: " + LocalEvents.TYPES[e.type].title)
		add_xp(20)
		for s in subscribers.values():
			if s.node in e.nodes:
				s.sat = minf(100.0, s.sat + 4.0)


func can_self_repair(id: int) -> bool:
	return incidents.active.has(id) and not incidents.active[id].dispatched \
		and incidents.active[id].type in B.SELF_REPAIR_TYPES and graph.edges.has(incidents.active[id].edge)


static func self_repair_bonus(loss_db: float) -> float:
	for b in B.SELF_REPAIR_BONUS:
		if loss_db < b[0]:
			return b[1]
	return 0.0


## Gracz sam zespawal kabel. W trybie spokojnym sygnal jest taki jak przed awaria,
## w trudnym slaby spaw zostawia na kablu dodatkowa strate.
func self_repair(id: int, loss_db: float) -> bool:
	if not can_self_repair(id):
		return false
	var e: Dictionary = graph.edges[incidents.active[id].edge]
	if mode == B.Mode.HARD:
		e.splice_db = minf(1.0, e.splice_db + maxf(0.0, loss_db - B.SPLICE_DB))
	money -= B.SELF_REPAIR_COST
	stats.spent += B.SELF_REPAIR_COST
	money_changed.emit(-float(B.SELF_REPAIR_COST), "Materiały do spawu")
	var bonus := self_repair_bonus(loss_db)
	if bonus > 0.0:
		earn(bonus, "Premia za spaw")
	stats.repairs += 1
	stats.self_repairs += 1
	if loss_db < B.SELF_REPAIR_BONUS[0][0]:
		stats.perfect += 1
	add_xp(15 if bonus > 0.0 else 8)
	incidents.resolve(id)
	return true


func season() -> int:
	return int(time_s / B.MONTH_S / B.SEASON_MONTHS) % 4


func month() -> int:
	return int(time_s / B.MONTH_S) + 1


## Swieta: grudzien (pierwszy miesiac zimy) i poczatek stycznia. Tylko ozdoby na mapie.
func holidays() -> bool:
	var m := fmod(time_s / B.MONTH_S, 12.0)
	return m >= 9.0 and m < 10.2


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


func force_weather(kind: String, time: float) -> void:
	weather_until = maxf(weather_until, time_s + time)
	if weather != kind:
		weather = kind
		weather_changed.emit(weather)


## Dyspozytor po wielkiej awarii zaczyna od linii, na ktorych czeka najwiecej klientow.
func _auto_dispatch() -> void:
	var list: Array = incidents.active.values()
	if disaster.current.get("phase", "") == "hit":
		var weight := {}
		for i in list:
			weight[i.id] = disaster.who_waits(i, self)[2] if i.edge != 0 else 0.0
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return weight[a.id] > weight[b.id])
	for i in list:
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


## Cel gry: co najmniej kilku klientow w kazdym obszarze mapy.
func _tick_finish() -> void:
	if finished_month == 0 and world != null and not world.regions.is_empty() and covered_regions() >= world.regions.size():
		finished_month = month()
		history.note("finish", "Cel gry osiągnięty", self)
		finished.emit()


func covered_regions() -> int:
	var c := 0
	for r in region_units:
		if region_units[r] >= region_goal(r):
			c += 1
	return c


## Ilu klientow trzeba w obszarze, zeby liczyl sie do celu gry.
func region_goal(region: int) -> int:
	if world == null or region < 0 or region >= world.regions.size():
		return B.COVERED_CLIENTS
	return mini(B.COVERED_CLIENTS, int(world.regions[region].units * B.COVERED_SHARE))


## Ile budynkow w obszarze ma juz lacze, a ile jest ich wszystkich.
func buildings_in(region: int) -> int:
	return _region_subs.get(region, 0)


func region_buildings(region: int) -> int:
	if _region_total.is_empty() and world != null:
		for c in world.clients.values().filter(func(v: Dictionary) -> bool: return not v.has("lot")):
			_region_total[c.region] = int(_region_total.get(c.region, 0)) + 1
	return _region_total.get(region, 0)


func mark_dirty() -> void:
	_dirty = true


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


## Obciaza konto bez pytania, takze ponizej zera (kary umowne).
func charge(amount: float, reason: String) -> void:
	money -= amount
	stats.spent += amount
	money_changed.emit(-amount, reason)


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
	var fees := 0.0
	region_units = {}
	_region_subs = {}
	for id in subscribers:
		var s: Dictionary = subscribers[id]
		units += s.units
		if world != null and world.clients.has(id):
			var r: int = world.clients[id].region
			region_units[r] = int(region_units.get(r, 0)) + s.units
			_region_subs[r] = int(_region_subs.get(r, 0)) + 1
		if graph.nodes[s.node].online:
			# Darmowy okres dotyczy internetu, telewizja i telefon sa platne zawsze.
			inc += price_of(s) if time_s >= s.free_until else services_price(s)
			fees += Services.fees_of(s)
	income_month = inc
	client_units = units
	var up: float = fees + services.upkeep()
	var power: float = skills.mult("power", 0.75)
	for c in jobs.crews:
		up += Staff.wage(c.who)
	for n in graph.nodes.values():
		up += B.NODE_UPKEEP.get(n.kind, 0.0) * n.level * (power if n.kind in [B.Kind.HUB, B.Kind.POP] else 1.0)
	for s in subscribers.values():
		if s.has("flats"):
			up += B.CABINET_UPKEEP * s.cab
	for e in graph.edges.values():
		up += e.poles * B.POLE_RENT_MONTH
	serve_month = inc * serve_share()
	upkeep_month = up + serve_month


## Jaka czesc przychodu kosztuje obsluga klientow i lacze do internetu.
func serve_share() -> float:
	return B.SERVE_SHARE * client_units / (client_units + B.SERVE_HALF)


func services_price(s: Dictionary) -> float:
	return Services.income_of(s) * (1.0 + B.VAT if s.kind in B.VAT_KINDS else 1.0)


## Wszystko, co klient placi co miesiac.
func price_of(s: Dictionary) -> float:
	return internet_price(s) + services_price(s)


func internet_price(s: Dictionary) -> float:
	if s.has("big"):
		return s.big.pay
	if s.has("flats"):
		var sum := 0.0
		for i in s.flats.size():
			sum += s.flats[i] * B.FLAT_PRICE[i]
		return sum
	return B.PLANS[s.plan].price * s.units * (1.0 + B.VAT if s.kind in B.VAT_KINDS else 1.0)


# --- klienci ---

func _tick_requests(dt: float) -> void:
	_tick_flats(dt)
	for id in requests.keys():
		if time_s > requests[id].expires and not learning():
			requests.erase(id)
			requests_changed.emit()
	_request_t -= dt * (B.CAMPAIGN_SPEED if time_s < campaign_until else 1.0) * clampf(satisfaction / 75.0, 0.3, 1.3) * rival.demand_factor(self) * skills.mult("demand", 1.2)
	if _request_t > 0.0:
		return
	_request_t = B.REQUEST_EVERY_S * rng.randf_range(0.6, 1.4) / (1.0 + level * 0.06 + client_units / 200.0) / (1.0 + (unlocked.size() - 1) * B.REGION_SPEED)
	if open_requests() < max_requests():
		spawn_request()


## Mieszkancy blokow zglaszaja sie po kolei, gdy szafa w piwnicy dziala.
func _tick_flats(dt: float) -> void:
	_flat_t -= dt * (B.CAMPAIGN_SPEED if time_s < campaign_until else 1.0)
	if _flat_t > 0.0:
		return
	var blocks: Array = subscribers.keys().filter(func(id: int) -> bool:
		var s: Dictionary = subscribers[id]
		return s.has("flats") and graph.nodes[s.node].online and s.wait.size() < flats_limit(s) \
			and s.units + flats_going(s) + s.wait.size() < s.total)
	_flat_t = B.FLAT_EVERY_S * rng.randf_range(0.6, 1.4) / (1.0 + blocks.size() * 0.35)
	if not blocks.is_empty():
		if local_campaign() and rng.randf() < B.LOCAL_SHARE:
			var there: Array = blocks.filter(func(i: int) -> bool: return world.clients[i].region == campaign_region)
			if not there.is_empty():
				blocks = there
		var id: int = blocks[rng.randi() % blocks.size()]
		subscribers[id].wait.append(_random_plan())
		flats_changed.emit(id)


func cabinet_ports(s: Dictionary) -> int:
	return B.CABINET_PORTS[s.cab - 1]


## Mieszkania, do ktorych ekipa juz jedzie albo wlasnie je podlacza.
static func flats_going(s: Dictionary) -> int:
	return s.get("going", []).reduce(func(a: int, b: Array) -> int: return a + b.size(), 0)


## Im wiekszy blok, tym wiecej osob czeka naraz, zeby jeden wyjazd ekipy mial sens.
static func flats_limit(s: Dictionary) -> int:
	return clampi(int(s.total) / 10, B.FLAT_WAITING, 8)


## Zamawia montaz w mieszkaniu. Dopoki ekipa nie zaczela pracy w tym bloku, kolejne mieszkania dolaczaja do wyjazdu.
func connect_flat(building: int) -> bool:
	var s: Dictionary = subscribers[building]
	if s.wait.is_empty():
		return false
	if s.units + flats_going(s) >= cabinet_ports(s):
		message.emit("Szafa w piwnicy nie ma wolnych portów. Rozbuduj ją.", "bad")
		return false
	if not spend(B.FLAT_COST, "Podłączenie mieszkania"):
		return false
	if not s.has("going"):
		s.going = []
	var plan: int = s.wait.pop_front()
	var job: Dictionary = jobs.find_waiting("flats", building)
	if job.is_empty() or s.going.is_empty():
		s.going.append([plan])
		jobs.add_job("service", "flats", building, graph.nodes[s.node].pos, B.FLAT_WORK_S)
	else:
		s.going.back().append(plan)
		job.work += B.FLAT_WORK_S
	flats_changed.emit(building)
	return true


func _flats_done(building: int) -> void:
	if not subscribers.has(building) or subscribers[building].get("going", []).is_empty():
		return
	var s: Dictionary = subscribers[building]
	var plans: Array = s.going.pop_front()
	for p in plans:
		s.flats[p] += 1
		s.units += 1
		earn(B.ACTIVATION_FEE, "Aktywacja")
		add_xp(8)
	_dirty = true
	_sync_block(s)
	message.emit("Montaż w bloku skończony. Podłączone mieszkania: %d." % plans.size(), "good")
	flats_changed.emit(building)


func cabinet_upgrade_cost(s: Dictionary) -> int:
	return B.CABINET_COST[s.cab] if s.cab < B.CABINET_PORTS.size() and cabinet_ports(s) < s.total else 0


## Wieksza szafe tez montuje ekipa serwisowa, jedna naraz.
func upgrade_cabinet(building: int) -> bool:
	var s: Dictionary = subscribers[building]
	var cost := cabinet_upgrade_cost(s)
	if cost == 0 or not jobs.find("szafa", building).is_empty() or not spend(cost, "Rozbudowa szafy"):
		return false
	jobs.add_job("service", "szafa", building, graph.nodes[s.node].pos, B.CABINET_WORK_S)
	flats_changed.emit(building)
	return true


func _cabinet_done(building: int) -> void:
	if not subscribers.has(building) or not subscribers[building].has("flats"):
		return
	var s: Dictionary = subscribers[building]
	if cabinet_upgrade_cost(s) > 0:
		s.cab += 1
	_dirty = true
	message.emit("Szafa w bloku ma teraz %d portów." % cabinet_ports(s), "good")
	flats_changed.emit(building)


func _cancel_block_jobs(building: int) -> void:
	jobs.cancel("flats", building)
	jobs.cancel("szafa", building)


func _sync_block(s: Dictionary) -> void:
	var mbps := 0.0
	for i in s.flats.size():
		mbps += plan_demand_mbps(i, s.flats[i])
	graph.demand[s.node] = mbps + Services.demand_mbps(s)
	graph.nodes[s.node].weight = s.units
	graph.update_home(s.node)


## Przelicza ruch klienta po zmianie jego uslug.
func sync_demand(s: Dictionary) -> void:
	if s.has("flats"):
		_sync_block(s)
	elif not s.has("big"):
		graph.demand[s.node] = plan_demand_mbps(s.plan, s.units) + Services.demand_mbps(s)
		graph.update_home(s.node)


## Zwykle zgloszenia. Nowe budowy maja wlasne tempo i nie blokuja innych klientow.
func open_requests() -> int:
	return requests.keys().filter(func(id: int) -> bool: return world == null or not world.clients.get(id, {}).has("lot")).size()


func max_requests() -> int:
	var more: int = unlocked.size() - 1
	var base := mini(B.MAX_REQUESTS + level / 3 + client_units / B.REQUESTS_PER_CLIENTS + more * B.REGION_REQUESTS, B.REQUESTS_CAP + more * B.REGION_CAP)
	if time_s >= campaign_until:
		return base
	return base + (B.LOCAL_EXTRA if campaign_region >= 0 else B.CAMPAIGN_EXTRA)


func spawn_request() -> int:
	var sources: Array = []
	for n in graph.nodes.values():
		if n.kind != B.Kind.CLIENT and n.online:
			sources.append(n)
	if sources.is_empty() or world == null:
		return 0
	# Bez tego nowy obszar z kilkoma mufami ginalby w losowaniu wsrod setek starych.
	var target := _request_region()
	if target >= 0:
		var there: Array = sources.filter(func(n: Dictionary) -> bool: return n.region == target)
		var got := _spawn_from(there, target) if not there.is_empty() else 0
		if got != 0:
			return got
	return _spawn_from(sources, -1)


func local_campaign() -> bool:
	return campaign_region >= 0 and time_s < campaign_until


## Obszar, z ktorego ma przyjsc nastepne zgloszenie, albo -1, gdy skadkolwiek.
func _request_region() -> int:
	if unlocked.size() < 2:
		return -1
	if local_campaign() and rng.randf() < B.LOCAL_SHARE:
		return campaign_region
	if rng.randf() >= B.BEHIND_SHARE:
		return -1
	var behind: Array = unlocked.filter(func(r: int) -> bool: return int(region_units.get(r, 0)) < region_goal(r) and has_network(r))
	return behind[rng.randi() % behind.size()] if not behind.is_empty() else -1


func has_network(region: int) -> bool:
	return graph.nodes.values().any(func(n: Dictionary) -> bool: return n.kind != B.Kind.CLIENT and n.online and n.region == region)


func _spawn_from(sources: Array, target: int) -> int:
	var ready: Array = sources.filter(func(n: Dictionary) -> bool: return B.SPLIT_PORTS.has(int(n.kind)) and graph.ports_free(n.id) > 0)
	var close := not ready.is_empty() and rng.randf() < B.REQUEST_NEAR_SHARE
	for attempt in 7:
		var local := close and attempt < 3
		var src: Dictionary = ready[rng.randi() % ready.size()] if local else sources[rng.randi() % sources.size()]
		var near: Array = world.clients_near(src.pos, B.REQUEST_NEAR_M if local else B.REQUEST_RANGE_M * (0.45 if attempt < 5 else 1.0))
		var free := near.filter(func(id: int) -> bool:
			return not subscribers.has(id) and not requests.has(id) and not pending.has(id) and not contracts.offers.has(id) and not rival.homes.has(id) \
				and (world.clients[id].region == target if target >= 0 else world.clients[id].region in unlocked))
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
	var loyal: float = skills.mult("loyal", 0.7)
	var sum := 0.0
	var idx := 0
	for id in subscribers.keys():
		var s: Dictionary = subscribers[id]
		idx += 1
		if idx % PARTS == _slice:
			var n: Dictionary = graph.nodes[s.node]
			var d := dt * PARTS
			if not n.online:
				s.sat -= 0.45 * d * loyal
			elif over_nodes.has(s.node):
				s.sat -= 0.22 * d * loyal
			elif n.margin < B.WEAK_MARGIN_DB:
				s.sat = move_toward(s.sat, 60.0, 0.12 * d)
			else:
				s.sat = move_toward(s.sat, 98.0, 0.14 * d)
			s.sat = maxf(s.sat, 0.0)
			if s.sat < B.CHURN_BELOW and rng.randf() < 0.012 * d:
				if s.has("flats"):
					_lose_flat(s)
				else:
					lose_client(id)
					continue
			if s.free_until > 0.0 and time_s >= s.free_until:
				s.free_until = 0.0
				_dirty = true
		sum += s.sat
	satisfaction = sum / subscribers.size() if not subscribers.is_empty() else 75.0


func _lose_flat(s: Dictionary) -> void:
	for i in s.flats.size():
		if s.flats[i] > 0:
			s.flats[i] -= 1
			s.units -= 1
			Services.trim(s)
			s.sat = 45.0
			stats.lost += 1
			_sync_block(s)
			message.emit("Mieszkaniec bloku zrezygnował z powodu słabej usługi.", "bad")
			return


func lose_client(id: int, why := "") -> void:
	var s: Dictionary = subscribers[id]
	subscribers.erase(id)
	_cancel_block_jobs(id)
	for eid in graph.adjacency[s.node].duplicate():
		incidents.forget_edge(eid)
		graph.remove_edge(eid)
		edge_removed.emit(eid)
	graph.remove_node(s.node)
	graph.recompute()
	stats.lost += 1
	client_lost.emit(id)
	reviews.add(id, "gone", self)
	if why != "":
		message.emit(why, "bad")
		return
	message.emit("%s rozwiązuje umowę z powodu słabej usługi." % s.big.name if s.has("big") else "Klient zrezygnował z powodu słabej usługi.", "bad")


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
	return base * (1 + count_nodes([B.Kind.HUB])) if kind == B.Kind.HUB else roundi(base * skills.mult("parts", 0.75))


func pole_cost() -> int:
	return roundi(B.OWN_POLE_COST * skills.mult("parts", 0.75))


## site: pusta dzialka pod HUB (MapData.hub_sites); wtedy cena obejmuje ziemie, a dzialki sa Twoje.
func place_node(kind: int, pos: Vector2, region: int, site := {}) -> int:
	if not region in unlocked:
		message.emit("Ten obszar nie jest jeszcze odblokowany.", "bad")
		return 0
	if level < B.NODE_LEVEL[kind]:
		message.emit("%s odblokujesz na poziomie %d." % [B.KIND_NAME[kind], B.NODE_LEVEL[kind]], "bad")
		return 0
	var mufa := B.SPLIT_PORTS.has(kind)
	if mufa and world.nearest_pole(pos, B.POLE_SNAP_M).is_empty():
		message.emit("Mufa musi wisieć na słupie.", "bad")
		return 0
	if not spend(node_cost(kind) + int(site.get("price", 0)), B.KIND_NAME[kind]):
		return 0
	for p in site.get("parcels", []):
		consents.grant(p, B.Medium.BURIED)
	var first_hub: bool = kind == B.Kind.HUB and count_nodes([B.Kind.HUB]) == 0
	var id := graph.add_node(kind, pos, {
		"region": region, "name": "%s-%02d" % [["HUB", "POP", "M", "M"][kind], count_nodes([2, 3] if mufa else [kind]) + 1],
	})
	if first_hub:
		jobs.base_pos = pos
		for c in jobs.crews:
			c.pos = pos
	# POP wzmacnia mufy obok od razu, bez kabla.
	if kind in [B.Kind.HUB, B.Kind.POP]:
		graph.recompute()
	else:
		graph.changed()
	add_xp(5)
	node_added.emit(id)
	return id


# --- slupy gracza ---

func _sync_poles() -> void:
	if world != null:
		var ready := PackedVector2Array()
		for p in poles.values():
			if p.ready:
				ready.append(p.pos)
		world.own_poles = ready
	poles_changed.emit()


## Dlaczego slup nie moze tu stanac; pusty tekst, gdy moze. Zgode wlasciciela sprawdza place_pole.
func pole_problem(pos: Vector2) -> String:
	if not world.region_at(pos) in unlocked:
		return "Ten obszar jest jeszcze zablokowany."
	match world.obstacle_at(pos, B.POLE_WALL_M):
		"building":
			return "Za blisko budynku."
		"water":
			return "Tu jest woda."
		"rail":
			return "Tu są tory."
	for p in poles.values():
		if p.pos.distance_to(pos) < B.POLE_GAP_M:
			return "Za blisko innego słupa."
	if not world.nearest_pole(pos, B.POLE_GAP_M).is_empty():
		return "Za blisko innego słupa."
	for n in graph.nodes.values():
		if n.kind in [B.Kind.HUB, B.Kind.POP] and n.pos.distance_to(pos) < (B.HUB_HALF_M + 3.0 if n.kind == B.Kind.HUB else B.POLE_GAP_M):
			return "Za blisko stacji."
	return ""


## Prywatne dzialki pod slupem (najwyzej jedna).
func pole_parcels(pos: Vector2) -> Array:
	var p: Dictionary = world.parcel_at(pos)
	return [] if p.is_empty() or p.public else [p.id]


func place_pole(pos: Vector2) -> int:
	var why := pole_problem(pos)
	if why == "" and not consents.missing(pole_parcels(pos), B.Medium.AERIAL).is_empty():
		why = "Najpierw potrzebna jest zgoda właściciela działki."
	if why != "":
		message.emit(why, "bad")
		return 0
	if not spend(pole_cost(), "Słup"):
		return 0
	var id := _next_pole
	_next_pole += 1
	poles[id] = {"pos": pos, "ready": false, "since": 0}
	jobs.add_job("ground", "pole", id, pos, B.POLE_WORK_S)
	poles_changed.emit()
	return id


func pole_near(pos: Vector2, dist: float) -> int:
	var best := 0
	for id in poles:
		var d: float = poles[id].pos.distance_to(pos)
		if d <= dist:
			dist = d
			best = id
	return best


## Kabel starszy od slupa wisi po staremu i z niego nie korzysta.
func uses_pole(id: int, edge: int) -> bool:
	return edge >= poles[id].since


## Co wisi na slupie: nazwa mufy, "kabel" albo pusty tekst.
func pole_load(id: int) -> String:
	var pos: Vector2 = poles[id].pos
	if not poles[id].ready:
		return ""
	for n in graph.nodes.values():
		if B.SPLIT_PORTS.has(int(n.kind)) and n.pos.distance_to(pos) < 2.0:
			return n.name
	for e in graph.edges.values():
		if e.medium != B.Medium.AERIAL or not uses_pole(id, e.id):
			continue
		for i in range(1, e.path.size()):
			if Geometry2D.get_closest_point_to_segment(pos, e.path[i - 1], e.path[i]).distance_to(pos) <= B.POLE_REACH_M:
				return "kabel"
	return ""


func pole_refund(id: int) -> int:
	return int(B.OWN_POLE_COST * B.SALVAGE) if poles[id].ready or jobs.find("pole", id).get("active", false) else B.OWN_POLE_COST


func remove_pole(id: int) -> bool:
	if not poles.has(id) or pole_load(id) != "":
		return false
	var refund := pole_refund(id)
	jobs.cancel("pole", id)
	poles.erase(id)
	earn(refund, "Zwrot za słup")
	_sync_poles()
	return true


## Wymiana splittera w istniejacej mufie, bez ruszania kabli.
func swap_splitter(id: int) -> bool:
	var n: Dictionary = graph.nodes[id]
	if n.kind == B.Kind.SPLIT8:
		if level < B.NODE_LEVEL[B.Kind.SPLIT16]:
			message.emit("Splitter 1:16 odblokujesz na poziomie %d." % B.NODE_LEVEL[B.Kind.SPLIT16], "bad")
			return false
		if not spend(B.SWAP_SPLITTER_COST, "Splitter 1:16"):
			return false
		n.kind = B.Kind.SPLIT16
	elif n.kind == B.Kind.SPLIT16:
		if graph.ports_used(id) > 8:
			message.emit("Zajęte jest więcej niż 8 portów.", "bad")
			return false
		n.kind = B.Kind.SPLIT8
	else:
		return false
	graph.recompute()
	return true


## Koszt trasy przygotowanej przez planer: {length, medium, poles, own_poles, drop}.
static func route_cost(route: Dictionary) -> int:
	var table: Dictionary = B.DROP_COST_M if route.drop else B.CABLE_COST_M
	var c: float = route.length * table[route.medium] * cable_factor
	if route.medium == B.Medium.AERIAL:
		c += route.own_poles * B.OWN_POLE_COST
	return int(ceilf(c / 10.0) * 10.0)


static func build_time(route: Dictionary) -> float:
	var hang := clampf(route.length / B.HANG_MPS, B.HANG_MIN_S, B.HANG_MAX_S)
	return hang if route.medium == B.Medium.AERIAL else hang * B.DIG_FACTOR


## Do nowego domu kabel wchodzi tylko pod ziemia.
func buried_only(node: int) -> bool:
	var n: Dictionary = graph.nodes.get(node, {})
	return not n.is_empty() and n.kind == B.Kind.CLIENT and world != null and world.clients.get(n.ref, {}).has("lot")


func build_edge(x: int, y: int, route: Dictionary) -> int:
	if route.medium == B.Medium.AERIAL and (buried_only(x) or buried_only(y)):
		message.emit("Nowy budynek można podłączyć tylko kablem w ziemi.", "bad")
		return 0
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
	graph.changed()
	edge_added.emit(id)
	return id


func connect_client(client_id: int, splitter: int, route: Dictionary) -> int:
	if not requests.has(client_id):
		message.emit("To zgłoszenie już wygasło.", "bad")
		return 0
	var c: Dictionary = world.clients[client_id]
	var block: bool = c.kind == 1
	var extra: int = B.CABINET_COST[0] if block else 0
	if money < route_cost(route) + extra:
		message.emit("Brakuje %s na przyłącze." % B.money_text(route_cost(route) + extra - money), "bad")
		return 0
	var node := graph.add_node(B.Kind.CLIENT, c.pos, {"ref": client_id, "region": c.region, "block": block})
	var edge := build_edge(splitter, node, route)
	if edge == 0:
		graph.remove_node(node)
		graph.recompute()
		return 0
	if block:
		spend(extra, "Szafa serwerowa w piwnicy")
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
	if job.kind == "guard":
		return
	if job.kind == "flats":
		_flats_done(job.ref)
		return
	if job.kind == "szafa":
		_cabinet_done(job.ref)
		return
	if job.kind == "review":
		maintenance.done(job.ref, self)
		return
	if job.kind == "order":
		orders.helped(job.ref, self)
		return
	if job.kind == "pole":
		if poles.has(job.ref):
			poles[job.ref].ready = true
			poles[job.ref].since = graph.next_id
			add_xp(3)
			_sync_poles()
			message.emit("Słup stoi. Możesz powiesić na nim mufę albo poprowadzić kabel.", "good")
		return
	if not graph.edges.has(job.ref):
		return
	var e: Dictionary = graph.edges[job.ref]
	e.state = NetworkGraph.EdgeState.OK
	if e.replaces != 0:
		_finish_rebuild(e)
		return
	var n: Dictionary = graph.nodes[e.b]
	if n.kind == B.Kind.CLIENT and pending.has(n.ref):
		_activate_client(n)
	else:
		add_xp(4)
		if e.standby:
			message.emit("Linia zapasowa gotowa. Użyjesz jej przy awarii.", "good")
	if not graph.attach_home(n.id):
		graph.recompute()


func _activate_client(n: Dictionary) -> void:
	var c: Dictionary = world.clients[n.ref]
	var p: Dictionary = pending[n.ref]
	pending.erase(n.ref)
	if p.has("big"):
		contracts.start(n.ref, n.id, self)
		client_connected.emit(n.ref)
		return
	if c.kind == 1:
		subscribers[n.ref] = {"node": n.id, "plan": 0, "sat": 80.0, "units": 0, "kind": 1, "free_until": 0.0,
			"flats": [0, 0, 0, 0], "wait": [_random_plan(), _random_plan()], "total": c.units, "cab": 1}
		_sync_block(subscribers[n.ref])
		add_xp(40)
		message.emit("Szafa w piwnicy bloku działa. Podłącz pierwsze mieszkania.", "good")
		client_connected.emit(n.ref)
		return
	var units := 1
	subscribers[n.ref] = {
		"node": n.id, "plan": int(p.plan), "sat": 78.0, "units": units, "kind": c.kind,
		"free_until": time_s + B.FREE_MONTHS * B.MONTH_S if p.free else 0.0,
	}
	graph.demand[n.id] = plan_demand_mbps(p.plan, units)
	earn(B.ACTIVATION_FEE * units, "Aktywacja")
	add_xp(mini(10 * units, 60))
	client_connected.emit(n.ref)


# --- duzi klienci ---

## Osobny kabel do duzego klienta z HUB, POP albo mufy.
func connect_big(id: int, source: int, route: Dictionary) -> int:
	if not contracts.offers.has(id) or contracts.offers[id].state != "signed":
		message.emit("Ta umowa jest już nieaktualna.", "bad")
		return 0
	if pending.has(id):
		message.emit("Kabel do tego klienta jest już w budowie.", "warn")
		return 0
	var c: Dictionary = world.clients[id]
	var node := graph.add_node(B.Kind.CLIENT, c.pos, {"ref": id, "region": c.region, "big": true})
	var edge := build_edge(source, node, route)
	if edge == 0:
		graph.remove_node(node)
		graph.recompute()
		return 0
	pending[id] = {"plan": 0, "free": false, "big": true}
	node_added.emit(node)
	return edge


# --- usuwanie i przebudowa kabli ---

## Kabel jako trasa, tak jak liczy ja planer.
func _route_of(e: Dictionary) -> Dictionary:
	var n: Dictionary = graph.nodes[e.b]
	return {"length": e.length, "medium": e.medium, "own_poles": e.own_poles, "drop": n.kind == B.Kind.CLIENT and not n.big}


## Zwrot po zdjeciu kabla: polowa materialu, a przed rozpoczeciem budowy calosc.
func salvage_of(id: int) -> int:
	var e: Dictionary = graph.edges[id]
	var r := _route_of(e)
	if e.state == NetworkGraph.EdgeState.BUILDING and not jobs.find("edge", id).get("active", false):
		return route_cost(r)
	r.own_poles = 0
	return int(route_cost(r) * B.SALVAGE)


## Ilu klientow zostanie bez internetu po usunieciu kabla (linie zapasowe przejma, co sie da).
func removal_impact(id: int) -> int:
	var e: Dictionary = graph.edges[id]
	if e.state != NetworkGraph.EdgeState.OK:
		return 0
	var before := graph.online_clients()
	graph.set_block_signals(true)
	e.state = NetworkGraph.EdgeState.CUT
	graph.recompute()
	var lost: int = before - graph.online_clients()
	if lost > 0:
		lost -= int(graph.best_backup_for_outage().gain)
	e.state = NetworkGraph.EdgeState.OK
	graph.recompute()
	graph.set_block_signals(false)
	return maxi(lost, 0)


## Czy po usunieciu tego kabla budynek traci jedyne przylacze.
func is_only_line(id: int) -> bool:
	var e: Dictionary = graph.edges[id]
	return e.replaces == 0 and graph.nodes[e.b].kind == B.Kind.CLIENT and graph.inputs_used(e.b) < 2


func remove_cable(id: int) -> bool:
	if not graph.edges.has(id):
		return false
	var e: Dictionary = graph.edges[id]
	var refund := salvage_of(id)
	var only := is_only_line(id)
	var client: Dictionary = graph.nodes[e.b]
	var goal := graph.online_clients() - (int(client.online) * int(client.weight) if only else 0)
	_detach(id)
	if only:
		_release_client(client)
	graph.recompute()
	_promote_backups(goal)
	earn(refund, "Zwrot za kabel")
	_dirty = true
	return true


## Zdejmuje kabel ze wszystkich list. Zaplanowana przebudowa tego kabla staje sie zwykla budowa.
func _detach(id: int) -> void:
	jobs.cancel("edge", id)
	incidents.forget_edge(id)
	for o in graph.edges.values():
		if o.replaces == id:
			o.replaces = 0
	graph.remove_edge(id)
	edge_removed.emit(id)


## Budynek zostaje bez kabla: umowa sie konczy, a niedokonczone przylacze wraca na liste zgloszen.
func _release_client(n: Dictionary) -> void:
	if pending.has(n.ref):
		var p: Dictionary = pending[n.ref]
		pending.erase(n.ref)
		if not p.has("big"):
			add_request(n.ref, int(p.plan), bool(p.free))
	elif subscribers.has(n.ref):
		subscribers.erase(n.ref)
		_cancel_block_jobs(n.ref)
		client_lost.emit(n.ref)
	graph.remove_node(n.id)
	requests_changed.emit()


## Linie zapasowe, ktore po zmianie przywracaja sygnal, staja sie na stale podstawowymi.
func _promote_backups(goal: int) -> void:
	for e in graph.edges.values():
		if e.standby and e.activated:
			var inner: int = e.b if graph.nodes[e.b].feed == e.id else (e.a if graph.nodes[e.a].feed == e.id else 0)
			if inner != 0 and not graph.adjacency[inner].any(func(eid: int) -> bool:
				var o: Dictionary = graph.edges[eid]
				return eid != e.id and not o.standby and o.b == inner):
				e.standby = false
				e.activated = false
				for s in subscribers.values():
					if s.has("big") and int(s.big.auto) == e.id:
						s.big.auto = 0
	for i in 8:
		if graph.online_clients() >= goal:
			break
		var best: Dictionary = graph.best_backup_for_outage()
		if best.edge == 0:
			break
		graph.edges[best.edge].standby = false
		graph.recompute()
		message.emit("Linia zapasowa przejęła ruch i jest teraz podstawową.", "good")
	graph.recompute()


## Dokladana kwota za przebudowe: nowy kabel minus zwrot za stary.
func rebuild_cost(old: int, route: Dictionary) -> int:
	return maxi(0, route_cost(route) - salvage_of(old))


func can_rebuild(id: int) -> bool:
	if not graph.edges.has(id):
		return false
	var e: Dictionary = graph.edges[id]
	return e.state != NetworkGraph.EdgeState.BUILDING and not graph.edges.values().any(func(o: Dictionary) -> bool: return o.replaces == id)


## Buduje nowy kabel w miejsce starego. Stary dziala, dopoki nowy nie jest gotowy. source: wezel poczatkowy (moze byc inny niz dotad).
func rebuild_cable(old: int, source: int, route: Dictionary) -> int:
	if not can_rebuild(old):
		message.emit("Tego kabla nie da się teraz przebudować.", "bad")
		return 0
	var e: Dictionary = graph.edges[old]
	if route.medium == B.Medium.AERIAL and buried_only(e.b):
		message.emit("Nowy budynek można podłączyć tylko kablem w ziemi.", "bad")
		return 0
	if route.medium == B.Medium.BURIED and level < B.BURIED_LEVEL:
		message.emit("Przekopy odblokujesz na poziomie %d." % B.BURIED_LEVEL, "bad")
		return 0
	if source != e.a and graph.ports_free(source) < 1:
		message.emit("%s nie ma wolnych portów." % B.KIND_NAME[int(graph.nodes[source].kind)], "bad")
		return 0
	if not consents.missing(route.parcels, route.medium).is_empty():
		message.emit("Najpierw potrzebna jest zgoda właścicieli działek.", "bad")
		return 0
	if not spend(rebuild_cost(old, route), "Przebudowa kabla"):
		return 0
	var path: PackedVector2Array = route.path
	if path[0].distance_squared_to(graph.nodes[source].pos) > path[path.size() - 1].distance_squared_to(graph.nodes[source].pos):
		path = path.duplicate()
		path.reverse()
	var id := graph.add_edge(source, e.b, route.medium, path, {
		"standby": e.standby, "poles": route.poles, "own_poles": route.own_poles, "replaces": old,
	})
	jobs.add_job("aerial" if route.medium == B.Medium.AERIAL else "ground", "edge", id, path[0], build_time(route), path, not route.drop)
	graph.recompute()
	edge_added.emit(id)
	return id


func _finish_rebuild(e: Dictionary) -> void:
	var old: int = e.replaces
	if graph.edges.has(old):
		var o: Dictionary = graph.edges[old]
		# Przebudowa przecietego kabla konczy tez jego awarie, wiec objazdy przestaja byc potrzebne.
		for i in incidents.active.values():
			if i.edge == old:
				for eid in i.rerouted:
					if graph.edges.has(eid):
						graph.edges[eid].activated = false
		e.standby = o.standby
		e.activated = o.activated
		e.parked = o.parked
		for i in incidents.active.values():
			for list in [i.rerouted, i.parked]:
				var at: int = list.find(old)
				if at >= 0:
					list[at] = e.id
		for s in subscribers.values():
			if s.has("big") and int(s.big.auto) == old:
				s.big.auto = e.id
		_detach(old)
	e.replaces = 0
	add_xp(4)
	message.emit("Nowy kabel działa, stary zdjęty.", "good")
	graph.recompute()


## Usuwa urzadzenie, do ktorego dochodzi najwyzej kabel zasilajacy. HUB tylko wtedy, gdy jest drugi.
func can_remove_node(id: int) -> bool:
	var n: Dictionary = graph.nodes[id]
	if n.kind == B.Kind.CLIENT or graph.ports_used(id) > 0:
		return false
	return n.kind != B.Kind.HUB or count_nodes([B.Kind.HUB]) > 1


func remove_device(id: int) -> bool:
	if not can_remove_node(id):
		return false
	jobs.cancel("review", id)
	var n: Dictionary = graph.nodes[id]
	for i in incidents.active.keys():
		if incidents.active[i].node == id:
			incidents.resolve(i)
	for eid in graph.adjacency[id].duplicate():
		remove_cable(eid)
	graph.remove_node(id)
	graph.recompute()
	earn(B.NODE_COST[n.kind] / 2.0, "Zwrot za sprzęt")
	_dirty = true
	return true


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
	return roundi(table[n.level] * (skills.mult("grow", 0.8) if n.kind == B.Kind.HUB else 1.0) / 100.0) * 100


func upgrade_node(node_id: int) -> bool:
	var cost := upgrade_cost(node_id)
	if cost == 0 or growing.has(node_id) or not spend(cost, "Rozbudowa " + graph.nodes[node_id].name):
		return false
	if graph.nodes[node_id].kind == B.Kind.HUB:
		var t: float = B.HUB_BUILD_S[graph.nodes[node_id].level]
		growing[node_id] = [time_s + t, t]
		graph.topology_changed.emit()
		return true
	graph.nodes[node_id].level += 1
	add_xp(30)
	graph.recompute()
	return true


## Konczy rozbudowe siedziby: dopiero teraz przybywa portow i przepustowosci.
func _tick_growing() -> void:
	for id in growing.keys():
		if not graph.nodes.has(id):
			growing.erase(id)
		elif time_s >= growing[id][0]:
			growing.erase(id)
			graph.nodes[id].level += 1
			add_xp(30)
			graph.recompute()
			history.note("hub%d.%d" % [id, graph.nodes[id].level], "%s: %s" % [graph.nodes[id].name, B.HUB_STAGE[graph.nodes[id].level - 1].to_lower()], self)
			hub_grown.emit(id)
			message.emit("%s: rozbudowa gotowa, poziom %d." % [graph.nodes[id].name, graph.nodes[id].level], "good")


func set_cable_factor(v: float) -> void:
	cable_factor = v


func hire_cost(type: String) -> int:
	var n: int = jobs.count(type) - 1
	return int(B.CREW_HIRE_COST[type] * pow(B.CREW_RISE, mini(n, B.CREW_STEEP)) * pow(B.CREW_RISE_LATE, maxi(0, n - B.CREW_STEEP)))


## Kandydaci do pracy na ten miesiac.
func candidates(type: String) -> Array:
	return Staff.candidates("%s.%s.%d.%d" % [company, type, month(), jobs.crews.size()], jobs.names())


func candidate_cost(type: String, who: Dictionary) -> int:
	return int(round(hire_cost(type) * (1.0 + (Staff.level_of(who) - 1) * B.STAFF_SKILL_PRICE) / 100.0) * 100.0)


func dismiss(id: int) -> bool:
	_dirty = true
	return jobs.dismiss(id)


func hire(type: String, who := {}) -> bool:
	var cost := hire_cost(type) if who.is_empty() else candidate_cost(type, who)
	if jobs.count(type) >= B.CREW_MAX or not spend(cost, "Nowy monter"):
		return false
	jobs.hire(type, who)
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


func campaign_cost(region := -1) -> int:
	return B.CAMPAIGN_COST * level * (B.LOCAL_COST if region >= 0 else 1)


## Reklama w calej sieci albo tylko w jednym obszarze.
func start_campaign(region := -1) -> bool:
	if time_s < campaign_until:
		message.emit("Kampania już trwa.", "warn")
		return false
	if region >= 0 and not has_network(region):
		message.emit("Najpierw zbuduj tam sieć. Bez niej nikt się nie zgłosi.", "bad")
		return false
	if not spend(campaign_cost(region), "Kampania reklamowa"):
		return false
	campaign_region = region
	campaign_until = time_s + B.CAMPAIGN_S
	return true


func unlock_region(index: int) -> bool:
	if index in unlocked or not spend(world.regions[index].cost, "Obszar: " + world.regions[index].name):
		return false
	unlocked.append(index)
	history.note("r%d" % index, "Nowy obszar: " + world.regions[index].name, self)
	add_xp(150)
	region_unlocked.emit(index)
	return true


func _on_incident_started(inc: Dictionary) -> void:
	stats.outages += 1
	if incidents.quiet:
		return
	message.emit(IncidentManager.TITLE[inc.type], "bad")


# --- zapis ---

func to_dict() -> Dictionary:
	return {
		"mode": mode, "company": company, "money": money, "xp": xp, "level": level, "time": time_s,
		"unlocked": unlocked, "subs": _keys_out(subscribers), "requests": _keys_out(requests),
		"pending": _keys_out(pending), "dispatcher": dispatcher, "campaign": campaign_until, "campaign_region": campaign_region, "lesson": lesson,
		"mission": mission_index, "mission_id": Missions.LIST[mission_index].id if mission_index < Missions.LIST.size() else "end", "weather": weather, "weather_until": weather_until, "debt": debt_s, "grant": grant_at,
		"over": over, "stats": stats, "graph": graph.to_dict(), "jobs": jobs.to_dict(),
		"incidents": incidents.to_dict(), "consents": consents.records, "events": events.to_dict(), "contracts": contracts.to_dict(),
		"services": services.to_dict(), "achievements": achievements.to_dict(), "history": history.to_dict(), "maintenance": maintenance.to_dict(), "skills": skills.to_dict(), "reviews": reviews.to_dict(), "disaster": disaster.to_dict(), "growing": _keys_out_list(growing), "finished": finished_month, "rival": rival.to_dict(), "orders": orders.to_dict(), "homes": homes.to_dict(),
		"poles": poles.keys().map(func(id: int) -> Array: return [id, poles[id].pos.x, poles[id].pos.y, int(poles[id].ready), poles[id].since]),
	}


func _keys_out_list(d: Dictionary) -> Array:
	return d.keys().map(func(k: int) -> Array: return [k, d[k][0], d[k][1]])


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


## Po poprawkach mapy czesc budynkow okazuje sie stodolami. Ich przylacza znikaja, a gracz dostaje zwrot.
func _adapt_to_map() -> void:
	if world == null:
		return
	for id in requests.keys():
		if not world.clients.has(id):
			requests.erase(id)
	var refund := 0.0
	for id in subscribers.keys() + pending.keys():
		var known: bool = world.clients.has(id)
		var block: bool = known and world.clients[id].kind == 1
		if known and (not block or subscribers.has(id) and subscribers[id].has("flats")):
			if subscribers.has(id):
				subscribers[id].kind = world.clients[id].kind
				if block:
					subscribers[id].total = maxi(world.clients[id].units, subscribers[id].units)
			continue
		for n in graph.nodes.values():
			if n.kind == B.Kind.CLIENT and n.ref == id:
				graph.remove_node(n.id)
				break
		subscribers.erase(id)
		pending.erase(id)
		refund += 400.0
	map_refund = refund
	money += refund


func from_dict(d: Dictionary) -> void:
	mode = int(d.mode)
	company = str(d.company)
	money = float(d.money)
	xp = int(d.xp)
	level = int(d.level)
	time_s = float(d.time)
	unlocked = (d.unlocked as Array).map(func(v: Variant) -> int: return int(v))
	subscribers = _keys_in(d.subs, ["node", "plan", "units", "kind", "total", "cab"])
	for s in subscribers.values():
		for k in ["flats", "wait", "tv", "tel"]:
			if s.has(k):
				s[k] = (s[k] as Array).map(func(v: Variant) -> int: return int(v))
		if s.has("going"):
			s.going = (s.going as Array).map(func(b: Array) -> Array: return b.map(func(v: Variant) -> int: return int(v)))
	requests = _keys_in(d.requests, ["plan"])
	pending = _keys_in(d.pending, ["plan"])
	dispatcher = bool(d.dispatcher)
	campaign_until = float(d.campaign)
	campaign_region = int(d.get("campaign_region", -1))
	lesson = d.get("lesson", {})
	var m: int = int(d.mission)
	mission_index = Missions.index_of(d.get("mission_id", Missions.OLD_ORDER[m] if m < Missions.OLD_ORDER.size() else "end"))
	weather = str(d.weather)
	weather_until = float(d.weather_until)
	debt_s = float(d.debt)
	grant_at = float(d.get("grant", 0.0))
	over = bool(d.over)
	for k in d.stats:
		stats[k] = d.stats[k] if k in ["earned", "spent"] else int(d.stats[k])
	graph.from_dict(d.graph)
	homes.from_dict(d.get("homes", {}), self)
	_adapt_to_map()
	for s in subscribers.values():
		if s.has("flats"):
			_sync_block(s)
		elif s.has("big"):
			graph.demand[s.node] = s.big.mbps
		else:
			graph.demand[s.node] = plan_demand_mbps(s.plan, s.units) + Services.demand_mbps(s)
	incidents.from_dict(d.incidents)
	poles = {}
	for a in d.get("poles", []):
		poles[int(a[0])] = {"pos": Vector2(a[1], a[2]), "ready": bool(int(a[3])), "since": int(a[4])}
		_next_pole = maxi(_next_pole, int(a[0]) + 1)
	_sync_poles()
	jobs.from_dict(d.jobs, graph)
	consents.records = {}
	for p in d.consents:
		var r: Dictionary = d.consents[p]
		consents.records[p] = {"s": str(r.s), "m": int(r.m), "until": float(r.until), "tries": int(r.tries)}
	rival.from_dict(d.get("rival", {}), self)
	_season = season()
	events.from_dict(d.get("events", {}), self)
	contracts.from_dict(d.get("contracts", {}), self)
	services.from_dict(d.get("services", {}))
	orders.from_dict(d.get("orders", {}), self)
	achievements.from_dict(d.get("achievements", {}))
	finished_month = int(d.get("finished", 0))
	maintenance.from_dict(d.get("maintenance", {}))
	reviews.from_dict(d.get("reviews", {}))
	disaster.from_dict(d.get("disaster", {}))
	growing = {}
	for g in d.get("growing", []):
		growing[int(g[0])] = [float(g[1]), float(g[2])]
	skills.from_dict(d.get("skills", []), self)
	graph.recompute()
	refresh_economy()
	history.from_dict(d.get("history", {}), self)
