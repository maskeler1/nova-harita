extends Node
## The simulation: who owns which territory, money, armies, fronts and AI.
## Money is kept in US dollars and shown in the player's own currency.

signal day_passed(day: int)
signal news(text: String, color: Color, sub: String)
signal captured(t: int, from_nation: int, to_nation: int)
signal revolted(t: int, from_nation: int, to_nation: int)
signal front_started(f: Dictionary)
signal front_ended(f: Dictionary, won: bool)
signal nation_gone(n: int)
signal peace_offer(n: int, terms: Dictionary)
signal alliance_offer(n: int)
signal ally_attacked(ally: int, attacker: int)
signal player_attacked(f: Dictionary)
signal player_broke(broke: bool)
signal game_over(won: bool)
signal goal_done(id: String, title: String, reward: float)
signal year_over(year: int, summary: Dictionary)
signal player_event(ev: Dictionary)

const TAX := 0.05                 # share of GDP the state can use for this game
const DAY_SECONDS := [0.0, 0.8, 0.4, 0.2, 0.1]   # paused, 1x, 2x, 4x, 8x
const ATTACK_SHARE := 0.6         # share of free troops an AI sends to a new front
const TRUCE_DAYS := 180
const BREAK_DAYS := 60            # no attack on a former ally for this long
const UNREST_DAYS := 150.0
const MOBILISE := 0.006           # share of home population that can serve
const STRONG_ID := "TUR"          # this country always has the biggest army
const STRONG_LEAD := 1.1          # ... this much bigger than the next one
const STRONG_COST := 0.4          # and its soldiers cost this share to raise and keep
const MAX_LEVEL := 10
const MAX_ALLIES := 3
const MERC_SHARE := 0.25
const PEACE_ASK_GAP := 40     # days between two peace questions to the player
const AUTO_CALM_AT := 0.55
const HELP_NEAR := 0.15
const HELP_FAR := 0.06
const HELP_MAX := 4.0      # allied help is at most this many times the player's own push
const MERC_DAYS := 90
const WIN_SHARE := 0.5            # share of the world economy that wins the game
const AI_RATIO := 3.0             # strength an AI wants over another AI before attacking

const UPGRADES := ["ordu", "ekonomi", "kale"]

const DIFFS := [
	{"name": "Kolay", "ratio": 4.5, "weight": 0.5, "roll": 0.0, "bonus": 0.9, "grace": 180, "coalition": 0, "revolt": 0.6, "mob": 2.0, "open": 3, "atk": 1.2, "pdef": 0.85, "ally": 0.2},
	{"name": "Normal", "ratio": 2.4, "weight": 1.4, "roll": 0.05, "bonus": 1.0, "grace": 120, "coalition": 8, "revolt": 1.0, "mob": 1.2, "open": 2, "atk": 1.0, "pdef": 1.0, "ally": 0.0},
	{"name": "Zor", "ratio": 1.7, "weight": 2.2, "roll": 0.1, "bonus": 1.15, "grace": 75, "coalition": 5, "revolt": 1.3, "mob": 1.0, "open": 1, "atk": 1.0, "pdef": 1.0, "ally": -0.05},
]

const PALETTE := [
	Color("#D9534F"), Color("#4C8DF6"), Color("#E8833A"), Color("#35B87A"), Color("#9A6BF0"),
	Color("#24B8BE"), Color("#E0659F"), Color("#9CCB4E"), Color("#B0473F"), Color("#5E7CE2"),
	Color("#C0612F"), Color("#3FA7D6"), Color("#B5578C"), Color("#6CC3A0"),
]
const PLAYER_COLOR := Color("#F4B942")
const NEUTRALS := [Color("#2F3B4D"), Color("#354357"), Color("#2C3849"), Color("#394659"), Color("#323F52")]

var rng := RandomNumberGenerator.new()
var started := false
var player := -1
var day := 0
var speed := 1                    # index into DAY_SECONDS
var difficulty := 1               # index into DIFFS
var _acc := 0.0
var defeat_enabled := true
var won_once := false

# per territory (index = country index)
var own: PackedInt32Array
var unrest: PackedFloat32Array
var gdp: PackedFloat64Array

# per nation (index = home country index)
var alive: PackedByteArray
var treasury: PackedFloat64Array
var troops: PackedFloat64Array
var eco: PackedFloat32Array
var floor_troops: PackedFloat64Array
## hired soldiers: nation -> [extra cap, last day]
var mercs := {}
var _last_player_offer := -999
## true while land changes hands by a peace treaty, not by battle
var by_treaty := false
## the player's share of the world economy, every 30 days
var share_hist := PackedFloat32Array()
## the player's restless land is calmed by itself when money allows
var auto_calm := false
var pop: PackedFloat64Array       # per territory, people
var levels: Array = []            # Array of Dictionary kind -> level
var color: Array = []
var allies: Array = []            # Array of Dictionary(set) of nation indices
var truce: Dictionary = {}        # "a:b" -> day the truce ends
var at_war: Dictionary = {}       # "a:b" -> day of the last fighting
var fronts: Array = []            # Array of Dictionary
var garrison: Dictionary = {}     # territory -> extra defenders sent there
var hostile: Dictionary = {}      # nations that joined against the player
var broke := false                # the player cannot pay the army
var goals_done: Dictionary = {}   # goal id -> day reached
var year_stats: Dictionary = {}   # what happened to the player this year
var _next_event := 45             # day of the next event for the player
var _ultimatum_day: Dictionary = {}

## Goals on the way to the win, in order. [id, title, kind, value]
const GOALS := [
	["ilk", "İlk toprağını al", "lands", 2],
	["muttefik", "Bir müttefik edin", "allies", 1],
	["gelistir3", "Bir geliştirmeyi 3. seviyeye çıkar", "level", 3],
	["bes", "5 ülkeye ulaş", "lands", 5],
	["dunya3", "Dünya ekonomisinin %3'ünü al", "share", 0.03],
	["on", "10 ülkeye ulaş", "lands", 10],
	["dunya10", "Dünya ekonomisinin %10'unu al", "share", 0.10],
	["yirmi", "20 ülkeye ulaş", "lands", 20],
	["dunya25", "Dünya ekonomisinin %25'ini al", "share", 0.25],
	["kirk", "40 ülkeye ulaş", "lands", 40],
]
var _last_ally_try: Dictionary = {}
var _offer_cooldown: Dictionary = {}
var _ally_offer_day: Dictionary = {}


func _ready() -> void:
	Data.load_all()


func diff() -> Dictionary:
	return DIFFS[difficulty]


func new_game(player_index: int, seed_value := 0, diff_index := 1) -> void:
	var n := Data.count()
	rng.seed = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system())
	own = PackedInt32Array(); own.resize(n)
	unrest = PackedFloat32Array(); unrest.resize(n)
	gdp = PackedFloat64Array(); gdp.resize(n)
	alive = PackedByteArray(); alive.resize(n)
	treasury = PackedFloat64Array(); treasury.resize(n)
	troops = PackedFloat64Array(); troops.resize(n)
	eco = PackedFloat32Array(); eco.resize(n)
	floor_troops = PackedFloat64Array(); floor_troops.resize(n)
	pop = PackedFloat64Array(); pop.resize(n)
	levels.clear(); color.clear(); allies.clear(); truce.clear(); at_war.clear(); fronts.clear()
	garrison.clear(); hostile.clear(); goals_done.clear(); _ultimatum_day.clear(); mercs.clear()
	auto_calm = false
	_last_player_offer = -999
	share_hist = PackedFloat32Array()
	_next_event = 45
	_last_ally_try.clear(); _offer_cooldown.clear(); _ally_offer_day.clear()
	for i in n:
		var c: Dictionary = Data.countries[i]
		own[i] = i
		unrest[i] = 0.0
		gdp[i] = maxf(float(c.gdp), 2e8)
		alive[i] = 1
		treasury[i] = gdp[i] * TAX / 365.0 * 30.0
		troops[i] = maxf(float(c.troops), 1500.0)
		floor_troops[i] = troops[i] * 1.25
		pop[i] = float(c.population)
		eco[i] = 0.6
		levels.append({"ordu": 0, "ekonomi": 0, "kale": 0})
		color.append(PALETTE[absi(hash(c.id)) % PALETTE.size()])
		allies.append({})
	var s_i := strong_nation()
	if s_i >= 0:
		troops[s_i] = start_troops(s_i)
		floor_troops[s_i] = troops[s_i] * 1.25
	player = player_index
	difficulty = clampi(diff_index, 0, DIFFS.size() - 1)
	color[player] = PLAYER_COLOR
	day = 0
	speed = 1
	_acc = 0.0
	won_once = false
	broke = false
	started = true
	_new_year_stats()


