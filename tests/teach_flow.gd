extends SceneTree
## The guided first turns of the first battle, played with real mouse input. Pictures go to the folder in SHOTS.

var ok := true


func _init() -> void:
	_run.call_deferred()


func _frames(n := 8) -> void:
	for i in n:
		await process_frame


func _shot(n: String) -> void:
	await _frames(4)
	if OS.get_environment("SHOTS") != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + n + ".png")


func _press(at: Vector2, right := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
		e.button_mask = (MOUSE_BUTTON_MASK_RIGHT if right else MOUSE_BUTTON_MASK_LEFT) if down else 0
		e.pressed = down
		root.push_input(e, true)
		await process_frame
	await _frames(4)


func _click(b: Button) -> void:
	await _frames(3)
	await _press(b.get_global_rect().get_center())


## Left: choose; right: move or attack there.
func _cell(b: BattleScreen, c: Vector2i, right := false) -> void:
	await create_timer(1.2).timeout          # the camera may still be flying
	await _press(b._cell_on_screen(c).get_center(), right)


func _expect(good: bool, what: String) -> void:
	ok = ok and good
	print("通过  " if good else "没通过  ", what)


func _scene(file: String) -> Node:
	for i in 400:
		await process_frame
		if current_scene and current_scene.scene_file_path == file and current_scene.is_node_ready():
			break
	await _frames(20)
	_expect(current_scene.scene_file_path == file, "到了画面 " + file.get_file())
	return current_scene


func _wait_idle(b: BattleScreen) -> void:
	for i in 2000:
		if not b._busy:
			break
		await process_frame
	await _frames(6)


func _run() -> void:
	for f in ["saves/manual.json", "saves/auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	var set := GameSettings.new()
	set.seen.append(BattleState.FIRST)       # the film is tested elsewhere
	set.speed = 1
	set.save()
	Session.battle = BattleState.FIRST
	change_scene_to_file(Session.MENU)
	var m := await _scene(Session.MENU)
	await _click(m._buttons["new"])
	await _click(m._buttons["battle_shanghai_1937"])
	_expect(m._buttons.has("teach") and m._buttons["teach"].button_pressed, "第一次玩：选路线的页面上“边打边教”是开着的")
	await _shot("t1_choice")
	await _click(m._buttons["course_history"])
	var b: BattleScreen = await _scene(Session.FIGHT)
	var t := b.tutorial
	_expect(t != null and t.at == 0, "教学开始")
	await _shot("t2_hello")
	await _click(t._ok)
	_expect(t._step()["wait"] == "start", "第二步：按开始")
	await _shot("t3_start")
	await _click(b.hud._buttons["start"])
	await _frames(10)
	_expect(t._step()["wait"] == "card", "开始以后：讲日期卡片")
	await _click(b.hud._buttons["card_ok"])
	await _frames(10)
	_expect(t._step()["wait"] == "select", "然后选528团")
	await _shot("t4_select")
	var u := b.state.unit("c528")
	await _cell(b, u.cell)
	_expect(b.over.selected == "c528" and t._step()["wait"] == "beside", "点了528团，下一步：走到日军旁边")
	await _shot("t5_beside")
	# a wrong move first: the guide tells how to take it back
	var r := b.state.reach(u)
	var wrong := HexMap.NONE
	for c in r:
		if b.state.can_stop(r, c) and not r[c]["stop"]:
			wrong = c
			break
	await _cell(b, wrong, true)
	await _wait_idle(b)
	await create_timer(0.4).timeout
	_expect(t._text.text.contains("撤销移动"), "走错了：提示撤销")
	await _shot("t6_stuck")
	await _click(b.hud._buttons["undo"])
	await _frames(6)
	b.select(u)
	await _cell(b, Vector2i(6, 11), true)
	await _wait_idle(b)
	await create_timer(0.4).timeout
	_expect(b.state.owners["aiguo"] == "CN" and t._step()["wait"] == "attack", "走进爱国女校，占领了；下一步：进攻")
	await _shot("t7_attack")
	var foe := t._foe()
	await _cell(b, foe.cell, true)
	_expect(b._asked_cell == foe.cell, "点日军：先看预计损失")
	await _shot("t8_forecast")
	await _cell(b, foe.cell, true)
	await _wait_idle(b)
	await create_timer(0.4).timeout
	_expect(u.acted and t._step()["wait"] == "guns_mode", "进攻以后：叫重炮")
	await _click(b.hud._buttons["guns"])
	await _frames(6)
	_expect(t._step()["wait"] == "guns", "按了重炮：点目标")
	await _shot("t9_guns")
	foe = t._foe()
	var left := b.state.guns_left
	if foe:
		await _cell(b, foe.cell, true)
		await _cell(b, foe.cell, true)
		await _wait_idle(b)
	await create_timer(0.4).timeout
	_expect(b.state.guns_left == left - 1 and t._step()["wait"] == "ok", "重炮开了火，说明别的部队")
	await _shot("t10_others")
	await _click(t._ok)
	_expect(t._step()["wait"] == "end", "然后结束回合")
	await _click(b.hud._buttons["end"])
	await _frames(4)
	_expect(t._step()["wait"] == "play", "日军行动时，说明正在行动")
	await _wait_idle(b)
	if b.hud._card.visible:
		await _click(b.hud._buttons["card_ok"])
	await create_timer(0.6).timeout
	_expect(b.state.turn == 2 and t._step()["wait"] == "ok", "第二回合：讲夜间")
	await _shot("t11_night")
	await _click(t._ok)
	_expect(t._step().get("button", "") == "goals", "讲目标一栏")
	await _shot("t12_goals")
	await _click(t._ok)
	_expect(t._step()["wait"] == "end", "自己指挥一回合")
	await _click(b.hud._buttons["end"])
	await _wait_idle(b)
	if b.hud._card.visible:
		await _click(b.hud._buttons["card_ok"])
	await create_timer(0.6).timeout
	_expect(t._box.visible and t._ok.text == "开始自己指挥", "最后一步：教学结束")
	await _shot("t13_bye")
	await _click(t._ok)
	await _frames(4)
	_expect(not is_instance_valid(t) and GameSettings.new().taught, "教学结束，记住已经教过")
	# the next time the switch is off, and a skipped guide counts as taught
	change_scene_to_file(Session.MENU)
	m = await _scene(Session.MENU)
	await _click(m._buttons["new"])
	await _click(m._buttons["battle_shanghai_1937"])
	_expect(not m._buttons["teach"].button_pressed, "教过以后，“边打边教”默认关上")
	await _click(m._buttons["teach"])
	await _click(m._buttons["course_early"])
	b = await _scene(Session.FIGHT)
	t = b.tutorial
	_expect(t != null, "可以再打开教学")
	await _click(t._ok)
	await _click(b.hud._buttons["start"])
	await _click(b.hud._buttons["card_ok"])
	await create_timer(0.4).timeout
	u = b.state.unit("c528")
	await _cell(b, u.cell)
	await _cell(b, Vector2i(6, 11), true)
	await _wait_idle(b)
	await create_timer(0.4).timeout
	foe = t._foe()
	await _cell(b, foe.cell, true)
	await _cell(b, foe.cell, true)
	await _wait_idle(b)
	await create_timer(0.4).timeout
	_expect(t._alt and t._text.text.contains("14日白天起"), "提前进攻：13日没有重炮，换成说明")
	await _shot("t14_early_guns")
	await _click(t._ok)
	_expect(t._step()["wait"] == "ok" and not t._alt, "跳过叫重炮那两步")
	await _click(t._skip)
	await _frames(4)
	_expect(not is_instance_valid(b.tutorial), "跳过教学")
	for f in ["saves/manual.json", "saves/auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	print("教学流程：", "全部通过" if ok else "有没通过的")
	change_scene_to_file(Session.MENU)
	m = await _scene(Session.MENU)
	await _click(m._buttons["quit"])
