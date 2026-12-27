extends SceneTree
## Trening Autopilota z linii polecen: godot --headless --path . -s tests/train.gd -- <minuty> <tryb> <procesy> <plik> [miesiace]

const Learner := preload("res://core/learner.gd")
const Trainer := preload("res://game/trainer.gd")


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	Engine.max_fps = 10
	var l := Learner.new(a[3])
	l.load_file()
	var t := Trainer.new()
	root.add_child(t)
	if a.size() > 4:
		t.months = int(a[4])
	print("start ", t.start(l, int(a[1]), int(a[2])))
	var end := Time.get_ticks_msec() + int(float(a[0]) * 60000)
	while Time.get_ticks_msec() < end:
		await process_frame
	var n := t.done
	t.stop()
	await create_timer(1.0).timeout
	print("GIER ", n, " procesy dzialaja: ", OS.execute("pgrep", ["-f", Trainer.FLAG]) == 0)
	print(l.text())
	quit()
