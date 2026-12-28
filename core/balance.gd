extends RefCounted
## Wszystkie liczby do strojenia rozgrywki w jednym miejscu.

enum Kind { HUB, POP, SPLIT8, SPLIT16, CLIENT }
enum Medium { AERIAL, BURIED }
enum Mode { CALM, HARD }

const KIND_NAME := {
	Kind.HUB: "Centrala HUB", Kind.POP: "Stacja POP", Kind.SPLIT8: "Mufa 1:8",
	Kind.SPLIT16: "Mufa 1:16", Kind.CLIENT: "Przyłącze",
}
const MEDIUM_NAME := { Medium.AERIAL: "po słupach", Medium.BURIED: "przekop" }

# --- optyka (GPON klasy B+) ---
const OPTICAL_BUDGET_DB := 28.0
const FIBER_DB_PER_KM := 0.35
const SPLICE_DB := 0.1
const SPLICE_EVERY_M := 500.0
const CONNECTOR_DB := 0.5
const SPLIT_LOSS := { Kind.SPLIT8: 10.5, Kind.SPLIT16: 13.8 }
const WEAK_MARGIN_DB := 2.0
## Strata na przelocie do nastepnej mufy: idzie nia prawie cale wlokno, dopiero dom dostaje czesc ze splittera.
const CHAIN_LOSS := { Kind.SPLIT8: 3.0, Kind.SPLIT16: 4.5 }
## POP sam wzmacnia mufy w tym promieniu, bez kabla.
const POP_RANGE_M := 120.0

# --- wezly ---
const SPLIT_PORTS := { Kind.SPLIT8: 8, Kind.SPLIT16: 16 }
const HUB_PORTS := [4, 8, 16, 32, 64]
const HUB_CAPACITY_GBPS := [2.5, 10.0, 40.0, 160.0, 1200.0]
const HUB_UPGRADE_COST := [0, 15000, 60000, 250000, 900000]
const POP_PORTS := [8, 16, 32, 64]
const POP_CAPACITY_GBPS := [10.0, 40.0, 160.0, 600.0]
const POP_UPGRADE_COST := [0, 30000, 120000, 450000]
const NODE_COST := { Kind.HUB: 8000, Kind.POP: 25000, Kind.SPLIT8: 600, Kind.SPLIT16: 1100 }
const NODE_UPKEEP := { Kind.HUB: 60.0, Kind.POP: 80.0, Kind.SPLIT8: 1.0, Kind.SPLIT16: 2.0 }
const NODE_LEVEL := { Kind.HUB: 1, Kind.SPLIT8: 1, Kind.SPLIT16: 2, Kind.POP: 4 }

# --- trasy ---
const CABLE_COST_M := { Medium.AERIAL: 6.0, Medium.BURIED: 22.0 }
const DROP_COST_M := { Medium.AERIAL: 2.0, Medium.BURIED: 9.0 }
const OWN_POLE_COST := 350
## Slupy stawiane recznie: czas pracy, najmniejszy odstep od innego slupa, odstep od budynku i zwrot przy zdjeciu.
const POLE_WORK_S := 14.0
## Wieszanie kabla na slupach w metrach na sekunde. Kopanie tej samej trasy trwa DIG_FACTOR razy dluzej.
const HANG_MPS := 7.3
const HANG_MIN_S := 6.0
const HANG_MAX_S := 170.0
const DIG_FACTOR := 3.0
const POLE_GAP_M := 8.0
const POLE_WALL_M := 1.5
## Kabel korzysta ze slupa, ktory stoi nie dalej od trasy.
const POLE_REACH_M := 9.0
const POLE_SPACING_M := 40.0
const POLE_RENT_MONTH := 0.5
const MAX_DROP_M := 260.0
const BURIED_LEVEL := 2

