extends Node
## The simulation: who owns which territory, money, armies, fronts and AI.
## Money is kept in US dollars and shown in the player's own currency.

signal day_passed(day: int)
signal news(text: String, color: Color, sub: String)
signal captured(t: int, from_nation: int, to_nation: int)
signal front_started(f: Dictionary)
signal front_ended(f: Dictionary, won: bool)
signal nation_gone(n: int)
signal peace_offer(n: int)
signal player_attacked(f: Dictionary)
signal game_over(won: bool)

const TAX := 0.05                 # share of GDP the state can use for this game
const DAY_SECONDS := [0.0, 0.8, 0.4, 0.2]   # paused, 1x, 2x, 4x
const ATTACK_SHARE := 0.6         # share of free troops sent to a new front
const TRUCE_DAYS := 180
const UNREST_DAYS := 150.0

const PALETTE := [
	Color("#D9534F"), Color("#4C8DF6"), Color("#E8833A"), Color("#35B87A"), Color("#9A6BF0"),
	Color("#24B8BE"), Color("#E0659F"), Color("#9CCB4E"), Color("#C9A227"), Color("#5E7CE2"),
	Color("#D96C3B"), Color("#3FA7D6"), Color("#B5578C"), Color("#6CC3A0"),
]
const PLAYER_COLOR := Color("#F4B942")
const NEUTRALS := [Color("#2F3B4D"), Color("#354357"), Color("#2C3849"), Color("#394659"), Color("#323F52")]

var rng := RandomNumberGenerator.new()
var started := false
var player := -1
var day := 0
var speed := 1                    # index into DAY_SECONDS
var _acc := 0.0
var defeat_enabled := true

# per territory (index = country index)
var own: PackedInt32Array
var unrest: PackedFloat32Array
var gdp: PackedFloat64Array

# per nation (index = home country index)
var alive: PackedByteArray
var treasury: PackedFloat64Array
var troops: PackedFloat64Array
var eco: PackedFloat32Array
var color: Array = []
var allies: Array = []            # Array of Dictionary(set) of nation indices
var truce: Dictionary = {}        # "a:b" -> day the truce ends
var at_war: Dictionary = {}       # "a:b" -> true
var fronts: Array = []            # Array of Dictionary
var _last_ally_try: Dictionary = {}
var _offer_cooldown: Dictionary = {}


func _ready() -> void:
	Data.load_all()


func new_game(player_index: int, seed_value := 0) -> void:
	var n := Data.count()
	rng.seed = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system())
	own = PackedInt32Array(); own.resize(n)
	unrest = PackedFloat32Array(); unrest.resize(n)
	gdp = PackedFloat64Array(); gdp.resize(n)
	alive = PackedByteArray(); alive.resize(n)
	treasury = PackedFloat64Array(); treasury.resize(n)
	troops = PackedFloat64Array(); troops.resize(n)
	eco = PackedFloat32Array(); eco.resize(n)
	color.clear(); allies.clear(); truce.clear(); at_war.clear(); fronts.clear()
	_last_ally_try.clear(); _offer_cooldown.clear()
	for i in n:
		var c: Dictionary = Data.countries[i]
		own[i] = i
		unrest[i] = 0.0
		gdp[i] = maxf(float(c.gdp), 2e8)
		alive[i] = 1
		treasury[i] = gdp[i] * TAX / 365.0 * 30.0
		troops[i] = maxf(float(c.troops), 1500.0)
		eco[i] = 0.6
		color.append(PALETTE[absi(hash(c.id)) % PALETTE.size()])
		allies.append({})
	player = player_index
	color[player] = PLAYER_COLOR
	day = 0
	speed = 1
	_acc = 0.0
	started = true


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


func income(n: int) -> float:
	var s := 0.0
	for t in own.size():
		if own[t] == n:
			s += gdp[t] * TAX / 365.0 * (1.0 - 0.5 * unrest[t])
	return s


func gdppc(n: int) -> float:
	return maxf(float(Data.countries[n].gdppc), 400.0)


func soldier_cost(n: int) -> float:
	return 6000.0 + 0.35 * gdppc(n)


