extends RefCounted
## Drzewko rozwoju firmy: cztery galezie, w kazdej ulepszenia po kolei. Punkt za kazdy poziom od trzeciego.

const FIRST_LEVEL := 3
const RESET_COST := 2500

## [id, nazwa, opis]; kolejnosc w galezi to kolejnosc odblokowania.
const TREE := {
	"build": {"name": "Budowa", "icon": "shovel", "items": [
		["hang", "Zgrana brygada", "Wieszanie kabla o 20% szybsze"],
		["cable", "Kabel z hurtowni", "Kable tańsze o 12%"],
		["dig", "Nowa koparka", "Prace w ziemi i słupy o 30% szybsze"],
		["parts", "Własny magazyn", "Mufy, POP-y i słupy tańsze o 25%"]]},
	"service": {"name": "Serwis", "icon": "wrench", "items": [
		["repair", "Części pod ręką", "Naprawy i przeglądy o 25% szybsze"],
		["wear", "Dobre osłony", "Linie starzeją się o 30% wolniej"],
		["drive", "Lepsze auta", "Ekipy dojeżdżają o 25% szybciej"],
		["calm", "Monitoring sieci", "Awarii jest o 20% mniej"]]},
	"client": {"name": "Klienci", "icon": "people", "items": [
		["demand", "Dobra opinia", "Zgłoszenia przychodzą o 20% częściej"],
		["consent", "Dobry sąsiad", "Właściciele częściej się zgadzają (+15%)"],
		["big", "Dział handlowy", "Duzi klienci płacą o 12% więcej"],
		["loyal", "Stała obsługa", "Zadowolenie spada o 30% wolniej"]]},
	"net": {"name": "Sieć", "icon": "wifi", "items": [
		["power", "Oszczędny prąd", "Utrzymanie HUB-ów i POP-ów tańsze o 25%"],
		["signal", "Mocniejszy laser", "Sygnał mocniejszy o 1,5 dB"],
		["cap", "Szybsze karty", "HUB i POP obsłużą o 25% więcej ruchu"],
		["grow", "Projekt z szuflady", "Rozbudowa siedziby tańsza o 20%"]]},
}

signal changed

var owned: Dictionary = {}


func has(id: String) -> bool:
	return owned.has(id)


## Mnoznik: k, gdy ulepszenie kupione, inaczej 1.
func mult(id: String, k: float) -> float:
	return k if owned.has(id) else 1.0


func total(level: int) -> int:
	return maxi(0, level - FIRST_LEVEL + 1)


func points(level: int) -> int:
	return maxi(0, total(level) - owned.size())


## Nastepne ulepszenie w galezi albo pusty tekst, gdy wszystkie sa kupione.
func next_in(branch: String) -> String:
	for i in TREE[branch].items:
		if not owned.has(i[0]):
			return i[0]
	return ""


func can_take(id: String, level: int) -> bool:
	return points(level) > 0 and TREE.keys().any(func(b: String) -> bool: return next_in(b) == id)


func take(id: String, sim: RefCounted) -> bool:
	if not can_take(id, sim.level):
		return false
	owned[id] = true
	apply(sim)
	changed.emit()
	return true


func reset_cost() -> int:
	return RESET_COST * owned.size()


func reset(sim: RefCounted) -> bool:
	if owned.is_empty() or not sim.spend(reset_cost(), "Zmiana rozwoju firmy"):
		return false
	owned.clear()
	apply(sim)
	changed.emit()
	return true


## Przekazuje premie tam, gdzie liczy sie wynik. Wywolywane po kazdej zmianie i po wczytaniu gry.
func apply(sim: RefCounted) -> void:
	sim.jobs.pace_mult = {"aerial": mult("hang", 1.2), "ground": mult("dig", 1.3), "service": mult("repair", 1.25)}
	sim.jobs.drive_mult = mult("drive", 1.25)
	sim.set_cable_factor(mult("cable", 0.88))
	sim.graph.extra_db = 1.5 if has("signal") else 0.0
	sim.graph.cap_mult = mult("cap", 1.25)
	sim.incidents.rate_mult = mult("calm", 0.8)
	sim.consents.bonus = 0.15 if has("consent") else 0.0
	sim.graph.recompute()
	sim.mark_dirty()


func to_dict() -> Array:
	return owned.keys()


func from_dict(d: Array, sim: RefCounted) -> void:
	owned = {}
	var known: Array = []
	for b in TREE.values():
		for i in b.items:
			known.append(i[0])
	for id in d:
		if str(id) in known:
			owned[str(id)] = true
	apply(sim)