# --- klienci ---
const MONTH_S := 150.0
## Tempo gry przy predkosci 1x.
const TIME_SCALE := 0.8
const PLANS := [
	{"name": "100 Mb/s", "down": 100, "up": 50, "price": 49, "level": 1},
	{"name": "300 Mb/s", "down": 300, "up": 100, "price": 59, "level": 2},
	{"name": "600 Mb/s", "down": 600, "up": 200, "price": 69, "level": 4},
	{"name": "1000 Mb/s", "down": 1000, "up": 300, "price": 99, "level": 6},
]
const ACTIVATION_FEE := 50
## Firmy (2) i zaklady (3) placa cennik plus VAT.
const VAT := 0.23
const VAT_KINDS := [2, 3]

# --- mufa i blok ---
## Mufa musi wisiec na istniejacym slupie; tyle metrow moze sie roznic polozenie.
const POLE_SNAP_M := 1.5
const SWAP_SPLITTER_COST := 650
const CABINET_PORTS := [8, 16, 32, 64, 128]
const CABINET_COST := [4000, 3000, 6000, 12000, 20000]
const CABINET_UPKEEP := 35.0
const FLAT_COST := 250
## Abonament w bloku dla kolejnych pakietow z PLANS: taniej niz w domu, bo klientow jest duzo naraz.
const FLAT_PRICE := [35, 42, 49, 69]
const FLAT_EVERY_S := 19.0
const FLAT_WAITING := 3
## Montaz przez ekipe serwisowa: jeden wyjazd obejmuje wszystkie zamowione mieszkania w bloku.
const FLAT_WORK_S := 8.0
const CABINET_WORK_S := 24.0
const PEAK_USAGE := 0.09
const REQUEST_RANGE_M := 420.0
const REQUEST_EVERY_S := 42.0
## Wiekszosc zgloszen przychodzi z okolicy muf z wolnymi portami.
const REQUEST_NEAR_M := 140.0
const REQUEST_NEAR_SHARE := 0.8
const REQUEST_LIFETIME_S := 420.0

# --- budowy nowych domow ---
const HOME_FIRST_S := 480.0 * TIME_SCALE
## Prawdziwe sekundy przy predkosci 1x: nowa budowa rusza co 8-10 minut grania.
const HOME_EVERY_S := 540.0 * TIME_SCALE
const HOME_BUILD_S := 360.0 * TIME_SCALE
## Osiedle: kolejne domy koncza sie co ESTATE_STEP_S.
const ESTATE_BUILD_S := 600.0 * TIME_SCALE
const ESTATE_STEP_S := 45.0 * TIME_SCALE
const BLOCK_BUILD_S := 720.0 * TIME_SCALE
const ESTATE_CHANCE := 0.25
const BLOCK_CHANCE := 0.125
const HOME_MIN_CLIENTS := 4
const HOME_NEAR_M := 500.0

# --- konkurencja (tylko tryb trudny) ---
const RIVAL_START_S := 600.0
const RIVAL_MIN_CLIENTS := 8
const RIVAL_EVERY_S := 80.0
## Klient, ktory czeka dluzej, moze pojsc do konkurencji.
const RIVAL_WAIT_S := 170.0
const RIVAL_TAKE_CHANCE := 0.55
const RIVAL_SAD_BELOW := 45.0
const RIVAL_LOYAL_ABOVE := 80.0
const RIVAL_MAX_SHARE := 0.12
const RIVAL_CONTRACT_MONTHS := 6.0
const RIVAL_OFFER_COST := 300
const RIVAL_PROMO_EVERY_S := 600.0
const RIVAL_PROMO_S := 110.0
const RIVAL_PROMO_DEMAND := 0.55

## Ile zgloszen moze czekac naraz: start, przyrost na poziom i na klientow, sufit.
const MAX_REQUESTS := 2
const REQUESTS_PER_CLIENTS := 150
const REQUESTS_CAP := 12
## Kazdy kolejny obszar to wiecej zgloszen: naraz na mapie, w limicie i ich tempo.
const REGION_REQUESTS := 2
const REGION_CAP := 3
const REGION_SPEED := 0.15
const CHURN_BELOW := 22.0

