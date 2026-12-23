extends Node
## Main scene: the map plus every screen on top of it.

const SAVE_PATH := "user://save.json"
const MapView := preload("res://scripts/map_view.gd")

var map: MapView
var bg_layer: CanvasLayer
var ui_layer: CanvasLayer
var hud: Control
var phone := false
var W := 1440.0
var H := 810.0
var sel := -1
var playing := false
var _speed_before := 1
var _feed: Array = []            # [text, color, sub]
var _toast: Control
var _toast_tween: Tween
var _modal: Control
var _shots_dir := ""

# widgets rebuilt by _build_ui
var _tb_money: Label
var _tb_income: Label
var _tb_army: Label
var _tb_land: Label
var _tb_day: Label
var _speed_btns: Array = []
var _budget_slider: HSlider
var _budget_l: Label
var _budget_r: Label
var _recruit_sub: Label
var _feed_box: VBoxContainer
var _panel: Control
var _war_banner: Control
var _war_card: Control


func _ready() -> void:
	UI.init_fonts()
	bg_layer = CanvasLayer.new()
	bg_layer.layer = -1
	add_child(bg_layer)
	var bg := TextureRect.new()
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	g.colors = PackedColorArray([Color("#0E2236"), Color("#091827"), Color("#040A12")])
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.45)
	gt.fill_to = Vector2(1.05, 1.0)
	gt.width = 256
	gt.height = 256
	bg.texture = gt
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_layer.add_child(bg)

	map = MapView.new()
	add_child(map)
	map.territory_clicked.connect(_on_territory_clicked)
	map.empty_clicked.connect(func(): _select(-1))

	ui_layer = CanvasLayer.new()
	ui_layer.layer = 1
	add_child(ui_layer)
	var vig := TextureRect.new()
	var vt := GradientTexture2D.new()
	var vg := Gradient.new()
	vg.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	vg.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.5)])
	vt.gradient = vg
	vt.fill = GradientTexture2D.FILL_RADIAL
	vt.fill_from = Vector2(0.5, 0.5)
	vt.fill_to = Vector2(1.08, 1.0)
	vig.texture = vt
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(vig)

	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.theme = UI.make_theme()
	ui_layer.add_child(hud)

	Game.day_passed.connect(_on_day)
	Game.news.connect(_on_news)
	Game.captured.connect(_on_captured)
	Game.front_started.connect(_on_front_started)
	Game.front_ended.connect(func(_f, _w): _refresh_war())
	Game.player_attacked.connect(_on_player_attacked)
	Game.peace_offer.connect(_on_peace_offer)
	Game.game_over.connect(_on_game_over)

	get_window().size_changed.connect(_on_resize)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots_dir = a.substr(8)
	_on_resize()
	map.refresh()
	if _shots_dir != "":
		_run_shots.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_save()


# ---------------------------------------------------------------- layout

func _on_resize() -> void:
	var ws := Vector2(get_window().size)
	phone = ws.y > ws.x * 1.1
	var base := Vector2(430.0, 430.0 * ws.y / maxf(ws.x, 1.0)) if phone else Vector2(1440.0, 810.0)
	get_tree().root.content_scale_size = Vector2i(base)
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	await get_tree().process_frame
	var vs := map.get_viewport_rect().size
	W = vs.x
	H = vs.y
	_build_ui()


func _reset_refs() -> void:
	_tb_money = null
	_tb_income = null
	_tb_army = null
	_tb_land = null
	_tb_day = null
	_recruit_sub = null
	_feed_box = null
	_budget_l = null
	_budget_r = null
	_budget_slider = null
	_speed_btns.clear()


func _build_ui() -> void:
	UI.clear(hud)
	_reset_refs()
	_panel = null
	_war_banner = null
	_war_card = null
	_toast = null
	_modal = null
	if not playing:
		_build_start()
		return
	_build_topbar()
	if phone:
		_build_phone_bottom()
	else:
		_build_budget()
		_build_dock()
		_build_feed()
	_refresh_war()
	if sel >= 0:
		_open_panel(sel)
	_refresh_hud()


func _place(c: Control, pos: Vector2, size := Vector2.ZERO) -> void:
	hud.add_child(c)
	c.position = pos
	if size != Vector2.ZERO:
		c.size = size
	else:
		c.reset_size()


# ---------------------------------------------------------------- start screen

func _build_start() -> void:
	var card := UI.panel(22)
	var v := UI.vbox(8)
	card.add_child(v)
	v.add_child(UI.label("NOVA  ·  HARİTA", 12, UI.GOLD, UI.font_disp))
	v.add_child(UI.label("Bir ülke seç", 34 if not phone else 26, UI.T1, UI.font_disp))
	var info := UI.label("Haritada bir ülkeye dokun. Toprak al, büyü, dünyayı kendi rengine boya.", 14, UI.T2)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(minf(W - 60.0, 440.0), 0)
	v.add_child(info)
	if FileAccess.file_exists(SAVE_PATH):
		var cont := UI.button("Devam et", "play", UI.GOLD, true, 16, 44)
		cont.pressed.connect(_continue_game)
		v.add_child(cont)
	_place(card, Vector2(24, 24 if not phone else 56))

	if sel >= 0:
		var c: Dictionary = Data.countries[sel]
		var pc := UI.panel(18)
		var pv := UI.vbox(10)
		pc.add_child(pv)
		var head := UI.hbox(12)
		head.add_child(UI.flag_rect(sel, 46))
		var hv := UI.vbox(0)
		hv.add_child(UI.label(Data.name_of(sel), 24, UI.T1, UI.font_disp))
		hv.add_child(UI.label("%s  ·  %s kişi" % [c.capital, Fmt.num(float(c.population))], 13, UI.T2))
		head.add_child(hv)
		pv.add_child(head)
		var stats := UI.hbox(22)
		stats.add_child(_stat_small("Ordu", Fmt.troops(float(c.troops)) + " asker", UI.BLUE))
		stats.add_child(_stat_small("Günlük gelir", Fmt.money(float(c.gdp) * Game.TAX / 365.0, sel), UI.GOLD))
		stats.add_child(_stat_small("Para", "%s (%s)" % [c.currency.code, Data.currency_symbol(sel)], UI.GREEN))
		pv.add_child(stats)
		var go := UI.button("Bu ülkeyle başla", "flag", UI.GOLD, true, 18, 52)
		go.pressed.connect(_start_game.bind(sel))
		pv.add_child(go)
		var w := minf(W - 32.0, 460.0)
		pc.custom_minimum_size = Vector2(w, 0)
		hud.add_child(pc)
		pc.reset_size()
		pc.position = Vector2((W - pc.size.x) / 2.0, H - pc.size.y - 24.0)


