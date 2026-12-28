extends Node
## Jeden proces treningu: gra bez okna i grafiki. Uruchamia go game/trainer.gd przez boot.gd.

const Trainer := preload("res://game/trainer.gd")
const Learner := preload("res://core/learner.gd")
const Simulation := preload("res://core/simulation.gd")
const MapData := preload("res://world/map_data.gd")
const Planner := preload("res://world/route_planner.gd")
const Autopilot := preload("res://core/autopilot.gd")
const Release := preload("res://core/release.gd")
const STEP := 0.5
## Na wszelki wypadek proces co tyle gier zaczyna od nowa z pusta pamiecia.
const GAMES := 30

var _slot := 0
var _last := 0
var _sim: RefCounted
var _pilot: RefCounted
var _job: Dictionary = {}
var _month := 0
var _games := 0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	_slot = int(a[a.find(Trainer.FLAG) + 1])
	Engine.max_fps = 0


## Gra zyje, dopoki co chwile odswieza plik.
func _alive() -> bool:
	return Time.get_unix_time_from_system() - float(Trainer.take(Trainer.ALIVE).get("t", 0.0)) < 30.0


var _check := 0

func _process(_delta: float) -> void:
	if Time.get_ticks_msec() - _check > 3000:
		_check = Time.get_ticks_msec()
		# Plik bywa akurat podmieniany, wiec brak jednego odczytu to jeszcze nie koniec.
		if not _alive():
			await get_tree().create_timer(1.0).timeout
			if not _alive():
				get_tree().quit()
				return
	if _sim == null:
		_begin()
		return
	var until := Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < until:
		_sim.tick(STEP)
		_pilot.tick(STEP)
		if _sim.over or _sim.month() > int(_job.months):
			Trainer.put(Trainer.DIR + "wynik_%d.json" % _slot, {"serial": _job.serial, "score": Learner.score(_sim), "finish": _sim.finished_month})
			_last = int(_job.serial)
			Release.all([_pilot, _sim])
			_sim = null
			_pilot = null
			_games += 1
			if _games >= GAMES:
				get_tree().quit()
			return
	if _sim.month() != _month:
		_month = _sim.month()
		Trainer.put(Trainer.DIR + "postep_%d.json" % _slot, {"serial": _job.serial, "done": float(_month - 1) / float(_job.months)})


func _begin() -> void:
	var j := Trainer.take(Trainer.DIR + "zadanie_%d.json" % _slot)
	if j.is_empty() or int(j.serial) == _last:
		OS.delay_msec(200)
		return
	_job = j
	_month = 0
	# Swieza mapa, bo gra dopisuje do niej slupy i nowe domy.
	var map := MapData.new()
	map.load_all()
	var planner := Planner.new(map)
	planner.load_all()
	_sim = Simulation.new()
	_sim.world = map
	_sim.jobs.path_finder = planner.crew_path
	for r in [_sim.rng, _sim.jobs.rng, _sim.services.rng, _sim.homes.rng, _sim.consents.rng, _sim.disaster.rng, _sim.contracts.rng, _sim.orders.rng, _sim.incidents.rng]:
		r.randomize()
	_sim.start_new(int(j.mode), "Trening")
	_pilot = Autopilot.new(_sim, planner)
	_pilot.tune = Learner.clean(j.params)
