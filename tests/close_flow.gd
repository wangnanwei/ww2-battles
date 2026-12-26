extends "res://tests/feel_flow.gd"
## Close-ups (docs/改动记录.md, "近景特写"): the camera comes twice as close as before and the men stay sharp; their
## faces show how they are (shouting when they attack, tense when they hold, wounded as the unit loses men, worn out at
## night after fighting); and when shots are exchanged the view pushes in on the fight, time slows while the men fall,
## and the view goes back to where the player had it. A key ends it at once; a setting turns it off.
## Pictures go to the folder in SHOTS. Run (one UI test at a time, with a data folder of its own):
## XDG_DATA_HOME=/tmp/xdg_cl SHOTS=/tmp/cl xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/close_flow.gd

var A := HexMap.NONE         ## where our unit stands for the pictures
var B := HexMap.NONE         ## the Japanese unit facing it, to the east
var foe: BattleUnit


func _men(id: String) -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	for c in s.units.piece(id).art.get_children():
		if c is Sprite2D and c.has_meta("luck") and not c.is_queued_for_deletion() and not c.has_meta("down"):
			out.append(c)
	return out


func _faces(id: String) -> Dictionary:
	var n := {}
	for m in _men(id):
		var k := UnitLayer.face_of(m)
		k = "tense" if k == "" else k
		n[k] = n.get(k, 0) + 1
	return n


## Our unit `u` at A with `share` of its full strength, the Japanese unit at B whole, the view at zoom `z` on A.
func _stage(u: BattleUnit, z: float, share := 1.0) -> void:
	var st: BattleState = s.state
	for c in [A, B]:
		var o := st.unit_at(c)
		if o and o != u and o != foe:
			st.put(o, HexMap.NONE)
	st.put(u, A)
	st.put(foe, B)
	u.strength = maxi(1, roundi(u.full_strength * share))
	foe.strength = foe.full_strength
	s._refresh()
	for i in 2:
		s.cam.set_view(s.map.center(A) + Vector2(Hud.WIDTH * 0.5 / z, -60), z)
		await _wait(0.4)


## Both pieces stand inside the part of the screen beside the panel.
func _both_in_view(a: BattleUnit, b: BattleUnit) -> bool:
	var v: Rect2 = s.cam.visible_rect()
	v.size.x -= Hud.WIDTH / s.cam.zoom.x
	return v.has_point(s.units.piece(a.id).position) and v.has_point(s.units.piece(b.id).position)


func _view() -> Vector3:
	return Vector3(s.cam.position.x, s.cam.position.y, s.cam.zoom.x)


func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	root.push_input(e)
	await process_frame
	e = e.duplicate()
	e.pressed = false
	root.push_input(e)


