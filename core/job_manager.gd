extends RefCounted
## Ekipy i ich zlecenia: dojazd, praca, kolejka. Trzy specjalizacje: aerial, ground, service.

const B := preload("res://core/balance.gd")
const Staff := preload("res://core/staff.gd")

signal job_finished(job: Dictionary)
signal job_started(job: Dictionary)
signal promoted(crew: Dictionary)

## Premie z drzewka rozwoju (core/skills.gd).
var pace_mult := {}
var drive_mult := 1.0
var crews: Array = []
var queue: Array = []
var next_id := 1
var rng := RandomNumberGenerator.new()
var base_pos := Vector2.ZERO
## Callable(from: Vector2, to: Vector2) -> PackedVector2Array; dostarcza planer tras.
var path_finder := Callable()


func names() -> Array:
	return crews.map(func(c: Dictionary) -> String: return Staff.full_name(c.who))


func hire(type: String, who := {}) -> Dictionary:
	if who.is_empty():
		who = Staff.person(rng, names(), 1)
	var c := {"who": who, "id": next_id, "type": type, "state": "idle", "pos": base_pos, "path": PackedVector2Array(),
		"t": 0.0, "dur": 0.0, "job": {}}
	next_id += 1
	crews.append(c)
	return c


func count(type: String) -> int:
	return crews.filter(func(c: Dictionary) -> bool: return c.type == type).size()


func idle_count(type: String) -> int:
	return crews.filter(func(c: Dictionary) -> bool: return c.type == type and c.job.is_empty()).size()


## Obciazenie zespolu: {waiting, wait_s (orientacyjny czas do ostatniego zlecenia), busy}.
func workload(type: String) -> Dictionary:
	var waiting := 0
	var work := 0.0
	for j in queue:
		if j.crew == type:
			waiting += 1
			work += j.work + B.JOB_TRAVEL_S
	for c in crews:
		if c.type == type and not c.job.is_empty() and waiting > 0:
			work += c.job.eta
	var n := maxi(count(type), 1)
	return {"waiting": waiting, "wait_s": work / n, "busy": waiting >= B.CREW_BUSY_MIN and waiting >= n * B.CREW_BUSY_PER_WORKER}


## kind: "edge" (budowa linii) lub "incident" (naprawa); ref: id krawedzi lub awarii.
func add_job(crew_type: String, kind: String, ref: int, pos: Vector2, work_s: float,
		work_path := PackedVector2Array(), urgent := false) -> Dictionary:
	var j := {"id": next_id, "crew": crew_type, "kind": kind, "ref": ref, "pos": pos, "work": work_s,
		"path": work_path, "progress": 0.0, "eta": 0.0, "active": false, "urgent": urgent}
	next_id += 1
	if urgent:
		# Linie glowne wyprzedzaja przylacza domow, bo bez nich splitter nie dziala.
		var at := 0
		while at < queue.size() and queue[at].urgent:
			at += 1
		queue.insert(at, j)
	elif kind == "incident":
		# Awaria wyprzedza zwykle przeglady.
		var at := 0
		while at < queue.size() and not queue[at].kind in ["review", "guard", "flats", "szafa"]:
			at += 1
		queue.insert(at, j)
	else:
		queue.append(j)
	_assign()
	return j


func dismiss(id: int) -> bool:
	for c in crews:
		if c.id == id and c.job.is_empty() and count(c.type) > 1:
			crews.erase(c)
			return true
	return false


## Doswiadczenie za skonczone zlecenie. Linie glowne i awarie ucza dwa razy wiecej niz przylacza.
func _learn(c: Dictionary) -> void:
	var before := Staff.level_of(c.who)
	c.who.exp += (2.0 if c.job.urgent or c.job.kind == "incident" else 1.0) * (1.5 if c.who.trait == "learner" else 1.0) * B.STAFF_LEARN
	c.who.jobs += 1
	if Staff.level_of(c.who) > before:
		promoted.emit(c)


## Zlecenie czekajace w kolejce idzie na jej poczatek.
func hurry(kind: String, ref: int) -> bool:
	for i in queue.size():
		if queue[i].kind == kind and queue[i].ref == ref:
			queue.push_front(queue.pop_at(i))
			return true
	return false


func cancel(kind: String, ref: int) -> void:
	queue = queue.filter(func(j: Dictionary) -> bool: return not (j.kind == kind and j.ref == ref))
	for c in crews:
		if not c.job.is_empty() and c.job.kind == kind and c.job.ref == ref:
			_free_crew(c)


func find(kind: String, ref: int) -> Dictionary:
	for c in crews:
		if not c.job.is_empty() and c.job.kind == kind and c.job.ref == ref:
			return c.job
	for j in queue:
		if j.kind == kind and j.ref == ref:
			return j
	return {}


## Zlecenie, przy ktorym praca jeszcze sie nie zaczela, wiec mozna do niego cos dolozyc.
func find_waiting(kind: String, ref: int) -> Dictionary:
	for j in queue + crews.filter(func(c: Dictionary) -> bool: return c.state == "travel").map(func(c: Dictionary) -> Dictionary: return c.job):
		if not j.is_empty() and j.kind == kind and j.ref == ref:
			return j
	return {}


