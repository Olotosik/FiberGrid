extends Control
## Pierwsza scena: sprawdza aktualizacje na GitHubie, weryfikuje paczke i uruchamia gre.
## Ten plik zmienia sie tylko z nowym APK, dlatego celowo nie korzysta z innych skryptow gry.

const MANIFEST_URL := "https://github.com/Olotosik/FiberGrid/releases/latest/download/manifest.json"
const TRUSTED_PREFIX := "https://github.com/Olotosik/FiberGrid/releases/"
const DIR := "user://update/"
const INFO := DIR + "installed.json"
const PENDING := DIR + "pending"
const BLOCKED := DIR + "blocked.json"
const GAME := "res://game/game.tscn"

@onready var status: Label = $Box/Status
@onready var bar: ProgressBar = $Box/Bar
@onready var buttons: HBoxContainer = $Box/Buttons

var apk_build := 0
var _http: HTTPRequest


func _ready() -> void:
	# Proces treningu Autopilota nie dotyka aktualizacji, bo kilka naraz wchodziloby sobie w droge.
	get_tree().root.set_meta("trening", true)
	if "--trening" in OS.get_cmdline_user_args():
		apk_build = int(_json("res://data/version.json").get("build", 0))
		var u := _json(INFO)
		if int(u.get("build", 0)) > apk_build:
			ProjectSettings.load_resource_pack(DIR + str(u.file).get_file(), true)
		get_tree().change_scene_to_file.call_deferred("res://game/worker.tscn")
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	apk_build = int(_json("res://data/version.json").get("build", 0))
	$Box/Buttons/Get.pressed.connect(_open_apk)
	$Box/Buttons/Later.pressed.connect(_launch)
	_drop_broken_update()
	if OS.has_feature("editor") and not OS.has_feature("force_update"):
		_launch()
		return
	status.text = "Sprawdzam aktualizacje…"
	var m := await _fetch_manifest()
	if m.is_empty():
		_launch()
		return
	if int(m.get("min_apk", 0)) > apk_build or str(m.get("engine", "")) != _engine():
		if int(m.get("apk_build", 0)) > apk_build:
			status.text = "Jest nowa wersja aplikacji. Pobierz ją i potwierdź instalację."
			buttons.visible = true
			return
	elif int(m.build) > _current_build() and int(m.build) != int(_json(BLOCKED).get("build", 0)):
		await _download(m)
	_launch()


static func _engine() -> String:
	var v := Engine.get_version_info()
	return "%d.%d" % [v.major, v.minor]


func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)


func _current_build() -> int:
	return maxi(apk_build, int(_json(INFO).get("build", 0)))


## Gdy poprzedni start z nowa paczka nie dotrwal do konca, paczka wypada i nie wraca.
func _drop_broken_update() -> void:
	var info := _json(INFO)
	if info.is_empty():
		return
	if FileAccess.file_exists(PENDING):
		_write(BLOCKED, JSON.stringify({"build": info.build}))
		_remove_update(info)
	elif int(info.build) <= apk_build:
		_remove_update(info)


func _remove_update(info: Dictionary) -> void:
	for p in [DIR + str(info.get("file", "")).get_file(), INFO, PENDING]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _fetch_manifest() -> Dictionary:
	_http = HTTPRequest.new()
	_http.timeout = 5.0
	add_child(_http)
	if _http.request(MANIFEST_URL) != OK:
		return {}
	var r: Array = await _http.request_completed
	_http.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		return {}
	var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	if not d is Dictionary or not d.has_all(["build", "pck_url", "sha256", "size"]):
		return {}
	return d if str(d.pck_url).begins_with(TRUSTED_PREFIX) else {}


func _download(m: Dictionary) -> void:
	status.text = "Pobieram aktualizację %d (%.1f MB)…" % [int(m.build), float(m.size) / 1e6]
	bar.visible = true
	var file := "patch_%d.pck" % int(m.build)
	_http = HTTPRequest.new()
	_http.timeout = 1800.0
	_http.download_file = DIR + file + ".part"
	add_child(_http)
	if _http.request(m.pck_url) != OK:
		return
	set_process(true)
	var r: Array = await _http.request_completed
	set_process(false)
	_http.queue_free()
	var part := DIR + file + ".part"
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200 or FileAccess.get_sha256(part) != str(m.sha256):
		status.text = "Aktualizacja się nie pobrała. Uruchamiam obecną wersję."
		if FileAccess.file_exists(part):
			DirAccess.remove_absolute(part)
		return
	_remove_update(_json(INFO))
	DirAccess.rename_absolute(part, DIR + file)
	_write(INFO, JSON.stringify({"build": int(m.build), "file": file, "sha256": m.sha256}))


func _process(_delta: float) -> void:
	if is_instance_valid(_http) and _http.get_body_size() > 0:
		bar.value = 100.0 * _http.get_downloaded_bytes() / _http.get_body_size()


func _open_apk() -> void:
	OS.shell_open(TRUSTED_PREFIX + "latest")


func _launch() -> void:
	buttons.visible = false
	status.text = "Wczytuję mapę Skołyszyna i Jasła…"
	var info := _json(INFO)
	if not info.is_empty():
		var p := DIR + str(info.file).get_file()
		if FileAccess.get_sha256(p) == str(info.sha256) and ProjectSettings.load_resource_pack(p, true):
			_write(PENDING, "1")
		else:
			_remove_update(info)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(GAME)