func _stat_small(k: String, v: String, col: Color) -> Control:
	var b := UI.vbox(2)
	b.add_child(UI.caps(k, 10))
	b.add_child(UI.label(v, 15, col, UI.font_disp))
	return b


func _start_game(t: int) -> void:
	Game.new_game(t)
	playing = true
	sel = -1
	map.select(-1)
	map.refresh()
	map.focus_rect(Data.bboxes[t].grow(Data.bboxes[t].size.length() * 1.2 + 60.0), 1.0, 0.0, 0.8)
	_build_ui()
	_toast_show("%s senin. Komşularına bak, ilk hedefini seç." % Data.name_of(t), UI.GOLD)


func _continue_game() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY or not Game.load_dict(d):
		_toast_show("Kayıt açılamadı.", UI.RED)
		return
	playing = true
	sel = -1
	map.refresh()
	map.focus_rect(Data.bboxes[Game.player].grow(200.0), 1.0, 0.0, 0.8)
	_build_ui()


func _save() -> void:
	if not playing or not Game.started or not Game.alive[Game.player]:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(Game.save_dict()))


# ---------------------------------------------------------------- top bar

func _build_topbar() -> void:
	var p := Game.player
	var bar := UI.panel(10 if phone else 12)
	var h := UI.hbox(14 if not phone else 10)
	bar.add_child(h)
	h.add_child(UI.flag_rect(p, 32 if not phone else 26))
	var nv := UI.vbox(0)
	nv.add_child(UI.label(Data.name_of(p), 17 if not phone else 14, UI.T1, UI.font_disp))
	_tb_day = UI.label("", 11, UI.T2)
	nv.add_child(_tb_day)
	h.add_child(nv)
	h.add_child(_vsep())
	var mv := UI.vbox(0)
	if not phone:
		mv.add_child(UI.caps("Hazine", 10))
	_tb_money = UI.label("", 17 if not phone else 14, UI.T1, UI.font_disp)
	_tb_income = UI.label("", 11, UI.GOLD)
	mv.add_child(_tb_money)
	mv.add_child(_tb_income)
	h.add_child(mv)
	h.add_child(_vsep())
	var av := UI.vbox(0)
	if not phone:
		av.add_child(UI.caps("Ordu", 10))
	_tb_army = UI.label("", 17 if not phone else 14, UI.T1, UI.font_disp)
	av.add_child(_tb_army)
	av.add_child(UI.label("asker", 11, UI.BLUE))
	h.add_child(av)
	if not phone:
		h.add_child(_vsep())
		var lv := UI.vbox(0)
		lv.add_child(UI.caps("Toprak", 10))
		_tb_land = UI.label("", 17, UI.T1, UI.font_disp)
		lv.add_child(_tb_land)
		lv.add_child(UI.label("ülke", 11, UI.GREEN))
		h.add_child(lv)
	_place(bar, Vector2(14 if phone else 20, 48 if phone else 16))
	if phone:
		bar.size.x = W - 28.0 - 58.0

	var sp := UI.panel(6)
	var sh := UI.hbox(4)
	sp.add_child(sh)
	_speed_btns.clear()
	var labels := ["", "1×", "2×", "4×"]
	var range_ids := [0, 1, 2, 3] if not phone else [0, 2]
	for i in range_ids:
		var b := UI.button(labels[i], "pause" if i == 0 else "", UI.T2, false, 14, 38)
		b.custom_minimum_size = Vector2(40, 38)
		if phone and i != 0:
			# on the phone one button cycles 1x/2x/4x
			b.pressed.connect(_cycle_speed)
		else:
			b.pressed.connect(_set_speed.bind(i))
		sh.add_child(b)
		_speed_btns.append([i, b])
	var menu := UI.button("", "menu", UI.T2, false, 14, 38)
	menu.custom_minimum_size = Vector2(40, 38)
	menu.pressed.connect(_open_menu)
	if not phone:
		sh.add_child(menu)
	hud.add_child(sp)
	sp.reset_size()
	if phone:
		sp.position = Vector2(W - sp.size.x - 14.0, 48)
		sp.visible = true
	else:
		sp.position = Vector2(W - sp.size.x - 20.0, 16)


func _vsep() -> Control:
	var c := ColorRect.new()
	c.color = UI.LINE
	c.custom_minimum_size = Vector2(1, 30)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _cycle_speed() -> void:
	_set_speed(1 + (Game.speed % 3))


func _set_speed(s: int) -> void:
	Game.set_speed(s)
	_refresh_speed()


func _refresh_speed() -> void:
	for pair in _speed_btns:
		var i: int = pair[0]
		var b: Button = pair[1]
		var on := Game.speed == i if not (phone and i != 0) else Game.speed > 0
		if phone and i != 0:
			b.text = ["", "1×", "2×", "4×"][maxi(Game.speed, 1)]
		UI.style_button(b, UI.GOLD if on else UI.T2, on and i != 0)
		if i == 0:
			b.icon = UI.icon_tex("play" if Game.speed == 0 else "pause")
			UI.style_button(b, UI.GOLD if Game.speed == 0 else UI.T2, false)


