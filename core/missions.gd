extends RefCounted
## Zadania w kolejnosci. Funkcja progress czyta stan symulacji i zwraca biezaca wartosc.

const LIST := [
	{"id": "hub", "text": "Postaw centralę HUB na wolnej działce", "kind": "hub", "goal": 1, "reward": 500},
	{"id": "c1", "text": "Podłącz pierwszy dom", "kind": "clients", "goal": 1, "reward": 1000},
	{"id": "c6", "text": "Podłącz 6 domów w Skołyszynie", "kind": "clients", "goal": 6, "reward": 2500},
	{"id": "s3", "text": "Zamontuj 3 mufy na słupach", "kind": "splitters", "goal": 3, "reward": 2000},
	{"id": "c15", "text": "Obsługuj 15 klientów", "kind": "clients", "goal": 15, "reward": 4000},
	{"id": "r1", "text": "Usuń pierwszą awarię", "kind": "repairs", "goal": 1, "reward": 2500},
	{"id": "loop", "text": "Zbuduj linię zapasową (pętlę)", "kind": "backups", "goal": 1, "reward": 4000},
	{"id": "c40", "text": "Obsługuj 40 klientów", "kind": "clients", "goal": 40, "reward": 10000},
	{"id": "blok", "text": "Podłącz 5 mieszkań w bloku", "kind": "flats", "goal": 5, "reward": 6000},
	{"id": "big1", "text": "Podłącz pierwszego dużego klienta", "kind": "big", "goal": 1, "reward": 8000},
	{"id": "tv", "text": "Uruchom telewizję w menu Usługi", "kind": "tv", "goal": 1, "reward": 7000},
	{"id": "reg2", "text": "Odblokuj drugą miejscowość", "kind": "regions", "goal": 2, "reward": 10000},
	{"id": "pop", "text": "Uruchom stację POP", "kind": "pops", "goal": 1, "reward": 12000},
	{"id": "c100", "text": "Obsługuj 100 klientów", "kind": "clients", "goal": 100, "reward": 25000},
	{"id": "inc", "text": "Osiągnij 15 000 zł miesięcznie", "kind": "income", "goal": 15000, "reward": 30000},
	{"id": "big4", "text": "Miej 4 umowy z dużymi klientami", "kind": "big", "goal": 4, "reward": 35000},
	{"id": "reg4", "text": "Działaj w 4 obszarach", "kind": "regions", "goal": 4, "reward": 60000},
	{"id": "c400", "text": "Obsługuj 400 klientów", "kind": "clients", "goal": 400, "reward": 120000},
	{"id": "jaslo", "text": "Wejdź do Jasła", "kind": "regions", "goal": 6, "reward": 250000},
	{"id": "c1500", "text": "Obsługuj 1500 klientów", "kind": "clients", "goal": 1500, "reward": 600000},
	{"id": "all", "text": "Połącz całą mapę: 9 obszarów", "kind": "regions", "goal": 9, "reward": 2000000},
	{"id": "finish", "text": "Miej po 10 klientów w każdym z 9 obszarów", "kind": "covered", "goal": 9, "reward": 1000000},
]


## Kolejnosc sprzed wprowadzenia identyfikatorow w zapisie gry.
const OLD_ORDER := ["hub", "c1", "c6", "s3", "c15", "r1", "loop", "c40", "blok", "reg2", "pop", "c100", "inc", "reg4", "c400", "jaslo", "c1500", "all"]


static func index_of(id: String) -> int:
	for i in LIST.size():
		if LIST[i].id == id:
			return i
	return LIST.size()


static func progress(kind: String, sim: RefCounted) -> int:
	match kind:
		"hub":
			return sim.count_nodes([0])
		"pops":
			return sim.count_nodes([1])
		"splitters":
			return sim.count_nodes([2, 3])
		"clients":
			return sim.client_units
		"flats":
			var f := 0
			for s in sim.subscribers.values():
				if s.has("flats"):
					f += s.units
			return f
		"big":
			return sim.subscribers.values().filter(func(s: Dictionary) -> bool: return s.has("big")).size()
		"tv":
			return int(sim.services.owned.tv)
		"covered":
			return sim.covered_regions()
		"repairs":
			return sim.stats.repairs
		"backups":
			var c := 0
			for e in sim.graph.edges.values():
				if e.standby and e.state == 1:
					c += 1
			return c
		"regions":
			return sim.unlocked.size()
		"income":
			return int(sim.income_month)
	return 0
