extends Node
## Balance report, run in CI: long headless games, numbers written to logs/balance.md.
## godot --headless --path . res://tests/balance.tscn -- --out=logs

var lines: PackedStringArray = []
var out_dir := "."
var caps := 0
var revolts := 0
var player_attacked := 0
var player_lost := 0
var player_revolts := 0
var peace_offers := 0
var peace_taken := 0
var ally_offers := 0
var ended := {"won": 0, "lost": 0}


func p(s: String) -> void:
	lines.append(s)
	print(s)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	Data.load_all()
	Game.captured.connect(func(_t, a, _b):
		caps += 1
		if a == Game.player:
			player_lost += 1)
	Game.revolted.connect(func(_t, a, _b):
		revolts += 1
		if a == Game.player:
			player_revolts += 1)
	Game.player_attacked.connect(func(_f): player_attacked += 1)
	Game.peace_offer.connect(_on_peace)
	Game.alliance_offer.connect(func(_n): ally_offers += 1)
	Game.game_over.connect(func(won): ended["won" if won else "lost"] += 1)
	var t0 := Time.get_ticks_msec()
	p("# Denge raporu\n")
	_world()
	_economy()
	_bots(1)
	_bots(2)
	_bots(0)
	p("Toplam süre: %d ms" % (Time.get_ticks_msec() - t0))
	DirAccess.make_dir_recursive_absolute(out_dir)
	var f := FileAccess.open(out_dir.path_join("balance.md"), FileAccess.WRITE)
	f.store_string("\n".join(lines))
	get_tree().quit()


func _on_peace(n: int, _terms: Dictionary) -> void:
	peace_offers += 1
	# the bot takes a peace that costs it no land
	var t := Game.peace_terms(Game.player, n)
	for x in t.land:
		if t.land[x] != Game.player:
			return
	if t.payer == Game.player:
		return
	peace_taken += 1
	Game.make_peace(Game.player, n)


func _reset() -> void:
	caps = 0
	revolts = 0
	player_attacked = 0
	player_lost = 0
	player_revolts = 0
	peace_offers = 0
	peace_taken = 0
	ally_offers = 0
	ended = {"won": 0, "lost": 0}


func _biggest() -> Array:
	var best := -1
	var best_n := 0
	for k in Data.count():
		if Game.alive[k] and Game.territory_count(k) > best_n:
			best_n = Game.territory_count(k)
			best = k
	return [best, best_n]


func _alive() -> int:
	var a := 0
	for k in Data.count():
		if Game.alive[k]:
			a += 1
	return a


func _world() -> void:
	p("## 1. Oyuncu hiçbir şey yapmazsa (Türkiye, Normal, 3 tohum × 3 yıl)\n")
	p("| tohum | yıl | yaşayan | el değiştiren | isyan | en büyük | Türkiye'ye saldırı | Türkiye toprağı | ms/yıl |")
	p("|---|---|---|---|---|---|---|---|---|")
	for seed_v in [1, 2, 3]:
		Game.new_game(Data.index_of["TUR"], seed_v, 1)
		Game.defeat_enabled = false
		_reset()
		var t0 := Time.get_ticks_msec()
		for d in range(1, 1096):
			Game.tick()
			if d % 365 == 0:
				var b := _biggest()
				p("| %d | %d | %d | %d | %d | %s (%d) | %d | %d | %d |" % [seed_v, d / 365, _alive(), caps, revolts, Data.name_of(b[0]), b[1], player_attacked, Game.territory_count(Game.player), (Time.get_ticks_msec() - t0) / (d / 365)])
	var lv := {"ordu": 0, "ekonomi": 0, "kale": 0}
	for k in Data.count():
		for kind in lv:
			lv[kind] += Game.level(k, kind)
	p("\n3. yılda yapay zekâ geliştirme seviyeleri toplamı: %s\n" % str(lv))
	var big: Array = []
	for k in Data.count():
		if Game.alive[k]:
			big.append(k)
	big.sort_custom(func(a, b): return Game.troops[a] > Game.troops[b])
	p("| en kalabalık ordular (3. yıl) | asker | sınır | kasa ($) | gelir/gün ($) |")
	p("|---|---|---|---|---|")
	for k in big.slice(0, 6):
		p("| %s | %s | %s | %s | %s |" % [Data.name_of(k), Fmt.num(Game.troops[k]), Fmt.num(Game.manpower_cap(k)), Fmt.num(Game.treasury[k]), Fmt.num(Game.income(k))])
	p("")


