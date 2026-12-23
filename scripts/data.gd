extends Node
## Static world data: 167 countries, their shapes, flags and exchange rates.

var map_size := Vector2(4000, 2000)
var countries: Array = []          # Array of Dictionary (from data/countries.json)
var index_of: Dictionary = {}      # id -> index
var shapes: Dictionary = {}        # id -> {tri: {v, i}, rings: [...]}
var extra_land: Array = []         # shapes of land that is not part of the game
var fx: Dictionary = {}            # id -> local currency per 1 USD
var neighbors: Array = []          # index -> PackedInt32Array of reachable indices
var rings: Array = []              # index -> Array[PackedVector2Array]
var bboxes: Array = []             # index -> Rect2 of the main landmass
var hitboxes: Array = []           # index -> Rect2 of every part
var flags: Dictionary = {}         # id -> Texture2D (lazy)
var cities: Array = []             # index -> Array of [name, x, y, capital 1/0]
var gdp_rank: Array = []           # index -> place by economy size, 0 = biggest


func _ready() -> void:
	load_all()


func _read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("cannot open " + path)
		return null
	return JSON.parse_string(f.get_as_text())


func load_all() -> void:
	if not countries.is_empty():
		return
	var cd: Dictionary = _read_json("res://data/countries.json")
	map_size = Vector2(cd.map.width, cd.map.height)
	countries = cd.countries
	for i in countries.size():
		index_of[countries[i].id] = i
	var sd: Dictionary = _read_json("res://data/shapes.json")
	shapes = sd.countries
	extra_land = sd.extra
	if FileAccess.file_exists("res://data/fx.json"):
		var fd: Dictionary = _read_json("res://data/fx.json")
		for id in fd.byCountry:
			fx[id] = float(fd.byCountry[id].perUsd)
	var cd2: Variant = _read_json("res://data/cities.json") if FileAccess.file_exists("res://data/cities.json") else {}
	var order: Array = range(countries.size())
	order.sort_custom(func(a, b): return float(countries[a].gdp) > float(countries[b].gdp))
	gdp_rank.resize(countries.size())
	for r in order.size():
		gdp_rank[order[r]] = r
	for i in countries.size():
		var c: Dictionary = countries[i]
		cities.append(cd2.get(c.id, []) if typeof(cd2) == TYPE_DICTIONARY else [])
		var nb := PackedInt32Array()
		for other in c.land + c.sea:
			if index_of.has(other):
				nb.append(index_of[other])
		neighbors.append(nb)
		var rs: Array = []
		for flat in shapes[c.id].rings:
			rs.append(flat_to_points(flat))
		rings.append(rs)
		var b: Array = c.bbox
		bboxes.append(Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1]))
		var hb: Array = c.get("hit", b)
		hitboxes.append(Rect2(hb[0], hb[1], hb[2] - hb[0], hb[3] - hb[1]))


static func flat_to_points(flat: Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(flat.size() / 2)
	for k in pts.size():
		pts[k] = Vector2(flat[k * 2], flat[k * 2 + 1])
	return pts


func count() -> int:
	return countries.size()


## Short name used on the map and in messages (ABD, Kongo DC).
func name_of(i: int) -> String:
	return countries[i].get("short", countries[i].name)


func full_name(i: int) -> String:
	return countries[i].name


## Capital of a territory as the map knows it, or "" when there is none.
func capital_name(i: int) -> String:
	for c in cities[i]:
		if c[3] == 1:
			return c[0]
	return ""


func is_land_neighbor(a: int, b: int) -> bool:
	return countries[a].land.has(countries[b].id)


func flag(i: int) -> Texture2D:
	var id: String = countries[i].id
	if not flags.has(id):
		var p := "res://flags/%s.png" % id
		flags[id] = load(p) if ResourceLoader.exists(p) else null
	return flags[id]


func per_usd(i: int) -> float:
	var id: String = countries[i].id
	if fx.has(id) and fx[id] > 0.0:
		return fx[id]
	return 1.0


func currency_symbol(i: int) -> String:
	if not fx.has(countries[i].id) and countries[i].currency.code != "USD":
		return "$"
	var sym: String = countries[i].currency.symbol
	# fall back to the currency code when the font cannot draw the sign
	for f in [UI.font_reg, UI.font_disp, UI.font_mid]:
		if f == null:
			continue
		for k in sym.length():
			if not _font_has(f, sym.unicode_at(k)):
				return countries[i].currency.code
	return sym


func _font_has(f: Font, ch: int) -> bool:
	if f.has_char(ch):
		return true
	for fb in f.fallbacks:
		if fb.has_char(ch):
			return true
	return false


## Capital shown in panels: the map's own (Turkish where known) name first.
func capital_label(i: int) -> String:
	var c := capital_name(i)
	return c if c != "" else String(countries[i].capital)


## Index of the territory under a map point, or -1.
func territory_at(p: Vector2) -> int:
	for i in countries.size():
		if not hitboxes[i].grow(1.0).has_point(p):
			continue
		var inside := false
		for r in rings[i]:
			if Geometry2D.is_point_in_polygon(p, r):
				inside = not inside
		if inside:
			return i
	return -1