func _refresh_hud() -> void:
	if not playing or _tb_money == null:
		return
	var p := Game.player
	_tb_day.text = "Gün %d  ·  %d. yıl" % [Game.day, Game.day / 365 + 1]
	_tb_money.text = Fmt.money(Game.treasury[p], p)
	var net := Game.income(p) * Game.eco[p] - Game.troops[p] * Game.upkeep(p)
	_tb_income.text = ("+" if net >= 0.0 else "") + Fmt.money(net, p) + " / gün"
	_tb_income.add_theme_color_override("font_color", UI.GOLD if net >= 0.0 else UI.RED)
	_tb_army.text = Fmt.troops(Game.troops[p])
	if _tb_land:
		_tb_land.text = str(Game.territory_count(p))
	if _recruit_sub:
		_recruit_sub.text = "+%s asker" % Fmt.troops(Game.treasury[p] * 0.25 / Game.soldier_cost(p))
	_refresh_speed()


# ---------------------------------------------------------------- budget, dock, feed (desktop)

func _build_budget() -> void:
	var p := UI.panel(14)
	var v := UI.vbox(8)
	p.add_child(v)
	v.add_child(UI.caps("Bütçe", 11))
	var row := UI.hbox()
	_budget_l = UI.label("", 13, UI.GREEN, UI.font_mid)
	_budget_r = UI.label("", 13, UI.BLUE, UI.font_mid)
	row.add_child(_budget_l)
	row.add_child(UI.spacer())
	row.add_child(_budget_r)
	v.add_child(row)
	_budget_slider = _make_budget_slider()
	v.add_child(_budget_slider)
	var help := UI.label("Ekonomiye verdiğin para kasada birikir ve ülkeyi büyütür. Orduya verdiğin para her gün asker olur.", 11, UI.T2)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size = Vector2(230, 0)
	v.add_child(help)
	p.custom_minimum_size = Vector2(258, 0)
	hud.add_child(p)
	p.reset_size()
	p.position = Vector2(20, H - p.size.y - 20.0)
	_refresh_budget_labels()


func _make_budget_slider() -> HSlider:
	var s := HSlider.new()
	s.min_value = 20
	s.max_value = 90
	s.step = 5
	s.value = Game.eco[Game.player] * 100.0
	s.custom_minimum_size = Vector2(200, 22)
	s.focus_mode = Control.FOCUS_NONE
	var grab := _circle_tex(22)
	s.add_theme_icon_override("grabber", grab)
	s.add_theme_icon_override("grabber_highlight", grab)
	var bgs := StyleBoxFlat.new()
	bgs.bg_color = UI.BLUE
	bgs.set_corner_radius_all(5)
	bgs.content_margin_top = 5
	bgs.content_margin_bottom = 5
	s.add_theme_stylebox_override("slider", bgs)
	var fill: StyleBoxFlat = bgs.duplicate()
	fill.bg_color = UI.GREEN
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.value_changed.connect(func(v):
		Game.eco[Game.player] = v / 100.0
		_refresh_budget_labels()
		_refresh_hud())
	return s


func _circle_tex(d: int) -> Texture2D:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c := Vector2(d / 2.0, d / 2.0)
	for x in d:
		for y in d:
			var dist := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var a := clampf(d / 2.0 - dist, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _refresh_budget_labels() -> void:
	if _budget_l == null:
		return
	var e := int(round(Game.eco[Game.player] * 100.0))
	_budget_l.text = "Ekonomi %%%d" % e
	_budget_r.text = "Ordu %%%d" % (100 - e)


func _build_dock() -> void:
	var p := UI.panel(8)
	var h := UI.hbox(8)
	p.add_child(h)
	var specs := [
		["Asker topla", "plus", UI.BLUE, "_recruit"],
		["Saldır", "sword", UI.RED, "_dock_attack"],
		["Barış / İttifak", "hand", UI.GREEN, "_dock_diplo"],
	]
	for sp in specs:
		var b := Button.new()
		b.custom_minimum_size = Vector2(176, 58)
		b.focus_mode = Control.FOCUS_NONE
		UI.style_button(b, sp[2], false)
		var row := UI.hbox(12)
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 12
		row.alignment = BoxContainer.ALIGNMENT_BEGIN
		var ic := UI.icon(sp[1], 22, sp[2])
		row.add_child(ic)
		var tv := UI.vbox(0)
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.add_child(UI.label(sp[0], 16, UI.T1, UI.font_disp))
		var sub := UI.label("", 11, UI.T2)
		tv.add_child(sub)
		row.add_child(tv)
		b.add_child(row)
		b.pressed.connect(Callable(self, sp[3]))
		h.add_child(b)
		if sp[3] == "_recruit":
			_recruit_sub = sub
		elif sp[3] == "_dock_attack":
			sub.text = "Bir ülke seç"
		else:
			sub.text = "Ülke seç, teklif et"
	hud.add_child(p)
	p.reset_size()
	p.position = Vector2((W - p.size.x) / 2.0, H - p.size.y - 20.0)


func _build_feed() -> void:
	_feed_box = UI.vbox(6)
	_feed_box.custom_minimum_size = Vector2(270, 0)
	hud.add_child(_feed_box)
	_render_feed()


func _render_feed() -> void:
	if _feed_box == null or phone:
		return
	UI.clear(_feed_box)
	for item in _feed.slice(maxi(_feed.size() - 3, 0)):
		var p := UI.panel(10, UI.BG, 12)
		var h := UI.hbox(10)
		p.add_child(h)
		var dot := ColorRect.new()
		dot.color = item[1]
		dot.custom_minimum_size = Vector2(8, 8)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(dot)
		var v := UI.vbox(0)
		v.add_child(UI.label(item[0], 13, UI.T1, UI.font_mid))
		v.add_child(UI.label(item[2], 11, UI.T3))
		h.add_child(v)
		p.custom_minimum_size = Vector2(270, 0)
		_feed_box.add_child(p)
	_feed_box.reset_size()
	_feed_box.position = Vector2(W - 270.0 - 20.0, H - _feed_box.size.y - 20.0)
	if _war_card and not phone:
		_feed_box.visible = _panel == null


func _on_news(text: String, col: Color, sub: String) -> void:
	# keep the feed about the player and big moves only
	_feed.append([text, col, sub])
	if _feed.size() > 30:
		_feed.pop_front()
	_render_feed()


# ---------------------------------------------------------------- phone bottom sheet

func _build_phone_bottom() -> void:
	if sel >= 0:
		return
	var sheet := _sheet()
	var v := UI.vbox(10)
	sheet.add_child(v)
	var row := UI.hbox()
	_budget_l = UI.label("", 13, UI.GREEN, UI.font_mid)
	_budget_r = UI.label("", 13, UI.BLUE, UI.font_mid)
	row.add_child(_budget_l)
	row.add_child(UI.spacer())
	row.add_child(_budget_r)
	v.add_child(row)
	_budget_slider = _make_budget_slider()
	v.add_child(_budget_slider)
	var h := UI.hbox(10)
	var rb := UI.button("Asker topla", "plus", UI.BLUE, false, 15, 48)
	rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rb.pressed.connect(_recruit)
	h.add_child(rb)
	var mb := UI.button("Menü", "menu", UI.T2, false, 15, 48)
	mb.pressed.connect(_open_menu)
	h.add_child(mb)
	v.add_child(h)
	var hint := UI.label("Bir ülkeye dokun: saldır ya da ittifak kur.", 12, UI.T3)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	_fit_sheet(sheet)
	_refresh_budget_labels()


func _sheet() -> PanelContainer:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.07, 0.1, 0.15, 0.97)
	s.corner_radius_top_left = 24
	s.corner_radius_top_right = 24
	s.border_color = UI.LINE
	s.border_width_top = 1
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 14
	s.content_margin_bottom = 26
	s.shadow_color = Color(0, 0, 0, 0.5)
	s.shadow_size = 18
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", s)
	return p