func upkeep(n: int) -> float:
	return soldier_cost(n) / 400.0


func quality(n: int) -> float:
	return clampf(0.4 + log(gdppc(n)) / log(10.0) * 0.13, 0.7, 1.05)


func committed(n: int) -> float:
	var s := 0.0
	for f in fronts:
		if f.attacker == n:
			s += f.troops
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
	if not front_on(t).is_empty():
		var f := front_on(t)
		if f.attacker == n:
			return "Burada zaten savaşıyorsun."
	if source_for(n, t) == -1:
		return "Sınırın ya da yakın kıyın yok."
	if free_troops(n) < 2000.0:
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
	return maxf(troops[d] - committed(d), troops[d] * 0.2) * share


func area_factor(t: int) -> float:
	return clampf(float(Data.countries[t].area) / 150000.0, 0.25, 8.0)


func defence_strength(t: int) -> float:
	var d := own[t]
	var home_bonus := 1.2 if t == d else 1.0
	return defenders(t) * quality(d) * 1.25 * home_bonus


## Estimate of an attack on t by n with `amount` troops: {chance, days, loss}.
func estimate(n: int, t: int, amount: float) -> Dictionary:
	var att := amount * quality(n)
	var def := defence_strength(t)
	var r := att / maxf(att + def, 1.0)
	var spd := _speed(r, t)
	var days := 999.0 if spd <= 0.0 else 1.0 / spd
	var chance := clampf((r - 0.45) / 0.3, 0.02, 0.97)
	var loss := amount * 0.024 * (def / maxf(att + def, 1.0)) * minf(days, 200.0)
	return {"chance": chance, "days": days, "loss": minf(loss, amount)}


func _speed(r: float, t: int) -> float:
	return 0.12 * (r - 0.45) / sqrt(area_factor(t))


# ---------------------------------------------------------------- actions

func set_speed(s: int) -> void:
	speed = clampi(s, 0, 3)


func recruit(n: int) -> float:
	var spend := treasury[n] * 0.25
	if spend <= 0.0:
		return 0.0
	treasury[n] -= spend
	var got := spend / soldier_cost(n)
	troops[n] += got
	return got


func attack(n: int, t: int, share := ATTACK_SHARE) -> Dictionary:
	if can_attack(n, t) != "":
		return {}
	var d := own[t]
	var s := source_for(n, t)
	var amount := free_troops(n) * share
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
	if not is_at_war(n, d):
		at_war[key(n, d)] = true
		news.emit("%s, %s savaş açtı" % [Data.name_of(n), Fmt.dat(Data.name_of(d))], color[n] if n != player else PLAYER_COLOR, "%s cephesi" % Data.name_of(t))
	front_started.emit(f)
	if d == player:
		player_attacked.emit(f)
	return f


func _label(t: int) -> Vector2:
	var l: Array = Data.countries[t].label
	return Vector2(l[0], l[1])


func cut_of(f: Dictionary) -> float:
	return lerpf(f.dmin, f.dmax, clampf(f.progress, 0.0, 1.0))


func offer_peace(n: int, other: int) -> bool:
	if not is_at_war(n, other):
		return false
	var mine := 0.0
	var theirs := 0.0
	for f in fronts:
		if f.attacker == n and f.defender == other:
			mine += f.progress
		elif f.attacker == other and f.defender == n:
			theirs += f.progress
	var power := free_troops(n) * quality(n) / maxf(free_troops(other) * quality(other), 1.0)
	var willing := mine >= theirs + 0.2 or power > 1.4 or (theirs < 0.1 and rng.randf() < 0.5)
	if other == player:
		willing = true
	if willing:
		make_peace(n, other)
	return willing


func make_peace(a: int, b: int) -> void:
	at_war.erase(key(a, b))
	truce[key(a, b)] = day + TRUCE_DAYS
	for f in fronts.duplicate():
		if (f.attacker == a and f.defender == b) or (f.attacker == b and f.defender == a):
			_end_front(f, false, true)
	news.emit("%s ile %s barış yaptı" % [Data.name_of(a), Data.name_of(b)], Color("#5BD08A"), "%d gün ateşkes" % TRUCE_DAYS)


