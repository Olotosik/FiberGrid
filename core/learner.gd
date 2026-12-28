extends RefCounted
## Nauka Autopilota na probach: zmienia kilka ustawien, gra i zapamietuje zestawy, ktore wypadaja lepiej.
## Kazdy zestaw gra kilka razy, bo pojedynczy wynik zalezy tez od szczescia.

const FILE := "user://autopilot_nauka.json"
## Zmienia sie po wiekszych zmianach cen albo zasad: stare wyniki przestaja byc porownywalne.
const RULES := 2
const KEEP := 60
const PROVEN := 3
## Wynik liczony po tylu miesiacach, zeby gry dalo sie porownac.
const JUDGE_MONTH := 72

## nazwa: [domyslnie, od, do, opis zmiany w gore, opis zmiany w dol]
const PARAMS := {
	"reserve_start": [4000.0, 500.0, 9000.0, "większy zapas gotówki na początku", "mniejszy zapas gotówki na początku"],
	"reserve_costs": [1.2, 0.2, 3.0, "większy zapas na rachunki", "mniejszy zapas na rachunki"],
	"ready": [14.0, 5.0, 45.0, "więcej muf na zapas", "mniej muf na zapas"],
	"ready_grow": [0.125, 0.04, 0.4, "szybsza rozbudowa muf z liczbą klientów", "wolniejsza rozbudowa muf z liczbą klientów"],
	"payback_node": [26.0, 10.0, 50.0, "mufy, które zwracają się dłużej", "tylko mufy z szybkim zwrotem"],
	"payback_home": [22.0, 8.0, 48.0, "droższe przyłącza do domów", "tylko tanie przyłącza do domów"],
	"payback_big": [12.0, 4.0, 26.0, "dalsze kable do dużych firm", "tylko bliskie duże firmy"],
	"compensation": [1.0, 0.2, 3.0, "częstsze odszkodowania", "rzadsze odszkodowania"],
	"upgrade_at": [0.6, 0.35, 0.8, "późniejsza rozbudowa HUB-ów", "wcześniejsza rozbudowa HUB-ów"],
	"hub_spare": [20000.0, 2000.0, 60000.0, "rzadsze stawianie nowych HUB-ów", "szybsze stawianie nowych HUB-ów"],
	"hub_homes": [45.0, 15.0, 110.0, "HUB-y tylko w gęstej zabudowie", "HUB-y też w luźnej zabudowie"],
	"region_spare": [22000.0, 3000.0, 80000.0, "późniejszy zakup obszarów", "wcześniejszy zakup obszarów"],
	"crew_queue": [2.0, 0.7, 5.0, "późniejsze zatrudnianie", "wcześniejsze zatrudnianie"],
	"crew_share": [0.45, 0.15, 0.95, "lepsi i drożsi pracownicy", "tańsi pracownicy"],
	"ads_share": [0.2, 0.02, 0.6, "częstsza reklama", "rzadsza reklama"],
	"shop_spare": [1.4, 1.02, 3.0, "późniejszy zakup telewizji i telefonu", "wcześniejszy zakup telewizji i telefonu"],
	"site_near": [2.0, 0.3, 4.0, "HUB jak najbliżej pierwszych domów", "HUB mniej zależny od najbliższych domów"],
	"site_far": [0.5, 0.05, 1.5, "HUB w środku dużej okolicy", "HUB mniej zależny od dalszej okolicy"],
}
const SKILLS := ["hang", "demand", "power", "repair", "cable", "consent", "signal", "wear", "dig", "big", "cap", "drive", "parts", "loyal", "grow", "calm"]

var path := FILE
## tryb -> {next, games, entries: [{id, params, change, scores: [], from}], finish}
var modes: Dictionary = {}
var rng := RandomNumberGenerator.new()


func _init(file := FILE) -> void:
	path = file
	rng.randomize()


static func defaults() -> Dictionary:
	var p := {}
	for k in PARAMS:
		p[k] = PARAMS[k][0]
	p["skills"] = SKILLS.duplicate()
	return p


## Uzupelnia braki i pilnuje granic, gdyby plik byl stary albo zmieniony.
static func clean(d: Dictionary) -> Dictionary:
	var p := defaults()
	for k in PARAMS:
		if d.has(k):
			p[k] = clampf(float(d[k]), PARAMS[k][1], PARAMS[k][2])
	var order: Array = []
	for s in d.get("skills", []):
		if s in SKILLS and not s in order:
			order.append(str(s))
	for s in SKILLS:
		if not s in order:
			order.append(s)
	p["skills"] = order
	return p


func mode_data(mode: int) -> Dictionary:
	if not modes.has(mode):
		modes[mode] = {"next": 1, "games": 0, "finish": 0, "entries": [{"id": 0, "params": defaults(), "change": "ustawienia startowe", "scores": []}]}
	return modes[mode]


static func mean(e: Dictionary) -> float:
	return e.scores.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / e.scores.size() if not e.scores.is_empty() else 0.0


## Ostrozna ocena: jedna udana gra jeszcze niczego nie dowodzi.
static func rating(e: Dictionary) -> float:
	return mean(e) * (1.0 - 0.25 / sqrt(e.scores.size())) if not e.scores.is_empty() else -INF


func ranked(mode: int) -> Array:
	var l: Array = mode_data(mode).entries.filter(func(e: Dictionary) -> bool: return not e.scores.is_empty())
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rating(a) > rating(b))
	return l


## Najlepszy sprawdzony zestaw: co najmniej PROVEN gier, zeby nie wygral sam fart.
func best(mode: int) -> Dictionary:
	var l := ranked(mode).filter(func(e: Dictionary) -> bool: return e.scores.size() >= PROVEN)
	return l[0] if not l.is_empty() else first(mode)