func _economy() -> void:
	p("## 2. Başlangıç (bütçe %60 ekonomi): asker, sınır, kasa\n")
	p("| ülke | asker | sınır | gelir/gün ($) | net/gün ($) | ordu ilk seviye ($) | 1. yıl asker | 1. yıl kasa ($) |")
	p("|---|---|---|---|---|---|---|---|")
	for id in ["USA", "CHN", "IND", "DEU", "TUR", "BRA", "NGA", "GEO", "ISL"]:
		var i: int = Data.index_of[id]
		Game.new_game(i, 3, 1)
		Game.defeat_enabled = false
		var fl := Game.daily_flow(i)
		var t0 := Game.troops[i]
		var cap0 := Game.manpower_cap(i)
		var c0 := Game.upgrade_cost(i, "ordu")
		for d in 365:
			Game.tick()
		p("| %s | %s | %s | %s | %s | %s | %s | %s |" % [Data.name_of(i), Fmt.num(t0), Fmt.num(cap0), Fmt.num(fl.income), Fmt.num(fl.net), Fmt.num(c0), Fmt.num(Game.troops[i]), Fmt.num(Game.treasury[i])])
	p("")


func _bot_turn(i: int) -> void:
	# spend: calm, upgrade, recruit
	for t in Data.count():
		if Game.own[t] == i and t != i and Game.unrest[t] > 0.5 and Game.treasury[i] > Game.calm_cost(t) * 2.0:
			Game.calm(i, t)
	for kind in ["ekonomi", "ordu", "kale"]:
		if Game.treasury[i] > Game.upgrade_cost(i, kind) * 1.5:
			Game.buy_upgrade(i, kind)
	if Game.treasury[i] > Game.income(i) * 40.0:
		Game.recruit(i)
	var mine := 0
	for f in Game.fronts:
		if f.attacker == i:
			mine += 1
	if mine >= 2:
		return
	var best := -1
	var best_c := 0.0
	for t in Data.count():
		if Game.own[t] == i or Game.can_attack(i, t) != "":
			continue
		var e := Game.estimate(i, t, Game.free_troops(i) * 0.5)
		var score: float = e.chance * sqrt(Game.gdp[t])
		if e.chance >= 0.65 and score > best_c:
			best_c = score
			best = t
	if best >= 0:
		Game.attack(i, best, 0.5)


func _bots(diff_i: int) -> void:
	p("## 3. Saldırgan bot, %s (her 7 günde karar, %%65 üstü şansla %%50 güçle saldırır, para fazlasını geliştirmeye verir)\n" % Game.DIFFS[diff_i].name)
	p("| ülke | 1. yıl toprak | 2. yıl | 3. yıl | dünya payı | asker / sınır | bota saldırı | kaybettiği | isyanla kopan | barış teklifi (kabul) | ittifak teklifi | sonuç |")
	p("|---|---|---|---|---|---|---|---|---|---|---|---|")
	var ids := ["TUR", "USA", "CHN", "DEU", "NGA", "GEO", "ISL"] if diff_i == 1 else ["TUR", "USA", "GEO"]
	for id in ids:
		var i: int = Data.index_of[id]
		Game.new_game(i, 42, diff_i)
		Game.defeat_enabled = true
		_reset()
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
			if ended.won > 0 and result == "devam":
				result = "kazandı (gün %d)" % d
		while ys.size() < 3:
			ys.append(0)
		p("| %s | %d | %d | %d | %s | %s / %s | %d | %d | %d | %d (%d) | %d | %s |" % [Data.name_of(i), ys[0], ys[1], ys[2], Fmt.pct(Game.world_share(i)), Fmt.num(Game.troops[i]), Fmt.num(Game.manpower_cap(i)), player_attacked, player_lost, player_revolts, peace_offers, peace_taken, ally_offers, result])
	p("")
