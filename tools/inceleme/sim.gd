extends Node
## Review-only: long headless games for balance numbers. Not part of the game.

var lines: PackedStringArray = []
var caps := 0
var player_lost_land := 0
var player_attacked := 0
var peace_offers := 0
var ended := {"won": 0, "lost": 0}
var fronts_won := 0
var fronts_lost := 0
var bot_attacks: Array = []   # [chance, won]
var _open_est := {}           # target -> chance at start
var out_dir := ""
var accept_peace := true
var end_reasons := {}


func p(s: String) -> void:
	lines.append(s)
	print(s)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	Data.load_all()
	Game.captured.connect(func(t, a, b):
		caps += 1
		if a == Game.player:
			player_lost_land += 1)
	Game.player_attacked.connect(func(_f): player_attacked += 1)
	Game.peace_offer.connect(func(n):
		peace_offers += 1
		if accept_peace:
			Game.make_peace(Game.player, n))
	Game.game_over.connect(func(won): ended["won" if won else "lost"] += 1)
	Game.front_ended.connect(func(f, won):
		if f.attacker == Game.player and _open_est.has(f.target):
			bot_attacks.append([_open_est[f.target], won])
			_open_est.erase(f.target)
			var r := "alındı" if won else ("barış" if not Game.is_at_war(f.attacker, f.defender) else ("başkası aldı" if Game.own[f.target] != f.defender else "saldırı tükendi"))
			end_reasons[r] = end_reasons.get(r, 0) + 1)

	p("# Simülasyon raporu (v0.1.0)\n")
	_world_only()
	_start_economy()
	_bots()
	_calibration()
	p("Cephelerin bitiş sebebi (barışı kabul eden bot): %s\n" % str(end_reasons))
	accept_peace = false
	bot_attacks.clear()
	end_reasons.clear()
	p("## 4b. Aynı botlar, AI barış tekliflerini reddederse\n")
	_bots()
	_calibration()
	p("Cephelerin bitiş sebebi (barışı reddeden bot): %s\n" % str(end_reasons))
	_alliances()
	_perf()
	var f := FileAccess.open(out_dir.path_join("sim.md"), FileAccess.WRITE)
	f.store_string("\n".join(lines))
	get_tree().quit()


func _world_only() -> void:
	p("## 1. Oyuncu hiçbir şey yapmazsa dünya (5 tohum × 3 yıl, oyuncu Türkiye)\n")
	p("| tohum | yıl | yaşayan ülke | el değiştiren (toplam) | en büyük imparatorluk | açık cephe | Türkiye toprağı | Türkiye'ye saldırı |")
	p("|---|---|---|---|---|---|---|---|")
	for seed_v in [1, 2, 3, 4, 5]:
		Game.new_game(Data.index_of["TUR"], seed_v)
		Game.defeat_enabled = false
		caps = 0
		player_attacked = 0
		for d in range(1, 1096):
			Game.tick()
			if d % 365 == 0:
				var alive := 0
				var best := -1
				var best_n := 0
				for k in Data.count():
					if Game.alive[k]:
						alive += 1
						var c := Game.territory_count(k)
						if c > best_n:
							best_n = c
							best = k
				p("| %d | %d | %d | %d | %s (%d ülke) | %d | %d | %d |" % [seed_v, d / 365, alive, caps, Data.name_of(best), best_n, Game.fronts.size(), Game.territory_count(Game.player), player_attacked])
	p("")


func _start_economy() -> void:
	p("## 2. Başlangıç ekonomisi (bütçe %60 ekonomi)\n")
	p("| ülke | günlük gelir ($) | kasaya net/gün ($) | asker | asker maliyeti ($) | 1. yıl sonunda asker | 1. yıl sonunda kasa ($) |")
	p("|---|---|---|---|---|---|---|")
	for id in ["USA", "CHN", "IND", "DEU", "TUR", "BRA", "NGA", "GEO", "ISL", "ARG", "EGY", "JPN"]:
		var i: int = Data.index_of[id]
		Game.new_game(i, 3)
		Game.defeat_enabled = false
		var inc := Game.income(i)
		var net := inc * Game.eco[i] - Game.troops[i] * Game.upkeep(i)
		var t0 := Game.troops[i]
		# freeze AI so only the economy is measured
		for d in 365:
			_tick_player_only(i)
		p("| %s | %s | %s | %s | %s | %s | %s |" % [Data.name_of(i), Fmt.num(inc), Fmt.num(net), Fmt.num(t0), Fmt.num(Game.soldier_cost(i)), Fmt.num(Game.troops[i]), Fmt.num(Game.treasury[i])])
	p("")


func _tick_player_only(i: int) -> void:
	# same economy as Game.tick for one nation, no AI, no fronts
	Game.day += 1
	var inc := Game.income(i)
	Game.treasury[i] += inc * Game.eco[i]
	Game.troops[i] += inc * (1.0 - Game.eco[i]) / Game.soldier_cost(i)
	Game.treasury[i] -= Game.troops[i] * Game.upkeep(i)
	if Game.treasury[i] < 0.0:
		Game.troops[i] *= 0.995
		Game.treasury[i] = 0.0


