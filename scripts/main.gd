extends Node
## Main scene: the map plus every screen on top of it.

const SAVE_PATH := "user://save.json"          # 0.6 and older: one save only
const SAVE_DIR := "user://kayitlar"
const MAX_SAVES := 5
var _slot := ""                                  # file of the game being played
const MapView := preload("res://scripts/map_view.gd")
var VERSION: String = ProjectSettings.get_setting("application/config/version", "")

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
var _modal_queue: Array = []     # questions waiting for the one on screen
var _modal_speed := 0            # speed to go back to after a question
var _shots_dir := ""
var _diff := 1                   # difficulty picked on the start screen
var _last_speed := 1
var _share := 0.5                # share of free troops the player sends to a new front

# widgets rebuilt by _build_ui
var _tb_money: Label
var _tb_income: Label
var _tb_army: Label
var _tb_army_sub: Label
var _tb_land_sub: Label
var _tb_land: Label
var _tb_day: Label
var _speed_btns: Array = []
var _budget_slider: HSlider
var _budget_l: Label
var _budget_r: Label
var _recruit_sub: Label
var _upgrade_sub: Label
var _feed_box: VBoxContainer
var _panel: Control
var _dock: Control
var _war_banner: Control
var _front_sel: Dictionary = {}
var _suggest := -1
var _suggest_share := 0.5
var _attack_paused := {}
var _suggest_day := -999
var _attack_sub: Label
var _hint_btn: Button
var _tb_bar: Control
var _tb_speed: Control
var _war_card: Control
var _war_front: Dictionary = {}
var _war_refs: Dictionary = {}
var _bottom_sheet: Control
var _news_strip: Control
var _hover_card: Control
var _hover_t := -1
var _last_mouse := Vector2.ZERO
var _start_focused := false
var _search: LineEdit
var _search_box: VBoxContainer
var _search_text := ""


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
	Game.alliance_offer.connect(_on_alliance_offer)
	Game.ally_attacked.connect(_on_ally_attacked)
	Game.revolted.connect(_on_revolted)
	Game.player_broke.connect(_on_player_broke)
	Game.goal_done.connect(_on_goal_done)
	Game.year_over.connect(_on_year_over)
	Game.player_event.connect(_on_player_event)
	Game.front_started.connect(func(f):
		if f.attacker == Game.player:
			_hint("cephe"))
	Game.captured.connect(func(_t, _a, b):
		if b == Game.player:
			_hint("ilk-toprak"))
	Game.game_over.connect(_on_game_over)

	map.territory_hovered.connect(_on_hover)
	get_tree().node_added.connect(func(n):
		if n is BaseButton:
			n.pressed.connect(Sfx.play.bind("click")))
	if OS.has_feature("mobile"):
		var dpi := maxf(float(DisplayServer.screen_get_dpi()), 1.0)
		var inches := Vector2(DisplayServer.screen_get_size()).length() / dpi
		if inches < 7.0:
			# phones play upright: the side-ways layout is too small to read
			DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_PORTRAIT)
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
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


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
	if not playing and not _start_focused and sel < 0:
		_start_focused = true
		_start_view()


func _start_view() -> void:
	if phone:
		# show Europe and the Middle East rather than the middle of the Atlantic
		var r: Rect2 = Data.bboxes[Data.index_of["TUR"]].merge(Data.bboxes[Data.index_of["DEU"]]).merge(Data.bboxes[Data.index_of["EGY"]])
		map.focus_rect(r.grow(60.0), 1.0, 0.0, 0.0, 0.0, 0.7)


func _reset_refs() -> void:
	_tb_money = null
	_tb_income = null
	_tb_army = null
	_tb_army_sub = null
	_tb_land_sub = null
	_tb_land = null
	_tb_day = null
	_recruit_sub = null
	_upgrade_sub = null
	_feed_box = null
	_budget_l = null
	_budget_r = null
	_budget_slider = null
	_speed_btns.clear()


func _build_ui() -> void:
	UI.clear(hud)
	_reset_refs()
	_panel = null
	_dock = null
	_bottom_sheet = null
	_news_strip = null
	_hover_card = null
	_search = null
	_search_box = null
	_war_front = {}
	_war_refs = {}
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
	info.custom_minimum_size = Vector2(minf(W - 96.0, 440.0), 0)
	v.add_child(info)
	var saves := _list_saves()
	for k in mini(saves.size(), 3):
		var sv: Dictionary = saves[k]
		var cont := UI.button("Devam et · %s" % sv.text, "play", UI.GOLD, k == 0, 14 if phone else 15, 44)
		cont.pressed.connect(_continue_game.bind(String(sv.path)))
		v.add_child(cont)
	_search = LineEdit.new()
	_search.placeholder_text = "Ülke ara"
	_search.text = _search_text
	_search.custom_minimum_size = Vector2(minf(W - 96.0, 440.0), 42)
	_search.add_theme_font_override("font", UI.font_reg)
	_search.add_theme_font_size_override("font_size", 15)
	_search.add_theme_stylebox_override("normal", UI.panel_style(UI.BG2, 12, UI.LINE, 10))
	_search.add_theme_stylebox_override("focus", UI.panel_style(UI.BG2, 12, Color(0.96, 0.73, 0.26, 0.6), 10))
	_search.text_changed.connect(_on_search)
	v.add_child(_search)
	_search_box = UI.vbox(4)
	v.add_child(_search_box)
	_fill_search()
	var ver := UI.label("Sürüm %s" % VERSION, 11, UI.T3)
	v.add_child(ver)
	_place(card, Vector2(24 if not phone else 14, 24 if not phone else 56))

	if sel >= 0:
		var c: Dictionary = Data.countries[sel]
		var pc := UI.panel(18)
		var pv := UI.vbox(10)
		pc.add_child(pv)
		var head := UI.hbox(12)
		head.add_child(UI.flag_rect(sel, 46))
		var hv := UI.vbox(0)
		hv.add_child(UI.label(Data.name_of(sel), 24, UI.T1, UI.font_disp))
		hv.add_child(UI.label("%s  ·  %s kişi" % [Data.capital_label(sel), Fmt.num(float(c.population))], 13, UI.T2))
		head.add_child(hv)
		pv.add_child(head)
		pv.add_child(_size_tag(sel))
		if sel == Game.strong_nation():
			pv.add_child(UI.chip("Dünyanın en büyük ordusu · asker çok daha ucuz", UI.BLUE))
		var stats := UI.hbox(22)
		stats.add_child(_stat_small("Ordu", Fmt.troops(Game.start_troops(sel)) + " asker", UI.BLUE))
		stats.add_child(_stat_small("Günlük gelir", Fmt.money(float(c.gdp) * Game.TAX / 365.0, sel), UI.GOLD))
		stats.add_child(_stat_small("Para", "%s (%s)" % [c.currency.code, Data.currency_symbol(sel)], UI.GREEN))
		pv.add_child(stats)
		pv.add_child(UI.caps("Zorluk", 10))
		var dh := UI.hbox(8)
		var dtext := ["Komşular sana pek saldırmaz, ordun büyük, saldırıların güçlü, ittifak kurmak kolay. Küçük ülkeler için iyi.", "Komşular güçlenince sana saldırır.", "Komşular birleşip üstüne gelir."]
		for i in Game.DIFFS.size():
			var db := UI.button(Game.DIFFS[i].name, "", UI.GOLD if i == _diff else UI.T2, false, 14, 38)
			db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			db.pressed.connect(func():
				_diff = i
				_build_ui())
			dh.add_child(db)
		pv.add_child(dh)
		pv.add_child(UI.label(dtext[_diff], 12, UI.T2))
		var go := UI.button("Bu ülkeyle başla", "flag", UI.GOLD, true, 18, 52)
		go.pressed.connect(_start_game.bind(sel))
		pv.add_child(go)
		var w := minf(W - 32.0, 460.0)
		pc.custom_minimum_size = Vector2(w, 0)
		hud.add_child(pc)
		pc.reset_size()
		pc.position = Vector2((W - pc.size.x) / 2.0, H - pc.size.y - 24.0)


## How hard a start this country gives, from the size of its economy.
func _size_tag(t: int) -> Control:
	var r: int = Data.gdp_rank[t]
	if r < 20:
		return UI.chip("Büyük ülke · kolay başlangıç", UI.GREEN)
	if r < 70:
		return UI.chip("Orta büyüklükte · dengeli başlangıç", UI.GOLD)
	return UI.chip("Küçük ülke · zor başlangıç", UI.RED)


func _on_search(text: String) -> void:
	_search_text = text
	_fill_search()


func _fill_search() -> void:
	if _search_box == null:
		return
	UI.clear(_search_box)
	var q := Fmt.lower(_search_text.strip_edges())
	if q.length() < 2:
		return
	var hits: Array = []
	for i in Data.count():
		var a := Fmt.lower(Data.name_of(i))
		var b := Fmt.lower(Data.full_name(i))
		if a.begins_with(q) or b.begins_with(q):
			hits.push_front(i)
		elif a.contains(q) or b.contains(q):
			hits.append(i)
	for i in hits.slice(0, 5):
		var bt := UI.button(Data.full_name(i), "", UI.T1, false, 14, 38)
		bt.icon = Data.flag(i)
		bt.expand_icon = true
		bt.add_theme_constant_override("icon_max_width", 28)
		bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bt.pressed.connect(func():
			_search_text = ""
			_select(i))
		_search_box.add_child(bt)
	if hits.is_empty():
		_search_box.add_child(UI.label("Bulunamadı", 12, UI.T3))


func _stat_small(k: String, v: String, col: Color) -> Control:
	var b := UI.vbox(2)
	b.add_child(UI.caps(k, 10))
	b.add_child(UI.label(v, 15, col, UI.font_disp))
	return b


func _start_game(t: int) -> void:
	Game.new_game(t, 0, _diff)
	_attack_paused.clear()
	_slot = _slot_for(t, _diff)
	_feed.clear()
	_modal_queue.clear()
	_modal_speed = 0
	playing = true
	sel = -1
	map.select(-1)
	map.refresh()
	map.focus_rect(Data.bboxes[t].grow(Data.bboxes[t].size.length() * 1.2 + 60.0), 1.0, 0.0, 0.8)
	_build_ui()
	_toast_show("%s senin. Komşularına bak, ilk hedefini seç." % Data.name_of(t), UI.GOLD)
	_hint("basla")


