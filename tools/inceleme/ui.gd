extends Node
## Review-only: drives the real game screens and saves screenshots. Not part of the game.

var main: Node
var out_dir := ""
var tag := ""
var notes: PackedStringArray = []
var n := 0


func note(s: String) -> void:
	notes.append("- " + s)
	print(s)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		if a.begins_with("--tag="):
			tag = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	# start from a clean save
	if FileAccess.file_exists("user://save.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run.call_deferred()


func frames(k: int) -> void:
	for i in k:
		await get_tree().process_frame


func shot(name: String) -> void:
	await frames(10)
	n += 1
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join("%s-%02d-%s.png" % [tag, n, name]))


## Screen (window) position of a map point.
func to_window(world: Vector2) -> Vector2:
	var vp := main.get_viewport()
	return vp.get_final_transform() * (main.map.get_canvas_transform() * world)


func click_window(pos: Vector2) -> void:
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


func label_pos(id: String) -> Vector2:
	var l: Array = Data.countries[Data.index_of[id]].label
	return Vector2(l[0], l[1])


func _run() -> void:
	await frames(20)
	var vs: Vector2 = main.map.get_viewport_rect().size
	note("Pencere %s, mantıksal ekran %s, telefon düzeni: %s" % [str(get_window().size), str(vs), str(main.phone)])
	await shot("acilis")

	# real click on Türkiye
	await click_window(to_window(label_pos("TUR")))
	note("Başlangıçta Türkiye'ye gerçek tıklama seçti mi: %s" % str(main.sel == Data.index_of["TUR"]))
	await shot("baslangic-secim")

	# wheel zoom and drag on the start screen
	var z0: float = main.map.cam.zoom.x
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(get_window().size) / 2.0
	for i in 4:
		Input.parse_input_event(wheel)
		await frames(1)
	note("Fare tekerleği yakınlaştırdı mı: %s (%.2f → %.2f)" % [str(main.map.cam.zoom.x > z0), z0, main.map.cam.zoom.x])
	var p0: Vector2 = main.map.cam.position
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = Vector2(get_window().size) / 2.0
	Input.parse_input_event(down)
	for i in 6:
		var mv := InputEventMouseMotion.new()
		mv.position = down.position + Vector2(40 * (i + 1), 10 * (i + 1))
		mv.relative = Vector2(40, 10)
		mv.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(mv)
		await frames(1)
	var up := down.duplicate()
	up.pressed = false
	up.position = down.position + Vector2(240, 60)
	Input.parse_input_event(up)
	await frames(3)
	note("Sürükleyince harita kaydı mı: %s, sürükleme ülke seçimini değiştirdi mi: %s" % [str(main.map.cam.position != p0), str(main.sel != Data.index_of["TUR"])])

	# start as Türkiye
	main._start_game(Data.index_of["TUR"])
	await frames(40)
	await shot("oyun-basi")
	note("Oyun başında hız: %d (0 = durdu)" % Game.speed)

	# speed buttons and real-time ticking
	var d0 := Game.day
	main._set_speed(3)
	await get_tree().create_timer(2.0).timeout
	note("4× hızda 2 saniyede geçen gün: %d" % (Game.day - d0))
	main._set_speed(0)

	# own territory panel
	main._select(Data.index_of["TUR"])
	await frames(30)
	await shot("panel-kendi-ulken")
	main._close_panel()
	# unreachable country
	main._select(Data.index_of["BRA"])
	await frames(30)
	await shot("panel-ulasilamaz")
	main._close_panel()

	# recruit with money and with an empty treasury
	var t0 := Game.troops[Game.player]
	main._recruit()
	note("Asker topla: %s → %s asker" % [Fmt.num(t0), Fmt.num(Game.troops[Game.player])])
	Game.treasury[Game.player] = 0.0
	main._recruit()
	await shot("bos-kasa-asker")

	# 120 days pass
	Game.defeat_enabled = false
	for i in 120:
		Game.tick()
	main.map.refresh()
	main._build_ui()
	await shot("gun-120")

	# attack the weakest land neighbour
	var target := -1
	var best := INF
	for t in Data.neighbors[Game.player]:
		if Game.can_attack(Game.player, t) == "" and Data.is_land_neighbor(Game.player, t):
			var ds := Game.defence_strength(t)
			if ds < best:
				best = ds
				target = t
	note("Saldırı hedefi: %s" % (Data.name_of(target) if target >= 0 else "yok"))
	if target >= 0:
		main._select(target)
		await frames(30)
		await shot("panel-hedef")
		main._do_attack(target)
		await frames(50)
		await shot("savas-basladi")
		for i in 6:
			Game.tick()
		await frames(10)
		await shot("savas-6-gun")
		# take a second front while the first is open
		var t2 := -1
		for t in Data.neighbors[Game.player]:
			if t != target and Game.can_attack(Game.player, t) == "":
				t2 = t
				break
		if t2 >= 0:
			main._select(t2)
			await frames(20)
			await shot("ikinci-cephe-paneli")
			main._close_panel()
		var guard := 0
		while not Game.front_on(target).is_empty() and guard < 300:
			Game.tick()
			guard += 1
		await frames(30)
		await shot("savas-bitti")
		note("Hedef kimde: %s, %d gün sürdü" % [Data.name_of(Game.own[target]), guard + 6])
		main._select(target)
		await frames(20)
		await shot("panel-alinan-yer")
		main._close_panel()

	# an AI attacks the player
	var enemy := -1
	for t in Data.neighbors[Game.player]:
		var o := Game.own[t]
		if o != Game.player and not Game.in_truce(o, Game.player) and not Game.is_ally(o, Game.player):
			enemy = o
			break
	if enemy >= 0:
		Game.troops[enemy] = Game.troops[Game.player] * 3.0
		var fr := Game.attack(enemy, Game.player)
		await frames(40)
		await shot("bize-saldiri")
		note("Bize saldırılınca oyun durdu mu: %s" % str(Game.speed == 0))
		for i in 10:
			Game.tick()
		await frames(10)
		await shot("savunma-10-gun")
		# AI peace offer dialog
		Game.peace_offer.emit(enemy)
		await frames(20)
		await shot("baris-teklifi")
		main._close_modal()

	# ally and truce panels
	var ally := -1
	for t in Data.neighbors[Game.player]:
		var o := Game.own[t]
		if o != Game.player and not Game.is_at_war(o, Game.player):
			ally = o
			break
	if ally >= 0:
		Game.allies[Game.player][ally] = true
		Game.allies[ally][Game.player] = true
		main._select(ally)
		await frames(20)
		await shot("panel-muttefik")
		main._close_panel()
	if enemy >= 0:
		Game.make_peace(Game.player, enemy)
		main.map.refresh()
		main._select(Game.territories_of(enemy)[0] if Game.territory_count(enemy) > 0 else enemy)
		await frames(20)
		await shot("panel-ateskes")
		main._close_panel()

	# menu, save, new game, continue
	main._open_menu()
	await frames(20)
	await shot("menu")
	main._close_modal()
	var day_before := Game.day
	main._save()
	main._new_game()
	await frames(30)
	await shot("yeni-oyun-devam-karti")
	main._continue_game()
	await frames(30)
	note("Kayıttan devam: gün %d → %d, ülke %s" % [day_before, Game.day, Data.name_of(Game.player)])
	await shot("devam-edildi")

	# late game world after 3 years
	for i in 900:
		Game.tick()
	main.map.refresh()
	main._build_ui()
	main.map.reset_view()
	await frames(30)
	await shot("gun-1000-dunya")
	note("1000. günde haber akışında %d olay var" % main._feed.size())

	# defeat dialog
	Game.game_over.emit(false)
	await frames(20)
	await shot("yenilgi")

	var f := FileAccess.open(out_dir.path_join("%s-notlar.md" % tag), FileAccess.WRITE)
	f.store_string("\n".join(notes))
	get_tree().quit()
