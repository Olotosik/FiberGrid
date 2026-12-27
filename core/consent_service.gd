extends RefCounted
## Zgody wlascicieli dzialek. Numery dzialek sa prawdziwe, wlasciciele zawsze zmysleni,
## a decyzja jest losowana i nie ma zwiazku z rzeczywistymi osobami.

const B := preload("res://core/balance.gd")

signal changed

const FIRST := ["Adam", "Barbara", "Celina", "Dariusz", "Edward", "Felicja", "Grażyna", "Henryk", "Irena", "Józef",
	"Krystyna", "Leon", "Maria", "Norbert", "Olga", "Paweł", "Renata", "Stefan", "Teresa", "Urszula", "Wiktor", "Zofia"]
const LAST := ["Kabelek", "Miedza", "Zagroda", "Sadek", "Brzózka", "Kłosek", "Stodółka", "Łączka", "Potoczek", "Górka",
	"Jabłonka", "Płotek", "Studzienka", "Kopka", "Olszynka", "Wierzbka", "Grządka", "Słupek", "Dróżka", "Kamyk"]

## numer dzialki -> {"s": "yes"/"no", "m": medium, "until": czas ponowienia, "tries": liczba prob}
var bonus := 0.0
var records: Dictionary = {}
var rng := RandomNumberGenerator.new()


static func owner_name(parcel: String) -> String:
	var h := absi(hash(parcel))
	return "%s %s" % [FIRST[h % FIRST.size()], LAST[(h / 97) % LAST.size()]]


## Zgoda na przekop obejmuje tez slupy, ale nie odwrotnie.
func has_consent(parcel: String, medium: int) -> bool:
	var r: Dictionary = records.get(parcel, {})
	return r.get("s", "") == "yes" and int(r.m) >= medium


func is_refused(parcel: String, medium: int) -> bool:
	var r: Dictionary = records.get(parcel, {})
	return r.get("s", "") == "no" and int(r.m) <= medium


func can_ask(parcel: String, medium: int, now: float) -> bool:
	if has_consent(parcel, medium):
		return false
	return not is_refused(parcel, medium) or now >= float(records[parcel].until)


func ask(parcel: String, medium: int, satisfaction: float, now: float) -> bool:
	if has_consent(parcel, medium):
		return true
	if not can_ask(parcel, medium, now):
		return false
	var tries := int(records.get(parcel, {}).get("tries", 0)) + 1
	var chance: float = B.CONSENT_CHANCE[medium] + (satisfaction - 60.0) / 250.0
	var ok := rng.randf() < clampf(chance + bonus, 0.1, 0.95)
	records[parcel] = {"s": "yes" if ok else "no", "m": medium, "until": now + B.CONSENT_RETRY_S, "tries": tries}
	changed.emit()
	return ok


func grant(parcel: String, medium: int) -> void:
	records[parcel] = {"s": "yes", "m": medium, "until": 0.0, "tries": int(records.get(parcel, {}).get("tries", 0))}
	changed.emit()


static func compensation(parcel: String, medium: int) -> int:
	var base := 600 if medium == B.Medium.AERIAL else 1500
	return base + (absi(hash(parcel + "k")) % 9) * 100


func missing(parcels: Array, medium: int) -> Array:
	return parcels.filter(func(p: String) -> bool: return not has_consent(p, medium))