func _bot_turn(i: int) -> void:
	if Game.treasury[i] > Game.income(i) * 60.0:
		Game.recruit(i)
	var mine := 0
	for f in Game.fronts:
		if f.attacker == i:
			mine += 1
	if mine >= 1:
		return
	var best := -1
	var best_c := 0.0
	for t in Data.count():
		if Game.own[t] == i or Game.can_attack(i, t) != "":
			continue
		var e := Game.estimate(i, t, Game.free_troops(i) * Game.ATTACK_SHARE)
		var score: float = e.chance * sqrt(Game.gdp[t])
		if e.chance >= 0.65 and score > best_c:
			best_c = score
			best = t
	if best >= 0:
		var e := Game.estimate(i, best, Game.free_troops(i) * Game.ATTACK_SHARE)
		_open_est[best] = e.chance
		Game.attack(i, best)


func _bots() -> void:
	p("## 3. Saldırgan bot oyuncu (her 7 günde karar, %65 üstü şansla saldırır, kasa 60 günlük geliri aşınca asker toplar)\n")
	p("| ülke | 1. yıl toprak | 2. yıl | 3. yıl | 3. yıl asker | 3. yıl kasa ($) | 3. yıl gelir/gün ($) | bota saldırı | kaybettiği yer | barış teklifi | sonuç |")
	p("|---|---|---|---|---|---|---|---|---|---|---|")
	for id in ["TUR", "USA", "CHN", "IND", "BRA", "NGA", "DEU", "JPN", "GEO", "ISL", "EGY", "ARG"]:
		var i: int = Data.index_of[id]
		Game.new_game(i, 42)
		Game.defeat_enabled = true
		player_attacked = 0
		player_lost_land = 0
		peace_offers = 0
		ended = {"won": 0, "lost": 0}
		var ys: Array = []
		var result := "devam"
		for d in range(1, 1096):
			if d % 7 == 0 and Game.alive[i]:
				_bot_turn(i)
			Game.tick()
			if d % 365 == 0:
				ys.append(Game.territory_count(i))
			if not Game.alive[i]:
				result = "yok oldu (gün %d)" % d
				break
			if ended.won > 0:
				result = "kazandı (gün %d)" % d
				break
		while ys.size() < 3:
			ys.append(0)
		p("| %s | %d | %d | %d | %s | %s | %s | %d | %d | %d | %s |" % [Data.name_of(i), ys[0], ys[1], ys[2], Fmt.num(Game.troops[i]), Fmt.num(Game.treasury[i]), Fmt.num(Game.income(i)), player_attacked, player_lost_land, peace_offers, result])
	p("")


func _calibration() -> void:
	p("## 4. Paneldeki kazanma şansı doğru mu (botun bütün saldırıları)\n")
	var buckets := {}
	for a in bot_attacks:
		var b := int(floor(float(a[0]) * 10.0)) * 10
		if not buckets.has(b):
			buckets[b] = [0, 0]
		buckets[b][0] += 1
		if a[1]:
			buckets[b][1] += 1
	p("| gösterilen şans | saldırı | kazanılan | gerçek oran |")
	p("|---|---|---|---|")
	var keys := buckets.keys()
	keys.sort()
	for b in keys:
		p("| %%%d–%d | %d | %d | %%%d |" % [b, b + 10, buckets[b][0], buckets[b][1], int(100.0 * buckets[b][1] / maxf(buckets[b][0], 1))])
	p("")


func _alliances() -> void:
	p("## 5. İttifak teklifleri (Türkiye, her komşuya bir kez)\n")
	Game.new_game(Data.index_of["TUR"], 9)
	var tur: int = Data.index_of["TUR"]
	var yes := 0
	var n := 0
	for x in Data.neighbors[tur]:
		n += 1
		if Game.propose_alliance(tur, x):
			yes += 1
	p("%d komşudan %d tanesi kabul etti." % [n, yes])
	p("")


func _perf() -> void:
	p("## 6. Hız\n")
	Game.new_game(Data.index_of["TUR"], 5)
	Game.defeat_enabled = false
	var t0 := Time.get_ticks_usec()
	for d in 1095:
		Game.tick()
	var us := Time.get_ticks_usec() - t0
	p("3 yıl (1095 gün) %d ms sürdü, gün başına %.2f ms." % [us / 1000, us / 1095.0 / 1000.0])
	var t1 := Time.get_ticks_usec()
	for k in 200:
		Data.territory_at(Vector2(Game.rng.randf() * Data.map_size.x, Game.rng.randf() * Data.map_size.y))
	p("200 rastgele tıklama %d ms." % ((Time.get_ticks_usec() - t1) / 1000))