func _fit_sheet(sheet: PanelContainer) -> void:
	sheet.custom_minimum_size = Vector2(W, 0)
	hud.add_child(sheet)
	sheet.reset_size()
	sheet.position = Vector2(0, H - sheet.size.y)


# ---------------------------------------------------------------- actions

func _recruit() -> void:
	var got := Game.recruit(Game.player)
	if got <= 0.0:
		_toast_show("Kasada para yok.", UI.RED)
	else:
		_toast_show("%s asker katıldı" % Fmt.troops(got), UI.BLUE)
	_refresh_hud()
	if sel >= 0:
		_open_panel(sel)


func _dock_attack() -> void:
	if sel < 0:
		_toast_show("Önce haritadan bir ülke seç.", UI.T2)
		return
	_do_attack(sel)


func _dock_diplo() -> void:
	if sel < 0:
		_toast_show("Önce haritadan bir ülke seç.", UI.T2)
		return
	_do_diplo(sel)


func _do_attack(t: int) -> void:
	var why := Game.can_attack(Game.player, t)
	if why != "":
		_toast_show(why, UI.RED)
		return
	var f := Game.attack(Game.player, t)
	if f.is_empty():
		return
	_close_panel()
	_set_speed(maxi(_speed_before, 1))
	map.refresh()


func _do_diplo(t: int) -> void:
	var d := Game.own[t]
	var p := Game.player
	if d == p:
		return
	if Game.is_at_war(p, d):
		if Game.offer_peace(p, d):
			_toast_show("%s barışı kabul etti." % Data.name_of(d), UI.GREEN)
		else:
			_toast_show("%s barışı reddetti." % Data.name_of(d), UI.RED)
	elif Game.is_ally(p, d):
		Game.break_alliance(p, d)
		_toast_show("%s ile ittifak bitti." % Data.name_of(d), UI.T2)
	else:
		if Game.propose_alliance(p, d):
			_toast_show("%s ittifakı kabul etti." % Data.name_of(d), UI.GREEN)
		else:
			_toast_show("%s şimdilik istemiyor. 30 gün sonra yine sorabilirsin." % Data.name_of(d), UI.T2)
	map.refresh()
	if sel >= 0:
		_open_panel(sel)


# ---------------------------------------------------------------- selection + panel

func _on_territory_clicked(t: int) -> void:
	if _modal:
		return
	_select(t)


func _select(t: int) -> void:
	sel = t
	map.select(t)
	if not playing:
		_build_ui()
		return
	if t < 0:
		_close_panel()
		return
	if _panel == null:
		_speed_before = Game.speed
		Game.set_speed(0)
	_open_panel(t)
	var r: Rect2 = Data.bboxes[t]
	if not phone:
		map.focus_rect(r.merge(Data.bboxes[Game.player]).grow(40.0), 0.7, 220.0, 0.5)
	else:
		map.focus_rect(r.grow(maxf(r.size.x, r.size.y) * 1.5 + 20.0), 1.0, 0.0, 0.5, 110.0, 0.6)


func _close_panel() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
		if Game.speed == 0 and _speed_before > 0:
			Game.set_speed(_speed_before)
	sel = -1
	map.select(-1)
	if phone:
		_build_ui()
	_refresh_hud()
	_render_feed()


func _open_panel(t: int) -> void:
	if _panel:
		_panel.queue_free()
	if phone:
		_panel = _phone_panel(t)
	else:
		_panel = _desktop_panel(t)
	_render_feed()
	_refresh_hud()


