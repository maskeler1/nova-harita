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
	check(alive > 125, "the world is not wiped out in a year (%d alive)" % alive)
	check(caps[0] < 60, "AI does not swallow the map in a year (%d captures)" % caps[0])
	check(ms < 20000, "a year simulates fast enough")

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

	# recruit
	var before := Game.troops[tur]
	Game.treasury[tur] = 1e10
	var got := Game.recruit(tur)
	check(got > 0.0 and Game.troops[tur] > before, "recruiting adds troops")

	# peace
	var arm: int = Data.index_of["ARM"]
	Game.attack(tur, arm)
	check(Game.is_at_war(tur, arm), "at war with Ermenistan")
	Game.make_peace(tur, arm)
	check(not Game.is_at_war(tur, arm) and Game.in_truce(tur, arm), "peace makes a truce")
	check(Game.can_attack(tur, arm) != "", "no attack during truce")

	# save / load round trip
	var s := Game.save_dict()
	var txt := JSON.stringify(s)
	var back = JSON.parse_string(txt)
	var day_before := Game.day
	var own_before := Game.own.duplicate()
	check(Game.load_dict(back), "save loads")
	check(Game.day == day_before and Game.own == own_before, "save keeps day and borders")

	if failures > 0:
		printerr("%d test(s) failed" % failures)
		get_tree().quit(1)
	else:
		print("all tests passed")
		get_tree().quit(0)
