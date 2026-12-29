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
	{"id": "finish", "text": "Miej 100 klientów w każdym z 9 obszarów", "kind": "covered", "goal": 9, "reward": 1000000},
]


## Podpowiedz do kazdego rodzaju zadania.
const HOW := {
	"hub": {"steps": ["Dotknij HUB na dole ekranu.", "Dotknij zielonej działki, najlepiej blisko wielu domów.", "Zatwierdź przyciskiem „Postaw”."], "why": "Z centrali wychodzi cały internet. Bez niej nie podłączysz nikogo."},
	"clients": {"steps": ["Powieś mufę na słupie, wokół którego stoi dużo domów.", "Połącz ją kablem z HUB-em albo z inną mufą.", "Poczekaj na pomarańczowe ikony zgłoszeń i dotykaj ich po kolei."], "why": "Każdy klient płaci co miesiąc. Gdy zgłoszeń jest mało, pomaga reklama i więcej muf w nowych miejscach."},
	"splitters": {"steps": ["Dotknij Mufa na dole.", "Dotknij słupa na mapie.", "Połącz mufę kablem. Możesz też ciągnąć kabel od poprzedniej mufy."], "why": "Jedna mufa obsłuży 8 domów w okolicy. Więcej muf to więcej miejsca dla klientów."},
	"repairs": {"steps": ["Poczekaj, aż po lewej pojawi się czerwony alarm.", "Dotknij go i wyślij ekipę serwisową.", "Niektóre kable możesz też zespawać samodzielnie."], "why": "Klienci bez internetu szybko tracą cierpliwość i odchodzą."},
	"backups": {"steps": ["Znajdź dwie działające mufy na końcach różnych linii.", "Wybierz Kabel i dotknij jednej, a potem drugiej.", "W oknie trasy zobaczysz napis o linii zapasowej. Zatwierdź."], "why": "Gdy jedna linia padnie, internet pójdzie drugą, a klienci tego nie zauważą. Jedna z muf musi mieć wolny port."},
	"flats": {"steps": ["Doprowadź kabel do bloku, gdy się zgłosi.", "Dotknij bloku. Zobaczysz, kto czeka na podłączenie.", "Wyślij ekipę przyciskiem „Podłącz”."], "why": "W jednym bloku mieszka wiele rodzin, a kabel z ulicy budujesz tylko raz."},
	"big": {"steps": ["Szukaj na mapie fioletowej teczki.", "Dotknij jej i przyjmij umowę.", "Poprowadź do budynku osobny kabel, zanim minie termin."], "why": "Szkoła albo zakład płaci tyle, co wiele domów naraz."},
	"tv": {"steps": ["Otwórz Usługi na dole ekranu.", "Kup telewizję, gdy będzie Cię na nią stać."], "why": "Obecni klienci dokupują ją sami, więc zarabiasz więcej bez nowych kabli."},
	"regions": {"steps": ["Otwórz Obszary na dole ekranu.", "Kup następny obszar.", "Postaw w nim HUB i pierwsze mufy."], "why": "Nowa miejscowość to setki nowych domów i więcej zgłoszeń naraz."},
	"pops": {"steps": ["Znajdź mufy ze słabym sygnałem, świecą na pomarańczowo.", "Wybierz POP na dole i postaw stację obok nich.", "Mufy w kole wzmocnią się same, bez kabla."], "why": "Im dalej od centrali, tym słabsze światło. POP je odnawia, więc możesz budować dalej."},
	"income": {"steps": ["Podłączaj kolejne domy, bloki i firmy.", "Uruchom telewizję i telefon w menu Usługi.", "Przyjmuj umowy z fioletowych teczek."], "why": "W Statystykach widać, skąd masz pieniądze i ile kosztuje utrzymanie."},
	"covered": {"steps": ["Zbuduj sieć w każdym obszarze.", "W Statystykach sprawdź, gdzie brakuje klientów.", "Zamów reklamę tylko w tym obszarze."], "why": "To cel gry. W Sławęcinie i Siedliskach wystarczą 52 osoby, wszędzie indziej potrzeba 100."},
}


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