func _relation_chips(t: int) -> HBoxContainer:
	var p := Game.player
	var d := Game.own[t]
	var row := UI.hbox(6)
	if d == p:
		row.add_child(UI.chip("Senin", UI.GOLD))
	elif Game.is_at_war(p, d):
		row.add_child(UI.chip("Savaştasınız", UI.RED))
	elif Game.is_ally(p, d):
		row.add_child(UI.chip("Müttefik", UI.GREEN))
	elif Game.in_truce(p, d):
		row.add_child(UI.chip("Ateşkes", UI.BLUE))
	else:
		row.add_child(UI.chip("Tarafsız", UI.T2))
	if d != p:
		var s := Game.source_for(p, t)
		if s >= 0:
			row.add_child(UI.chip("Kara sınırı var" if Data.is_land_neighbor(s, t) else "Deniz yolu var", UI.GREEN if Data.is_land_neighbor(s, t) else UI.BLUE))
		else:
			row.add_child(UI.chip("Ulaşamıyorsun", UI.T3))
	if d != t:
		row.add_child(UI.chip("%s elinde" % Fmt.gen(Data.name_of(d)), Game.territory_color(t).lightened(0.3)))
	if Game.unrest[t] > 0.05:
		row.add_child(UI.chip("Huzursuz", UI.RED))
	return row


func _desktop_panel(t: int) -> Control:
	var c: Dictionary = Data.countries[t]
	var p := Game.player
	var d := Game.own[t]
	var root := UI.panel(22, Color(0.07, 0.1, 0.15, 0.97), 0)
	var v := UI.vbox(14)
	root.add_child(v)
	# header
	var head := UI.hbox(14)
	head.add_child(UI.flag_rect(t, 58))
	var hv := UI.vbox(2)
	hv.add_child(UI.label(Data.full_name(t) if Data.full_name(t).length() <= 18 else Data.name_of(t), 28, UI.T1, UI.font_disp))
	hv.add_child(UI.label("%s  ·  %s kişi" % [c.capital, Fmt.num(float(c.population))], 13, UI.T2))
	head.add_child(hv)
	head.add_child(UI.spacer())
	var x := UI.button("", "x", UI.T2, false, 14, 36)
	x.custom_minimum_size = Vector2(36, 36)
	x.pressed.connect(_close_panel)
	head.add_child(x)
	v.add_child(head)
	v.add_child(_relation_chips(t))

	var inc := float(Game.gdp[t]) * Game.TAX / 365.0 * (1.0 - 0.5 * Game.unrest[t])
	var cards := UI.hbox(10)
	cards.add_child(_stat_card("Günlük gelir", Fmt.money(inc, t), ("≈ " + Fmt.money(inc, p) + " senin paranla") if Data.countries[t].currency.code != Data.countries[p].currency.code else "bu bölgeden"))
	if d == p:
		cards.add_child(_stat_card("Bölgen", "Huzursuzluk %s" % Fmt.pct(Game.unrest[t]), "Yeni alınan yer önce yarım gelir verir"))
		v.add_child(cards)
	else:
		var defs := Game.defenders(t)
		cards.add_child(_stat_card("Ordusu", Fmt.troops(defs) + " asker", "Seninki " + Fmt.troops(Game.free_troops(p)) + " boşta"))
		v.add_child(cards)
		var mine := Game.free_troops(p) * Game.ATTACK_SHARE * Game.quality(p)
		var theirs := Game.defence_strength(t)
		v.add_child(UI.caps("Güç dengesi", 10))
		var row := UI.hbox()
		row.add_child(UI.label("Sen " + Fmt.troops(Game.free_troops(p) * Game.ATTACK_SHARE), 12, UI.GOLD, UI.font_mid))
		row.add_child(UI.spacer())
		row.add_child(UI.label(Data.name_of(t) + " " + Fmt.troops(defs), 12, UI.T2, UI.font_mid))
		v.add_child(row)
		v.add_child(UI.split_bar(mine, theirs, UI.GOLD, Color("#9AA6B8")))
		var why := Game.can_attack(p, t)
		if why == "" or Game.is_at_war(p, d):
			var est := Game.estimate(p, t, Game.free_troops(p) * Game.ATTACK_SHARE)
			var box := UI.panel(14, Color(1, 0.42, 0.37, 0.08), 14, Color(1, 0.42, 0.37, 0.3))
			var bv := UI.vbox(8)
			box.add_child(bv)
			var bh := UI.hbox(8)
			bh.add_child(UI.icon("sword", 18, UI.RED))
			bh.add_child(UI.label("Saldırırsan", 16, UI.T1, UI.font_disp))
			bv.add_child(bh)
			var g := UI.hbox(26)
			g.add_child(_stat_small("Kazanma", Fmt.pct(est.chance), UI.GREEN if est.chance >= 0.6 else (UI.GOLD if est.chance >= 0.35 else UI.RED)))
			g.add_child(_stat_small("Süre", ("~%d gün" % int(ceil(est.days))) if est.days < 400 else "Çok uzun", UI.T1))
			g.add_child(_stat_small("Kayıp", "~" + Fmt.troops(est.loss) + " asker", Color("#FF8A7E")))
			bv.add_child(g)
			v.add_child(box)
			var gain := UI.panel(14, Color(0.96, 0.73, 0.26, 0.06), 14, Color(0.96, 0.73, 0.26, 0.22))
			var gv := UI.vbox(6)
			gain.add_child(gv)
			var gh := UI.hbox(8)
			gh.add_child(UI.icon("crown", 18, UI.GOLD))
			gh.add_child(UI.label("Alırsan", 16, UI.T1, UI.font_disp))
			gv.add_child(gh)
			gv.add_child(_kv("Gelir", "+" + Fmt.money(inc * 0.5, p) + " / gün, sonra " + Fmt.money(inc, p)))
			gv.add_child(_kv("Nüfus", "+" + Fmt.num(float(c.population)) + " kişi"))
			gv.add_child(_kv("İlk aylar", "Halk huzursuz, gelir yarım"))
			v.add_child(gain)
		else:
			var nb := UI.label(why, 13, UI.T2)
			v.add_child(nb)
		var fill := Control.new()
		fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(fill)
		var atk := UI.button("Saldır", "sword", UI.RED, true, 19, 56)
		atk.disabled = why != ""
		atk.pressed.connect(_do_attack.bind(t))
		v.add_child(atk)
		var h2 := UI.hbox(10)
		var dip_text := "Barış teklif et" if Game.is_at_war(p, d) else ("İttifakı bitir" if Game.is_ally(p, d) else "İttifak öner")
		var dip := UI.button(dip_text, "dove" if Game.is_at_war(p, d) else "hand", UI.GREEN, false, 15, 48)
		dip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dip.pressed.connect(_do_diplo.bind(t))
		h2.add_child(dip)
		var rec := UI.button("Asker topla", "plus", UI.BLUE, false, 15, 48)
		rec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rec.pressed.connect(_recruit)
		h2.add_child(rec)
		v.add_child(h2)
	var w := 400.0
	root.custom_minimum_size = Vector2(w, H)
	hud.add_child(root)
	root.position = Vector2(W - w, 0)
	root.size = Vector2(w, H)
	return root


