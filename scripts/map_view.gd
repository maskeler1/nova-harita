extends Node2D
## The world map: country shapes, borders, labels, fronts and the camera.

signal territory_clicked(t: int)
signal territory_hovered(t: int)
signal empty_clicked

const FRONT_SHADER := preload("res://shaders/front.gdshader")
const OCEAN := Color("#0A1826")
const EXTRA_LAND := Color("#263140")
const BORDER := Color(0.04, 0.07, 0.11, 0.9)

var cam: Camera2D
var meshes: Array = []            # MeshInstance2D per territory
var labels: Array = []            # Label per territory (country name, small)
var big_labels: Dictionary = {}   # nation -> Label (empire name, big)
var selected := -1
var hovered := -1
var _overlay: Node2D
var _borders: Node2D
var _label_layer: Node2D
var _top: Node2D                  # troop badges, drawn above the names
var _font_small: FontVariation
var _font_big: FontVariation
var _dragging := false
var _press_pos := Vector2.ZERO
var _moved := 0.0
var _touches := {}
var _pinch_dist := 0.0
var _time := 0.0
var _focus_tween: Tween
var _anchors: Dictionary = {}     # Label -> world position of its centre
var _last_zoom := -1.0
var hover_frame := -10            # frame of the last mouse move the map saw
var _city_font: FontVariation


func _ready() -> void:
	Data.load_all()
	var reg: FontFile = load("res://fonts/inter-latin-600-normal.woff2").duplicate()
	reg.fallbacks = [load("res://fonts/inter-latin-ext-600-normal.woff2")]
	reg.multichannel_signed_distance_field = true
	var bold: FontFile = load("res://fonts/space-grotesk-latin-700-normal.woff2").duplicate()
	bold.fallbacks = [load("res://fonts/space-grotesk-latin-ext-700-normal.woff2")]
	bold.multichannel_signed_distance_field = true
	_font_small = FontVariation.new()
	_font_small.base_font = reg
	_font_small.spacing_glyph = 1
	_font_big = FontVariation.new()
	_font_big.base_font = bold
	_font_big.spacing_glyph = 6
	_city_font = FontVariation.new()
	_city_font.base_font = reg

	var grat := Node2D.new()
	grat.draw.connect(_draw_graticule.bind(grat))
	add_child(grat)

	var shadow := MeshInstance2D.new()
	shadow.mesh = _build_mesh_all()
	shadow.modulate = Color(0, 0, 0, 0.5)
	shadow.position = Vector2(0.6, 1.4)
	add_child(shadow)

	for e in Data.extra_land:
		var mi := MeshInstance2D.new()
		mi.mesh = _mesh_from_tri(e.tri)
		mi.modulate = EXTRA_LAND
		add_child(mi)

	for i in Data.count():
		var mi := MeshInstance2D.new()
		mi.mesh = _mesh_from_tri(Data.shapes[Data.countries[i].id].tri)
		add_child(mi)
		meshes.append(mi)

	_borders = Node2D.new()
	_borders.draw.connect(_draw_borders)
	add_child(_borders)

	_overlay = Node2D.new()
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	_label_layer = Node2D.new()
	add_child(_label_layer)
	for i in Data.count():
		var l := Label.new()
		l.text = Data.name_of(i)
		var ls := LabelSettings.new()
		ls.font = _font_small
		ls.font_size = int(clampf(float(Data.countries[i].labelSize) * 0.16, 3.0, 22.0) * 4.0)
		ls.font_color = Color(0.86, 0.9, 0.95, 0.6)
		l.label_settings = ls
		l.scale = Vector2.ONE * 0.25
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label_layer.add_child(l)
		labels.append(l)
		_place_label(l, Data.countries[i].label)

	_top = Node2D.new()
	_top.draw.connect(_draw_top)
	add_child(_top)

	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()
	get_viewport().size_changed.connect(_on_resize)
	_on_resize()
	reset_view()

	Game.captured.connect(func(_t, _a, _b): refresh())
	Game.front_started.connect(func(_f): refresh())
	Game.front_ended.connect(func(_f, _w): refresh())
	Game.nation_gone.connect(func(_n): refresh())


