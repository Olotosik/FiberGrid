extends Control
## Konfetti na zakonczenie glownego celu. Znika samo.

const COLORS := [Color("36d6f0"), Color("e9a320"), Color("5fd07a"), Color("b48cff"), Color("ff7d73"), Color.WHITE]
const LIFE := 7.0

var _bits: Array = []
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 130:
		_bits.append([randf(), randf_range(-0.9, 0.0), randf_range(0.18, 0.36), randf_range(2.0, 7.0), randf() * TAU, COLORS[i % COLORS.size()]])


func _process(delta: float) -> void:
	_t += delta
	if _t > LIFE:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var fade := clampf(LIFE - _t, 0.0, 1.0)
	for b in _bits:
		var p := Vector2(b[0] * size.x + sin(_t * 2.0 + b[4]) * 24.0, (b[1] + _t * b[2]) * size.y)
		draw_set_transform(p, _t * b[3] + b[4], Vector2(1.0, absf(cos(_t * b[3])) + 0.15))
		draw_rect(Rect2(-6, -4, 12, 8), Color(b[5], fade))
	draw_set_transform(Vector2.ZERO)