func _stat_card(k: String, v: String, s: String) -> Control:
	var p := UI.panel(12, UI.BG2, 12)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vb := UI.vbox(2)
	p.add_child(vb)
	vb.add_child(UI.caps(k, 10))
	vb.add_child(UI.label(v, 19, UI.T1, UI.font_disp))
	var sl := UI.label(s, 11, UI.T3)
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.custom_minimum_size = Vector2(150, 0)
	vb.add_child(sl)
	return p


func _kv(k: String, v: String) -> Control:
	var h := UI.hbox()
	h.add_child(UI.label(k, 13, UI.T2))
	h.add_child(UI.spacer())
	h.add_child(UI.label(v, 13, UI.T1, UI.font_mid))
	return h


func _phone_panel(t: int) -> Control:
	UI.clear(hud)
	_reset_refs()
	_toast = null
	_modal = null
	_build_topbar()
	_war_banner = null
	_war_card = null
	_refresh_war_banner_only()
	var c: Dictionary = Data.countries[t]
	var p := Game.player
	var d := Game.own[t]
	var sheet := _sheet()
	var v := UI.vbox(10)
	sheet.add_child(v)
	var head := UI.hbox(12)
	head.add_child(UI.flag_rect(t, 40))
	var hv := UI.vbox(0)
	hv.add_child(UI.label(Data.name_of(t), 20, UI.T1, UI.font_disp))
	var sub := "Senin bölgen" if d == p else ("%s · ordusu %s" % [_status_text(t), Fmt.troops(Game.defenders(t))])
	hv.add_child(UI.label(sub, 12, UI.T2))
	head.add_child(hv)
	head.add_child(UI.spacer())
	var why := Game.can_attack(p, t)
	if d != p and why == "":
		var est := Game.estimate(p, t, Game.free_troops(p) * Game.ATTACK_SHARE)
		var cv := UI.vbox(0)
		cv.add_child(UI.label("Kazanma", 11, UI.T2))
		cv.add_child(UI.label(Fmt.pct(est.chance), 20, UI.GREEN if est.chance >= 0.6 else UI.GOLD, UI.font_disp))
		head.add_child(cv)
	var x := UI.button("", "x", UI.T2, false, 14, 34)
	x.custom_minimum_size = Vector2(34, 34)
	x.pressed.connect(_close_panel)
	head.add_child(x)
	v.add_child(head)
	if d == p:
		v.add_child(_kv("Günlük gelir", Fmt.money(float(Game.gdp[t]) * Game.TAX / 365.0, p)))
		v.add_child(_kv("Huzursuzluk", Fmt.pct(Game.unrest[t])))
	else:
		var atk := UI.button("Saldır", "sword", UI.RED, true, 18, 54)
		atk.disabled = why != ""
		atk.pressed.connect(_do_attack.bind(t))
		v.add_child(atk)
		if why != "":
			var wl := UI.label(why, 12, UI.T2)
			wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(wl)
	var h2 := UI.hbox(10)
	if d != p:
		var dip := UI.button("Barış" if Game.is_at_war(p, d) else ("İttifakı bitir" if Game.is_ally(p, d) else "İttifak"), "dove" if Game.is_at_war(p, d) else "hand", UI.GREEN, false, 14, 46)
		dip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dip.pressed.connect(_do_diplo.bind(t))
		h2.add_child(dip)
	var rec := UI.button("Asker topla", "plus", UI.BLUE, false, 14, 46)
	rec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rec.pressed.connect(_recruit)
	h2.add_child(rec)
	v.add_child(h2)
	_fit_sheet(sheet)
	return sheet


func _status_text(t: int) -> String:
	var p := Game.player
	var d := Game.own[t]
	if Game.is_at_war(p, d):
		return "Savaştasınız"
	if Game.is_ally(p, d):
		return "Müttefik"
	if Game.in_truce(p, d):
		return "Ateşkes"
	return "Tarafsız"


# ---------------------------------------------------------------- war UI

func _player_front() -> Dictionary:
	for f in Game.fronts:
		if f.attacker == Game.player:
			return f
	for f in Game.fronts:
		if f.defender == Game.player:
			return f
	return {}


