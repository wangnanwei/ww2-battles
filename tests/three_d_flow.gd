extends SceneTree
## The 3D sample of the Luodian battle (scripts/ui/view3d/): opened from the menu, seen far, normal, close and turned,
## by day and by night; a unit chosen, moved and sent to attack with the mouse on the 3D view; the Japanese turn; the
## same game switched to 2D and back without losing anything; then played on to the end, and the result.
## Pictures go to SHOTS; frame times are printed (software drawing here: compare them only with each other).
## XDG_DATA_HOME=/tmp/xdg_td SHOTS=/tmp/td timeout 1500 xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/three_d_flow.gd

var ok := true
var times := {}


func _init() -> void:
	_run.call_deferred()


func _expect(good: bool, what: String) -> void:
	ok = ok and good
	print("通过  " if good else "没通过  ", what)


func _shot(n: String) -> void:
	for i in 4:
		await process_frame
	if OS.get_environment("SHOTS") != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + n + ".png")


func _press(b: Button) -> void:
	for i in 3:
		await process_frame
	_expect(b.is_visible_in_tree() and not b.disabled, "可以按“%s”" % b.text)
	b.pressed.emit()
	for i in 3:
		await process_frame


func _scene(file: String) -> Node:
	for i in 400:
		await process_frame
		if current_scene and current_scene.scene_file_path == file and current_scene.is_node_ready():
			break
	for i in 10:
		await process_frame
	_expect(current_scene.scene_file_path == file, "到了画面 " + file.get_file())
	return current_scene


