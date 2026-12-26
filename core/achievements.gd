extends RefCounted
## Osiagniecia. Sprawdzane co dwie sekundy, najwyzej jedno naraz, zeby komunikaty sie nie nakladaly.

const B := preload("res://core/balance.gd")
const Staff := preload("res://core/staff.gd")
const Services := preload("res://core/services.gd")

signal unlocked(a: Dictionary)

const LIST := [
	{"id": "first", "name": "Pierwsze światło", "text": "Podłącz pierwszego klienta", "kind": "clients", "goal": 1, "reward": 200},
	{"id": "splice", "name": "Czysty spaw", "text": "Zespawaj kabel ze stratą poniżej 0,05 dB", "kind": "perfect", "goal": 1, "reward": 800},
	{"id": "splice5", "name": "Ręka chirurga", "text": "Zrób 5 takich spawów", "kind": "perfect", "goal": 5, "reward": 4000},
	{"id": "self10", "name": "Szef w terenie", "text": "Napraw samodzielnie 10 awarii", "kind": "self", "goal": 10, "reward": 4500},
	{"id": "winter", "name": "Pierwsza zima za nami", "text": "Przetrwaj 12 miesięcy", "kind": "months", "goal": 12, "reward": 2500},
	{"id": "loops", "name": "Zawsze w zapasie", "text": "Miej 5 linii zapasowych", "kind": "backups", "goal": 5, "reward": 4500},
	{"id": "block", "name": "Cała klatka", "text": "Podłącz wszystkie mieszkania w jednym bloku", "kind": "block", "goal": 1, "reward": 4500},
	{"id": "smile", "name": "Same uśmiechy", "text": "95% zadowolenia przy co najmniej 50 klientach", "kind": "smile", "goal": 95, "reward": 4500},
	{"id": "c100", "name": "Pierwsza setka", "text": "Obsługuj 100 klientów", "kind": "clients", "goal": 100, "reward": 6000},
	{"id": "calm", "name": "Spokojna setka", "text": "Przez 2 miesiące miej 100 klientów i ani jednej awarii", "kind": "calm", "goal": 300, "reward": 12000},
	{"id": "sko50", "name": "Pół Skołyszyna", "text": "Podłącz połowę budynków w Skołyszynie", "kind": "sko", "goal": 50, "reward": 15000},
	{"id": "sko100", "name": "Cały Skołyszyn", "text": "Podłącz każdy budynek w Skołyszynie", "kind": "sko", "goal": 100, "reward": 75000},
	{"id": "tv50", "name": "Wieczór przed ekranem", "text": "Sprzedaj telewizję 50 klientom", "kind": "tv", "goal": 50, "reward": 6000},
	{"id": "tel50", "name": "Halo, halo", "text": "Sprzedaj telefon 50 klientom", "kind": "tel", "goal": 50, "reward": 4000},
	{"id": "master", "name": "Mistrz w ekipie", "text": "Wyszkol montera do najwyższego poziomu", "kind": "master", "goal": 5, "reward": 8000},
	{"id": "crew10", "name": "Zgrany zespół", "text": "Zatrudniaj 10 monterów", "kind": "crew", "goal": 10, "reward": 8000},
	{"id": "big5", "name": "Poważny partner", "text": "Miej umowy z 5 dużymi klientami", "kind": "big", "goal": 5, "reward": 12000},
	{"id": "events", "name": "Dusza imprezy", "text": "Zdobądź premię za 10 wydarzeń", "kind": "events", "goal": 10, "reward": 9000},
	{"id": "order5", "name": "Złota rączka okolicy", "text": "Wykonaj 5 zleceń specjalnych", "kind": "orders", "goal": 5, "reward": 4000},
	{"id": "order20", "name": "Do zadań specjalnych", "text": "Wykonaj 20 zleceń specjalnych", "kind": "orders", "goal": 20, "reward": 15000},
	{"id": "km", "name": "Kilometry szkła", "text": "Miej 25 km kabli", "kind": "km", "goal": 25, "reward": 15000},
	{"id": "million", "name": "Milioner", "text": "Miej na koncie milion złotych", "kind": "money", "goal": 1000000, "reward": 40000},
	{"id": "c1000", "name": "Tysiąc domów", "text": "Obsługuj 1000 klientów", "kind": "clients", "goal": 1000, "reward": 75000},
	{"id": "map", "name": "Od Skołyszyna po Jasło", "text": "Miej po 10 klientów w każdym z 9 obszarów", "kind": "covered", "goal": 9, "reward": 200000},
]

## id -> miesiac zdobycia
var done: Dictionary = {}
## Ile sekund z rzedu siec ma co najmniej 100 klientow i zadnej awarii.
var calm_s := 0.0
var _t := 0.0


func tick(dt: float, sim: RefCounted) -> void:
	calm_s = calm_s + dt if sim.client_units >= 100 and sim.incidents.active.is_empty() else 0.0
	_t += dt
	if _t < 2.0:
		return
	_t = 0.0
	for a in LIST:
		if not done.has(a.id) and value(a, sim) >= a.goal:
			done[a.id] = sim.month()
			sim.earn(a.reward, "Osiągnięcie: " + a.name)
			sim.add_xp(30)
			unlocked.emit(a)
			return


func value(a: Dictionary, sim: RefCounted) -> int:
	match a.kind:
		"clients":
			return sim.client_units
		"perfect":
			return sim.stats.perfect
		"self":
			return sim.stats.self_repairs
		"orders":
			return sim.stats.orders
		"events":
			return sim.stats.events_won
		"months":
			return sim.month() - 1
		"calm":
			return int(calm_s)
		"money":
			return int(sim.money)
		"crew":
			return sim.jobs.crews.size()
		"covered":
			return sim.covered_regions()
		"smile":
			return int(sim.satisfaction) if sim.client_units >= 50 else 0
		"tv", "tel":
			var c := 0
			for s in sim.subscribers.values():
				c += Services.count(s, a.kind)
			return c
		"master":
			var top := 0
			for c in sim.jobs.crews:
				top = maxi(top, Staff.level_of(c.who))
			return top
		"block":
			for s in sim.subscribers.values():
				if s.has("flats") and s.units >= s.total:
					return 1
			return 0
		"big":
			return sim.subscribers.values().filter(func(s: Dictionary) -> bool: return s.has("big")).size()
		"backups":
			return sim.graph.edges.values().filter(func(e: Dictionary) -> bool: return e.standby and e.state == 1).size()
		"km":
			return int(cable_km(sim))
		"sko":
			var total: int = sim.region_buildings(0)
			return int(100.0 * sim.buildings_in(0) / total) if total > 0 else 0
	return 0


static func cable_km(sim: RefCounted) -> float:
	var m := 0.0
	for e in sim.graph.edges.values():
		if e.state != 0:
			m += e.length
	return m / 1000.0


## Postep w postaci tekstu do listy.
func progress_text(a: Dictionary, sim: RefCounted) -> String:
	var v := mini(value(a, sim), a.goal)
	match a.kind:
		"calm":
			return "%.1f z 2 mies." % (v / B.MONTH_S)
		"money":
			return B.money_text(v)
		"smile", "sko":
			return "%d%%" % v
		"km":
			return "%d z %d km" % [v, a.goal]
		"master":
			return "poziom %d z 5" % v
	return "%d z %d" % [v, a.goal]


func to_dict() -> Dictionary:
	return {"done": done, "calm": calm_s}


func from_dict(d: Dictionary) -> void:
	done = {}
	for id in d.get("done", {}):
		done[str(id)] = int(d.done[id])
	calm_s = float(d.get("calm", 0.0))
