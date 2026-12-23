class_name UI
## Small helpers to build the dark, rounded interface in code.

const BG := Color(0.086, 0.122, 0.176, 0.92)
const BG2 := Color(1, 1, 1, 0.045)
const LINE := Color(1, 1, 1, 0.08)
const T1 := Color("#EEF2F8")
const T2 := Color("#93A0B5")
const T3 := Color("#6D7A90")
const GOLD := Color("#F4B942")
const BLUE := Color("#7FB3FF")
const GREEN := Color("#5BD08A")
const RED := Color("#FF6B5E")
const DARK := Color("#1A1206")

static var font_reg: FontFile
static var font_mid: FontFile
static var font_bold: FontFile
static var font_disp: FontFile
static var _icons := {}


static func init_fonts() -> void:
	if font_reg:
		return
	font_reg = _font("inter", "400")
	font_mid = _font("inter", "600")
	font_bold = _font("inter", "700")
	font_disp = _font("space-grotesk", "700")


static func _font(fam: String, w: String) -> FontFile:
	var f: FontFile = load("res://fonts/%s-latin-%s-normal.woff2" % [fam, w]).duplicate()
	f.fallbacks = [load("res://fonts/%s-latin-ext-%s-normal.woff2" % [fam, w])]
	return f


static func make_theme() -> Theme:
	init_fonts()
	var th := Theme.new()
	th.default_font = font_reg
	th.default_font_size = 15
	th.set_color("font_color", "Label", T1)
	th.set_stylebox("panel", "PanelContainer", panel_style())
	var slider_bg := StyleBoxFlat.new()
	slider_bg.bg_color = Color(1, 1, 1, 0.1)
	slider_bg.set_corner_radius_all(5)
	slider_bg.content_margin_top = 4
	slider_bg.content_margin_bottom = 4
	th.set_stylebox("slider", "HSlider", slider_bg)
	var fill: StyleBoxFlat = slider_bg.duplicate()
	fill.bg_color = GREEN
	th.set_stylebox("grabber_area", "HSlider", fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", fill)
	return th


static func panel_style(bg := BG, radius := 16, border := LINE, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(1)
	s.shadow_color = Color(0, 0, 0, 0.42)
	s.shadow_size = 14
	s.shadow_offset = Vector2(0, 6)
	s.set_content_margin_all(pad)
	s.anti_aliasing = true
	return s


static func panel(pad := 14, bg := BG, radius := 16, border := LINE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_style(bg, radius, border, pad))
	return p


static func label(text: String, size := 15, col := T1, font: FontFile = null) -> Label:
	init_fonts()
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if font:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func caps(text: String, size := 11, col := T2) -> Label:
	var l := label(text.to_upper(), size, col, font_mid)
	return l


static func icon(name: String, size := 20, col := T1) -> TextureRect:
	if not _icons.has(name):
		_icons[name] = load("res://icons/%s.png" % name)
	var t := TextureRect.new()
	t.texture = _icons[name]
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(size, size)
	t.modulate = col
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func icon_tex(name: String) -> Texture2D:
	if not _icons.has(name):
		_icons[name] = load("res://icons/%s.png" % name)
	return _icons[name]


## A button with optional icon, filled (primary) or soft.
static func button(text: String, icon_name := "", col := T1, filled := false, size := 16, height := 46) -> Button:
	init_fonts()
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.add_theme_font_override("font", font_disp)
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_NONE
	if icon_name != "":
		b.icon = icon_tex(icon_name)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", int(size * 1.25))
		b.add_theme_constant_override("h_separation", 10)
	style_button(b, col, filled)
	return b


static func style_button(b: Button, col: Color, filled: bool) -> void:
	var fg := Color.WHITE if filled else col
	if filled and col.get_luminance() > 0.55:
		fg = DARK
	for st in ["normal", "hover", "pressed", "disabled"]:
		var s := StyleBoxFlat.new()
		s.set_corner_radius_all(12)
		s.anti_aliasing = true
		s.set_content_margin_all(10)
		if filled:
			s.bg_color = col
			if st == "hover":
				s.bg_color = col.lightened(0.08)
			if st == "pressed":
				s.bg_color = col.darkened(0.1)
			s.shadow_color = Color(col.r, col.g, col.b, 0.35)
			s.shadow_size = 10
			s.shadow_offset = Vector2(0, 4)
		else:
			s.bg_color = Color(col.r, col.g, col.b, 0.12 if st != "hover" else 0.2)
			s.border_color = Color(col.r, col.g, col.b, 0.32)
			s.set_border_width_all(1)
		if st == "disabled":
			s.bg_color = Color(1, 1, 1, 0.05)
			s.border_color = Color(1, 1, 1, 0.06)
			s.shadow_size = 0
		b.add_theme_stylebox_override(st, s)
	var empty := StyleBoxEmpty.new()
	b.add_theme_stylebox_override("focus", empty)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, fg)
	for c in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		b.add_theme_color_override(c, fg)
	b.add_theme_color_override("font_disabled_color", T3)
	b.add_theme_color_override("icon_disabled_color", T3)


static func chip(text: String, col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(col.r, col.g, col.b, 0.13)
	s.set_corner_radius_all(99)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", s)
	p.add_child(label(text, 12, col, font_mid))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func hbox(sep := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


static func vbox(sep := 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Two-part bar (a vs b).
static func split_bar(a: float, b: float, ca: Color, cb: Color, h := 9) -> HBoxContainer:
	var box := hbox(3)
	box.custom_minimum_size = Vector2(0, h)
	var tot := maxf(a + b, 0.0001)
	for part in [[a / tot, ca], [b / tot, cb]]:
		var r := Panel.new()
		var s := StyleBoxFlat.new()
		s.bg_color = part[1]
		s.set_corner_radius_all(4)
		r.add_theme_stylebox_override("panel", s)
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.size_flags_stretch_ratio = maxf(part[0], 0.02)
		r.custom_minimum_size = Vector2(0, h)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(r)
	return box


static func flag_rect(i: int, w := 30) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Data.flag(i)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(w, w * 0.75)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()
