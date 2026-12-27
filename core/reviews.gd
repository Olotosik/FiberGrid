extends RefCounted
## Opinie klientow. Kazda ma prawdziwy powod: stan lacza, awarie, sygnal albo dlugi spokoj.

const B := preload("res://core/balance.gd")
const Staff := preload("res://core/staff.gd")
const KEEP := 40
const EVERY_S := [22.0, 48.0]
## Tyle opinii liczy sie do sredniej.
const RECENT := 30

const TEXTS := {
	"down": [1, ["Znowu nie mam internetu. Dzieci nie mają jak odrobić lekcji.", "Internet padł i cisza. Kiedy to naprawicie?", "Brak sygnału, a ja pracuję z domu. Tak się nie da."]],
	"slow": [2, ["Wieczorem film się zacina co chwilę.", "Miało być szybko, a strony otwierają się wieki.", "Jak wszyscy wrócą z pracy, internet ledwo dycha."]],
	"weak": [3, ["Działa, ale czasem przerywa.", "Bywa różnie, raz szybko, raz wolno.", "Nie jest źle, ale sygnał mógłby być mocniejszy."]],
	"fixed": [4, ["Była awaria, ale naprawili sprawnie.", "Kabel zerwało, ekipa przyjechała i po kłopocie.", "Przerwa była, ale ktoś się tym zajął. Szanuję."]],
	"new": [5, ["Podłączyli dziś. Panowie posprzątali po sobie.", "Nareszcie światłowód! Montaż poszedł gładko.", "Pierwszy dzień i już widać różnicę."]],
	"good": [5, ["Od miesięcy działa bez zarzutu.", "Zapomniałem, że internet może się zacinać.", "Polecam sąsiadom, nic nie przerywa.", "Wnuki przyjeżdżają chętniej, odkąd jest światłowód."]],
	"fine": [4, ["Wszystko w porządku, działa.", "Bez problemów, cena uczciwa.", "Jest dobrze, oby tak dalej."]],
	"gone": [1, ["Rezygnuję. Za dużo przerw.", "Zmieniam firmę, mam dość czekania na naprawę."]],
	"hero": [5, ["Po tej nawałnicy internet wrócił szybciej, niż się spodziewałem. Brawo!", "Pół wsi bez kabli, a oni w parę godzin wszystko naprawili."]],
	"late": [2, ["Zgłosiłem się i nikt nie przyjechał.", "Czekałem na podłączenie, aż mi przeszła ochota."]],
}

signal added(review: Dictionary)

## Od najnowszej: {m, id, who, stars, text, why}
var list: Array = []
var rng := RandomNumberGenerator.new()
var _next := 60.0
## Klient -> czas ostatniej naprawy po przerwie.
var _was_down: Dictionary = {}


func tick(dt: float, sim: RefCounted) -> void:
	_next -= dt
	if _next > 0.0 or sim.subscribers.is_empty():
		return
	_next = rng.randf_range(EVERY_S[0], EVERY_S[1])
	var ids: Array = sim.subscribers.keys()
	var id: int = ids[rng.randi() % ids.size()]
	# Niezadowoleni pisza chetniej.
	for i in 3:
		var other: int = ids[rng.randi() % ids.size()]
		if sim.subscribers[other].sat < sim.subscribers[id].sat:
			id = other
	add(id, reason(id, sim), sim)


func reason(id: int, sim: RefCounted) -> String:
	var s: Dictionary = sim.subscribers[id]
	var n: Dictionary = sim.graph.nodes[s.node]
	if not n.online:
		_was_down[id] = sim.time_s
		return "down"
	var up: int = sim.graph.root_of(s.node)
	if up != 0 and sim.incidents.is_overloaded(up):
		return "slow"
	if n.margin < B.WEAK_MARGIN_DB:
		return "weak"
	if sim.time_s - float(_was_down.get(id, -1e9)) < B.MONTH_S * 1.5:
		_was_down.erase(id)
		return "fixed"
	return "good" if s.sat >= 92.0 else "fine"


func add(id: int, why: String, sim: RefCounted) -> void:
	var t: Array = TEXTS[why]
	var lines: Array = t[1].filter(func(x: String) -> bool: return not list.slice(0, 6).any(func(r: Dictionary) -> bool: return r.text == x))
	if lines.is_empty():
		lines = t[1]
	var c: Dictionary = sim.world.clients.get(id, {}) if sim.world != null else {}
	var r := RandomNumberGenerator.new()
	r.seed = hash("klient%d" % id)
	var who: String = sim.subscribers[id].big.name if sim.subscribers.has(id) and sim.subscribers[id].has("big") else Staff.full_name(Staff.person(r, [], 1))
	list.push_front({"m": sim.month(), "id": id, "who": who, "stars": int(t[0]), "text": lines[rng.randi() % lines.size()], "why": why, "place": sim.history.place_of(c.parcel) if c.has("parcel") else ""})
	list.resize(mini(list.size(), KEEP))
	added.emit(list[0])


## Srednia gwiazdek z ostatnich opinii; 0, gdy jeszcze ich nie ma.
func average() -> float:
	var last := list.slice(0, RECENT)
	if last.is_empty():
		return 0.0
	return last.reduce(func(a: float, r: Dictionary) -> float: return a + r.stars, 0.0) / last.size()


func to_dict() -> Dictionary:
	return {"list": list}


func from_dict(d: Dictionary) -> void:
	list = []
	for r in d.get("list", []):
		list.append({"m": int(r.m), "id": int(r.id), "who": str(r.who), "stars": int(r.stars), "text": str(r.text), "why": str(r.why), "place": str(r.get("place", ""))})