func _refresh_war() -> void:
	if not playing:
		return
	if _war_banner:
		_war_banner.queue_free()
		_war_banner = null
	if _war_card:
		_war_card.queue_free()
		_war_card = null
	var f := _player_front()
	if f.is_empty():
		_render_feed()
		return
	_refresh_war_banner_only()
	if phone and sel >= 0:
		return
	var p := Game.player
	var attacking: bool = f.attacker == p
	var card: PanelContainer = _sheet() if phone else UI.panel(16)
	var v := UI.vbox(8)
	card.add_child(v)
	var row := UI.hbox()
	row.add_child(UI.caps("Ele geçirilen toprak" if attacking else "Kaybettiğin toprak", 11))
	row.add_child(UI.spacer())
	var pct := clampf(f.progress, 0.0, 1.0)
	row.add_child(UI.label(Fmt.pct(pct), 24, UI.GOLD if attacking else UI.RED, UI.font_disp))
	v.add_child(row)
	v.add_child(UI.split_bar(pct, 1.0 - pct, UI.GOLD if attacking else UI.RED, Color("#3A1512") if attacking else Color(0.96, 0.73, 0.26, 0.35), 12))
	var st := UI.hbox(22)
	st.add_child(_stat_small("Senin kaybın", Fmt.troops(f.lost_att if attacking else f.lost_def), UI.T1))
	st.add_child(_stat_small("Onların kaybı", Fmt.troops(f.lost_def if attacking else f.lost_att), Color("#FF8A7E")))
	var est := Game.estimate(f.attacker, f.target, f.troops)
	var left: float = (1.0 - f.progress) * est.days
	st.add_child(_stat_small("Kalan süre", ("~%d gün" % int(ceil(left))) if est.days < 400 else "Belirsiz", UI.T1))
	if not phone:
		st.add_child(UI.spacer())
		_war_buttons(st, f, attacking)
		v.add_child(st)
	else:
		v.add_child(st)
		var bh := UI.hbox(10)
		_war_buttons(bh, f, attacking)
		v.add_child(bh)
	if phone:
		_fit_sheet(card)
	else:
		card.custom_minimum_size = Vector2(640, 0)
		hud.add_child(card)
		card.reset_size()
		card.position = Vector2((W - card.size.x) / 2.0, H - card.size.y - 98.0)
	_war_card = card
	_render_feed()


func _war_buttons(box: HBoxContainer, f: Dictionary, attacking: bool) -> void:
	var tb := UI.button("Takviye gönder" if not phone else "Takviye", "plus", UI.BLUE, false, 14, 44)
	tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL if phone else Control.SIZE_FILL
	tb.pressed.connect(func():
		var add := Game.free_troops(Game.player) * 0.5
		if attacking and add > 1000.0:
			f.troops += add
			f.start_troops = maxf(f.start_troops, f.troops)
			_toast_show("%s asker cepheye gitti" % Fmt.troops(add), UI.BLUE)
		elif not attacking:
			_toast_show("Savunmada bütün boştaki askerin zaten savaşıyor.", UI.T2)
		else:
			_toast_show("Boşta askerin yok.", UI.T2)
		_refresh_war())
	box.add_child(tb)
	var other: int = f.defender if attacking else f.attacker
	var pb := UI.button("Barış teklif et", "dove", UI.GREEN, false, 14, 44)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL if phone else Control.SIZE_FILL
	pb.pressed.connect(func():
		if Game.offer_peace(Game.player, other):
			_toast_show("%s barışı kabul etti." % Data.name_of(other), UI.GREEN)
		else:
			_toast_show("%s barışı reddetti." % Data.name_of(other), UI.RED)
		map.refresh()
		_refresh_war())
	box.add_child(pb)


func _refresh_war_banner_only() -> void:
	var f := _player_front()
	if f.is_empty():
		return
	if _war_banner:
		_war_banner.queue_free()
	var p := Game.player
	var other: int = f.defender if f.attacker == p else f.attacker
	var s := UI.panel(10 if phone else 12, Color(0.22, 0.06, 0.05, 0.94), 16, Color(1, 0.42, 0.37, 0.45))
	var h := UI.hbox(10)
	s.add_child(h)
	h.add_child(UI.chip("SAVAŞ" if f.attacker == p else "SAVUNMA", Color("#FF5A4E")))
	h.add_child(UI.flag_rect(p, 26 if phone else 32))
	if not phone:
		h.add_child(UI.label(Data.name_of(p), 19, UI.T1, UI.font_disp))
	h.add_child(UI.icon("sword", 18, Color("#FF8A7E")))
	h.add_child(UI.flag_rect(other, 26 if phone else 32))
	h.add_child(UI.label(Data.name_of(other), 19 if not phone else 15, UI.T1, UI.font_disp))
	h.add_child(UI.label("·  %d. gün" % (Game.day - int(f.day) + 1), 13, UI.T2))
	hud.add_child(s)
	s.reset_size()
	if phone:
		s.position = Vector2(14, 112)
		s.size.x = W - 28.0
	else:
		s.position = Vector2((W - s.size.x) / 2.0 - (200.0 if _panel else 0.0), 16)
	_war_banner = s


## Shows the fought-over land above the war card.
func _focus_war(t: int, duration := 0.8) -> void:
	var r: Rect2 = Data.bboxes[t]
	var g := maxf(r.size.x, r.size.y) * 0.35 + 6.0
	map.focus_rect(r.grow(g), 1.0, 0.0, duration, 150.0 if phone else 110.0, 0.62)


func _on_front_started(f: Dictionary) -> void:
	if f.attacker == Game.player:
		_focus_war(f.target)
	_refresh_war()


func _on_player_attacked(f: Dictionary) -> void:
	_speed_before = maxi(Game.speed, 1)
	Game.set_speed(0)
	_toast_show("%s sana saldırdı! Hedef: %s" % [Data.name_of(f.attacker), Data.name_of(f.target)], UI.RED)
	_focus_war(f.target)
	_refresh_war()
	_refresh_speed()


func _on_captured(t: int, from_nation: int, to_nation: int) -> void:
	map.refresh()
	if to_nation == Game.player:
		_toast_show("%s ele geçirildi!" % Data.name_of(t), UI.GOLD, "Gelir artacak, halk bir süre huzursuz")
	elif from_nation == Game.player:
		_toast_show("%s, %s aldı" % [Data.name_of(to_nation), Fmt.acc(Data.name_of(t))], UI.RED)
	_refresh_war()
	_refresh_hud()


func _on_day(d: int) -> void:
	_refresh_hud()
	if _war_card or not _player_front().is_empty():
		_refresh_war()
	if d % 15 == 0:
		_save()


# ---------------------------------------------------------------- toast, modal, menu