## A real click of the mouse on the screen, through the panel and the 3D view as the player's would go.
func _click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	root.push_input(m)
	await process_frame
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.position = at
		e.global_position = at
		e.button_mask = (MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if down else 0
		root.push_input(e)
		await process_frame
	for i in 2:
		await process_frame


func _view(v: View3D, at: Vector2, dist: float, yaw_deg: float, pitch: float) -> void:
	v.focus = at
	v.dist = dist
	v.yaw = deg_to_rad(yaw_deg)
	v.pitch = pitch
	v._place()
	for i in 80:
		await process_frame
		if not v.ground.is_loading():
			break


## The mean and the slowest of `n` frames, in milliseconds.
func _frames(name_: String, n := 12) -> void:
	await process_frame
	var all: Array[float] = []
	for i in n:
		var t := Time.get_ticks_usec()
		await process_frame
		all.append((Time.get_ticks_usec() - t) / 1000.0)
	var mean := 0.0
	for x in all:
		mean += x
	mean /= all.size()
	times[name_] = [mean, all.max()]
	print("帧时间  %s：平均 %.0f 毫秒，最慢 %.0f 毫秒" % [name_, mean, all.max()])


func _close_cards(b: BattleScreen) -> void:
	for i in 60:
		await ChoiceAnswer.answer(b)
		if b.memorial:
			b.memorial.close()
		elif b.hud.card_shown():
			b._on_button("card_ok")
		else:
			break
		await process_frame


func _run() -> void:
	for f in ["saves/luodian_manual.json", "saves/luodian_auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	Session.battle = "luodian_1937"
	change_scene_to_file(Session.MENU)
	var m := await _scene(Session.MENU)
	_expect(not View3D.wanted, "主菜单：默认是2D")
	m._open(m._choice_page())
	_expect(m._buttons.has("three_d"), "罗店的开局页有“3D样板”")
	await _press(m._buttons["three_d"])
	var b: BattleScreen = await _scene(Session.FIGHT)
	var v: View3D = null
	for c in b.get_children():
		if c is View3D:
			v = c
	_expect(v != null, "罗店战场上有3D样板")
	for i in 600:
		await process_frame
		if v.on and v.built:
			break
	_expect(v.on and v.cam.current and not b._world.visible, "从菜单进来直接是3D")
	_expect(b.state.phase == BattleState.Phase.DEPLOY, "战前部署")
	var town := b.map.place("luodian")["pos"] as Vector2
	# ---- the deployment, from far, normal, close and turned
	await _view(v, Vector2(5000, 4300), 8800, 0, 58)
	await _frames("远（整张地图）")
	await _shot("3d_a_far")
	await _view(v, town, 1600, 0, 52)
	await _frames("中（几个格子）")
	await _shot("3d_b_normal")
	await _view(v, town + Vector2(60, 40), 420, 25, 36)
	await _frames("近（看清人）")
	await _shot("3d_c_close")
	await _view(v, town, 1300, 140, 46)
	await _shot("3d_d_turned")
	b.settings.speed = 0
	await _press(b.hud._buttons["start"])
	await _close_cards(b)
	_expect(b.state.phase == BattleState.Phase.PLAY and b.state.turn == 1, "开始战役，第1回合")
	# ---- choose a unit with the mouse on the 3D view, and move it with the right button
	var u: BattleUnit = null
	for x in b.state.side_units(BattleState.PLAYER):
		if x.on_map() and not b.state.reach(x).is_empty() and b.state.reach(x).keys().any(func(c: Vector2i) -> bool: return c != x.cell and b.state.can_stop(b.state.reach(x), c)):
			u = x
			break
	_expect(u != null, "有能走的中国部队")
	await _view(v, b.map.center(u.cell), 1500, 0, 52)
	await _click(v.screen_of(b.map.center(u.cell), 8.0))
	_expect(b.over.selected == u.id, "在3D画面上左键点中“%s”" % u.name)
	var to := HexMap.NONE
	var best := -1
	var free := Rect2(320, 220, 1100, 760)         # clear of the panel and the buttons
	for c: Vector2i in b.over.marks:
		if b.over.marks[c] in ["go", "stop"] and free.has_point(v.screen_of(b.map.center(c), 3.0)):
			var d := b.map.distance(c, u.cell)
			if d > best and d <= 2:
				best = d
				to = c
	_expect(to != HexMap.NONE, "能走到的格子标在地上")
	var mp := v.screen_of(b.map.center(to), 3.0)
	var hover := InputEventMouseMotion.new()
	hover.position = mp
	hover.global_position = mp
	root.push_input(hover)
	for i in 3:
		await process_frame
	_expect(b.over.hover == to and b.over.route.size() >= 2, "指着格子时显示路线")
	await _shot("3d_e_selected")
	var t0 := Time.get_ticks_msec()
	Engine.time_scale = 0.08
	await _click(mp, MOUSE_BUTTON_RIGHT)
	await _shot("3d_f_walking")
	Engine.time_scale = 1.0
	while b._busy:
		await process_frame
	await _close_cards(b)
	_expect(u.cell == to, "右键下命令，部队走到了（%d毫秒）" % (Time.get_ticks_msec() - t0))
	for i in 4:
		await process_frame
	_expect(v.troops.squad(u.id).cell == to and not v.troops.is_walking(u.id), "3D的兵也走到了")
	# ---- an attack: a unit put next to the Japanese for the test, the order given with the mouse
	var a: BattleUnit = null
	var foe: BattleUnit = null
	for x in b.state.side_units(BattleState.PLAYER):
		if x.on_map() and not x.acted and x != u and x.strength >= 6:
			a = x
			break
	for y in b.state.side_units(BattleState.ENEMY):
		if y.on_map() and y.strength > 0:
			for c in b.map.neighbors(y.cell):
				if b.map.can_enter(c, HexMap.Mover.INFANTRY) and b.state.unit_at(c) == null and b.map.terrain_key(c) in ["A", "V", "R", "D"]:
					foe = y
					b.state.put(a, c)
					break
		if foe:
			break
	_expect(a != null and foe != null, "为了测试，把“%s”放到日军“%s”旁边" % [a.name if a else "", foe.name if foe else ""])
	b._refresh()
	v.troops.sync(true)
	await _view(v, (b.map.center(a.cell) + b.map.center(foe.cell)) * 0.5, 700, 20, 40)
	await _click(v.screen_of(b.map.center(a.cell), 8.0))
	_expect(b.over.selected == a.id and b.over.marks.get(foe.cell, "") == "hit", "选中它，日军格子上有进攻标记")
	await _shot("3d_g_target")
	var foe_before := foe.strength
	await _click(v.screen_of(b.map.center(foe.cell), 6.0), MOUSE_BUTTON_RIGHT)
	_expect(b._asked_cell == foe.cell, "右键点日军：先看预计损失")
	await _shot("3d_h_forecast")
	var men_before := v.troops.standing(foe.id)
	Engine.time_scale = 0.12
	await _click(v.screen_of(b.map.center(foe.cell), 6.0), MOUSE_BUTTON_RIGHT)
	for i in 3:
		await process_frame
	await _shot("3d_i_fire")
	for i in 6:
		await process_frame
	await _shot("3d_j_fire2")
	Engine.time_scale = 1.0
	while b._busy:
		await process_frame
	for i in 6:
		await process_frame
	await _shot("3d_k_after")
	_expect(foe.strength < foe_before or a.strength < 10, "打了一仗：日军 %d → %d" % [foe_before, foe.strength])
	_expect(v.troops.standing(foe.id) <= men_before, "3D的日军少了人：%d → %d" % [men_before, v.troops.standing(foe.id)])
	await _close_cards(b)
	# ---- the Japanese turn, watched in 3D
	var saved := JSON.stringify(b.state.to_dict())
	await _view(v, town, 1900, 0, 52)
	b._on_button("end")
	var shot_in_turn := false
	for i in 4000:
		await process_frame
		if not shot_in_turn and b.state.phase == BattleState.Phase.ENEMY and v.fx.busy():
			await _shot("3d_l_enemy_turn")
			shot_in_turn = true
		if not b._busy and b.state.phase != BattleState.Phase.ENEMY:
			break
	_expect(b.state.turn == 2 and b.state.phase == BattleState.Phase.PLAY, "日军行动完，第2回合")
	await _close_cards(b)
	_expect(b.state.is_night(), "第2回合是夜里")
	# ---- the night
	await _view(v, town, 1600, 0, 52)
	await _frames("中，夜里")
	await _shot("3d_m_night")
	await _view(v, town + Vector2(60, 40), 520, -30, 38)
	await _shot("3d_n_night_close")
	await _view(v, Vector2(5000, 4300), 8800, 0, 58)
	await _shot("3d_o_night_far")
	# ---- the same game in 2D and back
	saved = JSON.stringify(b.state.to_dict())
	await _view(v, town, 1600, 0, 52)
	await _press(v._toggle)
	for i in 6:
		await process_frame
	_expect(not v.on and b._world.visible and not v.visible and not v.cam.current, "切到2D")
	_expect(JSON.stringify(b.state.to_dict()) == saved, "切换没有改动这一局")
	var c2 := b.cam.position - Vector2(Hud.WIDTH * 0.5 / b.cam.zoom.x, 0)
	_expect(c2.distance_to(town) < 400.0, "2D地图停在同一个地方")
	await _shot("3d_p_back_in_2d")
	for i in 6:                 # the 2D camera may still be flying to the next unit
		await process_frame
	b.cam.set_view(b.map.center(u.cell) + Vector2(Hud.WIDTH * 0.5 / 0.5, 0), 0.5)
	var seen := b.cam.position - Vector2(Hud.WIDTH * 0.5 / b.cam.zoom.x, 0)
	await _press(v._toggle)
	for i in 6:
		await process_frame
	_expect(v.on and not b._world.visible and v.focus.distance_to(seen) < 120.0, "切回3D，看着2D刚才看的地方")
	_expect(JSON.stringify(b.state.to_dict()) == saved, "来回切换，这一局没有变")
	await _shot("3d_q_again_3d")
	# ---- on to the end of the battle, quickly
	b.settings.speed = 2
	await _view(v, town, 1400, 0, 52)
	var turns := 0
	while b.state.phase != BattleState.Phase.OVER and turns < 40:
		while Time.get_ticks_msec() < b._calm:          # a hurried second press is ignored, as for the player
			await process_frame
		b._on_button("end")
		for i in 4000:
			await process_frame
			if not b._busy:
				break
		await _close_cards(b)
		turns += 1
	_expect(b.state.phase == BattleState.Phase.OVER, "打完了（%d回合）" % b.state.turn)
	for i in 10:
		await process_frame
	_expect(b._result != null and b._result.visible and v.on, "在3D里出结算")
	await _shot("3d_r_result")
	b._on_result("look")
	await _view(v, town, 2400, 30, 50)
	await _shot("3d_s_last_look")
	b._on_result("review")
	for i in 10:
		await process_frame
	_expect(b.review != null and not v.on and b._world.visible and v._toggle.disabled, "战后复盘在2D地图上看")
	b.review.close()
	for i in 6:
		await process_frame
	_expect(b.review == null and not v._toggle.disabled, "关了复盘，又能切到3D")
	print("帧时间（软件绘图，只能互相比较）：", times)
	for f in ["saves/luodian_manual.json", "saves/luodian_auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	print("3D样板流程测试：", "全部通过" if ok else "有没通过的")
	SoundDesk.of(self).quit()