func propose_alliance(n: int, other: int) -> bool:
	if is_at_war(n, other) or not alive[other]:
		return false
	var last: int = _last_ally_try.get(key(n, other), -999)
	if day - last < 30:
		return false
	_last_ally_try[key(n, other)] = day
	var ratio := troops[n] / maxf(troops[other], 1.0)
	var common_enemy := false
	for e in wars_of(n):
		if is_at_war(other, e):
			common_enemy = true
	var p := 0.25 + (0.35 if common_enemy else 0.0) + clampf(ratio - 0.5, 0.0, 1.0) * 0.3
	if rng.randf() < p:
		allies[n][other] = true
		allies[other][n] = true
		news.emit("%s ile %s müttefik oldu" % [Data.name_of(n), Data.name_of(other)], Color("#5BD08A"), "Birbirlerine saldırmazlar")
		return true
	return false


func break_alliance(n: int, other: int) -> void:
	allies[n].erase(other)
	allies[other].erase(n)


# ---------------------------------------------------------------- daily tick

func tick() -> void:
	day += 1
	var n := own.size()
	var inc := PackedFloat64Array(); inc.resize(n)
	for t in n:
		inc[own[t]] += gdp[t] * TAX / 365.0 * (1.0 - 0.5 * unrest[t])
		if unrest[t] > 0.0:
			unrest[t] = maxf(unrest[t] - 1.0 / UNREST_DAYS, 0.0)
		gdp[t] *= 1.0 + (eco[own[t]] - 0.2) * 0.00025
	for k in n:
		if not alive[k]:
			continue
		var e := eco[k]
		treasury[k] += inc[k] * e
		troops[k] += inc[k] * (1.0 - e) / soldier_cost(k)
		treasury[k] -= troops[k] * upkeep(k)
		if treasury[k] < 0.0:
			# cannot pay the army: some soldiers go home
			troops[k] *= 0.995
			treasury[k] = 0.0
	_tick_fronts()
	_tick_ai()
	day_passed.emit(day)


func _tick_fronts() -> void:
	for f in fronts.duplicate():
		var t: int = f.target
		var a: int = f.attacker
		var d := own[t]
		if d != f.defender:
			_end_front(f, false, true)
			continue
		var att: float = f.troops * quality(a)
		var defs := defenders(t)
		var def := defence_strength(t)
		var r := att / maxf(att + def, 1.0)
		f.progress += _speed(r, t)
		var la: float = f.troops * 0.012 * 2.0 * (def / maxf(att + def, 1.0))
		var ld: float = defs * 0.012 * 2.0 * (att / maxf(att + def, 1.0))
		la = minf(la, f.troops)
		ld = minf(ld, troops[d])
		f.troops -= la
		troops[a] = maxf(troops[a] - la, 0.0)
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
	# part of the loser's treasury is taken with the land
	var loot := treasury[loser] * clampf(gdp[t] / maxf(_total_gdp(loser) + gdp[t], 1.0), 0.0, 1.0) * 0.5
	treasury[loser] -= loot
	treasury[to] += loot
	_end_front(f, true, false)
	captured.emit(t, loser, to)
	var sub := "Gelir +%s / gün" % Fmt.money(gdp[t] * TAX / 365.0 * 0.5, player if player >= 0 else to)
	news.emit("%s, %s aldı" % [Data.name_of(to), Fmt.acc(Data.name_of(t))], PLAYER_COLOR if to == player else color[to], sub)
	if territory_count(loser) == 0:
		alive[loser] = 0
		for f2 in fronts.duplicate():
			if f2.attacker == loser:
				_end_front(f2, false, true)
		for k in at_war.keys():
			var p: PackedStringArray = k.split(":")
			if int(p[0]) == loser or int(p[1]) == loser:
				at_war.erase(k)
		troops[loser] = 0.0
		nation_gone.emit(loser)
		news.emit("%s haritadan silindi" % Data.name_of(loser), Color("#93A0B5"), "Toprağı kalmadı")
		if loser == player and defeat_enabled:
			game_over.emit(false)
	_check_win()