func first(mode: int) -> Dictionary:
	return mode_data(mode).entries.filter(func(e: Dictionary) -> bool: return e.id == 0)[0]


## O ile procent najlepszy zestaw wypada lepiej od startowego.
func gain(mode: int) -> int:
	var base := mean(first(mode))
	return roundi((mean(best(mode)) / base - 1.0) * 100.0) if base > 0.0 else 0


## Co zagrac teraz: powtorka obiecujacego zestawu albo nowa proba. busy: id gier w toku.
func next(mode: int, busy: Array = []) -> Dictionary:
	var d := mode_data(mode)
	var top := ranked(mode)
	if first(mode).scores.size() + busy.count(0) < 3:
		return first(mode)
	for e in top.slice(0, 4):
		if e.scores.size() + busy.count(e.id) < (12 if e == top[0] else 4):
			if e.scores.size() + busy.count(e.id) < 3 or rng.randf() < 1.0 / e.scores.size() ** 1.5:
				return e
	var parent: Dictionary = top[mini(int(absf(rng.randfn(0.0, 1.6))), mini(top.size() - 1, 5))]
	var e := mutate(parent.params)
	e.merge({"id": int(d.next), "scores": [], "from": parent.id})
	d.next = int(d.next) + 1
	d.entries.append(e)
	return e


func mutate(from: Dictionary) -> Dictionary:
	var p := clean(from)
	var said: Array = []
	var keys := PARAMS.keys()
	for i in rng.randi_range(1, 3):
		var k: String = keys.pop_at(rng.randi() % keys.size())
		var r: Array = PARAMS[k]
		var step: float = absf(rng.randfn(0.0, 0.3)) + 0.08
		var up := rng.randf() < 0.5
		if p[k] >= r[2] * 0.98:
			up = false
		elif p[k] <= r[1] * 1.02:
			up = true
		p[k] = clampf(p[k] * exp(step if up else -step), r[1], r[2])
		said.append(r[3] if up else r[4])
	if rng.randf() < 0.25:
		var a := rng.randi() % 8
		var s: String = p.skills.pop_at(a + rng.randi() % (p.skills.size() - a))
		p.skills.insert(a, s)
		said.append("ulepszenie „%s” wcześniej" % s)
	return {"params": p, "change": ", ".join(said)}


## found: zestaw, ktorego moze juz nie byc na liscie (gra na zywo wznowiona innego dnia).
func record(mode: int, id: int, score: float, finish := 0, found := {}) -> void:
	var d := mode_data(mode)
	if finish > 0 and (d.finish == 0 or finish < d.finish):
		d.finish = finish
	if score < 0.0:
		return
	if not found.is_empty() and not d.entries.any(func(e: Dictionary) -> bool: return e.id == id):
		d.entries.append({"id": id, "params": clean(found.params), "change": found.change, "scores": [], "from": 0})
	for e in d.entries:
		if e.id == id:
			e.scores.append(snappedf(score, 1.0))
			d.games = int(d.games) + 1
	# Najslabsze wypadaja, startowy zostaje do porownan. Zestawy bez wyniku moga jeszcze grac.
	var l := ranked(mode)
	while l.size() > KEEP:
		var out: Dictionary = l.pop_back()
		if out.id != 0:
			d.entries.erase(out)


## Wartosc firmy: gotowka, kupione obszary i roczny zysk. Za bankructwo zostaje samo to, co przezyla.
static func score(sim: RefCounted) -> float:
	if sim.over:
		return sim.month() * 100.0
	var v: float = maxf(0.0, sim.money) + maxf(0.0, sim.income_month - sim.upkeep_month) * 12.0
	for r in sim.unlocked:
		v += sim.world.regions[r].cost
	return v


func save() -> void:
	var out := {}
	for m in modes:
		out[str(m)] = modes[m]
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"rules": RULES, "modes": out}))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	DirAccess.rename_absolute(path + ".tmp", path)


func load_file() -> void:
	modes = {}
	var from := path if FileAccess.file_exists(path) else path + ".tmp"
	if not FileAccess.file_exists(from):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(from))
	if not d is Dictionary or int(d.get("rules", 0)) != RULES:
		return
	for m in d.get("modes", {}):
		var q: Dictionary = d.modes[m]
		var list: Array = []
		for e in q.get("entries", []):
			list.append({"id": int(e.id), "params": clean(e.params), "change": str(e.change), "scores": e.scores, "from": int(e.get("from", 0))})
		# Proby przerwane przed koncem gry nie maja wyniku, wiec sa zbedne.
		list = list.filter(func(e: Dictionary) -> bool: return e.id == 0 or not e.scores.is_empty())
		if list.any(func(e: Dictionary) -> bool: return e.id == 0):
			modes[int(m)] = {"next": int(q.next), "games": int(q.games), "finish": int(q.get("finish", 0)), "entries": list}


## Tekst do wklejenia w rozmowie: najlepsze zestawy i ich wyniki.
func text() -> String:
	var out := ""
	for m in modes:
		out += "Nauka, tryb %s: gier %d, zysk z nauki %d%%, najszybszy koniec: %d\n" % ["trudny" if m == 1 else "spokojny", modes[m].games, gain(m), modes[m].finish]
		out += "start: %s\n" % str(first(m).scores)
		for e in ranked(m).slice(0, 5):
			out += "#%d %s | %s | %s\n" % [e.id, str(e.scores), e.change, JSON.stringify(e.params)]
	return out
