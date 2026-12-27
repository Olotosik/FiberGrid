extends RefCounted
## Kronika firmy: stan na koniec kazdego miesiaca i wazne daty.

const B := preload("res://core/balance.gd")
const Services := preload("res://core/services.gd")

## Obreb ewidencyjny (poczatek numeru dzialki) -> miejscowosc.
const PLACES := {
	"180509_2.0001": "Bączal Dolny", "180509_2.0002": "Bączal Górny", "180509_2.0003": "Harklowa", "180509_2.0005": "Kunowa",
	"180509_2.0007": "Lisów", "180509_2.0008": "Przysieki", "180509_2.0009": "Pusta Wola", "180509_2.0010": "Siedliska Sławęcińskie",
	"180509_2.0012": "Skołyszyn", "180509_2.0013": "Sławęcin", "180504_2.0003": "Brzyście", "180504_2.0005": "Gorajowice",
	"180504_2.0006": "Jareniówka", "180504_2.0008": "Łaski", "180504_2.0011": "Opacie", "180504_2.0013": "Sobniów",
	"180504_2.0015": "Trzcinica", "180504_2.0017": "Wolica",
}
const CLIENTS := [10, 50, 100, 250, 500, 1000, 2000, 3000, 5000]
## Stary zapis nie ma kroniki, ale zna miesiace osiagniec.
const FROM_ACHIEVEMENTS := {"first": ["first", "Pierwszy klient"], "c100": ["c100", "100 klientów"], "c1000": ["c1000", "1000 klientów"]}

## [miesiac, klienci, przychod, utrzymanie, stan konta]
var months: Array = []
## [miesiac, id, tekst], od najstarszych.
var dates: Array = []
var _known: Dictionary = {}
var _month := 0
var _income := 0.0
var _costs := 0.0
var _units := -1


static func place_of(parcel: String) -> String:
	if parcel.begins_with("180501_1"):
		return "Jasło"
	return PLACES.get(parcel.get_slice(".", 0) + "." + parcel.get_slice(".", 1), "")


## Nazwa miejscowosci w tym punkcie mapy.
static func place_near(pos: Vector2, map: RefCounted) -> String:
	var ids: Array = map.clients_near(pos, 150.0) if map != null else []
	for id in ids:
		var n := place_of(map.clients[id].parcel)
		if n != "":
			return n
	return map.regions[map.region_at(pos)].name if map != null and map.region_at(pos) >= 0 else "okolica"


func start(sim: RefCounted) -> void:
	_month = sim.month()


func note(id: String, text: String, sim: RefCounted) -> void:
	if _known.has(id):
		return
	_known[id] = true
	dates.append([sim.month(), id, text])


func tick(dt: float, sim: RefCounted) -> void:
	_income += sim.income_month * dt / B.MONTH_S
	_costs += sim.upkeep_month * dt / B.MONTH_S
	if sim.client_units != _units:
		_units = sim.client_units
		for n in CLIENTS:
			if _units >= n:
				note("c%d" % n, "%d klientów" % n, sim)
	var m: int = sim.month()
	if _month == 0:
		_month = m
	if m != _month:
		months.append([_month, sim.client_units, roundi(_income), roundi(_costs), roundi(sim.money)])
		_month = m
		_income = 0.0
		_costs = 0.0


## Nowy klient: pierwszy w firmie, w miejscowosci, pierwszy blok i pierwsza duza umowa.
func client(id: int, sim: RefCounted) -> void:
	note("first", "Pierwszy klient", sim)
	var s: Dictionary = sim.subscribers.get(id, {})
	if s.has("flats"):
		note("block", "Pierwszy blok w sieci", sim)
	if s.has("big"):
		note("big", "Pierwsza duża umowa: %s" % s.big.name, sim)
	var place := place_of(sim.world.clients[id].parcel)
	if place != "":
		note("p" + place, "Pierwszy klient w miejscowości %s" % place, sim)


## Najlepszy miesiac: ten z najwyzszym zyskiem.
func best() -> Array:
	var b: Array = []
	for m in months:
		if b.is_empty() or m[2] - m[3] > b[2] - b[3]:
			b = m
	return b


func to_dict() -> Dictionary:
	return {"months": months, "dates": dates, "month": _month, "income": _income, "costs": _costs}


func from_dict(d: Dictionary, sim: RefCounted) -> void:
	months = []
	dates = []
	_known = {}
	for m in d.get("months", []):
		months.append((m as Array).map(func(v: Variant) -> int: return int(v)))
	for e in d.get("dates", []):
		dates.append([int(e[0]), str(e[1]), str(e[2])])
		_known[str(e[1])] = true
	_month = int(d.get("month", sim.month()))
	_income = float(d.get("income", 0.0))
	_costs = float(d.get("costs", 0.0))
	if d.is_empty():
		_adopt(sim)


## Zapis sprzed kroniki: znane daty bierzemy z osiagniec, reszta zostaje pominieta, zeby nie zmyslac miesiecy.
func _adopt(sim: RefCounted) -> void:
	for a in FROM_ACHIEVEMENTS:
		if sim.achievements.done.has(a):
			var e: Array = FROM_ACHIEVEMENTS[a]
			_known[e[0]] = true
			dates.append([sim.achievements.done[a], e[0], e[1]])
	if sim.finished_month > 0:
		dates.append([sim.finished_month, "finish", "Cel gry osiągnięty"])
		_known["finish"] = true
	dates.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if not sim.subscribers.is_empty():
		_known["first"] = true
	for n in CLIENTS:
		if sim.client_units >= n:
			_known["c%d" % n] = true
	for id in sim.subscribers:
		var s: Dictionary = sim.subscribers[id]
		if s.has("flats"):
			_known["block"] = true
		if s.has("big"):
			_known["big"] = true
		if sim.world.clients.has(id):
			_known["p" + place_of(sim.world.clients[id].parcel)] = true
	for i in sim.unlocked:
		_known["r%d" % i] = true
	for k in ["tv", "tel"]:
		if sim.services.owned[k]:
			_known[k] = true
	if sim.month() > 1:
		note("start", "Początek kroniki", sim)
