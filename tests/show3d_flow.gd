extends SceneTree
## The 3D sample of Luodian made worth watching (docs/改动记录.md, "罗店3D：炮弹掀起泥土、房子被打塌、交战时镜头推近"):
## - shells and bombs throw up earth and leave holes (scripts/ui/view3d/shell_3d.gd, craters_3d.gd); the holes follow the
##   battle's record of shelling, so they come back the same when a saved game is read;
## - houses the 2D map's ruins (scripts/ui/ruins.gd) wreck are wrecked in 3D too, blown down once while it is shown
##   (collapse_3d.gd), and stay ruined, also after a saved game is read (without falling again);
## - the camera pushes in on the player's own attack, low beside the two units, and goes back exactly to the player's
##   view; a key cuts it short; the setting "交战时镜头推近" and the fastest animation speed turn it off; the history film
##   has no 3D view and no push-in; the soldiers' shouts stay off.
## Frame times during a shelling and a push-in are printed (software drawing: only for comparing).
## XDG_DATA_HOME=/tmp/xdg_s3t SHOTS=/tmp/s3t timeout 1800 xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/show3d_flow.gd

var ok := true
var times := {}
var b: BattleScreen
var v: View3D


func _init() -> void:
	_run.call_deferred()


func _expect(good: bool, what: String) -> void:
	ok = ok and good
	print("通过  " if good else "没通过  ", what)


func _f(n: int) -> void:
	for i in n:
		await process_frame


func _shot(n: String) -> void:
	await _f(4)
	if OS.get_environment("SHOTS") != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + n + ".png")


func _scene(file: String) -> Node:
	for i in 600:
		await process_frame
		if current_scene and current_scene.scene_file_path == file and current_scene.is_node_ready():
			break
	await _f(10)
	return current_scene


func _close_cards() -> void:
	for i in 60:
		await ChoiceAnswer.answer(b)
		if b.memorial:
			b.memorial.close()
		elif b.hud.card_shown():
			b._on_button("card_ok")
		else:
			break
		await process_frame


func _view(at: Vector2, dist: float, yaw_deg: float, pitch: float) -> void:
	v.focus = at
	v.dist = dist
	v.yaw = deg_to_rad(yaw_deg)
	v.pitch = pitch
	v._place()
	for i in 80:
		await process_frame
		if not v.ground.is_loading():
			break
	await _f(4)


## Frame times while `busy` says yes: [mean, slowest] in ms.
func _measure(name_: String, busy: Callable) -> void:
	var all: Array[float] = []
	await process_frame
	while busy.call() and all.size() < 400:
		var t := Time.get_ticks_usec()
		await process_frame
		all.append((Time.get_ticks_usec() - t) / 1000.0)
	if all.is_empty():
		return
	var mean := 0.0
	for x in all:
		mean += x
	mean /= all.size()
	times[name_] = [snappedf(mean, 1.0), snappedf(all.max(), 1.0), all.size()]
	print("帧时间  %s：平均 %.0f 毫秒，最慢 %.0f 毫秒（%d帧）" % [name_, mean, all.max(), all.size()])


func _quiet(name_: String, n := 12) -> void:
	var on := [n]
	await _measure(name_, func() -> bool:
		on[0] -= 1
		return on[0] >= 0)


## Every house: the 3D stage and the 2D map's stage (scripts/ui/ruins.gd through map_art.gd) agree.
func _agree() -> Vector2i:
	var bad := 0
	var wrecked := 0
	for i in v.props.house_count:
		if v.props.stage(i) != b.ground.art.stage_of(i):
			bad += 1
		if v.props.stage(i) == 2:
			wrecked += 1
	return Vector2i(bad, wrecked)


func _stages() -> PackedByteArray:
	var out := PackedByteArray()
	for i in v.props.house_count:
		out.append(v.props.stage(i))
	return out


func _home() -> Array:
	return [v.focus, v.dist, v.yaw, v.pitch]