## Mean milliseconds per frame over `sec` real seconds.
func _frame_ms(sec: float) -> float:
	await process_frame
	var t0 := Time.get_ticks_usec()
	var n := 0
	while Time.get_ticks_usec() - t0 < sec * 1000000.0:
		await process_frame
		n += 1
	return (Time.get_ticks_usec() - t0) / 1000.0 / maxi(n, 1)


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	await _open("dachang_1937")
	var st: BattleState = s.state
	s.settings.speed = 0
	_check(s.settings.closeups, "交战时镜头推近：默认打开")
	await _button("start")
	if s.hud.card_open():
		await _button("card_ok")
	var cn := st.unit("c55")
	for u in st.side_units("JP"):
		if u.kind == "infantry" and u.on_map() and foe == null:
			foe = u
	for y in range(st.map.rows / 3, st.map.rows - 2):
		for x in range(2, st.map.cols - 2):
			var c := Vector2i(x, y)
			if A != HexMap.NONE or st.fort_side(c) != "" or st.map.terrain_key(c) != "A":
				continue
			var ok := true
			for n in st.map.neighbors(c):
				ok = ok and not st.map.terrain_key(n) in ["W", "X", "N"] and st.unit_at(n) == null
			var e := c + Vector2i(1, 0)
			if ok and st.map.terrain_key(e) == "A" and st.fort_side(e) == "":
				A = c
				B = e
	_check(A != HexMap.NONE and foe != null, "找到摆部队的地方")
	var day := st.turn

	# ---- 1. twice as close, and still sharp ----
	var lim: Vector2 = s.cam.limits()
	_check(is_equal_approx(lim.y, 1.6), "最近能拉到 1.6 倍（以前 0.8），现在 %.2f" % lim.y)
	_check(MapCamera.MAX_STRETCH / 2.0 >= 1.5 - 0.001 and MapCamera.MAX_STRETCH / 1.8 >= 1.6 * 0.99,
			"Retina 屏（密度2）也能拉到 1.5 倍，以前是 0.75；密度1.8的屏也到 1.6")
	await _stage(cn, 0.5)
	var mid := Vector2(960 - Hud.WIDTH * 0.5, 540)
	for i in 30:         # the mouse wheel, as the player zooms
		var w := InputEventMouseButton.new()
		w.position = mid
		w.global_position = mid
		w.button_index = MOUSE_BUTTON_WHEEL_UP
		w.pressed = true
		w.factor = 1.0
		root.push_input(w, true)
		await process_frame
	_check(is_equal_approx(s.cam.zoom.x, lim.y), "滚轮一直往前滚，停在最近（%.2f）" % s.cam.zoom.x)
	await _stage(cn, lim.y)
	var soft := 0
	var tall := 0.0
	for m in _men(cn.id):
		var on_screen: float = m.texture.get_height() * absf(m.get_global_transform().get_scale().y) * s.cam.zoom.x
		tall = maxf(tall, on_screen)
		if m.texture.get_height() < on_screen * 1.0:       # one picture pixel to one screen pixel or finer
			soft += 1
	_check(tall >= 150.0 and soft == 0, "最近时一个兵约 %d 像素高，画的像素比屏幕多（模糊的 %d 个）" % [tall, soft])
	var fl: Texture2D = preload("res://assets/flag_cn.png")
	var flag_px: float = s.units.piece(cn.id).flag_size * s.units.piece(cn.id).global_scale.y * s.cam.zoom.x
	_check(fl.get_width() >= flag_px * 2.0, "旗子的画 %d 像素宽，屏幕上约 %d 像素，Retina 上也清楚" % [fl.get_width(), flag_px])
	var bags := preload("res://assets/sandbags.png")
	_check(bags.get_height() >= 50.0 * s.cam.zoom.x * 2.0, "沙袋的画够大（%d 像素高）" % bags.get_height())
	await _shot("1_cn_closest")
	s.cam.set_view(s.map.center(B) + Vector2(Hud.WIDTH * 0.5 / lim.y, -60), lim.y)
	await _wait(0.4)
	await _shot("1_jp_closest")
	# every picture a man can wear has its faces
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/units/men.json"))
	var missing := []
	for kit: String in ["de", "cn", "cnc", "db", "xiang", "yue", "gx", "sc", "scd", "bao", "jp", "jpn"]:
		for pose: String in ["rifle", "kneel", "ready", "crouch", "prone", "mg", "hmg", "advance", "advance2", "officer", "throw", "walk1", "walk2", "walk3"] \
				+ (["mortar"] if kit in ["jp", "jpn"] else ["march"]):
			var d: Dictionary = (info.get("%s_%s" % [kit, pose], {}) as Dictionary).get("face", {})
			if not (d.has("shout") and d.has("hurt") and d.has("tired")) or d.values().any(func(q: Array) -> bool: return q.size() != 6):
				missing.append("%s_%s" % [kit, pose])
	_check(missing.is_empty(), "每一种姿势都有喊、受伤、累三种脸（缺 %s）" % [missing])

	# ---- 2. faces by situation ----
	var f := _faces(cn.id)
	_check(f.size() == 1 and f.has("tense"), "满员、白天：都是紧绷的脸（%s）" % f)
	await _stage(cn, lim.y, 0.4)
	f = _faces(cn.id)
	_check(f.get("hurt", 0) >= 2 and f.get("hurt", 0) <= _men(cn.id).size() / 2, "兵力剩四成：有人受伤，包着绷带（%s）" % f)
	var painted := 0
	for m in _men(cn.id):
		if UnitLayer.face_of(m) == "hurt" and m.has_meta("face_on") and m.draw.get_connections().size() > 0:
			painted += 1
	_check(painted == f.get("hurt", 0), "受伤的人自己画上受伤的脸（%d）" % painted)
	await _shot("2_wounded_closest")
	s.cam.set_view(s.map.center(A) + Vector2(Hud.WIDTH * 0.5 / 0.6, -60), 0.6)
	await _wait(0.4)
	await _shot("2_wounded_normal_zoom")
	# at night after fighting: worn out
	var night := day
	while not st.is_night(night):
		night += 1
	st.turn = night
	await _stage(cn, lim.y, 0.4)
	f = _faces(cn.id)
	_check(f.get("tired", 0) >= _men(cn.id).size() * 0.4, "夜里，打过仗：多半累了（%s）" % f)
	await _shot("2_night_tired")
	st.turn = day
	await _stage(cn, lim.y, 1.0)
	f = _faces(cn.id)
	_check(f.size() == 1 and f.has("tense"), "回到白天满员：又都是紧绷的脸（%s）" % f)

	# ---- 3. attacking they shout, holding they are tense; the view pushes in and comes back ----
	await _stage(cn, 0.5)
	var home := _view()
	var e := _fight(cn, foe, 3, 1)
	s.show_.play(e)
	var most := 0.0
	var slowest := 1.0
	var shout := {}
	var foe_faces := {}
	var seen_both := false
	var t0 := Time.get_ticks_msec()
	var shot_in := false
	while s.show_._playing:
		await process_frame
		most = maxf(most, s.cam.zoom.x)
		slowest = minf(slowest, Engine.time_scale)
		if s.show_.is_close() and s.cam.zoom.x > home.z * 1.5:
			seen_both = seen_both or _both_in_view(cn, foe)
			if shout.is_empty() and _faces(cn.id).has("shout") and s.cam.zoom.x > home.z * 1.95:
				shout = _faces(cn.id)
				foe_faces = _faces(foe.id)
				await _shot("3_push_shout")
				shot_in = true
		if Engine.time_scale < 0.9 and not s.has_meta("fall_shot"):
			s.set_meta("fall_shot", true)
			await _shot("3_push_falling")
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	await _shot("3_back")
	var back := _view()
	_check(most >= home.z * 2.0 - 0.01, "交战时镜头推近（%.2f → %.2f）" % [home.z, most])
	_check(seen_both, "推近时双方都在画面里")
	_check(shout.get("shout", 0) >= _men(cn.id).size() / 2, "进攻的一方开火时在喊（%s）" % shout)
	_check(not foe_faces.has("shout"), "挨打的一方是紧绷的脸，不喊（%s）" % foe_faces)
	_check(slowest < 0.9, "人倒下时慢了一下（最慢 %.2f 倍）" % slowest)
	_check(Vector2(back.x, back.y).distance_to(Vector2(home.x, home.y)) < 0.5 and is_equal_approx(back.z, home.z),
			"打完镜头回到玩家原来的位置")
	_check(is_equal_approx(Engine.time_scale, 1.0), "打完时间恢复正常")
	print("　　一次进攻连推近带回来用了 %.1f 秒（测试机画得慢）" % took)
	await _game(2.6)
	_check(not _faces(cn.id).has("shout"), "打完不喊了")
	_men_match(cn, "推近打完一仗，我军")

	# ---- 4. a key ends the close-up at once ----
	cn.strength = cn.full_strength
	foe.strength = foe.full_strength
	s._refresh()
	await _wait(0.3)
	home = _view()
	e = _fight(cn, foe, 1, 1)
	s.show_.play(e)
	for i in 200:
		await process_frame
		if s.show_.is_close() and s.cam.zoom.x > home.z * 1.2:
			break
	_check(s.show_.is_close(), "推近开始了")
	await _key(KEY_SHIFT)
	await process_frame
	var cut := _view()
	_check(not s.show_.is_close() and Vector2(cut.x, cut.y).distance_to(Vector2(home.x, home.y)) < 0.5 and is_equal_approx(cut.z, home.z),
			"按一下键，镜头马上回到原来的位置")
	var moved := false
	while s.show_._playing:
		await process_frame
		moved = moved or not is_equal_approx(s.cam.zoom.x, home.z)
	_check(not moved, "跳过以后不再推近")
	await _game(2.6)

	# ---- 5. the setting turns it off; "关闭" animations, too ----
	s.settings.closeups = false
	var box := SettingsBox.new(s.settings)
	var named := false
	for c in box.find_children("*", "CheckButton", true, false):
		named = named or (c as CheckButton).text == "交战时镜头推近"
	box.free()
	_check(named, "设置里有“交战时镜头推近”")
	cn.strength = cn.full_strength
	foe.strength = foe.full_strength
	s._refresh()
	await _wait(0.3)
	home = _view()
	e = _fight(cn, foe, 1, 1)
	s.show_.play(e)
	moved = false
	while s.show_._playing:
		await process_frame
		moved = moved or not is_equal_approx(s.cam.zoom.x, home.z)
	_check(not moved, "关了推近：镜头不动")
	s.settings.closeups = true
	s.settings.speed = 2
	_check(not s.show_.wants_close({"k": "attack", "id": cn.id, "target": foe.id, "hit": 1}, false), "战斗动画“关闭”时也不推近")
	s.settings.speed = 0
	await _game(2.6)

	# ---- 6. the enemy's turn: only the heaviest blows, two at most in a turn ----
	st.turn += 2
	var small := {"k": "attack", "id": foe.id, "target": cn.id, "hit": 1, "back": 0, "dead": false, "lost": false}
	var big := {"k": "attack", "id": foe.id, "target": cn.id, "hit": 4, "back": 0, "dead": false, "lost": false}
	var w := [s.show_.wants_close(small, true), s.show_.wants_close(big, true), s.show_.wants_close(big, true), s.show_.wants_close(big, true)]
	_check(w == [false, true, true, false], "日军回合：小的交战不推近，大的推近，一个回合最多两次（%s）" % [w])
	st.turn += 2
	_check(s.show_.wants_close(big, true), "下一个日军回合又可以推近")
	st.turn = day
	# a heavy enemy blow, played as in the enemy's turn: the view looks there, pushes in, and comes back to that look
	cn.strength = cn.full_strength
	foe.strength = foe.full_strength
	s._refresh()
	await _wait(0.3)
	st.turn += 4
	s.settings.speed = 1          # "快速": the close-up is quicker too
	e = _fight(foe, cn, 4, 0)
	t0 = Time.get_ticks_msec()
	s.show_.play(e, true)
	most = 0.0
	while s.show_._playing:
		await process_frame
		most = maxf(most, s.cam.zoom.x)
	var fast := (Time.get_ticks_msec() - t0) / 1000.0
	_check(not s.show_.is_close() and is_equal_approx(Engine.time_scale, 1.0), "日军的重击推近以后回来，时间恢复")
	print("　　“快速”下日军一次重击连推近用了 %.1f 秒" % fast)
	s.settings.speed = 0
	st.turn = day
	await _game(2.6)

	# ---- 7. smoothness at the closest zoom, with the whole battle on the map ----
	cn.strength = cn.full_strength
	foe.strength = foe.full_strength
	s._refresh()
	var times := {}
	for z: float in [0.45, 0.8, lim.y]:
		s.cam.set_view(s.map.center(A) + Vector2(Hud.WIDTH * 0.5 / z, -60), z)
		await _wait(1.0)
		times[z] = await _frame_ms(3.0)
	print("　　每帧毫秒（测试机用软件画，只看相对快慢）：%s" % times)
	_check(times[lim.y] <= times[0.8] * 1.5 + 2.0, "最近时每帧不比 0.8 倍时慢很多（%.1f / %.1f 毫秒）" % [times[lim.y], times[0.8]])
	# a fight at the closest zoom
	s.cam.set_view(s.map.center(A) + Vector2(Hud.WIDTH * 0.5 / lim.y, -60), lim.y)
	await _wait(0.5)
	e = _fight(cn, foe, 2, 1)
	s.show_.play(e)
	var worst := 0
	var last := Time.get_ticks_usec()
	var frames := 0
	var spent := 0
	while s.show_._playing:
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxi(worst, now - last)
		spent += now - last
		frames += 1
		last = now
	print("　　最近时打一仗：平均每帧 %.1f 毫秒，最慢一帧 %.1f 毫秒" % [spent / 1000.0 / maxi(frames, 1), worst / 1000.0])
	await _game(2.6)

	# ---- 8. the other armies' faces, close up ----
	for k: Array in [["gx", "c517"], ["sc", "c133"]]:
		var u := st.unit(k[1])
		await _stage(u, lim.y, 0.5)
		e = _fight(u, foe, 1, 1)
		s.show_.settings.closeups = false
		s.show_.play(e)
		for i in 300:
			await process_frame
			if _faces(u.id).has("shout"):
				break
		await _shot("8_%s_shout" % k[0])
		while s.show_._playing:
			await process_frame
		s.show_.settings.closeups = true
		await _game(2.6)
		await _shot("8_%s_wounded" % k[0])
	print("近景特写测试：%s" % ("全部通过" if bad == 0 else "%d 项没通过" % bad))
	await _game(1.0)
	quit()