func _total_gdp(n: int) -> float:
	var s := 0.0
	for t in own.size():
		if own[t] == n:
			s += gdp[t]
	return s


func _end_front(f: Dictionary, won: bool, quiet: bool) -> void:
	fronts.erase(f)
	if not won and not quiet:
		news.emit("%s saldırısı durdu" % Data.name_of(f.attacker), Color("#93A0B5"), "%s cephesinde geri çekildi" % Data.name_of(f.target))
	front_ended.emit(f, won)


func _check_win() -> void:
	if player < 0 or not alive[player]:
		return
	var others := 0
	for k in alive.size():
		if alive[k] and k != player and not is_ally(player, k):
			others += 1
	if others == 0:
		game_over.emit(true)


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


func _ai_think(k: int) -> void:
	eco[k] = 0.45 if at_war_any(k) else 0.6
	# peace when a war goes badly
	for e in wars_of(k):
		var losing := false
		for f in fronts:
			if f.attacker == e and f.defender == k and f.progress > 0.45:
				losing = true
		if losing and rng.randf() < 0.35:
			if e == player:
				if day - int(_offer_cooldown.get(k, -999)) > 40:
					_offer_cooldown[k] = day
					peace_offer.emit(k)
			else:
				offer_peace(k, e)
	# start a new front?
	var busy := 0
	for f in fronts:
		if f.attacker == k:
			busy += 1
	if busy >= 2:
		return
	# big economies expand, small ones mostly defend themselves
	var size := clampf((log(maxf(_total_gdp(k), 1.0)) / log(10.0) - 10.5) / 2.0, 0.0, 1.0)
	if rng.randf() > 0.015 + 0.11 * size:
		return
	var ai_fronts := 0
	for f in fronts:
		if f.attacker != player:
			ai_fronts += 1
	if ai_fronts >= 10:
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
			var d := own[x]
			if d == k or is_ally(k, d) or in_truce(k, d):
				continue
			if not front_on(x).is_empty():
				continue
			var def := defence_strength(x)
			var ratio := avail / maxf(def, 1.0)
			if ratio < 3.0:
				continue
			var score := ratio * sqrt(gdp[x]) * (1.3 if Data.is_land_neighbor(t, x) else 0.8)
			if d == player:
				score *= 0.7
			if score > best_score:
				best_score = score
				best = x
	if best >= 0:
		attack(k, best)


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
	return {
		"v": 1, "player": player, "day": day,
		"owner": Array(own), "unrest": Array(unrest), "gdp": Array(gdp),
		"alive": Array(alive), "treasury": Array(treasury), "troops": Array(troops), "eco": Array(eco),
		"allies": al, "truce": truce, "at_war": at_war.keys(), "fronts": fs,
	}


func load_dict(s: Dictionary) -> bool:
	if int(s.get("v", 0)) != 1 or int(s.owner.size()) != Data.count():
		return false
	new_game(int(s.player))
	day = int(s.day)
	own = PackedInt32Array(s.owner)
	unrest = PackedFloat32Array(s.unrest)
	gdp = PackedFloat64Array(s.gdp)
	alive = PackedByteArray(s.alive)
	treasury = PackedFloat64Array(s.treasury)
	troops = PackedFloat64Array(s.troops)
	eco = PackedFloat32Array(s.eco)
	for i in allies.size():
		allies[i] = {}
		for a in s.allies[i]:
			allies[i][int(a)] = true
	truce = {}
	for k in s.truce:
		truce[k] = int(s.truce[k])
	at_war = {}
	for k in s.at_war:
		at_war[k] = true
	fronts = []
	for g in s.fronts:
		var f: Dictionary = g.duplicate()
		for key_name in ["attacker", "defender", "target", "source", "day"]:
			f[key_name] = int(f[key_name])
		f.origin = Vector2(g.origin[0], g.origin[1])
		f.dir = Vector2(g.dir[0], g.dir[1])
		fronts.append(f)
	return true
