extends Node
## Headless checks, run in CI: godot --headless --path . res://tests/test_runner.tscn

var failures := 0


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		printerr("  FAIL ", what)


func _ready() -> void:
	print("NOVA Harita tests")
	Data.load_all()
	for path in ["res://scripts/main.gd", "res://scripts/map_view.gd", "res://scripts/sfx.gd", "res://scripts/ui.gd"]:
		var sc: GDScript = load(path)
		check(sc != null and sc.can_instantiate(), "%s compiles" % path)
	check(Data.count() == 167, "167 countries (got %d)" % Data.count())
	var lonely := []
	for i in Data.count():
		if Data.neighbors[i].is_empty():
			lonely.append(Data.countries[i].id)
	check(lonely.is_empty(), "every country can reach a neighbour %s" % [lonely])
	var no_shape := []
	for c in Data.countries:
		if Data.shapes[c.id].tri.i.size() < 3:
			no_shape.append(c.id)
	check(no_shape.is_empty(), "every country has a shape %s" % [no_shape])
	var tur: int = Data.index_of["TUR"]
	var geo: int = Data.index_of["GEO"]
	check(Data.neighbors[tur].has(geo), "Türkiye borders Gürcistan")
	var lbl: Array = Data.countries[tur].label
	check(Data.territory_at(Vector2(lbl[0], lbl[1])) == tur, "click on Türkiye's label finds Türkiye")
	check(Data.currency_symbol(tur) == "₺", "Türkiye uses ₺")

	# formatting
	check(Fmt.num(1.42e12, 2) == "1,42 Tn", "1,42 Tn (%s)" % Fmt.num(1.42e12, 2))
	check(Fmt.num(9.8e9) == "9,8 Mr", "9,8 Mr (%s)" % Fmt.num(9.8e9))
	check(Fmt.num(412000) == "412 B", "412 B (%s)" % Fmt.num(412000))
	check(Fmt.num(3.0e6) == "3 Mn", "3 Mn (%s)" % Fmt.num(3.0e6))
	check(Fmt.date(0) == "1 Ocak 2027", "day 0 is 1 Ocak 2027 (%s)" % Fmt.date(0))
	check(Fmt.date(59) == "1 Mart 2027", "day 59 is 1 Mart 2027 (%s)" % Fmt.date(59))
	check(Fmt.lower("IĞDIR İzmir") == "ığdır izmir", "Turkish lower case (%s)" % Fmt.lower("IĞDIR İzmir"))
	check(Data.capital_name(tur) == "Ankara", "Türkiye's capital is Ankara")
	check(Data.capital_name(geo) == "Tiflis", "Gürcistan's capital is Tiflis")
	check(Data.gdp_rank[Data.index_of["USA"]] == 0, "USA has the biggest economy")

	# Türkiye always keeps the biggest army
	Game.new_game(Data.index_of["GEO"], 77, 1)
	var str_i: int = Game.strong_nation()
	var top_start := 0.0
	for k in Data.count():
		if k != str_i:
			top_start = maxf(top_start, Game.troops[k])
	check(str_i == tur and Game.troops[tur] > top_start, "Türkiye starts with the biggest army (%s vs %s)" % [Fmt.troops(Game.troops[tur]), Fmt.troops(top_start)])
	check(Game.soldier_cost(tur) < Game.soldier_cost(Data.index_of["GRC"]), "Türkiye's soldiers are cheaper")

	# a year of AI play
	Game.new_game(tur, 12345)
	Game.defeat_enabled = false
	var caps := [0]
	Game.captured.connect(func(_t, _a, _b): caps[0] += 1)
	var t0 := Time.get_ticks_msec()
	for d in 365:
		Game.tick()
	var ms := Time.get_ticks_msec() - t0
	print("  365 days took %d ms, %d captures, %d fronts open" % [ms, caps[0], Game.fronts.size()])
	var top_year := 0.0
	for k in Data.count():
		if k != tur and Game.alive[k]:
			top_year = maxf(top_year, Game.troops[k])
	check(Game.manpower_cap(tur) >= top_year, "after a year Türkiye still has room for the biggest army (%s vs %s)" % [Fmt.troops(Game.manpower_cap(tur)), Fmt.troops(top_year)])
	print("  Türkiye after a year: %s soldiers, biggest other %s" % [Fmt.troops(Game.troops[tur]), Fmt.troops(top_year)])
	var bad := false
	for k in Data.count():
		if is_nan(Game.treasury[k]) or is_nan(Game.troops[k]) or Game.treasury[k] < 0.0 or Game.troops[k] < 0.0:
			bad = true
	check(not bad, "no NaN or negative money/troops after a year")
	check(caps[0] > 0, "AI countries take land during the first year")
	var alive := 0
	for k in Data.count():
		if Game.alive[k]:
			alive += 1
	check(alive > 115, "the world is not wiped out in a year (%d alive)" % alive)
	check(caps[0] < 90, "AI does not swallow the map in a year (%d captures)" % caps[0])
	check(ms < 20000, "a year simulates fast enough")
	var chn: int = Data.index_of["CHN"]
	var over := []
	for k in Data.count():
		if Game.alive[k] and Game.troops[k] > Game.manpower_cap(k) * 1.1 + 100.0:
			over.append(Data.countries[k].id)
	check(over.is_empty(), "no army is far above its manpower cap %s" % [over])
	check(Game.troops[chn] < 1.2e7, "China's army stays bounded (%s)" % Fmt.num(Game.troops[chn]))

	# player attack on a weak neighbour
	Game.new_game(tur, 99)
	Game.defeat_enabled = false
	Game.troops[tur] = 400000.0
	var est := Game.estimate(tur, geo, Game.free_troops(tur) * Game.ATTACK_SHARE)
	check(est.chance > 0.6, "estimate says Türkiye should beat Gürcistan (%s)" % Fmt.pct(est.chance))
	check(Game.can_attack(tur, geo) == "", "Türkiye can attack Gürcistan")
	var f := Game.attack(tur, geo)
	check(not f.is_empty(), "front opened")
	var days := 0
	while Game.own[geo] != tur and days < 150:
		Game.tick()
		days += 1
	check(Game.own[geo] == tur, "Gürcistan taken in %d days" % days)
	check(Game.unrest[geo] > 0.5, "new land is restless")
	check(Game.can_attack(tur, tur) != "", "cannot attack own land")

	# recruit, up to the cap
	Game.troops[tur] = 100000.0
	var before := Game.troops[tur]
	Game.treasury[tur] = 1e10
	var got := Game.recruit(tur)
	check(got > 0.0 and Game.troops[tur] > before, "recruiting adds troops")
	Game.troops[tur] = Game.manpower_cap(tur)
	check(Game.recruit(tur) == 0.0, "no recruiting above the cap")

	# mercenaries
	Game.treasury[tur] = 1e14
	var cap0 := Game.manpower_cap(tur)
	var merc := Game.hire_mercs(tur)
	check(merc > 0.0 and Game.troops[tur] > cap0 * 1.2, "mercenaries go over the army limit")
	check(Game.manpower_cap(tur) > cap0 * 1.2, "mercenaries raise the limit while they serve")
	check(Game.hire_mercs(tur) == 0.0, "one mercenary contract at a time")
	Game.mercs[tur][1] = Game.day - 5
	Game.tick()
	check(Game.merc_extra(tur) == 0.0 and Game.troops[tur] <= Game.manpower_cap(tur) * 1.01, "mercenaries leave when the contract ends")

	# upgrades
	Game.treasury[tur] = 1e13
	var q0 := Game.quality(tur)
	var c0 := Game.upgrade_cost(tur, "ordu")
	check(Game.buy_upgrade(tur, "ordu"), "can buy an army upgrade")
	check(Game.level(tur, "ordu") == 1 and Game.quality(tur) > q0, "army upgrade makes troops better")
	check(Game.upgrade_cost(tur, "ordu") > c0, "next level costs more")
	Game.treasury[tur] = 0.0
	check(not Game.buy_upgrade(tur, "kale"), "no upgrade without money")

	# calming restless land
	Game.treasury[tur] = 1e12
	Game.unrest[geo] = 0.9
	check(Game.calm(tur, geo) and Game.unrest[geo] < 0.5, "calming lowers unrest")
	Game.unrest[geo] = 0.9
	Game.auto_calm = true
	Game._auto_calm()
	check(Game.unrest[geo] < 0.5, "the switch calms restless land by itself")
	Game.auto_calm = false

	# a revolt frees land and brings a dead nation back
	Game.unrest[geo] = 1.0
	Game._free(geo)
	check(Game.own[geo] == geo and Game.alive[geo] == 1, "Gürcistan rises up and is free again")
	check(Game.in_truce(tur, geo), "a truce follows the revolt")

	# peace with terms: land the attacker mostly holds changes hands
	var arm: int = Data.index_of["ARM"]
	Game.troops[tur] = Game.manpower_cap(tur)
	var fa := Game.attack(tur, arm, 0.5)
	check(Game.is_at_war(tur, arm), "at war with Ermenistan")
	fa.progress = 0.7
	var terms := Game.peace_terms(tur, arm)
	check(terms.land.get(arm, -1) == tur, "terms give Ermenistan to Türkiye")
	Game.make_peace(tur, arm)
	check(not Game.is_at_war(tur, arm), "peace ends the war")
	check(Game.own[arm] == tur, "Türkiye keeps the land it held at peace")
	var aze: int = Data.index_of["AZE"]
	Game.attack(tur, aze, 0.25)
	Game.make_peace(tur, aze)
	check(Game.in_truce(tur, aze) and Game.can_attack(tur, aze) != "", "no attack during truce")
	var syr: int = Data.index_of["SYR"]
	Game.troops[tur] = Game.manpower_cap(tur)
	var fs := Game.attack(tur, syr, 0.5)
	Game.troops[syr] = 100.0
	fs.progress = 0.35
	var ts := Game.peace_terms(syr, tur)
	check(ts.score <= -0.6 and ts.land.get(syr, -1) == tur, "a badly beaten side gives up land the winner is part way into (%.2f)" % ts.score)
	Game.make_peace(tur, syr)

	# one front per territory, defence reinforcement
	var irn: int = Data.index_of["IRN"]
	var irq: int = Data.index_of["IRQ"]
	Game.troops[irn] = 2e6
	var fi := Game.attack(irn, irq, 0.5)
	check(not fi.is_empty(), "Iran attacks Iraq")
	check(Game.can_attack(tur, irq) != "", "a second front on the same land is refused")
	var d0 := Game.defenders(irq)
	Game.troops[irq] += 50000.0
	Game.reinforce_defence(irq, 40000.0)
	check(Game.defenders(irq) > d0 + 30000.0, "sending troops to defend raises the defence")

	# alliances: no attack right after breaking one
	var bgr: int = Data.index_of["BGR"]
	Game.form_alliance(tur, bgr)
	check(Game.can_attack(tur, bgr) != "", "no attack on an ally")
	Game.break_alliance(tur, bgr)
	check(Game.can_attack(tur, bgr) != "", "no attack right after breaking an alliance")

	# save / load round trip
	var s := Game.save_dict()
	var txt := JSON.stringify(s)
	var back = JSON.parse_string(txt)
	var day_before := Game.day
	var own_before := Game.own.duplicate()
	check(Game.load_dict(back), "save loads")
	check(Game.day == day_before and Game.own == own_before, "save keeps day and borders")
	check(Game.level(tur, "ordu") == 1, "save keeps upgrades")

	# allies help the player's attacks
	var geo_h: int = Data.index_of["GEO"]
	var arm_h: int = Data.index_of["ARM"]
	var tur_h: int = Data.index_of["TUR"]
	Game.new_game(geo_h, 7, 0)
	Game.troops[geo_h] = Game.manpower_cap(geo_h)
	var alone := Game.estimate(geo_h, arm_h, Game.free_troops(geo_h) * 0.75, 0.0)
	Game.form_alliance(geo_h, tur_h)
	var plan := Game.help_plan(geo_h, arm_h)
	check(float(plan.troops) > 0.0, "an ally next door offers soldiers")
	var helped := Game.estimate(geo_h, arm_h, Game.free_troops(geo_h) * 0.75)
	check(helped.chance > alone.chance, "allied help raises the chance (%s → %s)" % [Fmt.pct(alone.chance), Fmt.pct(helped.chance)])
	var free_tur := Game.free_troops(tur_h)
	var fh := Game.attack(geo_h, arm_h, 0.5)
	check(float(fh.get("help", 0.0)) > 0.0, "help joins the front")
	check(Game.free_troops(tur_h) < free_tur, "soldiers sent to help are not free at home")
	var saved_help := Game.save_dict()
	var loaded := Game.load_dict(JSON.parse_string(JSON.stringify(saved_help)))
	var kept := 0.0
	for f2 in Game.fronts:
		if int(f2.target) == arm_h:
			kept = float(f2.get("help", 0.0))
	check(loaded and kept > 0.0, "help survives save and load")
	for i in 40:
		Game.tick()

	# a war with no fighting for 90 days and nothing to settle just ends
	Game.new_game(Data.index_of["TUR"], 4, 1)
	var quiet_e: int = Data.index_of["GRC"]
	Game.day = 200
	Game.at_war[Game.key(Game.player, quiet_e)] = 50
	var asked := [0]
	Game.peace_offer.connect(func(_n, _t): asked[0] += 1)
	Game._tick_wars()
	check(not Game.is_at_war(Game.player, quiet_e) and asked[0] == 0, "a quiet war ends without a question")

	# a suggested target is one the player can attack with a good chance
	Game.new_game(Data.index_of["TUR"], 3, 1)
	var sug := Game.suggest_target(Game.player)
	check(sug >= 0 and Game.can_attack(Game.player, sug) == "", "a target is suggested at the start (%s)" % (Data.name_of(sug) if sug >= 0 else "-"))
	# a long march into a huge country wears the army down: the chance says so
	Game.new_game(tur, 31, 1)
	var rus_h: int = Data.index_of["RUS"]
	var cyp_h: int = Data.index_of["CYP"]
	var q_h: float = Game.quality(tur)
	var amt_rus: float = Game.defence_strength(rus_h) * 0.7 / 0.3 / q_h
	var e_rus: Dictionary = Game.estimate(tur, rus_h, amt_rus, 0.0)
	check(not bool(e_rus.ok) and float(e_rus.chance) < 0.5, "a long march into Russia is not called likely (%s, push %s)" % [Fmt.pct(e_rus.chance), str(snappedf(e_rus.push, 0.01))])
	var amt_cyp: float = Game.defence_strength(cyp_h) * 0.7 / 0.3 / q_h
	var e_cyp: Dictionary = Game.estimate(tur, cyp_h, amt_cyp, 0.0)
	check(bool(e_cyp.ok) and float(e_cyp.chance) > 0.7, "the same push on a small island is likely (%s)" % Fmt.pct(e_cyp.chance))
	Game.new_game(Data.index_of["TUR"], 3, 1)
	var sug_big := Game.suggest_target(Game.player, 0.75)
	check(sug_big >= 0, "a bigger attack also finds a target (%s)" % (Data.name_of(sug_big) if sug_big >= 0 else "-"))

	# on Kolay the player's attacks are stronger than on Normal
	Game.new_game(geo_h, 7, 1)
	Game.troops[geo_h] = 60000.0
	var normal_c: float = Game.estimate(geo_h, arm_h, 45000.0, 0.0).push
	Game.new_game(geo_h, 7, 0)
	Game.troops[geo_h] = 60000.0
	var easy_c: float = Game.estimate(geo_h, arm_h, 45000.0, 0.0).push
	check(easy_c > normal_c, "Kolay makes the player's attack stronger (push %s → %s)" % [str(snappedf(normal_c, 0.01)), str(snappedf(easy_c, 0.01))])
	var aze_h: int = Data.index_of["AZE"]
	var easy_al: float = Game.alliance_chance(geo_h, aze_h)
	Game.new_game(geo_h, 7, 1)
	var normal_al: float = Game.alliance_chance(geo_h, aze_h)
	check(easy_al > normal_al, "Kolay makes alliances easier (%s → %s)" % [Fmt.pct(normal_al), Fmt.pct(easy_al)])

	# goals, land demands, player events
	Game.new_game(tur, 21, 1)
	Game.defeat_enabled = false
	var got_goal := [""]
	Game.goal_done.connect(func(id, _t, _r): got_goal[0] = id)
	Game.own[geo] = tur
	Game._check_goals()
	check(got_goal[0] == "ilk" and Game.goals_done.has("ilk"), "first land completes the first goal")
	check(Game.open_goals(3).size() == 3 and Game.open_goals(3)[0][0] != "ilk", "next goals are listed")
	var arm2: int = Data.index_of["ARM"]
	Game.troops[tur] = Game.manpower_cap(tur)
	Game.troops[arm2] = 2000.0
	check(Game.ultimatum_chance(tur, arm2) > 0.2, "a tiny neighbour may give in to a demand (%s)" % Fmt.pct(Game.ultimatum_chance(tur, arm2)))
	var tries := 0
	while Game.own[arm2] != tur and tries < 20:
		Game._ultimatum_day.clear()
		Game.ultimatum(tur, arm2)
		tries += 1
	check(Game.own[arm2] == tur, "a demand hands land over without war (%d tries)" % tries)
	check(Game.can_ultimatum(tur, Data.index_of["IRN"]) == "" or Game.ultimatum_chance(tur, Data.index_of["IRN"]) < 0.2, "a strong neighbour is hard to scare")
	var g0 := Game.gdp[tur]
	Game.answer_event("maden", false)
	check(Game.gdp[tur] > g0 * 1.05, "working the new mine grows the economy")
	var tr0 := Game.treasury[tur]
	Game.answer_event("maden", true)
	check(Game.treasury[tur] > tr0, "selling the mine fills the treasury")
	var aze3: int = Data.index_of["AZE"]
	Game._event_partner = aze3
	Game.answer_event("ticaret", true)
	check(Game.in_truce(tur, aze3), "a trade deal means no attack on that partner for a year")
	var seen := {}
	var got_ev := [""]
	var cb := func(ev): got_ev[0] = ev.id
	Game.player_event.connect(cb)
	var repeats := 0
	var last := ""
	for i in 30:
		Game._player_event()
		if got_ev[0] == last:
			repeats += 1
		last = got_ev[0]
		seen[got_ev[0]] = true
	Game.player_event.disconnect(cb)
	check(repeats == 0 and seen.size() >= 6, "events vary and never repeat back to back (%d kinds)" % seen.size())
	var years := [0]
	Game.year_over.connect(func(_y, _s): years[0] += 1)
	for d in 370:
		Game.tick()
	check(years[0] == 1, "a year summary comes after 365 days")
	check(Game.share_hist.size() >= 12, "world share is noted every month (%d)" % Game.share_hist.size())

	# difficulty: on Zor the AI attacks a weak player sooner or later
	var hit := [0]
	Game.player_attacked.connect(func(_f): hit[0] += 1)
	Game.new_game(geo, 5, 2)
	Game.defeat_enabled = false
	for d in 730:
		Game.tick()
	check(hit[0] > 0, "on Zor a weak Gürcistan is attacked within two years (%d)" % hit[0])

	if failures > 0:
		printerr("%d test(s) failed" % failures)
		get_tree().quit(1)
	else:
		print("all tests passed")
		get_tree().quit(0)