func _same_view(h: Array) -> bool:
	return v.focus.is_equal_approx(h[0]) and is_equal_approx(v.dist, h[1]) and is_equal_approx(v.yaw, h[2]) and is_equal_approx(v.pitch, h[3])


## Our unit at A beside the Japanese unit at B, both full, nobody has acted; the battle screen shows it.
func _face_off(u: BattleUnit, foe: BattleUnit, A: Vector2i, B: Vector2i) -> void:
	var st := b.state
	for c in [A, B]:
		var o := st.unit_at(c)
		if o and o != u and o != foe:
			st.put(o, HexMap.NONE)
	st.put(u, A)
	st.put(foe, B)
	u.strength = u.full_strength
	foe.strength = foe.full_strength
	u.acted = false
	u.tired = false
	b._refresh()
	v.troops.sync(true)
	await _f(10)


## The player's attack as the game makes it after the forecast is confirmed (BattleScreen._do).
func _attack(u: BattleUnit, foe: BattleUnit) -> Dictionary:
	var e := b.state.attack(u, foe)
	_expect(not e.is_empty(), "进攻%s→%s" % [u.name, foe.name])
	b._do(e, u)
	return e


func _settle() -> void:
	for i in 3000:
		await process_frame
		if not b._busy and not v.closing:
			break
	await _close_cards()
	await _f(6)