# --- ekipy ---
const CREW_NAME := { "aerial": "Ekipa słupowa", "ground": "Ekipa ziemna", "service": "Ekipa serwisowa" }
const CREW_HIRE_COST := { "aerial": 6000, "ground": 9000, "service": 7000 }
const CREW_WAGE_MONTH := 40.0
const CREW_SPEED_MPS := 24.0
## Najdluzszy dojazd: dalej auto jedzie szybciej, zeby awaria nie czekala w nieskonczonosc.
const CREW_DRIVE_MIN_S := 2.0
const CREW_DRIVE_MAX_S := 38.0
const JOB_TRAVEL_S := 11.0
const CREW_MAX := 10
## Kazda kolejna osoba w ekipie kosztuje wiecej: do CREW_STEEP osob szybko, potem lagodnie.
const CREW_RISE := 1.7
const CREW_STEEP := 4
const CREW_RISE_LATE := 1.25

# --- obsluga klientow i lacze do internetu ---
## Czesc przychodu, rosnie z wielkoscia firmy: przy SERVE_HALF klientach polowa najwyzszej stawki.
const SERVE_SHARE := 0.3
const SERVE_HALF := 400.0
## Ekipa jest przeciazona, gdy na jednego pracownika czeka tyle zlecen (i co najmniej tyle razem).
const CREW_BUSY_PER_WORKER := 2.0
const CREW_BUSY_MIN := 3
## Doswiadczenie potrzebne na kolejne poziomy montera, przyrost tempa i podwyzka na poziom.
const STAFF_EXP := [0, 12, 40, 100, 220]
## Jaka czesc doswiadczenia zostaje w glowie. Mniej = wolniejsze awanse (progi bez zmian, zeby nikt nie stracil poziomu).
const STAFF_LEARN := 0.45
const STAFF_PACE := 0.12
const STAFF_RAISE := 10.0
## O ile drozszy jest kandydat za kazdy poziom, ktory juz ma.
const STAFF_SKILL_PRICE := 0.45

# --- telewizja i telefon ---
## Ceny jak u lokalnego dostawcy. fee: czesc ceny oddawana nadawcom, share: ilu klientow na 100 chce uslugi.
const SERVICES := {
	"tel": {"name": "Telefon", "title": "Centrala telefoniczna", "level": 2, "cost": 2500, "upkeep": 20.0, "fee": 0.2, "share": 45, "packages": [
		{"name": "Oszczędny", "info": "bez darmowych minut", "price": 5, "weight": 0.35},
		{"name": "Domowy", "info": "200 darmowych minut", "price": 20, "weight": 0.45},
		{"name": "Rodzinny", "info": "600 darmowych minut", "price": 50, "weight": 0.2}]},
	"tv": {"name": "Telewizja", "title": "Stacja telewizyjna", "level": 3, "cost": 9000, "upkeep": 60.0, "fee": 0.55, "share": 65, "packages": [
		{"name": "Oszczędny", "info": "86 kanałów", "price": 35, "weight": 0.55},
		{"name": "Standard", "info": "138 kanałów", "price": 69, "weight": 0.3},
		{"name": "Ultra", "info": "172 kanały", "price": 85, "weight": 0.15}]},
}
const TV_MBPS := 6.0
const SERVICE_EVERY_S := 22.0
const SERVICE_WANT_FROM := 70.0
const SERVICE_QUIT_BELOW := 45.0

# --- cel gry ---
## Tylu klientow trzeba w kazdym obszarze, a w malych co czwarty lokal (Simulation.region_goal).
const COVERED_CLIENTS := 100
const COVERED_SHARE := 0.25
const DISPATCHER_LEVEL := 5
const DISPATCHER_COST := 40000

# --- awarie ---
const INCIDENT_GRACE_S := 300.0
const INCIDENT_BASE_RATE := 0.0007
const INCIDENT_RATE_PER_KM := 0.0003
const INCIDENT_MAX_RATE := 0.009
const STORM_LINE_FACTOR := 7.0
const MARTEN_WEIGHT := 16.0
const MAX_ACTIVE_INCIDENTS := 4
const REPAIR_COST := { "excavator": 1800, "line_break": 900, "snowstorm": 1100, "marten": 600, "cabinet": 1400, "overload": 1200, "flood": 1300 }
const REROUTE_COST := 400
## Tryb montera: gracz spawa sam. Materialy, premie [prog straty dB, kwota] i awarie, ktore mozna tak naprawic.
const SELF_REPAIR_COST := 150
const SELF_REPAIR_BONUS := [[0.05, 300.0], [0.1, 150.0]]
const SELF_REPAIR_TYPES := ["excavator", "line_break", "snowstorm", "marten"]