func _process(delta: float) -> void:
	if not started or speed == 0:
		return
	_acc += delta
	var step: float = DAY_SECONDS[speed]
	var guard := 0
	while _acc >= step and guard < 4:
		_acc -= step
		tick()
		guard += 1
		if speed == 0:
			_acc = 0.0
			break


# ---------------------------------------------------------------- helpers

func key(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]


func territories_of(n: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for t in own.size():
		if own[t] == n:
			out.append(t)
	return out


func territory_count(n: int) -> int:
	var k := 0
	for t in own.size():
		if own[t] == n:
			k += 1
	return k


func level(n: int, kind: String) -> int:
	return int(levels[n].get(kind, 0))


func territory_income(t: int) -> float:
	return gdp[t] * TAX / 365.0 * (1.0 - 0.5 * unrest[t]) * (1.0 + 0.08 * level(own[t], "ekonomi"))


func income(n: int) -> float:
	var s := 0.0
	for t in own.size():
		if own[t] == n:
			s += territory_income(t)
	if n != player:
		s *= float(diff().bonus)
	return s


## Where a nation's money goes each day.
func daily_flow(n: int) -> Dictionary:
	var inc := income(n)
	var room := maxf(manpower_cap(n) - troops[n], 0.0)
	var recruits := minf(inc * (1.0 - eco[n]) / soldier_cost(n), room)
	var upkeep_total := troops[n] * upkeep(n)
	return {
		"income": inc, "recruits": recruits, "upkeep": upkeep_total,
		"net": inc - recruits * soldier_cost(n) - upkeep_total, "full": room <= 1.0,
	}


func gdppc(n: int) -> float:
	return maxf(float(Data.countries[n].gdppc), 400.0)


func soldier_cost(n: int) -> float:
	return (6000.0 + 0.35 * gdppc(n)) * (STRONG_COST if n == strong_nation() else 1.0)


## The country that always keeps the biggest army, or -1.
func strong_nation() -> int:
	return int(Data.index_of.get(STRONG_ID, -1))


## Soldiers a country starts with; the strong one starts ahead of everyone.
func start_troops(n: int) -> float:
	var base := maxf(float(Data.countries[n].troops), 1500.0)
	if n != strong_nation():
		return base
	var top := 0.0
	for i in Data.count():
		if i != n:
			top = maxf(top, float(Data.countries[i].troops))
	return maxf(base, top * STRONG_LEAD)


## Keep the strong country's army room ahead of the biggest army in the world.
func _keep_strong_lead() -> void:
	var s_i := strong_nation()
	if s_i < 0 or not alive[s_i]:
		return
	var top := 0.0
	for k in own.size():
		if k != s_i and alive[k]:
			top = maxf(top, troops[k])
	floor_troops[s_i] = maxf(floor_troops[s_i], top * STRONG_LEAD)


func upkeep(n: int) -> float:
	return soldier_cost(n) / 400.0 * (0.5 if n == strong_nation() else 1.0)


func quality(n: int) -> float:
	return clampf(0.4 + log(gdppc(n)) / log(10.0) * 0.13, 0.7, 1.05) * (1.0 + 0.06 * level(n, "ordu"))


## Most soldiers a nation can keep: a share of the people it rules.
func manpower_cap(n: int) -> float:
	var s := 0.0
	var has_home := false
	for t in own.size():
		if own[t] != n:
			continue
		s += _people_for_army(t)
		if t == n:
			has_home = true
	if has_home:
		s = maxf(s, floor_troops[n])
	return s * (1.0 + 0.12 * level(n, "ordu")) + merc_extra(n)


## Extra army room bought with mercenaries, while their contract runs.
func merc_extra(n: int) -> float:
	var m: Array = mercs.get(n, [])
	return float(m[0]) if not m.is_empty() and day <= int(m[1]) else 0.0


func merc_days_left(n: int) -> int:
	var m: Array = mercs.get(n, [])
	return maxi(int(m[1]) - day, 0) if not m.is_empty() else 0


func merc_amount(n: int) -> float:
	return (manpower_cap(n) - merc_extra(n)) * MERC_SHARE


func merc_cost(n: int) -> float:
	return merc_amount(n) * soldier_cost(n) * 3.0


## Hire soldiers over the army limit for MERC_DAYS days. They cost three
## times a normal soldier and leave when the contract ends.
func hire_mercs(n: int) -> float:
	if merc_extra(n) > 0.0:
		return 0.0
	var amount := merc_amount(n)
	var cost := merc_cost(n)
	if amount <= 0.0 or treasury[n] < cost:
		return 0.0
	treasury[n] -= cost
	troops[n] += amount
	mercs[n] = [amount, day + MERC_DAYS]
	return amount


func _end_mercs(n: int) -> void:
	var m: Array = mercs[n]
	mercs.erase(n)
	var room := manpower_cap(n)
	var leave := minf(float(m[0]), maxf(troops[n] - room, 0.0))
	troops[n] -= leave
	if n == player:
		news.emit("Paralı askerlerin sözleşmesi bitti", Color("#8FA0B5"), "%s asker evine döndü" % Fmt.troops(leave) if leave >= 1.0 else "")


func _people_for_army(t: int) -> float:
	var m := MOBILISE * (float(diff().mob) if own[t] == player else 1.0)
	if own[t] == t:
		return pop[t] * m
	return pop[t] * m * 0.5 * (1.0 - 0.6 * unrest[t])


## On Kolay and Normal a player who has not expanded is left alone,
## unless the AI is already at war with them or has joined against them.
func player_open_to(k: int) -> bool:
	if is_at_war(k, player) or hostile.has(k):
		return true
	return territory_count(player) >= int(diff().open)


## manpower_cap for every nation in one pass.
func _all_caps() -> PackedFloat64Array:
	var n := own.size()
	var caps := PackedFloat64Array(); caps.resize(n)
	for t in n:
		caps[own[t]] += _people_for_army(t)
	for k in n:
		if own[k] == k:
			caps[k] = maxf(caps[k], floor_troops[k])
		caps[k] *= 1.0 + 0.12 * level(k, "ordu")
		caps[k] += merc_extra(k)
	return caps


func world_share(n: int) -> float:
	var mine := 0.0
	var all := 0.0
	for t in own.size():
		all += gdp[t]
		if own[t] == n:
			mine += gdp[t]
	return mine / maxf(all, 1.0)


func committed(n: int) -> float:
	var s := 0.0
	var key_n := str(n)
	for f in fronts:
		if f.attacker == n:
			s += f.troops
		elif f.has("help_from") and f.help_from.has(key_n):
			s += float(f.help_from[key_n]) * float(f.help) / maxf(float(f.help_start), 1.0)
	for t in garrison:
		if own[t] == n:
			s += garrison[t]
	return s


func free_troops(n: int) -> float:
	return maxf(troops[n] - committed(n), 0.0)


func nation_color(n: int) -> Color:
	return color[n]


## Colour a territory is drawn in.
func territory_color(t: int) -> Color:
	var o := own[t]
	if o == player:
		return PLAYER_COLOR
	if territory_count(o) > 1 or at_war_any(o):
		return color[o]
	return NEUTRALS[absi(hash(Data.countries[t].id)) % NEUTRALS.size()]


func at_war_any(n: int) -> bool:
	for k in at_war:
		var p: PackedStringArray = k.split(":")
		if int(p[0]) == n or int(p[1]) == n:
			return true
	return false


func wars_of(n: int) -> Array:
	var out: Array = []
	for k in at_war:
		var p: PackedStringArray = k.split(":")
		var a := int(p[0])
		var b := int(p[1])
		if a == n:
			out.append(b)
		elif b == n:
			out.append(a)
	return out


func is_at_war(a: int, b: int) -> bool:
	return at_war.has(key(a, b))


func is_ally(a: int, b: int) -> bool:
	return allies[a].has(b)


func in_truce(a: int, b: int) -> bool:
	return truce.get(key(a, b), -1) > day


func front_on(t: int) -> Dictionary:
	for f in fronts:
		if f.target == t:
			return f
	return {}


func borders(a: int, b: int) -> bool:
	for t in own.size():
		if own[t] != a:
			continue
		for x in Data.neighbors[t]:
			if own[x] == b:
				return true
	return false


## Territory of `n` from which territory t can be reached, or -1.
func source_for(n: int, t: int) -> int:
	var best := -1
	var best_land := false
	for s in Data.neighbors[t]:
		if own[s] != n:
			continue
		var land := Data.is_land_neighbor(s, t)
		if best == -1 or (land and not best_land):
			best = s
			best_land = land
	return best


func can_attack(n: int, t: int) -> String:
	var d := own[t]
	if d == n:
		return "Burası zaten senin."
	if is_ally(n, d):
		return "Müttefikine saldıramazsın."
	if in_truce(n, d):
		return "Ateşkes var, %d gün sonra bitiyor." % (truce[key(n, d)] - day)
	var f := front_on(t)
	if not f.is_empty():
		if f.attacker == n:
			return "Burada zaten savaşıyorsun."
		return "Burada başka bir savaş sürüyor."
	if source_for(n, t) == -1:
		return "Sınırın ya da yakın kıyın yok."
	if free_troops(n) < 2000.0 and free_troops(n) < troops[n] * 0.3:
		return "Boşta askerin yok."
	return ""


## Troops of nation d defending territory t.
func defenders(t: int) -> float:
	var d := own[t]
	var lands := territories_of(d)
	var total := 0.0
	for x in lands:
		total += gdp[x]
	var share := 1.0 if lands.size() <= 1 else clampf(gdp[t] / maxf(total, 1.0), 0.15, 0.8)
	# troops busy attacking elsewhere are not at home
	return maxf(free_troops(d), troops[d] * 0.2) * share + float(garrison.get(t, 0.0))


func area_factor(t: int) -> float:
	return clampf(float(Data.countries[t].area) / 150000.0, 0.25, 8.0)


func defence_strength(t: int) -> float:
	var d := own[t]
	var home_bonus := 1.2 if t == d else 1.0
	return defenders(t) * quality(d) * 1.25 * home_bonus * (1.0 + 0.12 * level(d, "kale"))


## Estimate of an attack on t by n with `amount` troops: {chance, days, loss}.
func estimate(n: int, t: int, amount: float, help := -1.0, progress := 0.0, floor_troops := -1.0) -> Dictionary:
	if help < 0.0:
		help = float(help_plan(n, t).strength) if n == player else 0.0
	var q := quality(n) * _player_push(n)
	var own_att := amount * q
	# allies back an attack, they do not fight it alone
	var helped := minf(help, own_att * HELP_MAX)
	var att := own_att + helped
	var def := defence_strength(t) * (float(diff().pdef) if n == player else 1.0)
	var r := att / maxf(att + def, 1.0)
	var spd := _speed(r, t)
	var days := 999.0 if spd <= 0.0 else 1.0 / spd
	var chance := clampf((r - 0.45) / 0.3, 0.02, 0.97)
	var loss := amount * 0.024 * (def / maxf(att + def, 1.0)) * minf(days, 200.0)
	# play the front out day by day: a long march into a huge country can
	# wear the army down before it gets there, whatever the first push says
	var left := amount
	var h := helped
	var prog := progress
	var floor_t := floor_troops if floor_troops >= 0.0 else amount * 0.15
	var ok := false
	if r > 0.45:
		for _d in 900:
			var a_s := left * q + h
			var rr := a_s / maxf(a_s + def, 1.0)
			prog += _speed(rr, t)
			if prog >= 1.0:
				ok = true
				break
			var lf := 0.024 * (1.0 - rr)
			left -= left * lf
			h -= h * lf
			if prog <= -0.15 or left < floor_t:
				break
	if ok:
		var spare := clampf((left - floor_t) / maxf(amount * 0.35, 1.0), 0.0, 1.0)
		chance = minf(chance, lerpf(0.5, 0.97, spare))
	else:
		chance = clampf(minf(chance, 0.45 * clampf(prog, 0.0, 1.0)), 0.02, 0.97)
	return {"chance": chance, "days": days, "loss": minf(loss, amount), "push": r, "ok": ok}


## The land a careful player would attack next: a likely win worth having.
func suggest_target(n: int, share := ATTACK_SHARE) -> int:
	var best := -1
	var best_s := 0.0
	var amount := free_troops(n) * share
	if amount <= 0.0:
		return -1
	for t in own.size():
		if own[t] == n or not alive[own[t]] or can_attack(n, t) != "":
			continue
		var e := estimate(n, t, amount)
		if float(e.chance) < 0.5:
			continue
		var s: float = float(e.chance) * sqrt(gdp[t]) / maxf(float(e.days), 5.0)
		if s > best_s:
			best_s = s
			best = t
	return best


## On Kolay the player's attacks hit harder.
func _player_push(n: int) -> float:
	return float(diff().atk) if n == player else 1.0


func _speed(r: float, t: int) -> float:
	return 0.12 * (r - 0.45) / sqrt(area_factor(t))


# ---------------------------------------------------------------- actions

func set_speed(s: int) -> void:
	speed = clampi(s, 0, DAY_SECONDS.size() - 1)


func recruit_amount(n: int) -> float:
	return minf(treasury[n] * 0.25 / soldier_cost(n), maxf(manpower_cap(n) - troops[n], 0.0))


func recruit(n: int) -> float:
	var got := recruit_amount(n)
	if got <= 0.0:
		return 0.0
	treasury[n] -= got * soldier_cost(n)
	troops[n] += got
	return got


func upgrade_cost(n: int, kind: String) -> float:
	return maxf(income(n), 1e5) * 25.0 * pow(1.6, level(n, kind))


func buy_upgrade(n: int, kind: String) -> bool:
	if level(n, kind) >= MAX_LEVEL:
		return false
	var cost := upgrade_cost(n, kind)
	if treasury[n] < cost:
		return false
	treasury[n] -= cost
	levels[n][kind] = level(n, kind) + 1
	return true


## Cost of calming a restless territory.
func calm_cost(t: int) -> float:
	return gdp[t] * TAX / 365.0 * 40.0


func calm(n: int, t: int) -> bool:
	if own[t] != n or unrest[t] < 0.05:
		return false
	var cost := calm_cost(t)
	if treasury[n] < cost:
		return false
	treasury[n] -= cost
	unrest[t] = maxf(unrest[t] - 0.5, 0.0)
	return true


## Calms the player's most restless land while it keeps two calms' worth of money.
func _auto_calm() -> void:
	if player < 0 or not alive[player]:
		return
	for t in own.size():
		if own[t] == player and t != player and unrest[t] > AUTO_CALM_AT and treasury[player] > calm_cost(t) * 2.0:
			calm(player, t)


func attack(n: int, t: int, share := ATTACK_SHARE) -> Dictionary:
	if can_attack(n, t) != "":
		return {}
	var d := own[t]
	var s := source_for(n, t)
	var amount := free_troops(n) * clampf(share, 0.05, 1.0)
	var src_p: Vector2 = _label(s)
	var to: Vector2 = _label(t)
	var dir := (to - src_p).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var dmin := INF
	var dmax := -INF
	for r in Data.rings[t]:
		for p in r:
			var dd: float = (p - src_p).dot(dir)
			dmin = minf(dmin, dd)
			dmax = maxf(dmax, dd)
	var f := {
		"attacker": n, "defender": d, "target": t, "source": s,
		"troops": amount, "start_troops": amount, "progress": 0.0,
		"origin": src_p, "dir": dir, "dmin": dmin, "dmax": dmax,
		"lost_att": 0.0, "lost_def": 0.0, "day": day,
	}
	fronts.append(f)
	var new_war := not is_at_war(n, d)
	at_war[key(n, d)] = day
	if new_war and (n == player or d == player):
		year_stats.wars += 1
	if new_war:
		news.emit("%s, %s savaş açtı" % [Data.name_of(n), Fmt.dat(Data.name_of(d))], color[n] if n != player else PLAYER_COLOR, "%s cephesi" % Data.name_of(t))
	front_started.emit(f)
	if d == player:
		player_attacked.emit(f)
	if new_war:
		_call_allies(d, n)
	if n == player:
		_send_help(f)
	return f


## Allies of the player send part of their free soldiers to the player's
## attacks: neighbours of the target or of the player more, others less.
func help_plan(n: int, t: int) -> Dictionary:
	var d := own[t]
	var sent := {}
	var total := 0.0
	var strength := 0.0
	for c in allies[n].keys():
		if not alive[c] or c == d or is_ally(c, d) or in_truce(c, d):
			continue
		if at_war_any(c) and not is_at_war(c, d):
			continue
		var near := borders(c, d) or borders(c, n)
		var amt := maxf(free_troops(c), 0.0) * (HELP_NEAR if near else HELP_FAR)
		if amt < 500.0:
			continue
		sent[c] = amt
		total += amt
		strength += amt * quality(c)
	return {"from": sent, "troops": total, "strength": strength}


func _send_help(f: Dictionary) -> void:
	var plan := help_plan(f.attacker, f.target)
	if float(plan.troops) <= 0.0:
		return
	f.help = plan.troops
	f.help_start = plan.troops
	f.help_q = float(plan.strength) / float(plan.troops)
	var from := {}
	var names := PackedStringArray()
	for c in plan.from:
		from[str(c)] = plan.from[c]
		names.append(Data.name_of(c))
	f.help_from = from
	news.emit("Müttefiklerin %s asker gönderdi" % Fmt.troops(plan.troops), Color("#5BD08A"), ", ".join(names))


## Strength the allies add to a front.
func help_strength(f: Dictionary) -> float:
	return float(f.get("help", 0.0)) * float(f.get("help_q", 0.0))


## Sends more of n's free troops to a front it attacks with.
func reinforce_front(f: Dictionary, amount: float) -> float:
	var n: int = f.attacker
	var add := minf(amount, free_troops(n))
	if add <= 0.0:
		return 0.0
	f.troops += add
	f.start_troops = maxf(f.start_troops, f.troops)
	return add


## Moves free troops of the owner into territory t to hold it.
func reinforce_defence(t: int, amount: float) -> float:
	var n := own[t]
	var add := minf(amount, free_troops(n))
	if add <= 0.0:
		return 0.0
	garrison[t] = float(garrison.get(t, 0.0)) + add
	return add


func _label(t: int) -> Vector2:
	var l: Array = Data.countries[t].label
	return Vector2(l[0], l[1])


func cut_of(f: Dictionary) -> float:
	return lerpf(f.dmin, f.dmax, clampf(f.progress, 0.0, 1.0))


# ---------------------------------------------------------------- peace

## How the war between a and b goes for a: above 0 a is winning.
func war_score(a: int, b: int) -> float:
	var s := 0.0
	for f in fronts:
		if f.attacker == a and f.defender == b:
			s += maxf(f.progress, 0.0)
		elif f.attacker == b and f.defender == a:
			s -= maxf(f.progress, 0.0)
	var pa := free_troops(a) * quality(a)
	var pb := free_troops(b) * quality(b)
	s += clampf(log(maxf(pa, 1.0) / maxf(pb, 1.0)) / log(10.0) * 0.3, -0.3, 0.3)
	return s


## What happens if a and b make peace now: land the attacker mostly holds
## changes hands and the side that is losing pays.
func peace_terms(a: int, b: int) -> Dictionary:
	var land := {}
	var s := war_score(a, b)
	for f in fronts:
		if not ((f.attacker == a and f.defender == b) or (f.attacker == b and f.defender == a)):
			continue
		# a side that is badly beaten also gives up land the winner is only part way into
		var winner := a if s > 0.0 else b
		var need := 0.25 if absf(s) >= 0.6 and f.attacker == winner else 0.5
		if f.progress >= need:
			land[int(f.target)] = int(f.attacker)
	var payer := -1
	var payee := -1
	var amount := 0.0
	if absf(s) >= 0.35:
		payer = b if s > 0.0 else a
		payee = a if s > 0.0 else b
		amount = minf(treasury[payer] * 0.3, income(payer) * 60.0 * minf(absf(s), 1.5))
		if amount < 1.0:
			payer = -1
			payee = -1
			amount = 0.0
	return {"a": a, "b": b, "land": land, "payer": payer, "payee": payee, "amount": amount, "score": s}


## Would nation `ai` agree to the terms of a peace with `other`?
func ai_accepts_peace(ai: int, other: int) -> bool:
	var terms := peace_terms(ai, other)
	var s: float = terms.score
	var gets_land := false
	var loses_land := false
	for t in terms.land:
		if terms.land[t] == ai:
			gets_land = true
		else:
			loses_land = true
	if s >= 0.2:
		return gets_land or terms.payee == ai
	if s > -0.2:
		return not loses_land and rng.randf() < 0.6
	return true


func offer_peace(n: int, other: int) -> bool:
	if not is_at_war(n, other):
		return false
	var willing := true if other == player else ai_accepts_peace(other, n)
	if willing:
		make_peace(n, other)
	return willing


func make_peace(a: int, b: int) -> void:
	var terms := peace_terms(a, b)
	at_war.erase(key(a, b))
	truce[key(a, b)] = day + TRUCE_DAYS
	for f in fronts.duplicate():
		if (f.attacker == a and f.defender == b) or (f.attacker == b and f.defender == a):
			_end_front(f, false, true)
	var gained := PackedStringArray()
	for t in terms.land:
		var to: int = terms.land[t]
		var from: int = own[t]
		if from == to or not alive[to]:
			continue
		own[t] = to
		unrest[t] = 0.7
		garrison.erase(t)
		gained.append(Data.name_of(t))
		by_treaty = true
		captured.emit(t, from, to)
		by_treaty = false
		_check_gone(from)
	if terms.payer >= 0:
		var amt := minf(terms.amount, treasury[terms.payer])
		treasury[terms.payer] -= amt
		treasury[terms.payee] += amt
	var sub := "%d gün ateşkes" % TRUCE_DAYS
	if not gained.is_empty():
		sub = "%s el değiştirdi · %s" % [", ".join(gained), sub]
	news.emit("%s ile %s barış yaptı" % [Data.name_of(a), Data.name_of(b)], Color("#5BD08A"), sub)
	if a == player or b == player:
		year_stats.peace += 1
	_check_win()


# ---------------------------------------------------------------- alliances

func ally_count(n: int) -> int:
	return allies[n].size()


func can_ally(n: int, other: int) -> String:
	if n == other or not alive[other]:
		return "Olmaz."
	if is_at_war(n, other):
		return "Savaştasınız. Önce barış yap."
	if is_ally(n, other):
		return "Zaten müttefiksiniz."
	if ally_count(n) >= MAX_ALLIES:
		return "En fazla %d müttefikin olabilir." % MAX_ALLIES
	var last: int = _last_ally_try.get(key(n, other), -999)
	if day - last < 30:
		return "%d gün sonra yine sorabilirsin." % (30 - (day - last))
	return ""


func propose_alliance(n: int, other: int) -> bool:
	if can_ally(n, other) != "":
		return false
	var p := alliance_chance(n, other)
	_last_ally_try[key(n, other)] = day
	if rng.randf() < p:
		form_alliance(n, other)
		return true
	return false


## How likely `other` is to say yes to an alliance with `n`.
func alliance_chance(n: int, other: int) -> float:
	if (hostile.has(other) and n == player) or ally_count(other) >= MAX_ALLIES:
		return 0.0
	var ratio := troops[n] / maxf(troops[other], 1.0)
	var common_enemy := false
	for e in wars_of(n):
		if is_at_war(other, e):
			common_enemy = true
	var base := 0.2 + (0.35 if common_enemy else 0.0) + clampf(ratio - 0.5, 0.0, 1.0) * 0.3
	if n == player:
		base += float(diff().get("ally", 0.0))
	return clampf(base, 0.0, 0.95)


func form_alliance(a: int, b: int) -> void:
	allies[a][b] = true
	allies[b][a] = true
	news.emit("%s ile %s müttefik oldu" % [Data.name_of(a), Data.name_of(b)], Color("#5BD08A"), "Birbirlerine saldırmaz, saldırıya uğrayana yardım ederler")


func break_alliance(n: int, other: int) -> void:
	allies[n].erase(other)
	allies[other].erase(n)
	truce[key(n, other)] = day + BREAK_DAYS


## Allies of `d` answer an attack by `attacker`.
func _call_allies(d: int, attacker: int) -> void:
	for c in allies[d].keys():
		if c == attacker or not alive[c] or is_ally(c, attacker) or in_truce(c, attacker) or is_at_war(c, attacker):
			continue
		if c == player:
			ally_attacked.emit(d, attacker)
			continue
		var p := 0.75 if d == player else 0.55
		if rng.randf() > p:
			continue
		at_war[key(c, attacker)] = day
		news.emit("%s, müttefiki %s için savaşa girdi" % [Data.name_of(c), Data.name_of(d)], Color("#5BD08A") if d == player else color[c], "%s ile savaşta" % Data.name_of(attacker))
		_ai_strike(c, attacker, 1.3)


## AI nation k attacks the best reachable territory of `enemy`.
func _ai_strike(k: int, enemy: int, need: float) -> bool:
	var avail := free_troops(k) * ATTACK_SHARE * quality(k)
	var best := -1
	var best_score := 0.0
	for t in own.size():
		if own[t] != enemy or not front_on(t).is_empty():
			continue
		var s := source_for(k, t)
		if s < 0:
			continue
		var ratio := avail / maxf(defence_strength(t), 1.0)
		if ratio < need:
			continue
		var score := ratio * sqrt(gdp[t]) * (1.3 if Data.is_land_neighbor(s, t) else 0.8)
		if score > best_score:
			best_score = score
			best = t
	if best >= 0:
		attack(k, best)
		return true
	return false


# ---------------------------------------------------------------- daily tick

func tick() -> void:
	day += 1
	var n := own.size()
	var inc := PackedFloat64Array(); inc.resize(n)
	var size_of := PackedInt32Array(); size_of.resize(n)
	for t in n:
		size_of[own[t]] += 1
	for t in n:
		var o := own[t]
		inc[o] += territory_income(t)
		if unrest[t] > 0.0:
			var slow := 1.0 + 0.03 * maxf(size_of[o] - 3, 0)
			unrest[t] = maxf(unrest[t] - 1.0 / (UNREST_DAYS * slow), 0.0)
		gdp[t] *= 1.0 + (eco[o] - 0.3) * 0.0005 + 0.00004 * level(o, "ekonomi")
	var bonus: float = diff().bonus
	if day % 10 == 0:
		_keep_strong_lead()
	var caps := _all_caps()
	for k in n:
		if not alive[k]:
			continue
		var e := eco[k]
		var day_inc := inc[k] * (bonus if k != player else 1.0)
		var cap := caps[k]
		var army_money := day_inc * (1.0 - e)
		var room := maxf(cap - troops[k], 0.0)
		var recruits := minf(army_money / soldier_cost(k), room)
		troops[k] += recruits
		# money the army could not use stays in the treasury
		treasury[k] += day_inc - recruits * soldier_cost(k)
		treasury[k] -= troops[k] * upkeep(k)
		if troops[k] > cap * 1.02:
			# more soldiers than the country can keep: some go home, and fast
			# when the homeland itself is lost
			troops[k] -= (troops[k] - cap) * (0.04 if own[k] == k else 0.2)
		if treasury[k] < 0.0:
			# cannot pay the army: some soldiers go home
			troops[k] *= 0.995
			treasury[k] = 0.0
			if k == player and not broke:
				broke = true
				player_broke.emit(true)
				news.emit("Kasa boş: askerler evine dönüyor", Color("#FF6B5E"), "Orduya daha az pay ver ya da ordu küçülsün")
		elif k == player and broke and treasury[k] > troops[k] * upkeep(k) * 3.0:
			broke = false
			player_broke.emit(false)
	for k in mercs.keys():
		if day > int(mercs[k][1]):
			_end_mercs(k)
	if auto_calm and day % 3 == 0:
		_auto_calm()
	if day % 30 == 0 and player >= 0:
		share_hist.append(world_share(player))
	_tick_fronts()
	_tick_revolts()
	_tick_wars()
	_tick_ai()
	if day % 5 == 0:
		_check_goals()
	if day >= _next_event:
		_world_event()
	if day % 365 == 0 and player >= 0 and alive[player]:
		var s := year_stats.duplicate()
		s.lands = territory_count(player)
		s.share = world_share(player)
		s.troops = troops[player]
		s.treasury = treasury[player]
		year_over.emit(day / 365, s)
		_new_year_stats()
	day_passed.emit(day)


func _tick_fronts() -> void:
	for f in fronts.duplicate():
		var t: int = f.target
		var a: int = f.attacker
		var d := own[t]
		if d != f.defender:
			_end_front(f, false, true)
			continue
		at_war[key(a, d)] = day
		var own_att: float = f.troops * quality(a) * _player_push(a)
		var att: float = own_att + minf(help_strength(f), own_att * HELP_MAX)
		var defs := defenders(t)
		var def := defence_strength(t) * (float(diff().pdef) if a == player else 1.0)
		var r := att / maxf(att + def, 1.0)
		f.progress += _speed(r, t)
		var la: float = f.troops * 0.012 * 2.0 * (def / maxf(att + def, 1.0))
		var ld: float = defs * 0.012 * 2.0 * (att / maxf(att + def, 1.0))
		la = minf(la, f.troops)
		ld = minf(ld, troops[d])
		var g := float(garrison.get(t, 0.0))
		if g > 0.0:
			garrison[t] = maxf(g - ld * g / maxf(defs, 1.0), 0.0)
		f.troops -= la
		troops[a] = maxf(troops[a] - la, 0.0)
		if float(f.get("help", 0.0)) > 0.0:
			# helpers fall too, and their own countries lose them
			var hl := minf(float(f.help) * 0.024 * (def / maxf(att + def, 1.0)), float(f.help))
			f.help = float(f.help) - hl
			var start := maxf(float(f.help_start), 1.0)
			for c in f.help_from:
				var k := int(c)
				troops[k] = maxf(troops[k] - hl * float(f.help_from[c]) / start, 0.0)
		troops[d] = maxf(troops[d] - ld, 0.0)
		f.lost_att += la
		f.lost_def += ld
		if f.progress >= 1.0:
			_capture(f)
		elif f.progress <= -0.15 or f.troops < f.start_troops * 0.15:
			_end_front(f, false, false)


func _capture(f: Dictionary) -> void:
	var t: int = f.target
	var loser := own[t]
	var to: int = f.attacker
	own[t] = to
	unrest[t] = 1.0
	garrison.erase(t)
	# part of the loser's treasury is taken with the land
	var loot := treasury[loser] * clampf(gdp[t] / maxf(_total_gdp(loser) + gdp[t], 1.0), 0.0, 1.0) * 0.5
	treasury[loser] -= loot
	treasury[to] += loot
	_end_front(f, true, false)
	captured.emit(t, loser, to)
	if to == player:
		year_stats.took += 1
	elif loser == player:
		year_stats.lost += 1
	var sub := "Gelir +%s / gün" % Fmt.money(gdp[t] * TAX / 365.0 * 0.5, player if player >= 0 else to)
	news.emit("%s, %s aldı" % [Data.name_of(to), Fmt.acc(Data.name_of(t))], PLAYER_COLOR if to == player else color[to], sub)
	_check_gone(loser)
	_check_win()


func _check_gone(loser: int) -> void:
	if not alive[loser] or territory_count(loser) > 0:
		return
	alive[loser] = 0
	for f2 in fronts.duplicate():
		if f2.attacker == loser:
			_end_front(f2, false, true)
	for k in at_war.keys():
		var p: PackedStringArray = k.split(":")
		if int(p[0]) == loser or int(p[1]) == loser:
			at_war.erase(k)
	for a in allies[loser].keys():
		allies[a].erase(loser)
	allies[loser] = {}
	hostile.erase(loser)
	troops[loser] = 0.0
	nation_gone.emit(loser)
	news.emit("%s haritadan silindi" % Data.name_of(loser), Color("#93A0B5"), "Toprağı kalmadı")
	if loser == player and defeat_enabled:
		game_over.emit(false)


func _total_gdp(n: int) -> float:
	var s := 0.0
	for t in own.size():
		if own[t] == n:
			s += gdp[t]
	return s


func _end_front(f: Dictionary, won: bool, quiet: bool) -> void:
	fronts.erase(f)
	var t: int = f.target
	if garrison.has(t) and front_on(t).is_empty():
		garrison.erase(t)
	if not won and not quiet:
		news.emit("%s saldırısı durdu" % Data.name_of(f.attacker), Color("#93A0B5"), "%s cephesinde geri çekildi" % Data.name_of(f.target))
	front_ended.emit(f, won)


func _check_win() -> void:
	if player < 0 or not alive[player] or won_once:
		return
	var others := 0
	for k in alive.size():
		if alive[k] and k != player and not is_ally(player, k):
			others += 1
	if others == 0 or world_share(player) >= WIN_SHARE:
		won_once = true
		game_over.emit(true)


## Restless conquered land can rise up and become free again.
func _tick_revolts() -> void:
	var factor: float = diff().revolt
	for t in own.size():
		var o := own[t]
		if o == t or unrest[t] < 0.35:
			continue
		var p := 0.0035 * (unrest[t] - 0.35) / 0.65
		if at_war_any(o):
			p *= 1.6
		if o == player:
			p *= factor
		if rng.randf() >= p:
			continue
		_free(t)


func _free(t: int) -> void:
	var from := own[t]
	var reborn := not alive[t]
	own[t] = t
	unrest[t] = 0.3
	garrison.erase(t)
	if reborn:
		alive[t] = 1
		troops[t] = maxf(float(Data.countries[t].population) * 0.003, 1500.0)
		treasury[t] = gdp[t] * TAX / 365.0 * 20.0
		eco[t] = 0.6
		allies[t] = {}
		levels[t] = {"ordu": 0, "ekonomi": 0, "kale": 0}
		for f in fronts.duplicate():
			if f.attacker == t:
				_end_front(f, false, true)
	if not is_at_war(from, t):
		truce[key(from, t)] = day + 120
	revolted.emit(t, from, t)
	if from == player:
		year_stats.revolts += 1
	var col := Color("#FF8A5B")
	if reborn:
		news.emit("%s bağımsızlığını ilan etti" % Data.name_of(t), col, "%s yönetimine karşı ayaklandı" % Fmt.gen(Data.name_of(from)))
	else:
		news.emit("%s halkı ayaklandı" % Data.name_of(t), col, "Bölge yeniden %s oldu" % Data.name_of(t))
	_check_gone(from)


## Wars where nobody fights any more end on their own.
func _tick_wars() -> void:
	if day % 10 != 0:
		return
	for k in at_war.keys():
		var last: int = at_war[k]
		if day - last < 90:
			continue
		var p: PackedStringArray = k.split(":")
		var a := int(p[0])
		var b := int(p[1])
		if a == player or b == player:
			var other := b if a == player else a
			var quiet_terms := peace_terms(other, player)
			if quiet_terms.land.is_empty() and int(quiet_terms.payer) < 0:
				# nothing to settle: a forgotten war just ends, without a question
				make_peace(other, player)
			elif day - int(_offer_cooldown.get(other, -999)) > 60 and day - _last_player_offer > PEACE_ASK_GAP:
				_offer_cooldown[other] = day
				_last_player_offer = day
				peace_offer.emit(other, quiet_terms)
			continue
		make_peace(a, b)


# ---------------------------------------------------------------- AI

func _tick_ai() -> void:
	var n := alive.size()
	for k in n:
		if not alive[k] or k == player:
			continue
		# each nation thinks about every 12 days, spread over days
		if (k + day) % 12 != 0:
			continue
		_ai_think(k)
	if day % 30 == 0:
		_coalition()


func _ai_think(k: int) -> void:
	var war := at_war_any(k)
	eco[k] = 0.45 if war else 0.6
	_ai_spend(k, war)
	# peace when a war goes badly, or a demand on the player while winning
	for e in wars_of(k):
		var s := war_score(k, e)
		if e == player:
			# one nation asks at most every 60 days, and nobody asks more often than PEACE_ASK_GAP
			if day - int(_offer_cooldown.get(k, -999)) <= 60 or day - _last_player_offer <= PEACE_ASK_GAP:
				continue
			var terms := peace_terms(k, player)
			var wins := false
			for t in terms.land:
				if terms.land[t] == k:
					wins = true
			if (s <= -0.45 and rng.randf() < 0.35) or (wins and s >= 0.3 and rng.randf() < 0.3):
				_offer_cooldown[k] = day
				_last_player_offer = day
				peace_offer.emit(k, terms)
		elif s <= -0.45 and rng.randf() < 0.35:
			offer_peace(k, e)
	_ai_ally(k)
	# start a new front?
	var busy := 0
	for f in fronts:
		if f.attacker == k:
			busy += 1
	if busy >= 2:
		return
	var d: Dictionary = diff()
	var grace := day < int(d.grace)
	var near_player := not grace and borders(k, player) and not is_ally(k, player)
	# big economies expand, small ones mostly defend themselves
	var size := clampf((log(maxf(_total_gdp(k), 1.0)) / log(10.0) - 10.5) / 2.0, 0.0, 1.0)
	var roll := 0.006 + 0.05 * size
	if near_player:
		roll += float(d.roll) * (2.0 if hostile.has(k) else 1.0)
	if rng.randf() > roll:
		return
	var ai_fronts := 0
	for f in fronts:
		if f.attacker != player:
			ai_fronts += 1
	if ai_fronts >= 9:
		return
	var avail := free_troops(k) * ATTACK_SHARE * quality(k)
	var best := -1
	var best_score := 0.0
	var seen := {}
	for t in own.size():
		if own[t] != k:
			continue
		for x in Data.neighbors[t]:
			if seen.has(x):
				continue
			seen[x] = true
			var o := own[x]
			if o == k or is_ally(k, o) or in_truce(k, o):
				continue
			if o == player and (grace or not player_open_to(k)):
				continue
			if not front_on(x).is_empty():
				continue
			var need := AI_RATIO
			if o == player:
				need = float(d.ratio) * (0.8 if hostile.has(k) else 1.0)
			var ratio := avail / maxf(defence_strength(x), 1.0)
			if ratio < need:
				continue
			var score := ratio * sqrt(gdp[x]) * (1.3 if Data.is_land_neighbor(t, x) else 0.8)
			if o == player:
				score *= float(d.weight) * (1.5 if hostile.has(k) else 1.0)
			if score > best_score:
				best_score = score
				best = x
	if best >= 0:
		attack(k, best)


## The AI spends money it does not need: calm land, then improve the country.
func _ai_spend(k: int, war: bool) -> void:
	for t in own.size():
		if own[t] == k and t != k and unrest[t] > 0.6 and treasury[k] > calm_cost(t) * 3.0:
			calm(k, t)
	var kind := "ordu" if war else ("kale" if hostile.has(k) or rng.randf() < 0.25 else "ekonomi")
	if level(k, kind) < MAX_LEVEL and treasury[k] > upgrade_cost(k, kind) * 1.4:
		buy_upgrade(k, kind)
	elif treasury[k] > upgrade_cost(k, "ordu") * 2.5:
		buy_upgrade(k, "ordu")
	if war and merc_extra(k) <= 0.0 and treasury[k] > merc_cost(k) * 4.0 and rng.randf() < 0.25:
		hire_mercs(k)


func _ai_ally(k: int) -> void:
	if ally_count(k) >= 2 or rng.randf() > 0.04:
		return
	# look for a partner against a common enemy or a strong neighbour
	var threat := -1
	var threat_power := troops[k] * quality(k) * 1.8
	for e in wars_of(k):
		if troops[e] * quality(e) > threat_power:
			threat = e
			threat_power = troops[e] * quality(e)
	if threat < 0:
		_offer_player_alliance(k)
		return
	for j in alive.size():
		if j == k or j == threat or not alive[j] or is_ally(k, j) or is_at_war(k, j):
			continue
		if not borders(j, threat):
			continue
		if j == player:
			if day - int(_ally_offer_day.get(k, -999)) > 120 and ally_count(player) < MAX_ALLIES and not hostile.has(k):
				_ally_offer_day[k] = day
				alliance_offer.emit(k)
			return
		if ally_count(j) < 2 and not is_ally(j, threat) and rng.randf() < 0.5:
			form_alliance(k, j)
			return


## A nation fighting the same enemy as the player asks them to join up.
func _offer_player_alliance(k: int) -> void:
	if player < 0 or not alive[player] or hostile.has(k) or is_ally(k, player) or is_at_war(k, player):
		return
	if ally_count(player) >= MAX_ALLIES or day - int(_ally_offer_day.get(k, -999)) <= 120:
		return
	for e in wars_of(k):
		if is_at_war(e, player):
			_ally_offer_day[k] = day
			alliance_offer.emit(k)
			return


## When the player grows big, strong neighbours join against them.
func _coalition() -> void:
	var need: int = diff().coalition
	if need <= 0 or player < 0 or not alive[player] or day < int(diff().grace):
		return
	if territory_count(player) < need:
		return
	var cands: Array = []
	for j in alive.size():
		if j == player or not alive[j] or is_ally(j, player) or hostile.has(j):
			continue
		if borders(j, player):
			cands.append(j)
	if cands.is_empty():
		return
	cands.sort_custom(func(a, b): return troops[a] * quality(a) > troops[b] * quality(b))
	var a: int = cands[0]
	hostile[a] = true
	if cands.size() > 1 and not is_ally(a, cands[1]) and ally_count(a) < MAX_ALLIES and ally_count(cands[1]) < MAX_ALLIES:
		var b: int = cands[1]
		hostile[b] = true
		form_alliance(a, b)
		news.emit("%s ile %s sana karşı birleşti" % [Data.name_of(a), Data.name_of(b)], Color("#FF6B5E"), "Büyüdükçe komşuların seni tehdit olarak görüyor")
	else:
		news.emit("%s seni tehdit olarak görüyor" % Data.name_of(a), Color("#FF6B5E"), "Büyüdükçe komşuların sana karşı hazırlanıyor")


# ---------------------------------------------------------------- goals, years, events, demands

func _new_year_stats() -> void:
	year_stats = {"took": 0, "lost": 0, "revolts": 0, "wars": 0, "peace": 0,
		"share0": world_share(player) if player >= 0 and own.size() > 0 else 0.0,
		"lands0": territory_count(player) if player >= 0 and own.size() > 0 else 0}


func goal_reward(_id: String) -> float:
	return income(player) * 20.0


func goal_progress(g: Array) -> float:
	match g[2]:
		"lands":
			return float(territory_count(player))
		"share":
			return world_share(player)
		"allies":
			return float(ally_count(player))
		"level":
			var best := 0
			for k in UPGRADES:
				best = maxi(best, level(player, k))
			return float(best)
	return 0.0


## The next goals that are not reached yet.
func open_goals(count := 3) -> Array:
	var out: Array = []
	for g in GOALS:
		if not goals_done.has(g[0]):
			out.append(g)
			if out.size() >= count:
				break
	return out


func _check_goals() -> void:
	if player < 0 or not alive[player]:
		return
	for g in GOALS:
		if goals_done.has(g[0]):
			continue
		if goal_progress(g) >= float(g[3]):
			goals_done[g[0]] = day
			var r := goal_reward(g[0])
			treasury[player] += r
			goal_done.emit(g[0], g[1], r)


## Something happens in the world every few weeks; now and then it is the player's to decide.
func _world_event() -> void:
	_next_event = day + rng.randi_range(25, 45)
	if player >= 0 and alive[player] and rng.randf() < 0.4:
		_player_event()
		return
	var k := -1
	for i in 20:
		var c := rng.randi_range(0, own.size() - 1)
		if alive[c] and c != player:
			k = c
			break
	if k < 0:
		return
	var kind := rng.randi_range(0, 4)
	var col := Color("#C9B98A")
	match kind:
		0:
			for t in territories_of(k):
				gdp[t] *= 0.96
			news.emit("%s kuraklıkla boğuşuyor" % Data.name_of(k), col, "Ekonomisi %4 küçüldü")
		1:
			for t in territories_of(k):
				gdp[t] *= 1.05
			news.emit("%s ekonomisi hızla büyüyor" % Data.name_of(k), col, "Ekonomisi %5 büyüdü")
		2:
			troops[k] *= 0.88
			news.emit("%s ordusunda darbe girişimi" % Data.name_of(k), col, "Ordusu %12 küçüldü")
		3:
			troops[k] *= 0.95
			for t in territories_of(k):
				gdp[t] *= 0.98
			news.emit("%s salgınla uğraşıyor" % Data.name_of(k), col, "Ordu ve ekonomi zayıfladı")
		_:
			for t in territories_of(k):
				gdp[t] *= 1.07
			news.emit("%s topraklarında zengin maden bulundu" % Data.name_of(k), col, "Ekonomisi %7 büyüdü")


const PLAYER_EVENTS := [
	{"id": "maden", "title": "Yeni bir maden bulundu",
		"body": "Mühendisler zengin bir maden yatağı buldu. Hemen satarsan kasaya para girer, işletirsen ekonomin kalıcı olarak büyür.",
		"a": "Hemen sat", "b": "İşlet"},
	{"id": "grev", "title": "İşçiler greve çıktı",
		"body": "Fabrikalarda grev var. Maaşları artırırsan kasadan para çıkar, artırmazsan ekonomi küçülür ve aldığın yerler huzursuzlanır.",
		"a": "Maaşları artır", "b": "Görmezden gel"},
	{"id": "gonullu", "title": "Gönüllüler orduya yazılmak istiyor",
		"body": "Binlerce genç orduya katılmak istiyor. Kabul edersen ordun hemen büyür, etmezsen ekonomide çalışırlar.",
		"a": "Orduya al", "b": "Ekonomide çalışsınlar"},
	{"id": "kriz", "title": "Bankalarda kriz var",
		"body": "Bankalar zor durumda. Kurtarırsan kasadan büyük para çıkar, kurtarmazsan ekonomin bir süre küçülür.",
		"a": "Bankaları kurtar", "b": "Kendi başlarına kalsınlar"},
	{"id": "deprem", "title": "Büyük bir deprem oldu",
		"body": "Bir şehrin ağır hasar gördü. Hemen yeniden kurarsan kasadan para çıkar; beklersen ekonomin küçülür.",
		"a": "Yeniden kur", "b": "Bekle"},
	{"id": "turnuva", "title": "Büyük bir turnuva için teklif geldi",
		"body": "Ülken büyük bir spor turnuvasına ev sahipliği yapabilir. Pahalıdır ama aldığın yerlerin halkı da kutlar.",
		"a": "Ev sahibi ol", "b": "Teşekkürler, hayır"},
	{"id": "ticaret", "title": "Ticaret anlaşması teklifi",
		"body": "Bir komşun ticaret anlaşması öneriyor. İmzalarsan ekonomin büyür ama bir yıl ona saldıramazsın.",
		"a": "İmzala", "b": "Reddet"},
]
var _recent_events: Array = []
var _event_partner := -1


func _player_event() -> void:
	# a neighbour at peace that could sign a trade deal
	_event_partner = -1
	var partners: Array = []
	for k in alive.size():
		if k != player and alive[k] and borders(player, k) and not is_at_war(player, k) and not hostile.has(k):
			partners.append(k)
	if not partners.is_empty():
		_event_partner = partners[rng.randi_range(0, partners.size() - 1)]
	# no event twice in a short row
	var pool: Array = []
	for e in PLAYER_EVENTS:
		if _recent_events.has(e.id) or (e.id == "ticaret" and _event_partner < 0):
			continue
		pool.append(e)
	var ev: Dictionary = pool[rng.randi_range(0, pool.size() - 1)].duplicate()
	_recent_events.append(ev.id)
	if _recent_events.size() > 3:
		_recent_events.pop_front()
	var inc := income(player)
	match ev.id:
		"maden":
			ev.a_text = "Kasaya %s girer." % Fmt.money(inc * 40.0, player)
			ev.b_text = "Ekonomin %6 büyür."
		"grev":
			ev.a_text = "Kasadan %s çıkar." % Fmt.money(inc * 15.0, player)
			ev.b_text = "Ekonomin %3 küçülür, aldığın yerler huzursuzlanır."
		"gonullu":
			ev.a_text = "Orduna %s asker katılır, 120 gün asker sınırının üstünde kalabilirler." % Fmt.troops(manpower_cap(player) * 0.08)
			ev.b_text = "Ekonomin %3 büyür."
		"kriz":
			ev.a_text = "Kasadan %s çıkar." % Fmt.money(minf(treasury[player] * 0.25, inc * 30.0), player)
			ev.b_text = "Ekonomin %6 küçülür."
		"deprem":
			ev.a_text = "Kasadan %s çıkar." % Fmt.money(inc * 20.0, player)
			ev.b_text = "Ekonomin %5 küçülür."
		"turnuva":
			ev.a_text = "Kasadan %s çıkar, aldığın yerlerde huzursuzluk azalır." % Fmt.money(inc * 25.0, player)
			ev.b_text = "Hiçbir şey değişmez."
		"ticaret":
			ev.title = "%s ticaret anlaşması öneriyor" % Data.name_of(_event_partner)
			ev.a_text = "Ekonomin %%4 büyür, bir yıl %s ülkesine saldıramazsın." % Data.name_of(_event_partner)
			ev.b_text = "Hiçbir şey değişmez."
	player_event.emit(ev)


## Applies the player's choice for an event: true = first option.
func answer_event(id: String, first: bool) -> void:
	var p := player
	var inc := income(p)
	match id:
		"maden":
			if first:
				treasury[p] += inc * 40.0
			else:
				_scale_home(p, 1.06)
		"grev":
			if first:
				treasury[p] = maxf(treasury[p] - inc * 15.0, 0.0)
			else:
				_scale_home(p, 0.97)
				for t in territories_of(p):
					if t != p:
						unrest[t] = minf(unrest[t] + 0.25, 1.0)
		"gonullu":
			if first:
				# they serve over the army limit for a while, like mercenaries
				var amt := manpower_cap(p) * 0.08
				troops[p] += amt
				if merc_extra(p) > 0.0:
					mercs[p][0] = float(mercs[p][0]) + amt
					mercs[p][1] = maxi(int(mercs[p][1]), day + 120)
				else:
					mercs[p] = [amt, day + 120]
			else:
				_scale_home(p, 1.03)
		"kriz":
			if first:
				treasury[p] = maxf(treasury[p] - minf(treasury[p] * 0.25, inc * 30.0), 0.0)
			else:
				_scale_home(p, 0.94)
		"deprem":
			if first:
				treasury[p] = maxf(treasury[p] - inc * 20.0, 0.0)
			else:
				_scale_home(p, 0.95)
		"turnuva":
			if first:
				treasury[p] = maxf(treasury[p] - inc * 25.0, 0.0)
				for t in territories_of(p):
					if t != p:
						unrest[t] = maxf(unrest[t] - 0.3, 0.0)
		"ticaret":
			if first and _event_partner >= 0 and alive[_event_partner]:
				_scale_home(p, 1.04)
				truce[key(p, _event_partner)] = day + 365


func _scale_home(n: int, f: float) -> void:
	for t in territories_of(n):
		gdp[t] *= f


## Asking a much weaker neighbour to hand over land without a war.
func ultimatum_chance(n: int, t: int) -> float:
	var d := own[t]
	if d == n or is_ally(n, d) or in_truce(n, d) or is_at_war(n, d) or source_for(n, t) < 0:
		return 0.0
	var ratio := free_troops(n) * quality(n) / maxf(defence_strength(t), 1.0)
	var c := clampf((ratio - 3.0) / 6.0, 0.0, 0.75)
	if t == d:
		c *= 0.5      # giving up the homeland is much harder
	if hostile.has(d):
		c *= 0.5
	return c


func can_ultimatum(n: int, t: int) -> String:
	var d := own[t]
	if d == n:
		return "Burası zaten senin."
	if is_at_war(n, d):
		return "Savaştasınız."
	if is_ally(n, d):
		return "Müttefikinden toprak isteyemezsin."
	if in_truce(n, d):
		return "Ateşkes var."
	if source_for(n, t) < 0:
		return "Sınırın yok."
	var last: int = _ultimatum_day.get(d, -999)
	if day - last < 90:
		return "%d gün sonra yine isteyebilirsin." % (90 - (day - last))
	return ""


## Returns true when the land is handed over. A refusal angers them: no truce, a cooldown.
func ultimatum(n: int, t: int) -> bool:
	if can_ultimatum(n, t) != "":
		return false
	var d := own[t]
	_ultimatum_day[d] = day
	if rng.randf() < ultimatum_chance(n, t):
		own[t] = n
		unrest[t] = 0.6
		garrison.erase(t)
		captured.emit(t, d, n)
		news.emit("%s, %s %s bıraktı" % [Data.name_of(d), Fmt.dat(Data.name_of(n)), Fmt.acc(Data.name_of(t))], PLAYER_COLOR if n == player else color[n], "Savaşmadan teslim etti")
		if n == player:
			year_stats.took += 1
		_check_gone(d)
		_check_win()
		return true
	news.emit("%s, %s isteğini reddetti" % [Data.name_of(d), Fmt.gen(Data.name_of(n))], Color("#93A0B5"), "%s vermedi" % Fmt.acc(Data.name_of(t)))
	return false


# ---------------------------------------------------------------- save / load

func save_dict() -> Dictionary:
	var fs: Array = []
	for f in fronts:
		var g: Dictionary = f.duplicate()
		g.origin = [f.origin.x, f.origin.y]
		g.dir = [f.dir.x, f.dir.y]
		fs.append(g)
	var al: Array = []
	for a in allies:
		al.append(a.keys())
	var gs := {}
	for t in garrison:
		gs[str(t)] = garrison[t]
	return {
		"v": 2, "player": player, "day": day, "difficulty": difficulty, "won": won_once,
		"owner": Array(own), "unrest": Array(unrest), "gdp": Array(gdp),
		"alive": Array(alive), "treasury": Array(treasury), "troops": Array(troops), "eco": Array(eco),
		"floor": Array(floor_troops), "levels": levels,
		"allies": al, "truce": truce, "at_war": at_war, "fronts": fs,
		"garrison": gs, "hostile": hostile.keys(),
		"goals": goals_done, "year": year_stats, "next_event": _next_event,
		"mercs": mercs, "auto_calm": auto_calm, "share_hist": Array(share_hist),
	}


func load_dict(s: Dictionary) -> bool:
	var v := int(s.get("v", 0))
	if (v != 1 and v != 2) or int(s.owner.size()) != Data.count():
		return false
	new_game(int(s.player), 0, int(s.get("difficulty", 1)))
	day = int(s.day)
	won_once = bool(s.get("won", false))
	own = PackedInt32Array(s.owner)
	unrest = PackedFloat32Array(s.unrest)
	gdp = PackedFloat64Array(s.gdp)
	alive = PackedByteArray(s.alive)
	treasury = PackedFloat64Array(s.treasury)
	troops = PackedFloat64Array(s.troops)
	eco = PackedFloat32Array(s.eco)
	if s.has("floor"):
		floor_troops = PackedFloat64Array(s.floor)
	auto_calm = bool(s.get("auto_calm", false))
	share_hist = PackedFloat32Array(s.get("share_hist", []))
	mercs = {}
	var ms: Dictionary = s.get("mercs", {})
	for k in ms:
		mercs[int(k)] = [float(ms[k][0]), int(ms[k][1])]
	if s.has("levels"):
		for i in levels.size():
			var l: Dictionary = s.levels[i]
			for kind in UPGRADES:
				levels[i][kind] = int(l.get(kind, 0))
	for i in allies.size():
		allies[i] = {}
		for a in s.allies[i]:
			allies[i][int(a)] = true
	truce = {}
	for k in s.truce:
		truce[k] = int(s.truce[k])
	at_war = {}
	if typeof(s.at_war) == TYPE_DICTIONARY:
		for k in s.at_war:
			at_war[k] = int(s.at_war[k])
	else:
		for k in s.at_war:
			at_war[k] = day
	fronts = []
	for g in s.fronts:
		var f: Dictionary = g.duplicate()
		for key_name in ["attacker", "defender", "target", "source", "day"]:
			f[key_name] = int(f[key_name])
		f.origin = Vector2(g.origin[0], g.origin[1])
		f.dir = Vector2(g.dir[0], g.dir[1])
		fronts.append(f)
	garrison = {}
	for k in s.get("garrison", {}):
		garrison[int(k)] = float(s.garrison[k])
	hostile = {}
	for h in s.get("hostile", []):
		hostile[int(h)] = true
	goals_done = {}
	var gd: Dictionary = s.get("goals", {})
	for k in gd:
		goals_done[k] = int(gd[k])
	var ys: Dictionary = s.get("year", {})
	for k in ys:
		year_stats[k] = ys[k]
	_next_event = int(s.get("next_event", day + 30))
	return true