func _run() -> void:
	for f in ["saves/luodian_manual.json", "saves/luodian_auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	var set := GameSettings.new()
	set.seen.append("luodian_1937")
	set.taught = true
	set.save()
	Session.battle = "luodian_1937"
	change_scene_to_file(Session.MENU)
	var m := await _scene(Session.MENU)
	m._open(m._choice_page())
	m._buttons["three_d"].pressed.emit()
	b = await _scene(Session.FIGHT)
	for c in b.get_children():
		if c is View3D:
			v = c
	for i in 600:
		await process_frame
		if v.on and v.built:
			break
	_expect(v != null and v.on and v.built, "罗店开局就是3D样板")
	_expect(not BattleVoices.enabled, "士兵喊声、军号仍然关着")
	var st := b.state
	st.rng.seed = 1937
	b.settings.speed = 0
	b.settings.closeups = true
	await _close_cards()
	b._on_button("start")
	await _f(10)
	await _close_cards()
	_expect(st.phase == BattleState.Phase.PLAY, "开始战役")

	# ---- 0. a real Japanese turn (seed 1937): its first action is the air raid on Luodian town, worked out by the
	# rules as soon as "end turn" is pressed; the houses it sets on fire burn when the bombs land, not before
	var town: Vector2i = b.map.place("luodian")["cell"]
	var stages0 := _stages()
	var bursts_t := v.shell.bursts
	var turn0 := st.turn
	await _f(10)
	while Time.get_ticks_msec() < b._calm:
		await process_frame
	b._on_button("end")
	var early := -1           # houses shown hit before the first bomb burst
	for i in 20000:
		await process_frame
		if early < 0 and st.shelled.has(town):
			var n := 0
			for j in v.props.house_count:
				n += 1 if v.props.stage(j) != stages0[j] else 0
			if v.shell.bursts == bursts_t:
				early = n
		if not b._busy and st.phase != BattleState.Phase.ENEMY and st.turn != turn0:
			break
	await _close_cards()
	await _f(10)
	var burnt := 0
	for j in v.props.house_count:
		burnt += 1 if v.props.stage(j) == 1 and stages0[j] == 0 else 0
	_expect(early == 0, "日军回合：炸弹落地之前，房子还没有变（%d座提前变了）" % early)
	_expect(v.shell.bursts > bursts_t and v.collapse.roofs == burnt and burnt > 0, "日军回合：飞机轰炸，%d处爆炸，%d座房子屋顶着火（%d座烧了）" % [v.shell.bursts - bursts_t, v.collapse.roofs, burnt])
	_expect(_agree().x == 0, "日军回合以后：2D和3D每座房子一样")
	var holes_ok := true
	for c0: Vector2i in st.shelled:
		holes_ok = holes_ok and v.craters.summary().has([c0, Craters3D.holes_for(st.shelled[c0])])
	_expect(holes_ok, "日军回合以后：每个挨炸的格子都有弹坑：%s" % [v.craters.summary()])

	# ---- 1. bombs on a town cell held by our men: earth thrown up, holes, houses blown down
	var c := HexMap.NONE
	var u: BattleUnit = null
	for x in st.side_units("CN"):
		if x.on_map() and b.map.terrain_key(x.cell) == "T" and v.props.ruins._houses.get(x.cell, PackedInt32Array()).size() >= 8 * Ruins.N:
			c = x.cell
			u = x
			break
	if u == null:             # after the Japanese turn nobody of ours holds a town: put one in Luodian (only for this test)
		c = town
		for x in st.side_units("CN"):
			if x.on_map() and x.kind == "infantry" and u == null:
				u = x
		var o := st.unit_at(c)
		if o and o != u:
			st.put(o, HexMap.NONE)
		st.put(u, c)
		b._refresh()
		v.troops.sync(true)
	_expect(u != null, "镇上有我军部队：%s" % (u.name if u else "无"))
	if u == null:
		_finish()
		return
	st.shelled[c] = 2                      # shelled before: some roofs burnt, a house down (no fall: it was before)
	b._refresh()
	v._catch_up(true)
	await _f(6)
	var ag := _agree()
	_expect(ag.x == 0, "炮击过的镇子：2D和3D每座房子一样（%d座不一样，塌了%d座）" % [ag.x, ag.y])
	_expect(v.collapse.played == 0, "原来就塌了的房子不会再塌一遍")
	_expect(v.craters.summary().has([c, Craters3D.holes_for(2)]), "原来的弹坑：%s" % [v.craters.summary()])
	var mid := b.map.center(c)
	await _view(mid + Vector2(30, 40), 420, 25, 32)
	await _quiet("近，炮击之前")
	await _shot("s3_a_before")
	# the Japanese aircraft, as the enemy's turn plays it: the rules first, then the show, then the record
	st.phase = BattleState.Phase.ENEMY
	(st as FieldState).air_left = maxi(1, (st as FieldState).air_left)
	var e: Dictionary = (st as FieldState).fire_air(c)
	st.phase = BattleState.Phase.PLAY
	_expect(not e.is_empty(), "日军飞机轰炸罗店镇（规则照常算：%s损失%d）" % [u.name, int(e.get("hit", 0))])
	var plan := v.props.stages_planned(c)
	var falls := plan.filter(func(h: Array) -> bool: return h[2] == 2).size()
	print("这次轰炸让%d座房子起火、%d座塌掉（和2D的规则一样算）" % [plan.size() - falls, falls])
	var bursts0 := v.shell.bursts
	b._busy = true
	var playing := [true]
	var go := func() -> void:
		await b.show_.play(e, true)
		playing[0] = false
	go.call()
	var shots := [0.9, 1.4, 2.0, 2.8]          # game seconds after the start
	var clock := 0.0
	var k := 0
	var frames: Array[float] = []
	while playing[0]:
		var t := Time.get_ticks_usec()
		await process_frame
		clock += root.get_process_delta_time()
		frames.append((Time.get_ticks_usec() - t) / 1000.0)
		if k < shots.size() and clock >= shots[k]:
			await _shot("s3_b%d_bombs" % k)
			k += 1
	var mean := 0.0
	for x in frames:
		mean += x
	mean /= maxi(1, frames.size())
	times["近，炸弹落下、房子倒塌"] = [snappedf(mean, 1.0), snappedf(frames.max(), 1.0), frames.size()]
	print("帧时间  近，炸弹落下、房子倒塌：平均 %.0f 毫秒，最慢 %.0f 毫秒（%d帧，含截图的帧）" % [mean, frames.max(), frames.size()])
	b._tally(e)
	b._busy = false
	b._refresh()
	await _shot("s3_b_after_bombs")
	for i in 400:
		await process_frame
		if v._live.is_empty() and not v.collapse.busy():
			break
	await _f(10)
	_expect(v.shell.bursts - bursts0 >= 6, "炸弹落地：%d处爆炸，掀起泥土" % (v.shell.bursts - bursts0))
	_expect(v.craters.summary().has([c, Craters3D.holes_for(st.shelled[c])]), "弹坑留在地上：%s（这一格记录里炸了%d次）" % [v.craters.summary(), st.shelled[c]])
	_expect(v.collapse.played == mini(falls, 7) and falls > 0, "被炸塌的房子当场倒下：%d座（该塌%d座）" % [v.collapse.played, falls])
	ag = _agree()
	_expect(ag.x == 0, "炸完以后2D和3D每座房子一样（%d座不一样，塌了%d座）" % [ag.x, ag.y])
	var played := v.collapse.played
	b._refresh()
	b.stepped.emit("check")
	v._catch_up(true)
	await _f(20)
	_expect(v.collapse.played == played, "倒过的房子不会再倒一遍")
	await _view(mid + Vector2(-20, 30), 360, 200, 30)
	await _shot("s3_c_ruins_other_side")
	# ---- saved, the record wiped, read again: the same holes and ruins, nothing falls again
	var holes := v.craters.summary()
	var stages := _stages()
	_expect(b._save("manual"), "存档")
	st.shelled.clear()
	b.traces.fought.clear()
	b._refresh()
	v._catch_up(true)
	await _f(10)
	_expect(v.craters.count() == 0 and v.props.wrecked() == 0, "清掉记录：弹坑和废墟都没了（检查读档真的会重建）")
	b._load(Session.save_name("manual"), "")
	await _f(20)
	_expect(JSON.stringify(v.craters.summary()) == JSON.stringify(holes), "读档以后弹坑一样：%s" % [v.craters.summary()])
	_expect(_stages() == stages and _agree().x == 0, "读档以后被炸塌、烧过的房子一样（塌了%d座）" % v.props.wrecked())
	_expect(v.collapse.played == played, "读档时房子不会再倒一遍")
	await _shot("s3_d_after_load")

	# ---- 2. the push-in on the player's own attack
	var foe: BattleUnit = null
	for x in st.side_units("JP"):
		if x.kind == "infantry" and not x.is_vehicle():
			foe = x
			break
	var A := HexMap.NONE
	var B := HexMap.NONE
	var me: BattleUnit = null
	for x in st.side_units("CN"):
		if x.on_map() and x.kind == "infantry" and x != u:
			me = x
			A = x.cell
			for n in b.map.neighbors(A):
				if b.map.terrain_key(n) != "T" and st.unit_at(n) == null and b.map.can_enter(n, HexMap.Mover.INFANTRY):
					B = n
					break
			if B != HexMap.NONE:
				break
	_expect(me != null and foe != null and B != HexMap.NONE, "找到对阵的两个部队：%s 对 %s" % [me.name if me else "", foe.name if foe else ""])
	await _face_off(me, foe, A, B)
	await _view(b.map.center(A).lerp(b.map.center(B), 0.5) + Vector2(80, 260), 1100, 40, 50)
	var home := _home()
	var cam2 := b.cam.position
	var low := [90.0, 99999.0, false, false]
	var watch := func() -> void:
		while b._busy:
			if v.closing:
				low[0] = minf(low[0], v.pitch)
				low[1] = minf(low[1], v.dist)
				var a2 := v.screen_of(b.map.center(A))
				var b2 := v.screen_of(b.map.center(B))
				var room := Rect2(Vector2.ZERO, Vector2(1920 - Hud.WIDTH, 1080))
				low[2] = low[2] or (room.has_point(a2) and room.has_point(b2) and v.pitch < 30.0)
				low[3] = low[3] or not b.cam.position.is_equal_approx(cam2)
			await process_frame
	_attack(me, foe)
	watch.call()
	var shot_taken := [false]
	var pics := func() -> void:
		while b._busy:
			if v.closing and v.pitch < v.LOW + 1.0 and not shot_taken[0]:
				shot_taken[0] = true
				await _shot("s3_e_pushed_in")
			await process_frame
	pics.call()
	await _measure("推近交战", func() -> bool: return b._busy)
	await _settle()
	_expect(low[0] < 30.0 and low[1] < home[1], "进攻时镜头推近：俯角最低%.0f度（原来%.0f度），最近%.0f（原来%.0f）" % [low[0], home[3], low[1], home[1]])
	_expect(low[2], "推近时两个部队都在画面里")
	_expect(not low[3], "推近时2D地图的镜头没有动")
	_expect(_same_view(home), "打完回到原来的视角，一点不差：%s / %s" % [_home(), home])
	_expect(not v.closing and is_equal_approx(Engine.time_scale, 1.0), "推近结束，时间恢复正常")
	await _shot("s3_f_back")
	# a key cuts it short
	await _face_off(me, foe, A, B)
	await _view(b.map.center(A) + Vector2(-120, 200), 900, -30, 46)
	home = _home()
	_attack(me, foe)
	for i in 300:
		await process_frame
		if v.closing and v.pitch < home[3] - 6.0:
			break
	var was_in := v.closing
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	root.push_input(key)
	await _f(2)
	_expect(was_in and not v.closing and _same_view(home), "推近当中按一下键：马上回到原来的视角")
	await _settle()
	_expect(_same_view(home), "这一仗打完，视角还在原来的地方")
	# the setting off: no push-in
	b.settings.closeups = false
	await _face_off(me, foe, A, B)
	home = _home()
	_attack(me, foe)
	var ever := [false]
	var spy := func() -> void:
		while b._busy:
			ever[0] = ever[0] or v.closing
			await process_frame
	spy.call()
	await _measure("同样的交战，不推近", func() -> bool: return b._busy)
	await _settle()
	_expect(not ever[0] and _same_view(home), "设置里关掉“交战时镜头推近”：镜头不动")
	b.settings.closeups = true
	# the fast animation speed: still pushes in, back to the view; the fastest (no animations): none
	b.settings.speed = 1
	await _face_off(me, foe, A, B)
	home = _home()
	ever[0] = false
	var t1 := Time.get_ticks_msec()
	_attack(me, foe)
	spy.call()
	await _settle()
	_expect(ever[0] and _same_view(home), "动画快速：也推近，回到原来的视角（%.1f秒）" % ((Time.get_ticks_msec() - t1) / 1000.0))
	b.settings.speed = 2
	await _face_off(me, foe, A, B)
	home = _home()
	ever[0] = false
	_attack(me, foe)
	spy.call()
	await _settle()
	_expect(not ever[0] and _same_view(home), "不放动画：不推近")
	b.settings.speed = 0

	# ---- 3. the history film: no 3D view, no push-in
	for f in ["saves/luodian_manual.json", "saves/luodian_auto.json"]:
		DirAccess.remove_absolute("user://" + f)
	View3D.wanted = true
	Session.watch = true
	Session.campaign = false
	change_scene_to_file(Session.FIGHT)
	var film: BattleScreen = await _scene(Session.FIGHT)
	var has3d := false
	for ch in film.get_children():
		has3d = has3d or ch is View3D
	_expect(film.replay != null and not has3d and film.show_.lens == null, "历史经过：只有2D，没有3D样板")
	var fake := {"k": "attack", "id": "x", "target": "y", "at": Vector2i(1, 1), "hit": 5}
	_expect(not film.show_.wants_close(fake, false), "历史经过里不推近")
	View3D.wanted = false
	_finish()


func _finish() -> void:
	print("帧时间（软件绘图，只能互相比较）：", times)
	for f in ["saves/luodian_manual.json", "saves/luodian_auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	print("3D炮击、房子倒塌、交战推近测试：", "全部通过" if ok else "有没通过的")
	SoundDesk.of(self).quit()