# --- siedziba HUB ---
## Czas rozbudowy do poziomu 2, 3, 4 i 5.
const HUB_BUILD_S := [0.0, 40.0, 70.0, 100.0, 140.0]
const HUB_HALF_M := 13.0
const HUB_STAGE := ["Kontener techniczny", "Mały budynek z anteną", "Biuro z garażem", "Piętrowa siedziba z masztem", "Centrala z serwerownią"]

# --- wielka awaria ---
const DISASTER_MIN_CLIENTS := 100
const DISASTER_FIRST_S := [150.0, 600.0]
const DISASTER_EVERY_S := [1500.0, 2300.0]
const DISASTER_WARN_S := 90.0
const DISASTER_REACH_M := 420.0
const FLOOD_REACH_M := 90.0
## Ile linii zrywa: [najmniej, najwiecej].
const DISASTER_LINES := { Mode.CALM: [3, 7], Mode.HARD: [5, 14] }
## Czas na premie: podstawa i dodatek na kazda linie.
const DISASTER_TIME_S := 120.0
const DISASTER_TIME_LINE_S := 40.0
const DISASTER_BONUS := 2000.0
const DISASTER_BONUS_CLIENT := 20.0
const DISASTER_HELP := 0.5

# --- starzenie sie sieci ---
## Po ilu miesiacach linia na slupach traci polowe stanu [spokojny, trudny]; w ziemi WEAR_BURIED razy wolniej.
const WEAR_HALF_MONTHS := { Mode.CALM: 40.0, Mode.HARD: 32.0 }
const WEAR_BURIED := 2.0
## Ile razy czesciej psuje sie linia calkiem zuzyta i od jakiego stanu gra proponuje przeglad.
const WEAR_RISK := 4.0
const WEAR_NOTICE := 0.6
## Po naprawie awarii linia odzyskuje czesc stanu.
const WEAR_REPAIRED := 0.6
const REVIEW_COST := 60.0
const REVIEW_COST_M := 0.35
const REVIEW_WORK_S := 10.0
const REVIEW_AT_ONCE := 5

# --- zgody wlascicieli ---
const CONSENT_CHANCE := { Medium.AERIAL: 0.74, Medium.BURIED: 0.45 }
const CONSENT_RETRY_S := 90.0
const FREE_MONTHS := 6

# --- tryby ---
const START_MONEY := { Mode.CALM: 60000.0, Mode.HARD: 35000.0 }
## Tryb spokojny: gdy firma stoi bez pieniedzy i bez zysku, gmina doplaca do rozwoju internetu.
const GRANT := 9000.0
const GRANT_BELOW := 1500.0
const GRANT_COOLDOWN_S := 300.0
const BANKRUPT_LIMIT := -20000.0
const BANKRUPT_MONTHS := 3.0

const CAMPAIGN_COST := 800
const CAMPAIGN_S := 150.0
## Ile razy szybciej zglaszaja sie chetni w czasie kampanii i ile wiecej moze czekac naraz.
const CAMPAIGN_SPEED := 3.0
const CAMPAIGN_EXTRA := 3
## Reklama w jednym obszarze: ile razy drozsza, ile zgloszen jest stamtad i ilu chetnych wiecej czeka.
const LOCAL_COST := 5
const LOCAL_SHARE := 0.67
const LOCAL_EXTRA := 8
## Taka czesc zgloszen trafia do obszarow, w ktorych brakuje klientow do celu gry.
const BEHIND_SHARE := 0.4
## Ceny obszarow Jasla, reszta jest w danych mapy.
const REGION_COST := {"jaslo_zachod": 1500000, "jaslo_centrum": 2500000, "jaslo_polnoc": 4500000, "jaslo_poludnie": 7000000}

