extends Node
## Play-test only (never merged): plays the real game through its screens like a person,
## with real clicks and key presses, and writes a diary plus screenshots.
## godot --path . res://tools/oyna/oyna.tscn -- --out=DIR --tag=NAME --country=TUR --diff=1 --days=1095

var main: Node
var out_dir := "."
var tag := "oyun"
var country := "TUR"
var diff := 1
var days := 1095
var diary: PackedStringArray = []
var n := 0
var stats := {"attacked": 0, "lost": 0, "took": 0, "revolts_lost": 0, "peace_offers": 0, "peace_taken": 0,
	"ally_offers": 0, "ally_taken": 0, "upgrades": 0, "calms": 0, "attacks": 0, "attacks_won": 0, "recruits": 0,
	"modals": 0, "toasts": 0, "quiet_max": 0, "won_day": -1}
var _last_break := -999
var _last_event_day := 0
var _kinds := ["ekonomi", "ordu", "kale"]
var _k := 0


func say(s: String) -> void:
	var line := "- Gün %d (%s): %s" % [Game.day, Fmt.date(Game.day), s] if Game.started else "- " + s
	diary.append(line)
	print(line)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--tag="):
			tag = a.substr(6)
		elif a.begins_with("--country="):
			country = a.substr(10)
		elif a.begins_with("--diff="):
			diff = int(a.substr(7))
		elif a.begins_with("--days="):
			days = int(a.substr(7))
	DirAccess.make_dir_recursive_absolute(out_dir)
	if FileAccess.file_exists("user://save.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	Game.captured.connect(_on_captured)
	Game.revolted.connect(func(t, a, _b):
		if a == Game.player:
			stats.revolts_lost += 1
			_event("%s ayaklandı ve benden koptu." % Data.name_of(t), "isyan"))
	Game.player_attacked.connect(func(f):
		stats.attacked += 1
		_event("%s bana saldırdı (%s)." % [Data.name_of(f.attacker), Data.name_of(f.target)], "saldiri"))
	Game.front_ended.connect(func(f, won):
		if f.attacker == Game.player:
			if won:
				stats.attacks_won += 1
			else:
				say("Saldırım %s cephesinde bitti, alamadım." % Data.name_of(f.target)))
	Game.game_over.connect(func(won):
		if won and stats.won_day < 0:
			stats.won_day = Game.day
		say("Oyun bitti: %s" % ("kazandım" if won else "kaybettim")))
	_run.call_deferred()


func _on_captured(t: int, from_n: int, to_n: int) -> void:
	if to_n == Game.player:
		stats.took += 1
		_event("%s benim oldu." % Data.name_of(t), "")
	elif from_n == Game.player:
		stats.lost += 1
		_event("%s %s aldı." % [Data.name_of(to_n), Fmt.acc(Data.name_of(t))], "kayip")


func _event(s: String, shot_name: String) -> void:
	stats.quiet_max = maxi(stats.quiet_max, Game.day - _last_event_day)
	_last_event_day = Game.day
	say(s)
	if shot_name != "":
		shoot.call_deferred(shot_name)


func frames(k: int) -> void:
	for i in k:
		await get_tree().process_frame


func shoot(name: String) -> void:
	await frames(6)
	n += 1
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join("%s-%03d-g%d-%s.png" % [tag, n, Game.day, name]))


func to_window(world: Vector2) -> Vector2:
	return main.get_viewport().get_final_transform() * (main.map.get_canvas_transform() * world)


func click(pos: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	Input.parse_input_event(down)
	await frames(2)
	var up := down.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await frames(3)


func key(code: int, unicode := 0) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.unicode = unicode
	e.pressed = true
	Input.parse_input_event(e)
	await frames(1)
	var u := e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)
	await frames(1)


func type_text(s: String) -> void:
	for k in s.length():
		var c := s.unicode_at(k)
		await key(c if c < 128 else KEY_UNKNOWN, c)


