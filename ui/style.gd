extends RefCounted
## Wyglad interfejsu: kolory, czcionki i fabryki kontrolek.

const NAVY := Color("142433")
const NAVY2 := Color("1e3447")
const NAVY3 := Color("2a465d")
const LINE := Color("3d5f7a")
const TEXT := Color("eef5fa")
const MUTED := Color("a9bfd0")
const CYAN := Color("35d6f0")
const GREEN := Color("4fc46a")
const AMBER := Color("ffbe3d")
const RED := Color("f0514b")
const F_MED := preload("res://assets/fonts/BarlowSemiCondensed-Medium.ttf")
const F_SEMI := preload("res://assets/fonts/BarlowSemiCondensed-SemiBold.ttf")
const F_BOLD := preload("res://assets/fonts/BarlowSemiCondensed-Bold.ttf")
const Icon := preload("res://ui/icon.gd")


static func box(bg: Color, radius := 12, border := Color.TRANSPARENT, pad := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(2)
	return s


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = F_MED
	t.default_font_size = 22
	t.set_color("font_color", "Label", TEXT)
	for st in [["normal", NAVY3], ["hover", NAVY3.lightened(0.06)], ["pressed", NAVY3.darkened(0.25)], ["disabled", Color(NAVY2, 0.8)]]:
		t.set_stylebox(st[0], "Button", box(st[1], 10, LINE if st[0] != "disabled" else Color(LINE, 0.4), 12))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_font("font", "Button", F_SEMI)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", Color(MUTED, 0.6))
	t.set_stylebox("panel", "PanelContainer", box(Color(NAVY, 0.95), 14, LINE, 14))
	t.set_stylebox("background", "ProgressBar", box(Color(0, 0, 0, 0.35), 5, Color.TRANSPARENT, 0))
	t.set_stylebox("fill", "ProgressBar", box(CYAN, 5, Color.TRANSPARENT, 0))
	t.set_stylebox("normal", "LineEdit", box(Color(0, 0, 0, 0.3), 8, LINE, 12))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0.3), 8, CYAN, 12))
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 10)
	return t


static func label(text: String, size := 22, color := TEXT, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font != null:
		l.add_theme_font_override("font", font)
	return l


static func wrap(text: String, size := 21, color := MUTED) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func icon(name: String, size := 28, color := TEXT) -> Control:
	var i := Icon.new()
	i.icon = name
	i.color = color
	i.custom_minimum_size = Vector2(size, size)
	i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i


static func tint_button(b: Button, bg: Color, fg := TEXT) -> Button:
	b.add_theme_stylebox_override("normal", box(bg, 10, bg.lightened(0.25), 12))
	b.add_theme_stylebox_override("hover", box(bg.lightened(0.05), 10, bg.lightened(0.25), 12))
	b.add_theme_stylebox_override("pressed", box(bg.darkened(0.2), 10, bg, 12))
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, fg)
	return b


static func button(text: String, on_press: Callable, height := 64) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.pressed.connect(on_press)
	return b


static func row(items: Array, sep := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	for i in items:
		h.add_child(i)
	return h


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func bar(value: float, color := CYAN, height := 10) -> ProgressBar:
	var p := ProgressBar.new()
	p.max_value = 1.0
	p.step = 0.001
	p.value = value
	p.show_percentage = false
	p.custom_minimum_size = Vector2(60, height)
	p.add_theme_stylebox_override("fill", box(color, 5, Color.TRANSPARENT, 0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func time_text(s: float) -> String:
	var n := int(ceilf(s))
	return "%d:%02d" % [n / 60, n % 60]


## Polska odmiana: 1 zlecenie, 2 zlecenia, 5 zlecen.
static func plural(n: int, one: String, few: String, many: String) -> String:
	if n == 1:
		return one
	return few if n % 10 in [2, 3, 4] and not n % 100 in [12, 13, 14] else many


## Suwak wygodny dla palca: gruba sciezka i duzy uchwyt.
static func style_slider(s: HSlider) -> void:
	for x in [["slider", NAVY3], ["grabber_area", Color("1f7f97")], ["grabber_area_highlight", Color("1f7f97")]]:
		var b := box(x[1], 7, LINE, 0)
		b.content_margin_top = 7
		b.content_margin_bottom = 7
		s.add_theme_stylebox_override(x[0], b)
	var g := GradientTexture2D.new()
	g.width = 40
	g.height = 40
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.gradient = Gradient.new()
	g.gradient.offsets = PackedFloat32Array([0.0, 0.9, 1.0])
	g.gradient.colors = PackedColorArray([CYAN, CYAN, Color(CYAN, 0.0)])
	for n in ["grabber", "grabber_highlight", "grabber_disabled"]:
		s.add_theme_icon_override(n, g)