func _toast_show(text: String, col: Color, sub := "") -> void:
	if is_instance_valid(_toast):
		_toast.queue_free()
	var bright := col == UI.GOLD
	var p := UI.panel(14, col if bright else UI.BG, 14, Color(col.r, col.g, col.b, 0.5))
	var v := UI.vbox(2)
	p.add_child(v)
	var l := UI.label(text, 16 if not phone else 14, UI.DARK if bright else UI.T1, UI.font_disp)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(minf(W - 60.0, 420.0), 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	if sub != "":
		var s := UI.label(sub, 12, UI.DARK if bright else UI.T2)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(s)
	hud.add_child(p)
	p.reset_size()
	p.position = Vector2((W - p.size.x) / 2.0 - (200.0 if (_panel and not phone) else 0.0), 90.0 if not phone else 170.0)
	_toast = p
	if _toast_tween:
		_toast_tween.kill()
	p.modulate.a = 0.0
	_toast_tween = p.create_tween()
	_toast_tween.tween_property(p, "modulate:a", 1.0, 0.2)
	_toast_tween.tween_interval(2.6)
	_toast_tween.tween_property(p, "modulate:a", 0.0, 0.5)
	_toast_tween.tween_callback(p.queue_free)


func _modal_card(title: String, body: String, buttons: Array) -> void:
	if _modal:
		_modal.queue_free()
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.add_child(shade)
	shade.position = Vector2.ZERO
	shade.size = Vector2(W, H)
	var card := UI.panel(22)
	var v := UI.vbox(12)
	card.add_child(v)
	v.add_child(UI.label(title, 24, UI.T1, UI.font_disp))
	var b := UI.label(body, 14, UI.T2)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(minf(W - 80.0, 380.0), 0)
	v.add_child(b)
	var h := UI.hbox(10)
	for spec in buttons:
		var bt := UI.button(spec[0], spec[1], spec[2], spec[3], 15, 46)
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cb: Callable = spec[4]
		bt.pressed.connect(func():
			_close_modal()
			cb.call())
		h.add_child(bt)
	v.add_child(h)
	shade.add_child(card)
	card.reset_size()
	card.position = (Vector2(W, H) - card.size) / 2.0
	_modal = shade


func _close_modal() -> void:
	if _modal:
		_modal.queue_free()
		_modal = null


func _on_peace_offer(n: int) -> void:
	_speed_before = maxi(Game.speed, 1)
	Game.set_speed(0)
	_refresh_speed()
	var accept := func():
		Game.make_peace(Game.player, n)
		map.refresh()
		_refresh_war()
		_set_speed(_speed_before)
	var refuse := func():
		_set_speed(_speed_before)
	var body := "Savaş onlar için kötü gidiyor. Kabul edersen cepheler kapanır ve %d gün ateşkes olur." % Game.TRUCE_DAYS
	_modal_card("%s barış istiyor" % Data.name_of(n), body,
		[["Kabul et", "dove", UI.GREEN, true, accept], ["Savaşa devam", "sword", UI.RED, false, refuse]])


func _on_game_over(won: bool) -> void:
	Game.set_speed(0)
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var title := "Dünya senin" if won else "Ülken haritadan silindi"
	var body := ("%d günde bütün dünyayı aldın." % Game.day) if won else ("%d gün dayandın. Başka bir ülkeyle yeniden dene." % Game.day)
	_modal_card(title, body, [["Yeni oyun", "flag", UI.GOLD, true, _new_game]])


func _open_menu() -> void:
	_speed_before = maxi(Game.speed, 1)
	Game.set_speed(0)
	_refresh_speed()
	var resume := func():
		_set_speed(_speed_before)
	_modal_card("Menü", "Oyun her 15 günde bir ve kapatırken kendiliğinden kaydedilir.",
		[["Devam", "play", UI.GOLD, true, resume], ["Yeni oyun", "flag", UI.T2, false, _new_game]])


func _new_game() -> void:
	_save()
	playing = false
	Game.started = false
	sel = -1
	map.select(-1)
	map.refresh()
	map.reset_view()
	_build_ui()


# ---------------------------------------------------------------- screenshots (CI)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await _frames(8)
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	img.save_png(_shots_dir.path_join(name + ".png"))
	print("shot ", name)


func _run_shots() -> void:
	var pre := "telefon-" if phone else "masaustu-"
	await _frames(10)
	_select(Data.index_of["TUR"])
	await _shot(pre + "0-baslangic")
	_start_game(Data.index_of["TUR"])
	Game.defeat_enabled = false
	Game.rng.seed = 7
	Game.set_speed(0)
	for i in 210:
		Game.tick()
	map.refresh()
	_build_ui()
	map.reset_view()
	if not phone:
		map.focus_rect(Rect2(400, 300, 3200, 1400), 1.0, 0.0, 0.0)
	await _shot(pre + "1-ana-harita")
	# pick the weakest reachable neighbour of the player
	var target := -1
	var best := INF
	for t in Data.count():
		if Game.own[t] == Game.player or Game.can_attack(Game.player, t) != "":
			continue
		var ds := Game.defence_strength(t)
		if Data.is_land_neighbor(Game.source_for(Game.player, t), t):
			ds *= 0.2
		if ds < best:
			best = ds
			target = t
	if target < 0:
		get_tree().quit()
		return
	_select(target)
	if not phone:
		map.focus_rect(Data.bboxes[target].merge(Data.bboxes[Game.player]).grow(40.0), 0.7, 220.0, 0.0)
	await _shot(pre + "2-ulke-paneli")
	_do_attack(target)
	Game.set_speed(0)
	var f := Game.front_on(target)
	var guard := 0
	print("shots: attack on ", Data.name_of(target), " front=", not f.is_empty(), " fronts=", Game.fronts.size(), " day=", Game.day)
	while not f.is_empty() and f.progress < 0.55 and guard < 200:
		Game.tick()
		guard += 1
	print("shots: after ", guard, " days progress=", f.get("progress", -1.0), " day=", Game.day)
	map.refresh()
	_refresh_war()
	_focus_war(target, 0.0)
	await _shot(pre + "3-savas")
	guard = 0
	while not Game.front_on(target).is_empty() and guard < 300:
		Game.tick()
		guard += 1
	map.refresh()
	_refresh_war()
	await _shot(pre + "4-sonra")
	get_tree().quit()