func _mesh_from_tri(tri: Dictionary) -> ArrayMesh:
	var v: Array = tri.v
	var idx: Array = tri.i
	var verts := PackedVector2Array()
	verts.resize(v.size() / 2)
	for k in verts.size():
		verts[k] = Vector2(v[k * 2], v[k * 2 + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(idx)
	var m := ArrayMesh.new()
	if verts.size() >= 3 and idx.size() >= 3:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _build_mesh_all() -> ArrayMesh:
	var verts := PackedVector2Array()
	var idx := PackedInt32Array()
	var all_tris: Array = []
	for c in Data.countries:
		all_tris.append(Data.shapes[c.id].tri)
	for e in Data.extra_land:
		all_tris.append(e.tri)
	for tri in all_tris:
		var base := verts.size()
		var v: Array = tri.v
		for k in v.size() / 2:
			verts.append(Vector2(v[k * 2], v[k * 2 + 1]))
		for i in tri.i:
			idx.append(int(i) + base)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _place_label(l: Label, pos: Array) -> void:
	l.reset_size()
	_anchors[l] = Vector2(pos[0], pos[1])
	l.position = _anchors[l] - l.size * l.scale / 2.0


## Keeps a label between `lo` and `hi` pixels tall on screen; returns false if it is too small to show.
func _fit_label(l: Label, lo: float, hi: float) -> bool:
	var z := cam.zoom.x
	var world_px: float = l.label_settings.font_size * 0.25
	var px := world_px * z
	if px < lo:
		return false
	var sc := 0.25 if px <= hi else 0.25 * hi / px
	l.scale = Vector2(sc, sc)
	if _anchors.has(l):
		l.position = _anchors[l] - l.size * sc / 2.0
	return true


# ---------------------------------------------------------------- refresh

## Recolours every territory and rebuilds empire labels.
func refresh() -> void:
	if not Game.started:
		for i in meshes.size():
			meshes[i].material = null
			meshes[i].modulate = Game.NEUTRALS[absi(hash(Data.countries[i].id)) % Game.NEUTRALS.size()].lightened(0.05)
		# nothing of a finished game stays on the start map
		for n in big_labels.keys():
			big_labels[n].queue_free()
		big_labels.clear()
		for l in labels:
			l.visible = true
		_borders.queue_redraw()
		_overlay.queue_redraw()
		_top.queue_redraw()
		_update_label_visibility()
		return
	for i in meshes.size():
		var f := Game.front_on(i)
		if f.is_empty():
			meshes[i].material = null
			meshes[i].modulate = Game.territory_color(i)
		else:
			var mat: ShaderMaterial = meshes[i].material
			if mat == null:
				mat = ShaderMaterial.new()
				mat.shader = FRONT_SHADER
				meshes[i].material = mat
			meshes[i].modulate = Color.WHITE
			var def_c := Game.territory_color(i)
			if f.defender == Game.player:
				def_c = Game.PLAYER_COLOR
			elif Game.territory_count(f.defender) <= 1:
				def_c = Color("#7C8796")
			mat.set_shader_parameter("att_color", Game.PLAYER_COLOR if f.attacker == Game.player else Game.nation_color(f.attacker))
			mat.set_shader_parameter("def_color", def_c)
			mat.set_shader_parameter("origin", f.origin)
			mat.set_shader_parameter("dir", f.dir)
			mat.set_shader_parameter("cut", Game.cut_of(f))
	_rebuild_big_labels()
	_borders.queue_redraw()
	_overlay.queue_redraw()
	_update_label_visibility()


## A short bright flash on land that just changed hands.
func flash(t: int) -> void:
	if t < 0 or t >= meshes.size():
		return
	var m: Node2D = meshes[t]
	var to := Game.territory_color(t)
	m.modulate = to.lightened(0.75)
	var tw := m.create_tween()
	tw.tween_property(m, "modulate", to.lightened(0.25), 0.18)
	tw.tween_property(m, "modulate", to, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func update_fronts() -> void:
	for f in Game.fronts:
		var mat: ShaderMaterial = meshes[f.target].material
		if mat:
			mat.set_shader_parameter("cut", Game.cut_of(f))
			mat.set_shader_parameter("time_s", _time)
	_overlay.queue_redraw()


func _rebuild_big_labels() -> void:
	var want := {}
	for t in Data.count():
		var n := Game.own[t]
		if Game.alive[n] and (Game.territory_count(n) > 1 or n == Game.player):
			want[n] = true
	for n in big_labels.keys():
		if not want.has(n):
			big_labels[n].queue_free()
			big_labels.erase(n)
	for n in want:
		var l: Label
		if big_labels.has(n):
			l = big_labels[n]
		else:
			l = Label.new()
			var ls := LabelSettings.new()
			ls.font = _font_big
			ls.outline_size = 10
			ls.outline_color = Color(0.02, 0.04, 0.07, 0.55)
			l.label_settings = ls
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_label_layer.add_child(l)
			big_labels[n] = l
		l.text = Fmt.upper(Data.name_of(n))
		var home: int = n if Game.own[n] == n else _biggest_of(n)
		var sz := clampf(float(Data.countries[home].labelSize) * 0.28, 5.0, 46.0)
		l.label_settings.font_size = int(sz * 4.0)
		l.label_settings.font_color = Color("#1A1206") if n == Game.player else Color.WHITE
		if n == Game.player:
			l.label_settings.outline_size = 0
		l.scale = Vector2.ONE * 0.25
		_place_label(l, Data.countries[home].label)
		labels[home].visible = false


func _biggest_of(n: int) -> int:
	var best := -1
	var ba := -1.0
	for t in Data.count():
		if Game.own[t] == n and float(Data.countries[t].labelSize) > ba:
			ba = float(Data.countries[t].labelSize)
			best = t
	return best


func _update_label_visibility() -> void:
	if cam == null:
		return
	_last_zoom = cam.zoom.x
	var hidden_homes := {}
	if not Game.started:
		for i in labels.size():
			labels[i].visible = _fit_label(labels[i], 6.5, 15.0)
		return
	for n in big_labels:
		var home: int = n if Game.own[n] == n else _biggest_of(n)
		hidden_homes[home] = true
		var l: Label = big_labels[n]
		l.visible = _fit_label(l, 9.0, 30.0)
	for i in labels.size():
		var l: Label = labels[i]
		var want_vis := not hidden_homes.has(i) and not (Game.started and Game.own[i] != i)
		if i == selected and want_vis:
			# the selected country always shows its name, readable however far out the map is
			_fit_label(l, 0.0, 17.0)
			var px: float = l.label_settings.font_size * 0.25 * cam.zoom.x
			if px < 12.0:
				var sc := 0.25 * 12.0 / maxf(px, 0.01)
				l.scale = Vector2(sc, sc)
				if _anchors.has(l):
					l.position = _anchors[l] - l.size * sc / 2.0
			l.visible = true
		else:
			l.visible = want_vis and _fit_label(l, 10.0, 17.0)


# ---------------------------------------------------------------- drawing

func _draw_graticule(node: Node2D) -> void:
	var w := Data.map_size.x
	var h := Data.map_size.y
	var c := Color(0.47, 0.63, 0.82, 0.06)
	var step := w / 24.0
	var x := 0.0
	while x <= w:
		node.draw_line(Vector2(x, 0), Vector2(x, h), c, -1.0)
		x += step
	var y := 0.0
	while y <= h:
		node.draw_line(Vector2(0, y), Vector2(w, y), c, -1.0)
		y += step


func _draw_borders() -> void:
	for e in Data.extra_land:
		for flat in e.rings:
			var pts := Data.flat_to_points(flat)
			if pts.size() > 1:
				_borders.draw_polyline(pts, BORDER, -1.0)
	for i in Data.count():
		for r in Data.rings[i]:
			if r.size() > 1:
				_borders.draw_polyline(r, BORDER, -1.0)
	if not Game.started:
		return
	# outline every multi-territory empire in a lighter shade of its colour
	for i in Data.count():
		var n := Game.own[i]
		if Game.territory_count(n) <= 1 and n != Game.player:
			continue
		var c := Game.territory_color(i).lightened(0.35)
		c.a = 0.55
		for r in Data.rings[i]:
			if r.size() > 1:
				_borders.draw_polyline(r, c, 0.35 if n == Game.player else 0.25, true)


func _draw_overlay() -> void:
	var z := maxf(cam.zoom.x, 0.0001)
	# selected territory: dashed white outline + capital star
	if selected >= 0:
		for r in Data.rings[selected]:
			for k in r.size() - 1:
				if k % 2 == 0:
					_overlay.draw_line(r[k], r[k + 1], Color(1, 1, 1, 0.95), 2.2 / z, true)
		var cp: Array = Data.countries[selected].label
		_draw_star(Vector2(cp[0], cp[1]) + Vector2(0, -22.0 / z), 7.0 / z, Color.WHITE)
	if not Game.started:
		return
	_draw_cities(z)
	# fronts: curved arrows from source to target, kept short over long sea routes
	for f in Game.fronts:
		var a: Vector2 = Game._label(f.source)
		var b: Vector2 = Game._label(f.target)
		var max_len := 260.0
		if a.distance_to(b) > max_len:
			a = b + (a - b).normalized() * max_len
		var col := Game.PLAYER_COLOR.lightened(0.25) if f.attacker == Game.player else Game.nation_color(f.attacker).lightened(0.2)
		if f.defender == Game.player:
			col = Color("#FF6B5E")
		_draw_arrow(a, b, col, z)
	_top.queue_redraw()


func _draw_top() -> void:
	if not Game.started or cam == null:
		return
	var z := maxf(cam.zoom.x, 0.0001)
	for f in Game.fronts:
		if f.attacker == Game.player or f.defender == Game.player or z > 1.2:
			_draw_badges(f, z)


## Capitals (and big cities when zoomed in) as small dots with names.
func _draw_cities(z: float) -> void:
	if z < 0.55:
		return
	for t in Data.count():
		var list: Array = Data.cities[t]
		for k in list.size():
			var c: Array = list[k]
			var cap: bool = c[3] == 1
			if not cap and z < 2.2:
				continue
			var p := Vector2(c[1], c[2])
			_overlay.draw_set_transform(p, 0.0, Vector2.ONE / z)
			if cap and Game.own[t] == Game.player and t == Game.player:
				_draw_star_px(Vector2.ZERO, 6.0, Game.PLAYER_COLOR.lightened(0.4))
			elif cap:
				_overlay.draw_circle(Vector2.ZERO, 3.4, Color(0.04, 0.07, 0.11, 0.85))
				_overlay.draw_circle(Vector2.ZERO, 2.2, Color(1, 1, 1, 0.9))
			else:
				_overlay.draw_circle(Vector2.ZERO, 2.0, Color(1, 1, 1, 0.6))
			if z >= (1.4 if cap else 2.6):
				var cname: String = c[0]
				_overlay.draw_string_outline(_city_font, Vector2(6, 4), cname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0.02, 0.04, 0.07, 0.8))
				_overlay.draw_string(_city_font, Vector2(6, 4), cname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.92, 0.95, 1, 0.85))
	_overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_star_px(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var ang := -PI / 2.0 + k * PI / 5.0
		var rad := r if k % 2 == 0 else r * 0.42
		pts.append(c + Vector2(cos(ang), sin(ang)) * rad)
	_overlay.draw_colored_polygon(pts, Color(0.04, 0.07, 0.11, 0.8))
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(c + (p - c) * 0.78)
	_overlay.draw_colored_polygon(inner, col)


## Troop badges on both sides of a front line, like "18 B".
func _draw_badges(f: Dictionary, z: float) -> void:
	var t: int = f.target
	var lp: Vector2 = Game._label(t)
	var dir: Vector2 = f.dir
	var cut := Game.cut_of(f)
	var along: float = (lp - f.origin).dot(dir)
	# sit just under the country's name so the numbers never cover it
	var p: Vector2 = lp + dir * (cut - along) + Vector2(0.0, (34.0 + 22.0 * absf(dir.y)) / z)
	var att_col := Game.PLAYER_COLOR if f.attacker == Game.player else Game.nation_color(f.attacker)
	var def_col := Game.PLAYER_COLOR if f.defender == Game.player else Game.territory_color(t).lightened(0.15)
	_badge(p - dir * (22.0 / z), Fmt.troops(f.troops), att_col, z)
	_badge(p + dir * (22.0 / z), Fmt.troops(Game.defenders(t)), def_col, z)


func _badge(pos: Vector2, text: String, col: Color, z: float) -> void:
	_top.draw_set_transform(pos, 0.0, Vector2.ONE / z)
	var size := _city_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	var r := Rect2(Vector2(-size.x / 2.0 - 7.0, -11.0), Vector2(size.x + 14.0, 20.0))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.12, 0.92)
	sb.border_color = col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	_top.draw_style_box(sb, r)
	var dark := col.get_luminance() > 0.6
	_top.draw_string(_city_font, Vector2(-size.x / 2.0, 4.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col.lightened(0.2) if not dark else col)
	_top.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var ang := -PI / 2.0 + k * PI / 5.0
		var rad := r if k % 2 == 0 else r * 0.42
		pts.append(c + Vector2(cos(ang), sin(ang)) * rad)
	_overlay.draw_colored_polygon(pts, col)


func _draw_arrow(a: Vector2, b: Vector2, col: Color, z: float) -> void:
	var mid := (a + b) / 2.0
	var d := b - a
	var ctrl := mid + Vector2(-d.y, d.x) * 0.22
	var pts := PackedVector2Array()
	var n := 24
	for k in n + 1:
		var t := float(k) / n * 0.86
		pts.append(a.lerp(ctrl, t).lerp(ctrl.lerp(b, t), t))
	var w := clampf(5.0 / z, 0.8, 6.0)
	var dash := Color(col.r, col.g, col.b, 0.95)
	_overlay.draw_polyline(pts, Color(0, 0, 0, 0.35), w * 1.8, true)
	_overlay.draw_polyline(pts, dash, w, true)
	var tip := pts[pts.size() - 1]
	var back := pts[pts.size() - 3]
	var dir := (tip - back).normalized()
	var nrm := Vector2(-dir.y, dir.x)
	var hs := w * 2.6
	var head := PackedVector2Array([tip + dir * hs, tip - dir * hs * 0.3 + nrm * hs, tip - dir * hs * 0.3 - nrm * hs])
	_overlay.draw_colored_polygon(head, dash)


func _process(delta: float) -> void:
	_time += delta
	if cam and cam.zoom.x != _last_zoom:
		_update_label_visibility()
	if Game.started and not Game.fronts.is_empty():
		update_fronts()


# ---------------------------------------------------------------- camera

func min_zoom() -> float:
	var vs := get_viewport_rect().size
	return maxf(vs.x / Data.map_size.x, vs.y / (Data.map_size.y * 1.02))


func reset_view() -> void:
	var z := min_zoom()
	cam.zoom = Vector2(z, z)
	cam.position = Vector2(Data.map_size.x / 2.0, Data.map_size.y * 0.47)
	_clamp_cam()
	_update_label_visibility()
	_overlay.queue_redraw()


func _on_resize() -> void:
	if cam == null:
		return
	if cam.zoom.x < min_zoom():
		cam.zoom = Vector2.ONE * min_zoom()
	_clamp_cam()
	_update_label_visibility()


func _clamp_cam() -> void:
	var vs := get_viewport_rect().size / cam.zoom
	var w := Data.map_size.x
	var h := Data.map_size.y
	cam.position.x = clampf(cam.position.x, minf(vs.x / 2.0, w / 2.0), maxf(w - vs.x / 2.0, w / 2.0))
	cam.position.y = clampf(cam.position.y, minf(vs.y / 2.0, h / 2.0), maxf(h - vs.y / 2.0, h / 2.0))


func zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before := screen_to_world(screen_pos)
	var z := clampf(cam.zoom.x * factor, min_zoom(), 40.0)
	cam.zoom = Vector2(z, z)
	var after := screen_to_world(screen_pos)
	cam.position += before - after
	_clamp_cam()
	_update_label_visibility()
	_overlay.queue_redraw()


func screen_to_world(p: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * p


## Smoothly moves the camera to show a rectangle of the map.
## `screen_frac` is the part of the screen width that may be used (a side panel covers the rest).
func focus_rect(r: Rect2, screen_frac := 1.0, offset_x := 0.0, duration := 0.6, offset_y := 0.0, height_frac := 1.0) -> void:
	var vs := get_viewport_rect().size
	var avail := Vector2(vs.x * screen_frac, vs.y * height_frac) * 0.7
	var z := clampf(minf(avail.x / maxf(r.size.x, 1.0), avail.y / maxf(r.size.y, 1.0)), min_zoom(), 40.0)
	var center := r.get_center() + Vector2(offset_x / z, offset_y / z)
	if _focus_tween:
		_focus_tween.kill()
	if duration <= 0.0:
		cam.zoom = Vector2(z, z)
		cam.position = center
		_clamp_cam()
		_update_label_visibility()
		_overlay.queue_redraw()
		return
	_focus_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_focus_tween.tween_property(cam, "zoom", Vector2(z, z), duration)
	_focus_tween.tween_property(cam, "position", center, duration)
	_focus_tween.chain().tween_callback(func():
		_clamp_cam()
		_update_label_visibility()
		_overlay.queue_redraw())


func select(t: int) -> void:
	selected = t
	_overlay.queue_redraw()
	_update_label_visibility()


# ---------------------------------------------------------------- input

func _unhandled_input(ev) -> void:
	if ev is InputEventScreenTouch:
		if ev.pressed:
			_touches[ev.index] = ev.position
		else:
			_touches.erase(ev.index)
		if _touches.size() == 2:
			var ps: Array = _touches.values()
			_pinch_dist = (ps[0] as Vector2).distance_to(ps[1])
			_moved = 999.0
		return
	if ev is InputEventScreenDrag:
		_touches[ev.index] = ev.position
		if _touches.size() == 2:
			var ps: Array = _touches.values()
			var d: float = (ps[0] as Vector2).distance_to(ps[1])
			if _pinch_dist > 0.0:
				zoom_at(((ps[0] as Vector2) + ps[1]) / 2.0, d / _pinch_dist)
			_pinch_dist = d
		return
	if ev is InputEventMagnifyGesture:
		zoom_at(ev.position, ev.factor)
		return
	if ev is InputEventPanGesture:
		cam.position += ev.delta * 8.0 / cam.zoom.x
		_clamp_cam()
		return
	if ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
			zoom_at(ev.position, 1.15)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
			zoom_at(ev.position, 1.0 / 1.15)
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_dragging = true
				_press_pos = ev.position
				_moved = 0.0
			else:
				if not _dragging:
					# the press went to a button; its release is not a map click
					return
				_dragging = false
				if _moved < 10.0 and _touches.size() < 2:
					var t := Data.territory_at(screen_to_world(ev.position))
					if t >= 0:
						territory_clicked.emit(t)
					else:
						empty_clicked.emit()
	elif ev is InputEventMouseMotion and not _dragging:
		hover_frame = Engine.get_process_frames()
		var h := Data.territory_at(screen_to_world(ev.position))
		if h != hovered:
			hovered = h
			territory_hovered.emit(h)
	elif ev is InputEventMouseMotion and _dragging:
		hover_frame = Engine.get_process_frames()
		if _touches.size() >= 2:
			return
		_moved += ev.relative.length()
		if _moved >= 10.0:
			if _focus_tween:
				_focus_tween.kill()
			cam.position -= ev.relative / cam.zoom.x
			_clamp_cam()
