extends RefCounted
## Monterzy: imiona, doswiadczenie, cechy i placa. Osoby sa zmyslone.

const B := preload("res://core/balance.gd")

## Imiona wybrane przez autora gry; trafiaja sie najczesciej.
const FAVORITE := ["Marcin", "Mateusz", "Rafał", "Michał", "Karol", "Kamil", "Oskar", "Wiesiek", "Łukasz", "Andrzej",
	"Hubert", "Tobiasz", "Daniel", "Wiktor", "Janusz"]
const FIRST := ["Marek", "Tomek", "Bartek", "Grzesiek", "Piotrek", "Wojtek", "Szymon", "Darek", "Janek", "Krzysiek", "Patryk", "Zbyszek",
	"Ola", "Asia", "Magda", "Kasia", "Ania", "Ewa", "Natalia", "Monika"]
const LAST := ["Kabelek", "Drabina", "Przewód", "Śrubka", "Mufka", "Zacisk", "Szpula", "Bednarka", "Gwint", "Cęgi",
	"Wtyczka", "Obejma", "Iskra", "Światełko", "Splot", "Klamra"]
const TITLES := [["Praktykant", "Praktykantka"], ["Monter", "Monterka"], ["Starszy monter", "Starsza monterka"],
	["Specjalista", "Specjalistka"], ["Mistrz", "Mistrzyni"]]
const TRAITS := {
	"": ["", ""],
	"driver": ["Szybki kierowca", "dojeżdża o 40% szybciej"],
	"handy": ["Złota rączka", "pracuje o dodatkowe 10% szybciej"],
	"learner": ["Bystra głowa", "uczy się o połowę szybciej"],
}


static func is_woman(who: Dictionary) -> bool:
	return str(who.first).ends_with("a")


static func full_name(who: Dictionary) -> String:
	return "%s %s" % [who.first, who.last]


## Trzech kandydatow do pracy. Ten sam zestaw do konca miesiaca, wiec nie da sie losowac bez konca.
static func candidates(seed_text: String, taken: Array) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash(seed_text)
	var out: Array = []
	var names := taken.duplicate()
	for i in 3:
		var w := person(r, names, [1, 1 + r.randi() % 2, 2 + r.randi() % 2][i])
		names.append(full_name(w))
		out.append(w)
	return out


static func person(r: RandomNumberGenerator, taken: Array, skill: int) -> Dictionary:
	var w := {}
	for attempt in 30:
		var pool: Array = FAVORITE if r.randf() < 0.7 else FIRST
		w = {"first": pool[r.randi() % pool.size()], "last": LAST[r.randi() % LAST.size()]}
		if not full_name(w) in taken:
			break
	w.trait = ["", "", "driver", "handy", "learner"][r.randi() % 5]
	w.exp = float(B.STAFF_EXP[skill - 1])
	w.jobs = 0
	return w


static func level_of(who: Dictionary) -> int:
	var l := 1
	while l < B.STAFF_EXP.size() and float(who.exp) >= B.STAFF_EXP[l]:
		l += 1
	return l


static func title(who: Dictionary) -> String:
	return TITLES[level_of(who) - 1][int(is_woman(who))]


## Postep do nastepnego poziomu, 0-1.
static func progress(who: Dictionary) -> float:
	var l := level_of(who)
	if l >= B.STAFF_EXP.size():
		return 1.0
	return (float(who.exp) - B.STAFF_EXP[l - 1]) / (B.STAFF_EXP[l] - B.STAFF_EXP[l - 1])


## Mnoznik szybkosci pracy.
static func pace(who: Dictionary) -> float:
	return 1.0 + (level_of(who) - 1) * B.STAFF_PACE + (0.1 if who.trait == "handy" else 0.0)


static func drive(who: Dictionary) -> float:
	return 1.4 if who.trait == "driver" else 1.0


static func wage(who: Dictionary) -> float:
	return B.CREW_WAGE_MONTH + (level_of(who) - 1) * B.STAFF_RAISE