# --- usuwanie i przebudowa kabli ---
## Jaka czesc ceny materialu wraca po zdjeciu kabla.
const SALVAGE := 0.5

# --- duzi klienci ---
const BIG_LEVEL := 3
const BIG_MIN_CLIENTS := 12
const BIG_MAX_OFFERS := 2
const BIG_FIRST_S := 300.0
const BIG_EVERY_S := [260.0, 480.0]
const BIG_OFFER_S := 300.0
const BIG_BUILD_S := 900.0
const BIG_TERM_MONTHS := 12.0
## Umowy wzgledem cennika z contracts.gd i podwyzka przy przedluzeniu.
const BIG_PAY := 0.75
const BIG_RAISE := 1.03
const BIG_SIGN_BONUS := 1.5
## Kara w trybie trudnym, gdy lacze nie dziala dluzej niz tyle sekund w miesiacu.
const BIG_DOWN_S := 15.0
const BIG_FINE := 0.5
const BIG_MAX_LINE_M := 900.0

# --- doba ---
## Jeden miesiac gry to jedna doba na ekranie. Dzien (7:00-20:00) trwa dluzej niz noc.
const DAY_SHARE := 0.72
## Ruch w sieci zalezy od godziny: [od godziny, mnoznik].
const USAGE_BY_HOUR := [[0.0, 0.45], [6.0, 0.7], [8.0, 0.85], [16.0, 1.0], [18.0, 1.25], [23.0, 0.8]]

# --- wydarzenia z okolicy ---
const EVENT_FIRST_S := 420.0
const EVENT_EVERY_S := [240.0, 420.0]
const EVENT_NOTICE_S := 30.0
const EVENT_S := 50.0
const EVENT_RANGE_M := 700.0
const EVENT_MIN_CLIENTS := 8
const EVENT_GOAL := 0.9
const EVENT_PAY_PER_CLIENT := 22.0
const EVENT_PAY_MIN := 300.0
const EVENT_PAY_MAX := 4500.0

# --- zlecenia specjalne ---
const ORDER_LEVEL := 4
const ORDER_MIN_CLIENTS := 25
const ORDER_FIRST_S := 60.0
## Odstep miedzy propozycjami: 13-17 minut prawdziwego czasu przy zwyklej predkosci.
const ORDER_EVERY_S := [780.0 * TIME_SCALE, 1020.0 * TIME_SCALE]
## Najkrotsza przerwa po zakonczonym zleceniu.
const ORDER_GAP_S := 300.0 * TIME_SCALE
const ORDER_OFFER_S := 240.0
const ORDER_REACH_M := 600.0
## Gra proponuje tylko miejsca blisko sieci, zeby nie zbierac dziesiatek zgod.
const ORDER_NEAR_M := 260.0
const ORDER_HELP_WORK_S := 30.0
const ORDER_FETE_S := 75.0
const ORDER_WIFI_MONTHS := 3.0
const ORDER_WIFI_RANGE_M := 400.0
const ORDER_DEMAND_MBPS := {"fete": 400.0, "wifi": 150.0}
## Jaka czesc czasu lacze musi dzialac, zeby dostac cala zaplate.
const ORDER_GOAL := 0.85
const ORDER_FAIL_SAT := 3.0

const SEASONS := ["Wiosna", "Lato", "Jesień", "Zima"]
const SEASON_MONTHS := 3


static func xp_for_level(level: int) -> int:
	return int(60.0 * pow(level, 1.7))


static func money_text(v: float) -> String:
	var n := int(roundf(absf(v)))
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "\u00a0" + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if v < -0.5 else "") + s + out + "\u00a0zł"


static func bandwidth_text(gbps: float) -> String:
	if gbps >= 1000.0:
		return "%.2f Tbps" % (gbps / 1000.0)
	if gbps >= 1.0:
		return "%.1f Gbps" % gbps
	return "%d Mbps" % int(gbps * 1000.0)