func _buttons(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c is BaseButton and c.is_visible_in_tree():
			out.append(c)
		_buttons(c, out)


## Clicks the visible button whose text starts with `text`. Returns false if none.
func press(text: String) -> bool:
	var all: Array = []
	_buttons(main.hud, all)
	for b in all:
		var bt: String = b.text if b is Button else ""
		if bt == "":
			for c in b.find_children("*", "Label", true, false):
				bt += (c as Label).text + " "
		if bt.strip_edges().begins_with(text) and not b.disabled:
			var r: Rect2 = b.get_global_rect()
			await click(main.get_viewport().get_final_transform() * r.get_center())
			return true
	return false


func click_country(t: int) -> void:
	var r: Rect2 = Data.bboxes[t]
	main.map.focus_rect(r.grow(maxf(r.size.x, r.size.y) * 0.8 + 30.0), 0.7, 0.0, 0.0)
	await frames(3)
	var l: Array = Data.countries[t].label
	await click(to_window(Vector2(l[0], l[1])))


func modal_title() -> String:
	if main._modal == null:
		return ""
	for c in main._modal.find_children("*", "Label", true, false):
		return (c as Label).text
	return ""


func _run() -> void:
	await frames(30)
	await shoot("acilis")
	# find the country with the search box, like a person would
	if main._search:
		await click(main.get_viewport().get_final_transform() * main._search.get_global_rect().get_center())
		await type_text(Data.name_of(Data.index_of[country]).substr(0, 4))
		await frames(5)
		await shoot("arama")
		var ok := await press(Data.full_name(Data.index_of[country]))
		await frames(5)
		say("Aramadan seçtim mi: %s (seçili: %d)" % [str(ok), main.sel])
		if not ok or main.sel < 0:
			say("Arama sonucunda %s çıkmadı, haritadan seçiyorum." % Data.name_of(Data.index_of[country]))
			await click_country(Data.index_of[country])
	await frames(30)
	if main.sel < 0:
		say("Ülke seçilemedi, haritadan bir kez daha deniyorum.")
		await click_country(Data.index_of[country])
		await frames(10)
	await press(Game.DIFFS[diff].name)
	await frames(5)
	await shoot("secim")
	await press("Bu ülkeyle başla")
	await frames(40)
	say("%s ile %s zorlukta başladım. %s asker, kasa %s." % [Data.name_of(Game.player), Game.diff().name, Fmt.troops(Game.troops[Game.player]), Fmt.money(Game.treasury[Game.player], Game.player)])
	await shoot("ilk-gun")
	Game.defeat_enabled = true
	var next_report := 90
	while Game.day < days and Game.alive[Game.player]:
		await _handle_modal()
		if Game.day >= next_report:
			next_report += 90
			_report()
			await shoot("durum")
		if Game.day % 7 == 0 or Game.speed == 0:
			await _think()
		# time passes: three days, then the screen catches up, like watching at full speed
		Game.set_speed(0)
		for k in 3:
			if main._modal == null and Game.alive[Game.player]:
				Game.tick()
		await frames(1)
	_report()
	await shoot("son")
	_write()
	get_tree().quit()


func _handle_modal() -> void:
	var title := modal_title()
	if title == "":
		return
	stats.modals += 1
	await shoot("soru")
	if title.ends_with("barış istiyor"):
		stats.peace_offers += 1
		var n := -1
		for k in Game.wars_of(Game.player):
			if title.begins_with(Data.name_of(k)):
				n = k
		var terms: Dictionary = Game.peace_terms(n, Game.player) if n >= 0 else {}
		var bad := false
		for t in terms.get("land", {}):
			if terms.land[t] != Game.player:
				bad = true
		if terms.get("payer", -1) == Game.player:
			bad = true
		# a human keeps fighting a war they are clearly winning unless the offer gives them land
		var gets_land := false
		for t in terms.get("land", {}):
			if terms.land[t] == Game.player:
				gets_land = true
		if not bad and not gets_land and float(terms.get("score", 0.0)) < -0.5:
			bad = true
		if not bad:
			stats.peace_taken += 1
			say("%s ile barışı kabul ettim." % title.replace(" barış istiyor", ""))
			await press("Kabul et")
		else:
			say("%s toprak ya da para istiyor, reddettim." % title.replace(" barış istiyor", ""))
			await press("Savaşa devam")
	elif title.ends_with("ittifak istiyor"):
		stats.ally_offers += 1
		if Game.ally_count(Game.player) < 2:
			stats.ally_taken += 1
			say("%s ile ittifak kurdum." % title.replace(" ittifak istiyor", ""))
			await press("Kabul et")
		else:
			await press("Hayır")
	elif title.begins_with("Dünya"):
		say("Kazandım ama oynamaya devam ediyorum.")
		await press("Devam et")
	elif title.begins_with("Ülken"):
		say("Ülkem silindi.")
		_write()
		get_tree().quit()
	else:
		say("Beklemediğim bir pencere: %s" % title)
		main._go_back()
	await frames(5)


func _think() -> void:
	var p := Game.player
	if main._modal:
		return
	# a real player switches on automatic calming once they find it
	if Game.territory_count(p) >= 3 and not Game.auto_calm:
		main._open_upgrades()
		await frames(3)
		if await press("Kapalı"):
			say("Geliştir'de huzuru kendiliğinden sağlamayı açtım.")
			await shoot("huzur-acik")
		main._go_back()
		await frames(3)
	# spend money: calm restless land first, then upgrades
	for t in Data.count():
		if Game.own[t] == p and t != p and Game.unrest[t] > 0.5 and Game.treasury[p] > Game.calm_cost(t) * 2.0:
			await click_country(t)
			if await press("Huzuru sağla"):
				stats.calms += 1
			main._select(-1)
	var kind: String = _kinds[_k % 3]
	if Game.level(p, kind) < Game.MAX_LEVEL and Game.treasury[p] > Game.upgrade_cost(p, kind) * 1.3:
		main._open_upgrades()
		await frames(3)
		var before := Game.level(p, kind)
		await press(Fmt.money(Game.upgrade_cost(p, kind), p))
		if Game.level(p, kind) > before:
			stats.upgrades += 1
			_k += 1
		main._go_back()
		await frames(3)
	if Game.recruit_amount(p) > Game.troops[p] * 0.05 and Game.treasury[p] > Game.income(p) * 30.0:
		await press("Asker topla")
		stats.recruits += 1
	# mercenaries when a war is on and money piles up
	if Game.wars_of(p).size() > 0 and Game.merc_extra(p) <= 0.0 and Game.treasury[p] > Game.merc_cost(p) * 2.0:
		main._open_upgrades()
		await frames(3)
		if await press(Fmt.money(Game.merc_cost(p), p)):
			stats["mercs"] = int(stats.get("mercs", 0)) + 1
			say("Paralı asker tuttum (%s)." % Fmt.troops(Game.merc_extra(p)))
			await shoot("parali")
		main._go_back()
		await frames(3)
	# ask a neighbour of an enemy for an alliance now and then
	if Game.ally_count(p) < Game.MAX_ALLIES and Game.day % 28 == 0:
		var order: Array = range(Data.count())
		order.sort_custom(func(a, b): return int(Game.borders(p, a)) > int(Game.borders(p, b)))
		for t in order:
			var d: int = Game.own[t]
			var need := 0.2 if Game.borders(p, d) else 0.45
			if d != t or d == p or Game.can_ally(p, d) != "" or Game.alliance_chance(p, d) < need:
				continue
			await click_country(t)
			await frames(4)
			if await press("İttifak"):
				stats["ally_asks"] = int(stats.get("ally_asks", 0)) + 1
				say("%s ittifak önerdim: %s" % [Fmt.dat(Data.name_of(d)), "kabul etti" if Game.is_ally(p, d) else "istemedi"])
			main._select(-1)
			break
	# defend a front that goes badly
	for f in Game.fronts:
		if f.defender == p and f.progress > 0.3 and Game.free_troops(p) > 1000.0:
			Game.reinforce_defence(f.target, Game.free_troops(p) * 0.5)
			say("%s savunmasına asker gönderdim." % Data.name_of(f.target))
	# two attacks at a time at most, like a careful human
	var mine := 0
	for f in Game.fronts:
		if f.attacker == p:
			mine += 1
	if mine >= 2:
		return
	var best := -1
	var best_s := 0.0
	var best_share := 0.5
	var all_in := -1
	var all_in_c := 0.0
	for t in Data.count():
		if Game.own[t] == p or Game.can_attack(p, t) != "":
			continue
		var e := Game.estimate(p, t, Game.free_troops(p) * 0.5)
		var s: float = e.chance * sqrt(Game.gdp[t]) / maxf(e.days, 5.0)
		if e.chance >= 0.55 and s > best_s:
			best_s = s
			best = t
			best_share = 0.5
		elif mine == 0 and best < 0:
			# nothing easy: a human would go all in on the best weak neighbour
			var e2 := Game.estimate(p, t, Game.free_troops(p) * 0.75)
			if e2.chance >= 0.5 and e2.chance > all_in_c:
				all_in_c = e2.chance
				all_in = t
	if best < 0 and all_in >= 0:
		best = all_in
		best_share = 0.75
	if best < 0:
		await _try_ultimatum()
		# boxed in by allies for a long time: a person would drop the weakest one
		var boxed: bool = (is_instance_valid(main._hint_btn) and main._hint_btn.text.begins_with("Komşuların hep dost")) or (is_instance_valid(main._attack_sub) and main._attack_sub.text == "Komşuların hep dost")
		if boxed and Game.day - _last_break > 200 and Game.day > 120:
			var weakest := -1
			for a in Game.allies[p].keys():
				if Game.borders(p, a) and (weakest < 0 or Game.troops[a] < Game.troops[weakest]):
					weakest = a
			if weakest >= 0:
				_last_break = Game.day
				await click_country(weakest)
				await frames(4)
				if await press("İttifakı bitir"):
					stats["breaks"] = int(stats.get("breaks", 0)) + 1
					say("Komşularım hep müttefikti; %s ile ittifakı bitirdim." % Data.name_of(weakest))
					await shoot("ittifak-bitti")
				main._select(-1)
		return
	await click_country(best)
	await frames(5)
	if main.sel != best:
		# the tap missed (land under a panel): a person would tap the suggestion or pan the map
		stats["click_fallbacks"] = int(stats.get("click_fallbacks", 0)) + 1
		if not await press("Öneri"):
			main._select(best)
		await frames(5)
		if main.sel != best:
			main._select(best)
			await frames(3)
	await press("%75" if best_share > 0.6 else "%50")
	await frames(3)
	if stats.attacks < 3:
		await shoot("hedef")
	await press("Saldır")
	await frames(2)
	var opened: Dictionary = Game.front_on(best)
	if not opened.is_empty() and opened.attacker == p:
		stats.attacks += 1
		say("%s saldırdım (kazanma şansı %s)." % [Fmt.dat(Data.name_of(best)), Fmt.pct(Game.estimate(p, best, Game.free_troops(p)).chance)])
	else:
		stats["attack_misses"] = int(stats.get("attack_misses", 0)) + 1
		if int(stats.attack_misses) <= 3:
			say("Saldır'a bastım ama %s ile savaş açılmadı." % Data.name_of(best))
			await shoot("acilmadi")
		main._select(-1)


## When no war looks winnable, ask a weak neighbour to hand over land.
func _try_ultimatum() -> void:
	var p := Game.player
	var best := -1
	var best_c := 0.3
	for t in Data.count():
		if Game.own[t] == p or Game.can_ultimatum(p, t) != "":
			continue
		var c: float = Game.ultimatum_chance(p, t)
		if c > best_c:
			best_c = c
			best = t
	if best < 0:
		return
	await click_country(best)
	await frames(5)
	if await press("Savaşmadan iste"):
		stats["ultimatums"] = int(stats.get("ultimatums", 0)) + 1
		await frames(3)
		say("%s savaşmadan istedim (şans %s): %s" % [Data.name_of(best), Fmt.pct(best_c), "verdi" if Game.own[best] == p else "vermedi"])
		await shoot("ultimatom")
	main._select(-1)


func _report() -> void:
	var p := Game.player
	var fl := Game.daily_flow(p)
	say("DURUM: %d toprak, dünya %s, asker %s / %s, kasa %s, net %s/gün, savaşlar: %s, müttefik %d" % [
		Game.territory_count(p), Fmt.pct(Game.world_share(p)), Fmt.troops(Game.troops[p]), Fmt.troops(Game.manpower_cap(p)),
		Fmt.money(Game.treasury[p], p), Fmt.money(fl.net, p), str(Game.wars_of(p).map(func(x): return Data.name_of(x))), Game.ally_count(p)])


func _write() -> void:
	var f := FileAccess.open(out_dir.path_join(tag + ".md"), FileAccess.WRITE)
	f.store_string("# %s\n\n%s\n\n## Sayılar\n%s\n" % [tag, "\n".join(diary), JSON.stringify(stats, "  ")])