func _continue_game(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY or not Game.load_dict(d):
		_toast_show("Kayıt açılamadı.", UI.RED)
		return
	_slot = _slot_for(Game.player, Game.difficulty)
	_attack_paused.clear()
	playing = true
	sel = -1
	_modal_queue.clear()
	_modal_speed = 0
	Game.set_speed(int(d.get("speed", 1)))
	map.refresh()
	map.focus_rect(Data.bboxes[Game.player].grow(200.0), 1.0, 0.0, 0.8)
	_build_ui()


## One save for each country and difficulty, so a new game never wipes another.
func _slot_for(t: int, diff: int) -> String:
	return SAVE_DIR.path_join("%s-%d.json" % [Data.countries[t].id, diff])


## Saved games, newest first: {path, text, time}. Moves an old single save over.
func _list_saves() -> Array:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	if FileAccess.file_exists(SAVE_PATH):
		var old := FileAccess.open(SAVE_PATH, FileAccess.READ)
		var od = JSON.parse_string(old.get_as_text()) if old else null
		old = null
		if typeof(od) == TYPE_DICTIONARY and od.has("player"):
			DirAccess.rename_absolute(SAVE_PATH, _slot_for(int(od.player), int(od.get("difficulty", 1))))
		else:
			DirAccess.remove_absolute(SAVE_PATH)
	var out: Array = []
	var dir := DirAccess.open(SAVE_DIR)
	if dir == null:
		return out
	for fn in dir.get_files():
		if not fn.ends_with(".json"):
			continue
		var path := SAVE_DIR.path_join(fn)
		var parts := fn.get_basename().split("-")
		if parts.size() != 2 or not Data.index_of.has(parts[0]):
			continue
		var t: int = Data.index_of[parts[0]]
		var dn := int(parts[1])
		var day := -1
		var f := FileAccess.open(path, FileAccess.READ)
		if f:
			# the day is near the start of the file; no need to parse it all
			var head := f.get_buffer(mini(f.get_length(), 4096)).get_string_from_utf8()
			var at := head.find("\"day\":")
			if at >= 0:
				var digits := ""
				for ch in head.substr(at + 6, 12):
					if ch < "0" or ch > "9":
						break
					digits += ch
				if digits != "":
					day = int(digits)
		var text := "%s, %s" % [Data.name_of(t), Game.DIFFS[clampi(dn, 0, Game.DIFFS.size() - 1)].name]
		if day >= 0:
			text += ", " + Fmt.date(day)
		out.append({"path": path, "text": text, "time": FileAccess.get_modified_time(path)})
	out.sort_custom(func(a, b): return int(a.time) > int(b.time))
	# keep only the newest few
	for k in range(MAX_SAVES, out.size()):
		DirAccess.remove_absolute(String(out[k].path))
	return out.slice(0, MAX_SAVES)


func _save() -> void:
	if not playing or not Game.started or not Game.alive[Game.player]:
		return
	if _slot == "":
		_slot = _slot_for(Game.player, Game.difficulty)
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open(_slot, FileAccess.WRITE)
	if f:
		var spd := Game.speed
		if _modal_speed > 0:
			spd = _modal_speed
		elif _panel and Game.speed == 0:
			spd = _speed_before
		var d := Game.save_dict()
		d["speed"] = spd
		f.store_string(JSON.stringify(d))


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
	_tb_army_sub = UI.label("asker", 11, UI.BLUE)
	av.add_child(_tb_army_sub)
	h.add_child(av)
	if not phone:
		h.add_child(_vsep())
		var lv := UI.vbox(0)
		lv.add_child(UI.caps("Toprak", 10))
		_tb_land = UI.label("", 17, UI.T1, UI.font_disp)
		lv.add_child(_tb_land)
		_tb_land_sub = UI.label("ülke", 11, UI.GREEN)
		lv.add_child(_tb_land_sub)
		h.add_child(lv)
	_place(bar, Vector2(14 if phone else 20, 48 if phone else 16))
	if phone:
		bar.size.x = W - 28.0 - 58.0
	_tb_bar = bar

	var sp := UI.panel(6)
	var sh := UI.hbox(4)
	sp.add_child(sh)
	_speed_btns.clear()
	var labels := ["", "1×", "2×", "4×", "8×"]
	var range_ids := [0, 1, 2, 3, 4] if not phone else [0, 2]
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
	_tb_speed = sp


func _vsep() -> Control:
	var c := ColorRect.new()
	c.color = UI.LINE
	c.custom_minimum_size = Vector2(1, 30)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _cycle_speed() -> void:
	_set_speed(1 + (Game.speed % 4))


func _set_speed(s: int) -> void:
	Game.set_speed(s)
	_refresh_speed()


func _refresh_speed() -> void:
	for pair in _speed_btns:
		var i: int = pair[0]
		var b: Button = pair[1]
		var on := Game.speed == i if not (phone and i != 0) else Game.speed > 0
		if phone and i != 0:
			b.text = ["", "1×", "2×", "4×", "8×"][maxi(Game.speed, 1)]
		UI.style_button(b, UI.GOLD if on else UI.T2, on and i != 0)
		if i == 0:
			b.icon = UI.icon_tex("play" if Game.speed == 0 else "pause")
			UI.style_button(b, UI.GOLD if Game.speed == 0 else UI.T2, false)


func _refresh_hud() -> void:
	if not playing or _tb_money == null:
		return
	var p := Game.player
	_refresh_suggestion()
	_tb_day.text = Fmt.date(Game.day)
	_tb_money.text = Fmt.money(Game.treasury[p], p)
	var flow := Game.daily_flow(p)
	var net: float = flow.net
	if Game.broke:
		_tb_income.text = "Kasa boş, askerler gidiyor"
	else:
		_tb_income.text = ("+" if net >= 0.0 else "") + Fmt.money(net, p) + " / gün"
	_tb_income.add_theme_color_override("font_color", UI.GOLD if net >= 0.0 and not Game.broke else UI.RED)
	_tb_army.text = Fmt.troops(Game.troops[p])
	if _tb_army_sub:
		if phone:
			_tb_army_sub.text = "sınırda" if flow.full else "asker"
		else:
			_tb_army_sub.text = "asker · sınır dolu" if flow.full else "asker · sınır %s" % Fmt.troops(Game.manpower_cap(p))
	if _tb_land:
		_tb_land.text = str(Game.territory_count(p))
	if _tb_land_sub:
		_tb_land_sub.text = "ülke · dünya %s" % Fmt.pct(Game.world_share(p))
	if _recruit_sub:
		var ra := Game.recruit_amount(p)
		_recruit_sub.text = ("+%s asker" % Fmt.troops(ra)) if ra >= 1.0 else ("Asker sınırı dolu" if flow.full else "Kasada para yok")
	if _upgrade_sub:
		_upgrade_sub.text = _cheapest_upgrade_text()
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
	var help := UI.label("Ekonomiye verdiğin para kasada birikir ve ülkeyi büyütür. Orduya verdiğin para her gün asker olur; asker sınırı dolunca kasaya kalır.", 11, UI.T2)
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
	_budget_r.text = ("Ordu %%%d" % (100 - e)) + (" · dolu" if Game.daily_flow(Game.player).full else "")


func _build_dock() -> void:
	var p := UI.panel(8)
	var h := UI.hbox(8)
	p.add_child(h)
	var specs := [
		["Asker topla", "plus", UI.BLUE, "_recruit"],
		["Saldır", "sword", UI.RED, "_dock_attack"],
		["Barış / İttifak", "hand", UI.GREEN, "_dock_diplo"],
		["Geliştir", "up", UI.GOLD, "_open_upgrades"],
	]
	for sp in specs:
		var b := Button.new()
		b.custom_minimum_size = Vector2(168, 58)
		b.focus_mode = Control.FOCUS_NONE
		UI.style_button(b, sp[2], false)
		var row := UI.hbox(12)
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 12
		row.offset_right = -10
		row.alignment = BoxContainer.ALIGNMENT_BEGIN
		var ic := UI.icon(sp[1], 22, sp[2])
		row.add_child(ic)
		var tv := UI.vbox(0)
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(UI.label(sp[0], 16, UI.T1, UI.font_disp))
		var sub := UI.label("", 11, UI.T2)
		# a long country name ends in "…" instead of running past the button
		sub.clip_text = true
		sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tv.add_child(sub)
		row.add_child(tv)
		b.add_child(row)
		b.pressed.connect(Callable(self, sp[3]))
		h.add_child(b)
		if sp[3] == "_recruit":
			_recruit_sub = sub
		elif sp[3] == "_open_upgrades":
			_upgrade_sub = sub
		elif sp[3] == "_dock_attack":
			sub.text = "Bir ülke seç"
			_attack_sub = sub
			_suggest_day = -999
		else:
			sub.text = "Ülke seç, teklif et"
	hud.add_child(p)
	p.reset_size()
	p.position = Vector2((W - p.size.x) / 2.0, H - p.size.y - 20.0)
	_dock = p


func _build_feed() -> void:
	_feed_box = UI.vbox(6)
	_feed_box.custom_minimum_size = Vector2(270, 0)
	hud.add_child(_feed_box)
	_render_feed()


func _render_feed() -> void:
	if is_instance_valid(_dock):
		_dock.visible = _panel == null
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
	_feed.append([text, col, sub, Game.day])
	if _feed.size() > 80:
		_feed.pop_front()
	_render_feed()
	if phone and playing:
		_show_news_strip(text, col)


## Phone: the latest news as one line under the top bar.
func _show_news_strip(text: String, col: Color) -> void:
	if is_instance_valid(_news_strip):
		_news_strip.queue_free()
	var p := UI.panel(8, Color(0.07, 0.1, 0.15, 0.9), 12)
	var h := UI.hbox(8)
	p.add_child(h)
	var dot := ColorRect.new()
	dot.color = col
	dot.custom_minimum_size = Vector2(7, 7)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(dot)
	var l := UI.label(text, 12, UI.T1, UI.font_mid)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.custom_minimum_size = Vector2(W - 70.0, 0)
	l.clip_text = true
	h.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(p)
	p.reset_size()
	p.position = Vector2(14, 112.0 + (52.0 if is_instance_valid(_war_banner) else 0.0))
	_news_strip = p
	var tw := p.create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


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
	var ub := UI.button("Geliştir", "up", UI.GOLD, false, 15, 48)
	ub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ub.pressed.connect(_open_upgrades)
	h.add_child(ub)
	var mb := UI.button("", "menu", UI.T2, false, 15, 48)
	mb.custom_minimum_size = Vector2(48, 48)
	mb.pressed.connect(_open_menu)
	h.add_child(mb)
	v.add_child(h)
	var hint := UI.button("Bir ülkeye dokun: saldır ya da ittifak kur.", "", UI.T3, false, 12, 30)
	hint.flat = true
	hint.pressed.connect(func():
		if _suggest >= 0:
			_share = _suggest_share
			_select(_suggest))
	v.add_child(hint)
	_hint_btn = hint
	_suggest_day = -999
	_fit_sheet(sheet)
	_bottom_sheet = sheet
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
		if Game.daily_flow(Game.player).full:
			_toast_show("Asker sınırı dolu.", UI.T2, "Daha çok toprak, ordu seviyesi ya da Geliştir'den paralı asker")
		else:
			_toast_show("Kasada para yok.", UI.RED)
	else:
		_toast_show("%s asker katıldı" % Fmt.troops(got), UI.BLUE)
	_refresh_hud()
	if sel >= 0:
		_open_panel(sel)


func _dock_attack() -> void:
	if sel < 0:
		if _suggest >= 0:
			_share = _suggest_share
			_select(_suggest)
			return
		_toast_show("Önce haritadan bir ülke seç.", UI.T2)
		return
	_do_attack(sel)


## Every few days, name the easiest worthwhile target on the dock or the phone hint.
func _refresh_suggestion() -> void:
	if Game.day - _suggest_day < 5 and _suggest >= 0 and Game.can_attack(Game.player, _suggest) == "":
		return
	_suggest_day = Game.day
	_suggest_share = 0.5
	_suggest = Game.suggest_target(Game.player, 0.5)
	if _suggest < 0 and Game.free_troops(Game.player) > 0.0:
		# nothing easy with half the army: maybe with three quarters
		_suggest = Game.suggest_target(Game.player, 0.75)
		if _suggest >= 0:
			_suggest_share = 0.75
	var text := ""
	var short := ""
	if _suggest >= 0:
		var est := Game.estimate(Game.player, _suggest, Game.free_troops(Game.player) * _suggest_share)
		var big := " %75 askerle" if _suggest_share > 0.6 else ""
		text = "%s ·%s şans %s" % [Data.name_of(_suggest), big, Fmt.pct(est.chance)]
		short = "%s şansla %s" % [Fmt.pct(est.chance), Data.name_of(_suggest)]
	var idle := Game.player >= 0 and Game.wars_of(Game.player).is_empty() and _suggest < 0
	var boxed := idle and _all_reachable_friendly()
	if is_instance_valid(_attack_sub):
		_attack_sub.text = short if short != "" else ("Komşuların hep dost" if boxed else ("Kolay hedef yok" if idle else "Bir ülke seç"))
	if is_instance_valid(_hint_btn):
		if text != "":
			_hint_btn.text = "Öneri: %s · dokun, göstereyim" % text
		elif boxed:
			_hint_btn.text = "Komşuların hep dost: büyümek için bir ittifakı bitirebilirsin."
		elif idle:
			_hint_btn.text = "Kolay hedef yok: orduya daha çok pay ver ya da müttefik bul."
		else:
			_hint_btn.text = "Bir ülkeye dokun: saldır ya da ittifak kur."


## True when every land the player can reach belongs to an ally or a truce partner.
func _all_reachable_friendly() -> bool:
	var p := Game.player
	var any := false
	for t in Data.count():
		var d := Game.own[t]
		if d == p or not Game.alive[d] or Game.source_for(p, t) == -1:
			continue
		any = true
		if not Game.is_ally(p, d) and not Game.in_truce(p, d):
			return false
	return any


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
	var f := Game.attack(Game.player, t, _share)
	if f.is_empty():
		return
	_close_panel()
	Sfx.play("war")
	map.refresh()


func _do_diplo(t: int) -> void:
	var d := Game.own[t]
	var p := Game.player
	if d == p:
		return
	if Game.is_at_war(p, d):
		_ask_peace(d)
		return
	elif Game.is_ally(p, d):
		Game.break_alliance(p, d)
		_toast_show("%s ile ittifak bitti." % Data.name_of(d), UI.T2, "%d gün ona saldıramazsın" % Game.BREAK_DAYS)
	else:
		var why := Game.can_ally(p, d)
		if why != "":
			_toast_show(why, UI.T2)
		elif Game.propose_alliance(p, d):
			_toast_show("%s ittifakı kabul etti." % Data.name_of(d), UI.GREEN, "Birinize saldıran olursa öteki yardıma gelir")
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
		if t >= 0:
			var r: Rect2 = Data.bboxes[t]
			map.focus_rect(r.grow(maxf(r.size.x, r.size.y) * 1.2 + 40.0), 1.0, 0.0, 0.5, 120.0 if phone else 110.0, 0.5 if phone else 0.62)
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
	if d != t and d != p:
		row.add_child(UI.chip("%s elinde" % Fmt.gen(Data.name_of(d)), Game.territory_color(t).lightened(0.3)))
	if Game.unrest[t] > 0.35:
		row.add_child(UI.chip("İsyan çıkabilir", UI.RED))
	elif Game.unrest[t] > 0.05:
		row.add_child(UI.chip("Huzursuz", Color("#FF8A5B")))
	if Game.hostile.has(d):
		row.add_child(UI.chip("Sana karşı", UI.RED))
	return row


func _desktop_panel(t: int) -> Control:
	var c: Dictionary = Data.countries[t]
	var p := Game.player
	var d := Game.own[t]
	var root := UI.panel(22, Color(0.07, 0.1, 0.15, 0.97), 0)
	# details scroll on short screens; the action buttons stay at the bottom
	var outer := UI.vbox(14)
	root.add_child(outer)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(sc)
	var v := UI.vbox(14)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	# header
	var head := UI.hbox(14)
	head.add_child(UI.flag_rect(t, 58))
	var hv := UI.vbox(2)
	hv.add_child(UI.label(Data.full_name(t) if Data.full_name(t).length() <= 18 else Data.name_of(t), 28, UI.T1, UI.font_disp))
	hv.add_child(UI.label("%s  ·  %s kişi" % [Data.capital_label(t), Fmt.num(float(c.population))], 13, UI.T2))
	head.add_child(hv)
	head.add_child(UI.spacer())
	var x := UI.button("", "x", UI.T2, false, 14, 36)
	x.custom_minimum_size = Vector2(36, 36)
	x.pressed.connect(_close_panel)
	head.add_child(x)
	v.add_child(head)
	v.add_child(_relation_chips(t))

	var inc := Game.territory_income(t) if d == p else float(Game.gdp[t]) * Game.TAX / 365.0
	var cards := UI.hbox(10)
	cards.add_child(_stat_card("Günlük gelir", Fmt.money(inc, t), ("≈ " + Fmt.money(inc, p) + " senin paranla") if Data.countries[t].currency.code != Data.countries[p].currency.code else "bu bölgeden"))
	if d == p:
		cards.add_child(_stat_card("Askere uygun", Fmt.troops(Game._people_for_army(t)), "Bu bölgeden en fazla bu kadar asker"))
		v.add_child(cards)
		_own_section(v, t)
	else:
		var defs := Game.defenders(t)
		cards.add_child(_stat_card("Ordusu", Fmt.troops(defs) + " asker", "Seninki " + Fmt.troops(Game.free_troops(p)) + " boşta"))
		v.add_child(cards)
		var mine := Game.free_troops(p) * _share * Game.quality(p)
		var theirs := Game.defence_strength(t)
		v.add_child(_share_row(t))
		var row := UI.hbox()
		row.add_child(UI.label("Sen " + Fmt.troops(Game.free_troops(p) * _share), 12, UI.GOLD, UI.font_mid))
		row.add_child(UI.spacer())
		row.add_child(UI.label(Data.name_of(t) + " " + Fmt.troops(defs), 12, UI.T2, UI.font_mid))
		v.add_child(row)
		v.add_child(UI.split_bar(mine, theirs, UI.GOLD, Color("#9AA6B8")))
		var why := Game.can_attack(p, t)
		if why == "" or Game.is_at_war(p, d):
			var est := Game.estimate(p, t, Game.free_troops(p) * _share)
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
			if why == "":
				var plan := Game.help_plan(p, t)
				if float(plan.troops) > 0.0:
					var hl := UI.label("Müttefiklerin %s asker gönderir, şansa dahil." % Fmt.troops(plan.troops), 12, UI.GREEN)
					hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					# a wrapped label needs a width, or the panel grows tall and pushes Saldır off screen
					hl.custom_minimum_size = Vector2(300, 0)
					bv.add_child(hl)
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
		var atk := UI.button("Saldır", "sword", UI.RED, true, 19, 56)
		atk.disabled = why != ""
		atk.pressed.connect(_do_attack.bind(t))
		outer.add_child(atk)
		var ult := _ultimatum_button(t)
		if ult:
			outer.add_child(ult)
		var h2 := UI.hbox(10)
		var dip_text := "Barış teklif et" if Game.is_at_war(p, d) else ("İttifakı bitir" if Game.is_ally(p, d) else "İttifak öner")
		if dip_text == "İttifak öner" and Game.can_ally(p, d) == "":
			dip_text = "İttifak öner · şans %s" % Fmt.pct(Game.alliance_chance(p, d))
		var dip := UI.button(dip_text, "dove" if Game.is_at_war(p, d) else "hand", UI.GREEN, false, 15, 48)
		dip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dip.pressed.connect(_do_diplo.bind(t))
		h2.add_child(dip)
		var rec := UI.button("Asker topla", "plus", UI.BLUE, false, 15, 48)
		rec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rec.pressed.connect(_recruit)
		h2.add_child(rec)
		outer.add_child(h2)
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
		var est := Game.estimate(p, t, Game.free_troops(p) * _share)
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
		v.add_child(_kv("Günlük gelir", Fmt.money(Game.territory_income(t), p)))
		_own_section(v, t)
	else:
		if why == "":
			v.add_child(_share_row(t))
		var atk := UI.button("Saldır", "sword", UI.RED, true, 18, 54)
		atk.disabled = why != ""
		atk.pressed.connect(_do_attack.bind(t))
		v.add_child(atk)
		var ult := _ultimatum_button(t)
		if ult:
			v.add_child(ult)
		if why != "":
			var wl := UI.label(why, 12, UI.T2)
			wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(wl)
	if d != p:
		var h2 := UI.hbox(10)
		var dip_label := "Barış" if Game.is_at_war(p, d) else ("İttifakı bitir" if Game.is_ally(p, d) else "İttifak")
		if dip_label == "İttifak" and Game.can_ally(p, d) == "":
			dip_label = "İttifak %s" % Fmt.pct(Game.alliance_chance(p, d))
		var dip := UI.button(dip_label, "dove" if Game.is_at_war(p, d) else "hand", UI.GREEN, false, 14, 46)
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

## The player's fronts: their own attacks first, then the ones they defend.
func _player_fronts() -> Array:
	var out: Array = []
	for f in Game.fronts:
		if f.attacker == Game.player:
			out.append(f)
	for f in Game.fronts:
		if f.defender == Game.player:
			out.append(f)
	return out


func _player_front() -> Dictionary:
	var all := _player_fronts()
	if all.is_empty():
		return {}
	for f in all:
		if is_same(f, _front_sel):
			return f
	return all[0]


## Tapping the war banner shows the next front.
func _next_front() -> void:
	var all := _player_fronts()
	if all.size() < 2:
		return
	var i := 0
	var cur := _player_front()
	for k in all.size():
		if is_same(all[k], cur):
			i = k
	_front_sel = all[(i + 1) % all.size()]
	Sfx.play("click")
	_refresh_war()
	_focus_war(_front_sel.target)


func _refresh_war(rebuild := true) -> void:
	if not playing:
		return
	var f := _player_front()
	if not rebuild and not f.is_empty() and is_same(f, _war_front) and is_instance_valid(_war_card):
		_update_war_card(f)
		_refresh_war_banner_only()
		return
	if _war_banner:
		_war_banner.queue_free()
		_war_banner = null
	if _war_card:
		_war_card.queue_free()
		_war_card = null
	_war_refs.clear()
	_war_front = f
	if f.is_empty():
		_render_feed()
		return
	_refresh_war_banner_only()
	if phone and sel >= 0:
		return
	var p := Game.player
	var attacking: bool = f.attacker == p
	var card: PanelContainer = UI.panel(12 if phone else 16)
	var v := UI.vbox(8)
	card.add_child(v)
	var row := UI.hbox()
	row.add_child(UI.caps("Ele geçirilen toprak" if attacking else "Kaybettiğin toprak", 11))
	row.add_child(UI.spacer())
	var pct_l := UI.label("", 24 if not phone else 20, UI.GOLD if attacking else UI.RED, UI.font_disp)
	row.add_child(pct_l)
	v.add_child(row)
	var bar := UI.split_bar(0.5, 0.5, UI.GOLD if attacking else UI.RED, Color("#3A1512") if attacking else Color(0.96, 0.73, 0.26, 0.35), 12 if not phone else 10)
	v.add_child(bar)
	var st := UI.hbox(22 if not phone else 14)
	var mine := _stat_small("Senin kaybın", "", UI.T1)
	var theirs := _stat_small("Onların kaybı", "", Color("#FF8A7E"))
	var left := _stat_small("Kalan süre", "", UI.T1)
	st.add_child(mine)
	st.add_child(theirs)
	st.add_child(left)
	if not phone:
		st.add_child(UI.spacer())
		_war_buttons(st, f, attacking)
		v.add_child(st)
	else:
		v.add_child(st)
		var bh := UI.hbox(10)
		_war_buttons(bh, f, attacking)
		v.add_child(bh)
	_war_refs = {"pct": pct_l, "bar": bar, "mine": mine.get_child(1), "theirs": theirs.get_child(1), "left": left.get_child(1), "attacking": attacking}
	_update_war_card(f)
	if phone:
		card.custom_minimum_size = Vector2(W - 28.0, 0)
		hud.add_child(card)
		card.reset_size()
		var bottom := _bottom_sheet.position.y if is_instance_valid(_bottom_sheet) else H
		card.position = Vector2(14, bottom - card.size.y - 10.0)
	else:
		card.custom_minimum_size = Vector2(640, 0)
		hud.add_child(card)
		card.reset_size()
		card.position = Vector2((W - card.size.x) / 2.0, H - card.size.y - 98.0)
	_war_card = card
	_render_feed()


## Changes only the numbers of the war card, so its buttons stay where they are.
func _update_war_card(f: Dictionary) -> void:
	if _war_refs.is_empty():
		return
	var attacking: bool = _war_refs.attacking
	var pct := clampf(f.progress, 0.0, 1.0)
	(_war_refs.pct as Label).text = Fmt.pct(pct)
	var bar: HBoxContainer = _war_refs.bar
	bar.get_child(0).size_flags_stretch_ratio = maxf(pct, 0.02)
	bar.get_child(1).size_flags_stretch_ratio = maxf(1.0 - pct, 0.02)
	(_war_refs.mine as Label).text = Fmt.troops(f.lost_att if attacking else f.lost_def)
	(_war_refs.theirs as Label).text = Fmt.troops(f.lost_def if attacking else f.lost_att)
	var est := Game.estimate(f.attacker, f.target, f.troops, Game.help_strength(f), f.progress, float(f.start_troops) * 0.15)
	var left_d: float = (1.0 - f.progress) * est.days
	var left_text := "~%d gün" % int(ceil(left_d))
	if float(est.push) <= 0.45:
		# the attack is losing ground
		left_text = "Geriliyorsun" if attacking else "Geriliyorlar"
	elif not bool(est.ok):
		# it moves, but the army will be worn out before the end
		left_text = "Asker yetmeyecek" if attacking else "Dayanırsın"
	elif left_d >= 400.0:
		left_text = "Çok uzun"
	(_war_refs.left as Label).text = left_text


func _war_buttons(box: HBoxContainer, f: Dictionary, attacking: bool) -> void:
	var tb_text := ("Takviye gönder" if attacking else "Savunmaya asker") if not phone else ("Takviye" if attacking else "Savun")
	var tb := UI.button(tb_text, "plus" if attacking else "shield", UI.BLUE, false, 14, 44)
	tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL if phone else Control.SIZE_FILL
	tb.pressed.connect(func():
		var amt := Game.free_troops(Game.player) * 0.5
		var got := Game.reinforce_front(f, amt) if attacking else Game.reinforce_defence(int(f.target), amt)
		if got >= 1.0:
			if attacking:
				_toast_show("%s asker cepheye gitti" % Fmt.troops(got), UI.BLUE)
			else:
				_toast_show("%s asker %s savunuyor" % [Fmt.troops(got), Fmt.acc(Data.name_of(int(f.target)))], UI.BLUE)
		else:
			_toast_show("Boşta askerin yok.", UI.T2, "Asker topla ya da başka bir cepheyi bitir")
		_update_war_card(f)
		_refresh_hud())
	box.add_child(tb)
	var other: int = f.defender if attacking else f.attacker
	var pb := UI.button("Barış teklif et" if not phone else "Barış", "dove", UI.GREEN, false, 14, 44)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL if phone else Control.SIZE_FILL
	pb.pressed.connect(func(): _ask_peace(other))
	box.add_child(pb)


func _refresh_war_banner_only() -> void:
	var f := _player_front()
	if f.is_empty():
		return
	var p := Game.player
	var other: int = f.defender if f.attacker == p else f.attacker
	var days_text := "·  %d. gün" % (Game.day - int(f.day) + 1)
	var all := _player_fronts()
	var idx := 0
	for k in all.size():
		if is_same(all[k], f):
			idx = k
	if is_instance_valid(_war_banner) and _war_banner.get_meta("front_day", -1) == int(f.day) and _war_banner.get_meta("other", -1) == other and _war_banner.get_meta("count", -1) == all.size() and _war_banner.get_meta("idx", -1) == idx:
		(_war_banner.get_meta("days") as Label).text = days_text
		return
	if _war_banner:
		_war_banner.queue_free()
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
	var dl := UI.label(days_text, 13, UI.T2)
	h.add_child(dl)
	if all.size() > 1:
		h.add_child(UI.chip("%d/%d  ›" % [idx + 1, all.size()], UI.T2))
	# a tap shows this front on the map, or the next one when there are several
	s.mouse_filter = Control.MOUSE_FILTER_STOP
	s.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	s.tooltip_text = "Öteki cepheyi göster" if all.size() > 1 else "Cepheyi haritada göster"
	var target: int = f.target
	s.gui_input.connect(func(ev: InputEvent):
		var mb := ev as InputEventMouseButton
		if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if _player_fronts().size() > 1:
				_next_front()
			else:
				_focus_war(target))
	s.set_meta("days", dl)
	s.set_meta("front_day", int(f.day))
	s.set_meta("other", other)
	s.set_meta("count", all.size())
	s.set_meta("idx", idx)
	hud.add_child(s)
	s.reset_size()
	if phone:
		s.position = Vector2(14, 112)
		s.size.x = W - 28.0
	else:
		s.position = _banner_spot(s.size)
	_war_banner = s


## Desktop: between the top bar and the speed buttons (or the open panel),
## and under the top bar when there is no room beside it.
func _banner_spot(sz: Vector2) -> Vector2:
	var left := 20.0
	var top_bottom := 90.0
	if is_instance_valid(_tb_bar):
		left = _tb_bar.position.x + _tb_bar.size.x + 16.0
		top_bottom = _tb_bar.position.y + _tb_bar.size.y
	var right := W - 20.0
	if is_instance_valid(_panel) and not phone:
		right = W - 400.0 - 16.0
	elif is_instance_valid(_tb_speed):
		right = _tb_speed.position.x - 16.0
	if right - left >= sz.x:
		return Vector2(clampf((left + right - sz.x) / 2.0, left, right - sz.x), 16.0)
	return Vector2(20.0, top_bottom + 10.0)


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
	var a: int = f.attacker
	var home: bool = int(f.target) == Game.player
	# stop the clock for a new enemy or an attack on the homeland, not for every front
	var fresh: bool = Game.day - int(_attack_paused.get(a, -9999)) > 180
	_toast_show("%s sana saldırdı! Hedef: %s" % [Data.name_of(a), Data.name_of(f.target)], UI.RED)
	Sfx.play("war")
	_refresh_war()
	if fresh or home:
		_attack_paused[a] = Game.day
		_speed_before = maxi(Game.speed, 1)
		Game.set_speed(0)
		_focus_war(f.target)
		_refresh_speed()


func _on_captured(t: int, from_nation: int, to_nation: int) -> void:
	map.refresh()
	var cap := Data.capital_name(t)
	if to_nation == Game.player:
		map.flash(t)
		if Game.by_treaty:
			_toast_show("%s barışla senin oldu" % Data.name_of(t), UI.GOLD, "Gelir artacak, halk bir süre huzursuz")
		else:
			_toast_show("%s düştü, %s senin!" % [cap, Data.name_of(t)] if cap != "" else "%s ele geçirildi!" % Data.name_of(t), UI.GOLD, "Gelir artacak, halk bir süre huzursuz")
		Sfx.play("capture")
	elif from_nation == Game.player:
		map.flash(t)
		var why := "Barış anlaşmasıyla verildi" if Game.by_treaty else (("%s düştü" % cap) if cap != "" else "")
		_toast_show("%s, %s aldı" % [Data.name_of(to_nation), Fmt.acc(Data.name_of(t))], UI.RED, why)
		Sfx.play("alert")
	_refresh_war()
	_refresh_hud()


func _on_day(d: int) -> void:
	_refresh_hud()
	if _war_card or not _player_front().is_empty():
		_refresh_war(false)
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
	var top_y := 90.0
	if not phone and is_instance_valid(_war_banner):
		top_y = maxf(top_y, _war_banner.position.y + _war_banner.size.y + 8.0)
	if phone:
		# below the top bar, the war banner and the news strip
		top_y = 112.0 + (52.0 if is_instance_valid(_war_banner) else 0.0) + (50.0 if is_instance_valid(_news_strip) else 0.0)
	p.position = Vector2((W - p.size.x) / 2.0 - (200.0 if (_panel and not phone) else 0.0), top_y)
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
	var b := UI.label(body, 14, UI.T2)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(minf(W - 80.0, 400.0), 0)
	_modal_custom(title, b, buttons)


func _modal_custom(title: String, content: Control, buttons: Array) -> void:
	if _modal:
		_modal.queue_free()
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.add_child(shade)
	var card := UI.panel(22)
	var v := UI.vbox(12)
	card.add_child(v)
	var tl := UI.label(title, 24 if not phone else 21, UI.T1, UI.font_disp)
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.custom_minimum_size = Vector2(minf(W - 80.0, 400.0), 0)
	v.add_child(tl)
	v.add_child(content)
	var h := UI.hbox(10)
	if not buttons.is_empty():
		shade.set_meta("cancel", buttons[buttons.size() - 1][4])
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
	if not _modal_queue.is_empty():
		var next: Callable = _modal_queue.pop_front()
		next.call_deferred()


## Pauses the game while a question is on screen, unless it is already paused.
func _pause_modal() -> void:
	if Game.speed > 0 and _modal_speed == 0:
		_modal_speed = Game.speed
		Game.set_speed(0)
		_refresh_speed()


func _resume_modal() -> void:
	if _modal_speed > 0 and _modal_queue.is_empty():
		Game.set_speed(_modal_speed)
		_modal_speed = 0
		_refresh_speed()


func _terms_text(terms: Dictionary) -> String:
	var p := Game.player
	var other: int = terms.a if terms.b == p else terms.b
	var lines := PackedStringArray()
	for t in terms.land:
		var to: int = terms.land[t]
		if to == p:
			lines.append("• %s sana geçer." % Data.name_of(t))
		else:
			lines.append("• %s, %s geçer." % [Data.name_of(t), Fmt.dat(Data.name_of(to))])
	if terms.payer == p:
		lines.append("• %s %s tazminat ödersin." % [Fmt.dat(Data.name_of(other)), Fmt.money(terms.amount, p)])
	elif terms.payee == p:
		lines.append("• %s sana %s tazminat öder." % [Data.name_of(other), Fmt.money(terms.amount, p)])
	if lines.is_empty():
		lines.append("• Kimse toprak ya da para almaz.")
	lines.append("• %d gün ateşkes olur." % Game.TRUCE_DAYS)
	return "\n".join(lines)


func _ask_peace(d: int) -> void:
	var p := Game.player
	if not Game.is_at_war(p, d):
		return
	_pause_modal()
	var terms := Game.peace_terms(p, d)
	var send := func():
		if Game.offer_peace(p, d):
			_toast_show("%s barışı kabul etti." % Data.name_of(d), UI.GREEN)
			Sfx.play("peace")
		else:
			_toast_show("%s barışı reddetti." % Data.name_of(d), UI.RED, "Savaşı kazanabileceğini düşünüyor")
		map.refresh()
		_refresh_war()
		_refresh_hud()
		if sel >= 0:
			_open_panel(sel)
		_resume_modal()
	_modal_card("%s ile barış" % Data.name_of(d), "Bugün barış yaparsan:\n" + _terms_text(terms) + "\n\nCephelerde yarıdan fazlası alınmış yerler alan tarafa geçer. Kaybeden taraf tazminat öder.",
		[["Teklif et", "dove", UI.GREEN, true, send], ["Vazgeç", "x", UI.T2, false, _resume_modal]])


func _on_peace_offer(n: int, terms: Dictionary) -> void:
	if _modal:
		_modal_queue.append(_on_peace_offer.bind(n, terms))
		return
	if not Game.is_at_war(n, Game.player):
		return
	terms = Game.peace_terms(n, Game.player)
	_pause_modal()
	var accept := func():
		Game.make_peace(Game.player, n)
		Sfx.play("peace")
		map.refresh()
		_refresh_war()
		_refresh_hud()
		_resume_modal()
	var winning: bool = terms.score > 0.0
	var lead := "Savaşı kazandığını düşünüyor ve şunları istiyor:" if winning else "Savaş onlar için kötü gidiyor. Kabul edersen:"
	_modal_card("%s barış istiyor" % Data.name_of(n), lead + "\n" + _terms_text(terms),
		[["Kabul et", "dove", UI.GREEN, true, accept], ["Savaşa devam", "sword", UI.RED, false, _resume_modal]])


func _on_alliance_offer(n: int) -> void:
	if _modal:
		_modal_queue.append(_on_alliance_offer.bind(n))
		return
	var p := Game.player
	if not Game.alive[n] or Game.is_ally(p, n) or Game.is_at_war(p, n) or Game.ally_count(p) >= Game.MAX_ALLIES:
		return
	_pause_modal()
	var enemies := PackedStringArray()
	for x in Game.wars_of(n):
		enemies.append(Data.name_of(x))
	var why := ("%s ile savaşta ve yardım arıyor. " % ", ".join(enemies)) if not enemies.is_empty() else ""
	var accept := func():
		Game.form_alliance(p, n)
		map.refresh()
		_resume_modal()
	_modal_card("%s ittifak istiyor" % Data.name_of(n), why + "Kabul edersen birbirinize saldırmazsınız ve birinize saldıran olursa öteki yardıma gelir. En fazla %d müttefikin olabilir." % Game.MAX_ALLIES,
		[["Kabul et", "hand", UI.GREEN, true, accept], ["Hayır", "x", UI.T2, false, _resume_modal]])


func _on_ally_attacked(ally: int, attacker: int) -> void:
	_toast_show("%s, müttefikin %s saldırdı" % [Data.name_of(attacker), Fmt.dat(Data.name_of(ally))], UI.GOLD, "Yardım etmek istersen %s saldırabilirsin" % Fmt.dat(Data.name_of(attacker)))


func _on_revolted(t: int, from_nation: int, to_nation: int) -> void:
	map.refresh()
	if from_nation == Game.player:
		_toast_show("%s ayaklandı ve senden koptu" % Data.name_of(t), UI.RED, "Huzursuz yerleri bölge panelinden sakinleştirebilirsin")
	elif to_nation == Game.player:
		_toast_show("%s halkı ayaklandı, toprağın geri döndü" % Data.name_of(t), UI.GOLD)
	_refresh_hud()
	if sel == t and _panel:
		_open_panel(t)


func _on_player_broke(is_broke: bool) -> void:
	if is_broke:
		_toast_show("Kasa boş: askerlerin evine dönüyor", UI.RED, "Bütçede orduya daha az pay ver")
	_refresh_hud()


func _on_game_over(won: bool) -> void:
	if _modal:
		_modal_queue.append(_on_game_over.bind(won))
		return
	_pause_modal()
	Sfx.play("capture" if won else "lose")
	if won:
		var share := Game.world_share(Game.player)
		var title := "Dünya ekonomisinin yarısı senin" if share >= Game.WIN_SHARE else "Dünya senin"
		var body := "%s ile %d günde (%s) kazandın. Dünyanın %s kadarı ve %d toprak artık senin. İstersen oynamaya devam edebilirsin." % [Data.name_of(Game.player), Game.day, Fmt.date(Game.day), Fmt.pct(share), Game.territory_count(Game.player)]
		var wv := UI.vbox(12)
		var bl := UI.label(body, 14, UI.T2)
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.custom_minimum_size = Vector2(minf(W - 80.0, 400.0), 0)
		wv.add_child(bl)
		if Game.share_hist.size() >= 2:
			wv.add_child(_share_chart(minf(W - 80.0, 400.0)))
		_modal_custom(title, wv, [["Devam et", "play", UI.GOLD, true, _resume_modal], ["Yeni oyun", "flag", UI.T2, false, _new_game]])
		return
	Game.set_speed(0)
	_modal_speed = 0
	if _slot != "" and FileAccess.file_exists(_slot):
		DirAccess.remove_absolute(_slot)
	var body2 := "%d gün dayandın. Başka bir ülkeyle ya da daha kolay bir zorlukla yeniden dene." % Game.day
	var lv := UI.vbox(12)
	var ll := UI.label(body2, 14, UI.T2)
	ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ll.custom_minimum_size = Vector2(minf(W - 80.0, 400.0), 0)
	lv.add_child(ll)
	if Game.share_hist.size() >= 2:
		lv.add_child(_share_chart(minf(W - 80.0, 400.0)))
	_modal_custom("Ülken haritadan silindi", lv, [["Yeni oyun", "flag", UI.GOLD, true, _new_game]])


func _open_menu() -> void:
	_pause_modal()
	var share := Game.world_share(Game.player)
	var v := UI.vbox(10)
	var body := UI.label("Zorluk: %s. Hedef: dünya ekonomisinin yarısı, şimdi %s. Oyun her 15 günde bir ve kapatırken kendiliğinden kaydedilir." % [Game.diff().name, Fmt.pct(share)], 14, UI.T2)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(minf(W - 80.0, 400.0), 0)
	v.add_child(body)
	v.add_child(_goals_box())
	var h := UI.hbox(8)
	var sb := UI.button("Ses açık" if Sfx.sound_on else "Ses kapalı", "", UI.T1 if Sfx.sound_on else UI.T3, false, 14, 40)
	sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sb.pressed.connect(func():
		Sfx.set_sound(not Sfx.sound_on)
		_open_menu())
	h.add_child(sb)
	var mb := UI.button("Müzik açık" if Sfx.music_on else "Müzik kapalı", "", UI.T1 if Sfx.music_on else UI.T3, false, 14, 40)
	mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mb.pressed.connect(func():
		Sfx.set_music(not Sfx.music_on)
		_open_menu())
	h.add_child(mb)
	var hb := UI.button("Geçmiş", "calendar", UI.T1, false, 14, 40)
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.pressed.connect(_open_history)
	h.add_child(hb)
	v.add_child(h)
	if not phone:
		v.add_child(UI.label("Kısayollar: Boşluk duraklatır, 1–4 hız, R asker toplar, G geliştirir, Esc kapatır.", 12, UI.T3))
	var howto := UI.button("Nasıl oynanır", "", UI.T1, false, 13, 36)
	howto.pressed.connect(_open_howto)
	v.add_child(howto)
	var about := UI.button("Hakkında ve lisanslar", "", UI.T2, false, 13, 36)
	about.pressed.connect(_open_about)
	v.add_child(about)
	v.add_child(UI.label("NOVA Harita %s" % VERSION, 11, UI.T3))
	_modal_custom("Menü", v,
		[["Devam", "play", UI.GOLD, true, _resume_modal], ["Yeni oyun", "flag", UI.T2, false, _confirm_new_game]])


func _open_about() -> void:
	var lines := [
		"NOVA Harita %s" % VERSION,
		"",
		"Oyun motoru: Godot Engine, MIT lisansı. © Godot Engine contributors, Juan Linietsky, Ariel Manzur.",
		"Ülke sınırları: Natural Earth (kamu malı), world-atlas üzerinden (ISC).",
		"Ülke bilgileri: mledoze/countries (world-countries), ODbL 1.0.",
		"Bayraklar: flag-icons, MIT lisansı.",
		"Başkent ve şehir konumları: SimpleMaps World Cities Basic, CC BY 4.0.",
		"Yazı tipleri: Inter ve Space Grotesk, SIL Open Font License 1.1.",
		"Döviz kurları: Avrupa Merkez Bankası, open.er-api.com, Dünya Bankası.",
		"",
		"Lisans metinlerinin tamamı oyunun GitHub sayfasında, THIRD_PARTY.md ve licenses klasöründe.",
	]
	var l := UI.label("\n".join(PackedStringArray(lines)), 13, UI.T2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(minf(W - 80.0, 440.0), 0)
	_modal_custom("Hakkında", l, [["Geri", "x", UI.T2, false, _open_menu]])


func _open_howto() -> void:
	var lines := [
		"• Haritada bir ülkeye dokun. Panel kazanma şansını gösterir; şans yüksekse Saldır'a bas.",
		"• Saldırı bir cephe açar. Çizgi yüzde 100'e varınca o yer senin. Takviye ile güç ekler, Barış ile savaşı bitirirsin.",
		"• Bütçe çubuğu parayı böler: ekonomi kasayı, ordu askerleri büyütür. Asker sınırı nüfusuna bağlıdır.",
		"• Geliştir'de ordu, ekonomi ve kale seviyeleri, paralı asker ve huzuru kendiliğinden sağlama anahtarı var.",
		"• Müttefiklerin saldırılarına asker yollar ve sana saldırılınca yardıma gelir. Bir müttefike dokunup İttifakı bitir ile ayrılabilirsin.",
		"• Yeni aldığın yerler huzursuzdur; sakinleştirmezsen ayaklanıp kopabilir.",
		"• Çok zayıf bir komşudan Savaşmadan iste ile toprak isteyebilirsin.",
		"• Dünya ekonomisinin yarısına ulaşınca kazanırsın.",
	]
	var l := UI.label("\n".join(PackedStringArray(lines)), 13, UI.T2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(minf(W - 80.0, 440.0), 0)
	_modal_custom("Nasıl oynanır", l, [["Geri", "x", UI.T2, false, _open_menu]])


func _confirm_new_game() -> void:
	_modal_card("Yeni oyun başlasın mı?", "Bu oyun kaydedilir ve başlangıç ekranındaki \"Devam et\" ile ona dönebilirsin. Son beş oyunun ayrı ayrı saklanır; aynı ülke ve zorlukla yeniden başlarsan o kaydın yerine yenisi yazılır.",
		[["Yeni oyun", "flag", UI.GOLD, true, _new_game], ["Vazgeç", "x", UI.T2, false, _open_menu]])


func _open_history() -> void:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(minf(W - 80.0, 420.0), minf(H * 0.55, 420.0))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := UI.vbox(8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	for k in range(_feed.size() - 1, -1, -1):
		var item: Array = _feed[k]
		var row := UI.hbox(10)
		var dot := ColorRect.new()
		dot.color = item[1]
		dot.custom_minimum_size = Vector2(8, 8)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		var tv := UI.vbox(0)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tl := UI.label(item[0], 13, UI.T1, UI.font_mid)
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tv.add_child(tl)
		tv.add_child(UI.label("%s  ·  %s" % [Fmt.date(int(item[3]) if item.size() > 3 else 0), item[2]], 11, UI.T3))
		row.add_child(tv)
		list.add_child(row)
	if _feed.is_empty():
		list.add_child(UI.label("Henüz bir şey olmadı.", 13, UI.T3))
	var box := UI.vbox(10)
	if Game.share_hist.size() >= 2:
		box.add_child(_share_chart(sc.custom_minimum_size.x))
	box.add_child(sc)
	_modal_custom("Geçmiş", box, [["Geri", "x", UI.T2, false, _open_menu]])


## Line of the player's world share over the game, one point a month.
func _share_chart(w: float) -> Control:
	var v := UI.vbox(4)
	# the monthly notes, and today as the last point
	var hist := Game.share_hist.duplicate()
	if Game.player >= 0:
		hist.append(Game.world_share(Game.player))
	var top := 0.0
	for x in hist:
		top = maxf(top, x)
	v.add_child(UI.caps("Dünya ekonomisindeki payın · en yüksek %s" % Fmt.pct(top), 10))
	# some room above the line, and small shares stay small
	top = maxf(top * 1.25, 0.05)
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 90)
	c.draw.connect(func():
		var sz := c.size
		c.draw_rect(Rect2(Vector2.ZERO, sz), Color(1, 1, 1, 0.03))
		var pts := PackedVector2Array()
		var n := hist.size()
		for k in n:
			var px := sz.x * float(k) / float(maxi(n - 1, 1))
			var py := sz.y - 4.0 - (sz.y - 10.0) * hist[k] / top
			pts.append(Vector2(px, py))
		var fill := pts.duplicate()
		fill.append(Vector2(sz.x, sz.y))
		fill.append(Vector2(0, sz.y))
		c.draw_colored_polygon(fill, Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.12))
		c.draw_polyline(pts, UI.GOLD, 2.0, true)
		c.draw_circle(pts[n - 1], 4.0, UI.GOLD))
	v.add_child(c)
	var yrs := UI.hbox(0)
	yrs.add_child(UI.label(Fmt.date(0), 11, UI.T3))
	yrs.add_child(UI.spacer())
	yrs.add_child(UI.label(Fmt.date(Game.day), 11, UI.T3))
	v.add_child(yrs)
	return v


func _go_back() -> void:
	if _modal:
		var cb: Callable = _modal.get_meta("cancel", Callable())
		_close_modal()
		if cb.is_valid():
			cb.call()
		return
	if is_instance_valid(_search) and _search.has_focus():
		_search.release_focus()
		return
	if sel >= 0:
		_select(-1)
		return
	if playing:
		_open_menu()
		return
	var quit := func():
		_save()
		get_tree().quit()
	var stay := func():
		pass
	_modal_card("Oyundan çıkılsın mı?", "İstediğin zaman geri dönebilirsin.", [["Çık", "x", UI.RED, true, quit], ["Vazgeç", "play", UI.T2, false, stay]])


func _unhandled_input(ev: InputEvent) -> void:
	var kev := ev as InputEventKey
	if kev == null or not kev.pressed or kev.echo:
		return
	var k: int = kev.keycode
	if k == KEY_ESCAPE:
		_go_back()
	elif not playing or _modal:
		return
	elif k == KEY_SPACE:
		if Game.speed == 0:
			_set_speed(maxi(_last_speed, 1))
		else:
			_last_speed = Game.speed
			_set_speed(0)
	elif k >= KEY_1 and k <= KEY_4:
		_set_speed(k - KEY_1 + 1)
	elif k == KEY_R:
		_recruit()
	elif k == KEY_G:
		_open_upgrades()
	else:
		return
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- upgrades, own land

const UPGRADE_SPECS := [
	["ordu", "Ordu", "sword", Color("#FF6B5E"), "Askerlerin %6 daha güçlü olur, asker sınırın %12 büyür."],
	["ekonomi", "Ekonomi", "coins", Color("#5BD08A"), "Gelirin %8 artar, ülken daha hızlı büyür."],
	["kale", "Kale", "fort", Color("#7FB3FF"), "Bütün toprakların %12 daha zor alınır."],
]


func _open_upgrades() -> void:
	if not playing:
		return
	_pause_modal()
	_show_upgrades()


func _show_upgrades() -> void:
	var p := Game.player
	var v := UI.vbox(10)
	v.add_child(UI.label("Kasandaki parayı kalıcı güce çevir. Her seviye bir öncekinden pahalı.", 13, UI.T2))
	for sp in UPGRADE_SPECS:
		var kind: String = sp[0]
		var lv := Game.level(p, kind)
		var row := UI.panel(12, UI.BG2, 12)
		var h := UI.hbox(12)
		row.add_child(h)
		h.add_child(UI.icon(sp[2], 24, sp[3]))
		var tv := UI.vbox(2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(UI.label("%s · seviye %d" % [sp[1], lv], 16, UI.T1, UI.font_disp))
		var dl := UI.label(sp[4], 12, UI.T2)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size = Vector2(minf(W - 220.0, 230.0), 0)
		tv.add_child(dl)
		h.add_child(tv)
		var top := lv >= Game.MAX_LEVEL
		var cost := Game.upgrade_cost(p, kind)
		var can := not top and Game.treasury[p] >= cost
		var b := UI.button("Son seviye" if top else Fmt.money(cost, p), "" if top else "up", UI.GOLD if can else UI.T3, can, 14, 44)
		b.disabled = not can
		b.pressed.connect(func():
			if Game.buy_upgrade(p, kind):
				_toast_show("%s seviye %d oldu" % [sp[1], Game.level(p, kind)], UI.GOLD)
				_refresh_hud()
				_show_upgrades())
		h.add_child(b)
		v.add_child(row)
	v.add_child(_merc_row())
	v.add_child(_auto_calm_row())
	v.add_child(UI.label("Kasa: %s" % Fmt.money(Game.treasury[p], p), 13, UI.GOLD, UI.font_mid))
	_modal_custom("Geliştir", v, [["Kapat", "x", UI.T2, false, _resume_modal]])


## Mercenaries: soldiers over the army limit for a while, at three times the price.
func _merc_row() -> Control:
	var p := Game.player
	var row := UI.panel(12, UI.BG2, 12)
	var h := UI.hbox(12)
	row.add_child(h)
	h.add_child(UI.icon("plus", 24, UI.BLUE))
	var tv := UI.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var left := Game.merc_days_left(p)
	var head := "Paralı asker" if left <= 0 else "Paralı asker · %d gün kaldı" % left
	tv.add_child(UI.label(head, 16, UI.T1, UI.font_disp))
	var txt := "%s asker hemen gelir, asker sınırını %d gün aşar. Normal askerin üç katı pahalı." % [Fmt.troops(Game.merc_amount(p)), Game.MERC_DAYS]
	if left > 0:
		txt = "%s paralı asker yanında. Sözleşme bitince evlerine dönerler." % Fmt.troops(Game.merc_extra(p))
	var dl := UI.label(txt, 12, UI.T2)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dl.custom_minimum_size = Vector2(minf(W - 220.0, 230.0), 0)
	tv.add_child(dl)
	h.add_child(tv)
	var cost := Game.merc_cost(p)
	var can := left <= 0 and Game.treasury[p] >= cost
	var b := UI.button("Tutuldu" if left > 0 else Fmt.money(cost, p), "" if left > 0 else "plus", UI.BLUE if can else UI.T3, can, 14, 44)
	b.disabled = not can
	b.pressed.connect(func():
		var got := Game.hire_mercs(p)
		if got > 0.0:
			_toast_show("%s paralı asker katıldı" % Fmt.troops(got), UI.BLUE, "%d gün sonra giderler" % Game.MERC_DAYS)
			Sfx.play("click")
			_refresh_hud()
			_show_upgrades())
	h.add_child(b)
	return row


## A switch that lets restless land be calmed without opening each one.
func _auto_calm_row() -> Control:
	var row := UI.panel(12, UI.BG2, 12)
	var h := UI.hbox(12)
	row.add_child(h)
	h.add_child(UI.icon("dove", 24, UI.GREEN))
	var tv := UI.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(UI.label("Huzuru kendiliğinden sağla", 16, UI.T1, UI.font_disp))
	var dl := UI.label("Açıkken huzursuz yerler kasada yeterli para varsa kendiliğinden sakinleşir. Her biri yine parayla.", 12, UI.T2)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dl.custom_minimum_size = Vector2(minf(W - 220.0, 230.0), 0)
	tv.add_child(dl)
	h.add_child(tv)
	var b := UI.button("Açık" if Game.auto_calm else "Kapalı", "", UI.GREEN if Game.auto_calm else UI.T2, Game.auto_calm, 14, 44)
	b.custom_minimum_size = Vector2(96, 44)
	b.pressed.connect(func():
		Game.auto_calm = not Game.auto_calm
		Sfx.play("click")
		_show_upgrades())
	h.add_child(b)
	return row


func _cheapest_upgrade_text() -> String:
	var p := Game.player
	var best := INF
	for sp in UPGRADE_SPECS:
		if Game.level(p, sp[0]) < Game.MAX_LEVEL:
			best = minf(best, Game.upgrade_cost(p, sp[0]))
	if best == INF:
		return "Hepsi son seviyede"
	if Game.treasury[p] >= best:
		return "Alınabilir"
	return "En ucuzu %s" % Fmt.money(best, p)


## Attack size buttons: 25, 50 or 75 percent of the free troops.
func _share_row(t: int) -> Control:
	var v := UI.vbox(6)
	v.add_child(UI.caps("Saldırı gücü · boştaki askerin", 10))
	var h := UI.hbox(8)
	for s in [0.25, 0.5, 0.75]:
		var on := absf(_share - s) < 0.01
		var b := UI.button("%%%d" % int(s * 100), "", UI.GOLD if on else UI.T2, on, 14, 36)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			_share = s
			_open_panel(t))
		h.add_child(b)
	v.add_child(h)
	return v


## The player's own territory: people, unrest, defence and upgrades.
func _own_section(v: VBoxContainer, t: int) -> void:
	var p := Game.player
	if t != p:
		var u := Game.unrest[t]
		var row := UI.hbox()
		row.add_child(UI.caps("Huzursuzluk", 10))
		row.add_child(UI.spacer())
		row.add_child(UI.label(Fmt.pct(u), 13, UI.RED if u > 0.35 else (Color("#FF8A5B") if u > 0.05 else UI.GREEN), UI.font_mid))
		v.add_child(row)
		v.add_child(UI.split_bar(u, 1.0 - u, UI.RED, Color(0.36, 0.82, 0.54, 0.35)))
		var txt := "Halk sakin, bölge tam gelir veriyor."
		if u > 0.35:
			txt = "Halk ayaklanabilir ve bölge senden kopabilir. Huzursuz yer yarım gelir verir."
		elif u > 0.05:
			txt = "Halk yavaş yavaş sakinleşiyor. Huzursuz yer daha az gelir verir."
		var tl := UI.label(txt, 12, UI.T2)
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.custom_minimum_size = Vector2(minf(W - 60.0, 340.0), 0)
		v.add_child(tl)
		if u > 0.05:
			var cost := Game.calm_cost(t)
			var cb := UI.button("Huzuru sağla · %s" % Fmt.money(cost, p), "dove", UI.GREEN, false, 14, 44)
			cb.disabled = Game.treasury[p] < cost
			cb.pressed.connect(func():
				if Game.calm(p, t):
					_toast_show("%s sakinleşti" % Data.name_of(t), UI.GREEN)
					_refresh_hud()
					_open_panel(t))
			v.add_child(cb)
	else:
		v.add_child(UI.caps("Başkentin", 10))
		for sp in UPGRADE_SPECS:
			v.add_child(_kv(sp[1], "seviye %d" % Game.level(p, sp[0])))
	var g := float(Game.garrison.get(t, 0.0))
	if g >= 1.0:
		v.add_child(_kv("Savunmadaki asker", Fmt.troops(g)))
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(fill)
	var h := UI.hbox(10)
	var rec := UI.button("Asker topla", "plus", UI.BLUE, false, 15, 48)
	rec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rec.pressed.connect(_recruit)
	h.add_child(rec)
	var up := UI.button("Geliştir", "up", UI.GOLD, false, 15, 48)
	up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	up.pressed.connect(_open_upgrades)
	h.add_child(up)
	v.add_child(h)


func _new_game() -> void:
	_save()
	_modal_queue.clear()
	_modal_speed = 0
	playing = false
	Game.started = false
	sel = -1
	map.select(-1)
	map.refresh()
	map.reset_view()
	_build_ui()
	_start_view()


# ---------------------------------------------------------------- goals, year summary, events, hints

func _goals_box() -> Control:
	var v := UI.vbox(6)
	var done := Game.goals_done.size()
	v.add_child(UI.caps("Hedefler · %d / %d tamam" % [done, Game.GOALS.size()], 10))
	for g in Game.open_goals(3):
		var row := UI.hbox(8)
		row.add_child(UI.icon("flag", 14, UI.GOLD))
		var l := UI.label(g[1], 13, UI.T1, UI.font_mid)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var cur := Game.goal_progress(g)
		var txt := ("%s / %s" % [Fmt.pct(cur), Fmt.pct(float(g[3]))]) if g[2] == "share" else ("%d / %d" % [int(cur), int(g[3])])
		row.add_child(UI.label(txt, 12, UI.T2))
		v.add_child(row)
	if Game.open_goals(1).is_empty():
		v.add_child(UI.label("Bütün ara hedefler tamam. Sırada dünya ekonomisinin yarısı var.", 12, UI.T2))
	return v


func _on_goal_done(_id: String, title: String, reward: float) -> void:
	_toast_show("Hedef tamam: %s" % title, UI.GOLD, "Ödül: kasaya %s" % Fmt.money(reward, Game.player))
	Sfx.play("capture")
	_refresh_hud()


func _on_year_over(year: int, s: Dictionary) -> void:
	if _modal:
		_modal_queue.append(_on_year_over.bind(year, s))
		return
	_pause_modal()
	var p := Game.player
	var lines := PackedStringArray()
	lines.append("• %d yer aldın, %d yer kaybettin." % [int(s.took), int(s.lost)])
	if int(s.revolts) > 0:
		lines.append("• %d yer ayaklanıp senden koptu." % int(s.revolts))
	lines.append("• %d savaşa girdin, %d barış yaptın." % [int(s.wars), int(s.peace)])
	lines.append("• Toprağın %d ülkeden %d ülkeye çıktı." % [int(s.lands0), int(s.lands)] if int(s.lands) >= int(s.lands0) else "• Toprağın %d ülkeden %d ülkeye indi." % [int(s.lands0), int(s.lands)])
	lines.append("• Dünya ekonomisindeki payın %s, yıl başında %s idi." % [Fmt.pct(float(s.share)), Fmt.pct(float(s.share0))])
	lines.append("• Ordun %s asker, kasan %s." % [Fmt.troops(float(s.troops)), Fmt.money(float(s.treasury), p)])
	var next: Array = Game.open_goals(1)
	if not next.is_empty():
		lines.append("\nSıradaki hedef: %s." % next[0][1])
	_modal_card("%d yılı bitti" % (2026 + year), "\n".join(lines), [["Devam", "play", UI.GOLD, true, _resume_modal]])


func _on_player_event(ev: Dictionary) -> void:
	if _shots_dir != "":
		# screenshots for CI stay free of random questions
		return
	if _modal:
		_modal_queue.append(_on_player_event.bind(ev))
		return
	_pause_modal()
	Sfx.play("alert")
	var pick := func(first: bool):
		Game.answer_event(ev.id, first)
		_refresh_hud()
		_resume_modal()
	var body := "%s\n\n• %s: %s\n• %s: %s" % [ev.body, ev.a, ev.a_text, ev.b, ev.b_text]
	_modal_card(ev.title, body, [[ev.a, "", UI.GOLD, true, pick.bind(true)], [ev.b, "", UI.T2, false, pick.bind(false)]])


func _ultimatum_button(t: int) -> Control:
	var p := Game.player
	var why := Game.can_ultimatum(p, t)
	if why == "Savaştasınız." or why == "Sınırın yok." or why == "Müttefikinden toprak isteyemezsin.":
		return null
	var c := Game.ultimatum_chance(p, t)
	var text := "Savaşmadan iste · şans %s" % Fmt.pct(c) if why == "" else "Savaşmadan iste · %s" % why
	var b := UI.button(text, "flag", UI.GOLD, false, 14, 42)
	b.disabled = why != "" or c <= 0.0
	b.pressed.connect(func():
		if Game.ultimatum(p, t):
			_toast_show("%s sana geçti, savaşmadan." % Data.name_of(t), UI.GOLD)
			Sfx.play("capture")
			_close_panel()
		else:
			_toast_show("%s reddetti." % Data.name_of(Game.own[t]), UI.RED, "90 gün sonra yine isteyebilirsin")
			_open_panel(t)
		map.refresh()
		_refresh_hud())
	return b


const HINTS := {
	"basla": ["Nasıl oynanır", "Haritada bir komşuna dokun. Panel kazanma şansını gösterir; şans yüksekse Saldır'a bas. Çok zayıf bir komşudan savaşmadan da toprak isteyebilirsin."],
	"cephe": ["Cephe açıldı", "Renkli çizgi her gün biraz ilerler. Yüzde 100 olunca o yer senin. Takviye ile daha çok asker gönderebilir, Barış ile savaşı bitirebilirsin."],
	"ilk-toprak": ["İlk toprağın", "Yeni yerin halkı bir süre huzursuz ve yarım gelir verir. Paneldeki Huzuru sağla ile sakinleştir ya da Geliştir'den bunu kendiliğinden yaptır. Kasada para birikince Geliştir ile ordunu ve ekonomini güçlendir."],
}


## A short how-to card, shown once per player.
func _hint(id: String) -> void:
	if _shots_dir != "" or not playing:
		return
	var cf := ConfigFile.new()
	cf.load(Sfx.SETTINGS)
	if cf.get_value("rehber", id, false):
		return
	cf.set_value("rehber", id, true)
	cf.save(Sfx.SETTINGS)
	if _modal:
		_modal_queue.append(_show_hint.bind(id))
		return
	_show_hint(id)


func _show_hint(id: String) -> void:
	_pause_modal()
	var h: Array = HINTS[id]
	_modal_card(h[0], h[1], [["Anladım", "play", UI.GOLD, true, _resume_modal]])


# ---------------------------------------------------------------- hover card (desktop)

func _on_hover(t: int) -> void:
	_hover_t = t
	if is_instance_valid(_hover_card):
		_hover_card.queue_free()
	_hover_card = null
	if phone or t < 0 or _modal or not playing:
		return
	var p := Game.player
	var d := Game.own[t]
	var c := UI.panel(10, Color(0.07, 0.1, 0.15, 0.96), 12)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UI.vbox(4)
	c.add_child(v)
	var h := UI.hbox(8)
	h.add_child(UI.flag_rect(t, 26))
	h.add_child(UI.label(Data.name_of(t), 15, UI.T1, UI.font_disp))
	v.add_child(h)
	if d != t:
		v.add_child(UI.label("%s elinde" % Fmt.gen(Data.name_of(d)) if d != p else "Senin toprağın", 12, Game.territory_color(t).lightened(0.3)))
	if d == p:
		v.add_child(UI.label("Huzursuzluk %s" % Fmt.pct(Game.unrest[t]), 12, UI.T2))
	else:
		v.add_child(UI.label("%s  ·  ordusu %s" % [_status_text(t), Fmt.troops(Game.defenders(t))], 12, UI.T2))
		if Game.can_attack(p, t) == "":
			var est := Game.estimate(p, t, Game.free_troops(p) * _share)
			v.add_child(UI.label("Kazanma şansın %s" % Fmt.pct(est.chance), 12, UI.GREEN if est.chance >= 0.6 else UI.GOLD))
	for el in v.get_children():
		el.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(c)
	c.reset_size()
	_hover_card = c
	_place_hover()


func _place_hover() -> void:
	if not is_instance_valid(_hover_card):
		return
	var m := hud.get_local_mouse_position()
	var pos := m + Vector2(18, 18)
	pos.x = minf(pos.x, W - _hover_card.size.x - 8.0)
	pos.y = minf(pos.y, H - _hover_card.size.y - 8.0)
	_hover_card.position = pos


func _process(_delta: float) -> void:
	if not is_instance_valid(_hover_card):
		return
	var m := hud.get_local_mouse_position()
	if m != _last_mouse:
		_last_mouse = m
		# the mouse is over a panel when the map no longer sees it move
		if Engine.get_process_frames() - map.hover_frame > 1:
			_hover_card.queue_free()
			_hover_card = null
			map.hovered = -1
			return
		_place_hover()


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


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _run_shots() -> void:
	var pre := "telefon-" if phone else "masaustu-"
	await _frames(10)
	await _wait(0.3)
	await _shot(pre + "0a-acilis")
	_search_text = "gür"
	_build_ui()
	await _shot(pre + "0b-arama")
	_search_text = ""
	_select(Data.index_of["TUR"])
	await _wait(0.8)
	await _shot(pre + "0c-baslangic")
	_start_game(Data.index_of["TUR"])
	Game.defeat_enabled = false
	Game.rng.seed = 7
	Game.set_speed(0)
	for i in 210:
		Game.tick()
	Game.treasury[Game.player] *= 3.0
	map.refresh()
	_build_ui()
	map.reset_view()
	if not phone:
		map.focus_rect(Rect2(400, 300, 3200, 1400), 1.0, 0.0, 0.0)
	await _shot(pre + "1-ana-harita")
	_open_upgrades()
	await _shot(pre + "1b-gelistir")
	_close_modal()
	_modal_speed = 0
	# pick the weakest reachable neighbour of the player
	var target := _weakest_target()
	if target < 0:
		get_tree().quit()
		return
	_select(target)
	if not phone:
		map.focus_rect(Data.bboxes[target].merge(Data.bboxes[Game.player]).grow(40.0), 0.7, 220.0, 0.0)
	await _shot(pre + "2-ulke-paneli")
	_share = 0.25
	_do_attack(target)
	Game.set_speed(0)
	var f := Game.front_on(target)
	var guard := 0
	while not f.is_empty() and f.progress < 0.55 and guard < 200:
		Game.tick()
		guard += 1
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
	var t2 := _weakest_target()
	if t2 >= 0:
		_do_attack(t2)
		Game.set_speed(0)
		for i in 8:
			Game.tick()
		_ask_peace(Game.own[t2])
		await _shot(pre + "5-baris")
		_close_modal()
		_modal_speed = 0
	_select(target)
	await _shot(pre + "6-kendi-bolgen")
	_select(-1)
	_open_menu()
	await _shot(pre + "7-menu")
	_open_history()
	await _shot(pre + "8-gecmis")
	_close_modal()
	_modal_speed = 0
	_new_game()
	await _wait(0.3)
	await _shot(pre + "9-yeni-oyun")
	get_tree().quit()


func _weakest_target() -> int:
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
	return target