func _assign() -> void:
	var left: Array = []
	for j in queue:
		var best := {}
		var best_d := INF
		for c in crews:
			if c.type == j.crew and c.job.is_empty():
				var d: float = c.pos.distance_squared_to(j.pos)
				if d < best_d:
					best_d = d
					best = c
		if best.is_empty():
			left.append(j)
			continue
		_send(best, j)
	queue = left


func _travel_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var p := PackedVector2Array()
	if path_finder.is_valid():
		p = path_finder.call(from, to)
	return p if p.size() >= 2 else PackedVector2Array([from, to])


func _send(c: Dictionary, j: Dictionary) -> void:
	c.job = j
	c.state = "travel"
	c.path = _travel_path(c.pos, j.pos)
	c.t = 0.0
	c.dur = clampf(path_length(c.path) / B.CREW_SPEED_MPS, B.CREW_DRIVE_MIN_S, B.CREW_DRIVE_MAX_S) / drive_mult / Staff.drive(c.who)
	j.active = true
	j.eta = c.dur + j.work / _pace(c)


## Tempo pracy: umiejetnosci montera razy premia firmy.
func _pace(c: Dictionary) -> float:
	return Staff.pace(c.who) * float(pace_mult.get(c.type, 1.0))


func _free_crew(c: Dictionary) -> void:
	c.job = {}
	c.path = _travel_path(c.pos, base_pos)
	c.state = "return"
	c.t = 0.0
	c.dur = clampf(path_length(c.path) / B.CREW_SPEED_MPS, B.CREW_DRIVE_MIN_S, B.CREW_DRIVE_MAX_S) / drive_mult


func tick(dt: float) -> void:
	var finished: Array = []
	for c in crews:
		if c.state == "idle":
			continue
		c.t += dt
		var k: float = clampf(c.t / maxf(c.dur, 0.01), 0.0, 1.0)
		match c.state:
			"travel":
				c.pos = point_at(c.path, k)
				c.job.eta = maxf(0.0, c.dur - c.t) + c.job.work / _pace(c)
				if k >= 1.0:
					c.state = "work"
					c.t = 0.0
					c.dur = c.job.work / _pace(c)
					job_started.emit(c.job)
			"work":
				c.job.progress = k
				c.job.eta = maxf(0.0, c.dur - c.t)
				if c.job.path.size() > 1:
					c.pos = point_at(c.job.path, k)
				if k >= 1.0:
					finished.append(c.job)
					_learn(c)
					_free_crew(c)
			"return":
				c.pos = point_at(c.path, k)
				if k >= 1.0:
					c.state = "idle"
					c.path = PackedVector2Array()
	for j in finished:
		job_finished.emit(j)
	if not queue.is_empty():
		_assign()


## Polozenie i kierunek ekipy z uwzglednieniem czasu od ostatniego kroku symulacji.
func smooth_state(c: Dictionary, offset: float) -> Dictionary:
	var path: PackedVector2Array = c.path
	if c.state == "work":
		path = c.job.path
	var k: float = clampf((c.t + offset) / maxf(c.dur, 0.01), 0.0, 1.0)
	if c.state == "idle" or path.size() < 2:
		return {"pos": c.pos, "dir": Vector2.RIGHT, "k": k}
	return {"pos": point_at(path, k), "dir": point_at(path, minf(1.0, k + 0.01)) - point_at(path, maxf(0.0, k - 0.01)), "k": k}


static func path_length(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in range(1, p.size()):
		s += p[i - 1].distance_to(p[i])
	return s


static func point_at(p: PackedVector2Array, k: float) -> Vector2:
	if p.is_empty():
		return Vector2.ZERO
	var left := path_length(p) * k
	for i in range(1, p.size()):
		var d := p[i - 1].distance_to(p[i])
		if left <= d and d > 0.0:
			return p[i - 1].lerp(p[i], left / d)
		left -= d
	return p[p.size() - 1]


func to_dict() -> Dictionary:
	var cs := []
	var people := []
	for c in crews:
		cs.append(c.type)
		people.append(c.who)
	var js := []
	for c in crews:
		if not c.job.is_empty():
			js.append(_job_out(c.job, 1.0 - float(c.job.progress)))
	for j in queue:
		js.append(_job_out(j, 1.0))
	return {"crews": cs, "people": people, "jobs": js, "base": [base_pos.x, base_pos.y]}


func _job_out(j: Dictionary, left: float) -> Array:
	return [j.crew, j.kind, j.ref, j.pos.x, j.pos.y, maxf(1.0, j.work * left), int(j.urgent)]


func from_dict(d: Dictionary, graph: RefCounted) -> void:
	crews.clear()
	queue.clear()
	base_pos = Vector2(d.base[0], d.base[1])
	var people: Array = d.get("people", [])
	for i in d.crews.size():
		var who: Dictionary = people[i].duplicate() if i < people.size() else {}
		if not who.is_empty():
			who.jobs = int(who.jobs)
		hire(str(d.crews[i]), who)
	for a in d.jobs:
		var path := PackedVector2Array()
		if a[1] == "edge":
			if not graph.edges.has(int(a[2])):
				continue
			path = graph.edges[int(a[2])].path
		add_job(str(a[0]), str(a[1]), int(a[2]), Vector2(a[3], a[4]), float(a[5]), path, a.size() > 6 and bool(int(a[6])))
