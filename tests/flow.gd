extends SceneTree
## From the title screen to the result and back, with real mouse input. Pictures go to the folder in SHOTS.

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


func _click(b: Button) -> void:
	await _frames(3)
	var at := b.get_global_rect().get_center()
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.pressed = down
		root.push_input(e, true)
		await process_frame
	await _frames(4)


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


func _run() -> void:
	for f in ["saves/manual.json", "saves/auto.json", "saves/luodian_manual.json", "saves/luodian_auto.json", "saves/dachang_manual.json", "saves/dachang_auto.json", "saves/hangzhouwan_manual.json", "saves/hangzhouwan_auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	change_scene_to_file(Session.MENU)
	var m := await _scene(Session.MENU)
	await create_timer(3.0).timeout
	_expect(SoundDesk.of(self).playing() == "menu", "主菜单有音乐")
	_expect(m._buttons["continue"].disabled, "没有存档时不能继续")
	await _shot("1_menu")
	await _click(m._buttons["settings"])
	await _shot("2_settings")
	await _click(m._buttons["settings_ok"])
	await _click(m._buttons["history"])
	for i in 6:
		await _click(m._buttons["page%d" % i])
		await _shot("3_history%d" % i)
	await _click(m._buttons["back"])
	await _click(m._buttons["new"])
	_expect(m._buttons["battle_luodian_1937"].text.begins_with("选择") and m._buttons["battle_shanghai_1937"].text.begins_with("选择"), "两场战役都能选")
	await _shot("4_battles")
	await _click(m._buttons["battle_shanghai_1937"])
	var film := await _scene(Session.OPENING)
	await create_timer(1.0).timeout
	var k := InputEventKey.new()
	k.keycode = KEY_SPACE
	k.pressed = true
	root.push_input(k)
	m = await _scene(Session.MENU)
	_expect(m._buttons.has("course_early"), "第一次开新战役先放动画，再选路线")
	await _shot("4_choice")
	await _click(m._buttons["course_early"])
	var b := await _scene(Session.FIGHT)
	var st: BattleState = b.state
	_expect(st.is_hypothesis() and st.turns == 20 and st.day() == 13, "提前进攻：13日开始，20回合")
	await _shot("5_deploy")
	await _click(b.hud._buttons["start"])
	await _shot("6_day13")
	for id: String in ["grid", "names", "guns"]:
		await _click(b.hud._buttons[id])
	_expect(not b.over.show_grid and not b.hud._buttons["grid"].button_pressed and not b.over.show_names and not b.hud._buttons["names"].button_pressed, "日期卡片开着时按“六角格”“地名”，按钮和地图一致")
	_expect(b._mode == "" and not b.hud._buttons["guns"].button_pressed, "日期卡片开着时按“重炮”，按钮不会一直亮着")
	for id: String in ["grid", "names"]:
		await _click(b.hud._buttons[id])
	await _click(b.hud._buttons["card_ok"])
	_expect(b.hud._buttons["guns"].disabled, "13日重炮不能开火")
	b.settings.speed = 2
	var bot := TestBot.new(st, "careful", "minor")
	while st.phase != BattleState.Phase.OVER:
		if b.hud.card_open() and b.hud._card.visible:
			await _click(b.hud._buttons["card_ok"])
		bot.play()
		b._refresh()
		if st.phase == BattleState.Phase.OVER:
			b._show_result()
			break
		await _click(b.hud._buttons["end"])
		while b._busy:
			await process_frame
		await ChoiceAnswer.answer(b)
		if st.turn == 6 and st.phase == BattleState.Phase.PLAY:
			await _click(b.hud._buttons["card_ok"]) if b.hud._card.visible else await _frames(1)
			await create_timer(3.0).timeout
			_expect(SoundDesk.of(self).playing() == "night", "夜间换音乐")
			await _shot("7_middle")
			var saved := JSON.stringify(st.to_dict())
			await _click(b.hud._buttons["menu"])
			m = await _scene(Session.MENU)
			_expect(not m._buttons["continue"].disabled, "可以继续上次：" + m._buttons["continue"].text)
			await _click(m._buttons["continue"])
			b = await _scene(Session.FIGHT)
			st = b.state
			_expect(JSON.stringify(st.to_dict()) == saved, "继续以后和离开时一样")
			b.settings.speed = 2
			bot = TestBot.new(st, "careful", "minor")
	await _frames(20)
	_expect(b._result != null and b._result.visible, "结算画面：%s，%s" % [st.result, st.reason])
	await _shot("8_result")
	await _click(b._result.buttons["look"])
	await _click(b.hud._buttons["end"])
	_expect(b._result.visible, "看过战场还能回到结算")
	await _click(b._result.buttons["menu"])
	m = await _scene(Session.MENU)
	await _click(m._buttons["new"])
	await _click(m._buttons["battle_shanghai_1937"])
	_expect(m._buttons.has("course_history"), "第二次不再放动画")
	await _click(m._buttons["course_history"])
	b = await _scene(Session.FIGHT)
	_expect(not b.state.is_hypothesis() and b.state.turns == 18, "历史路线：18回合")
	_expect(b._hint().contains("推定的位置"), "没有调整过：现在是参照史料推定的位置")
	b.state.deploy(b.state.unit("c523"), Vector2i(3, 14))
	b.select(null)
	_expect(b.hud._info.text.contains("已经调整过"), "调整过部署，不再说现在是推定的位置")
	await _click(b.hud._buttons["restore"])
	await _click(b.hud._buttons["start"])
	await _click(b.hud._buttons["card_ok"])
	await _click(b.hud._buttons["save"])
	var hq := Vector2i(6, 15)
	b.state.forts[hq] = {"hp": 2, "max": 2, "side": "CN", "kind": "barricade", "name": "街垒"}
	b.show_.fx._marks.append({p = Vector2.ZERO, r = 50.0, a = 0.0})
	b._refresh()
	_expect(b._hq.texture.resource_path.ends_with("hq_hit.png"), "在攻下的司令部修街垒，大楼仍是破损的样子")
	await _click(b.hud._buttons["load"])
	_expect(b._hq.texture.resource_path.ends_with("hq.png") and not b.units._walls.has(hq) and b.show_.fx._marks.is_empty(), "读取以后，司令部的街垒和弹坑不留在画面上")
	# clicking on and on to skip the enemy's turn must not end the player's next turn as well
	var again := BattleState.load_battle(Session.folder(), 3)
	again.start()
	b.state.from_dict(again.to_dict())
	b._refresh()
	await _click(b.hud._buttons["end"])
	for i in 400:
		if not b._busy:
			break
		b._on_button("end")      # not through _click: on a slow machine its frames take longer than a hurried hand
		await process_frame
	for i in 3:
		b._on_button("end")
		await process_frame
	_expect(b.state.turn == 2 and b.state.phase == BattleState.Phase.PLAY, "连点“跳过日军动画”不会把下一回合也结束掉")
	b.state.from_dict(again.to_dict())
	await create_timer(1.0).timeout
	b.state.turn = 2
	_expect(b._unit_text(b.state.unit("j1")).contains("移动 3"), "夜间，日军步兵的移动力也写成3")
	b.state.turn = 1
	# several pieces of news at the end of a turn are shown together
	b.settings.speed = 2
	b.state.owners["huishan"] = "CN"
	b.state.held["cut"] = 1
	await _click(b.hud._buttons["end"])
	while b._busy:
		await process_frame
	var said: String = b.hud._toast.text
	_expect(said.contains("移动力减1") and said.contains("守住汇山码头"), "回合结束时的几条消息不互相盖住：" + said.replace("\n", " / "))
	await _shot("9_news")
	# a game saved by the program of the first version goes on from the menu
	DirAccess.remove_absolute("user://saves/manual.json")
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://tests/golden/saves/held.json"), ProjectSettings.globalize_path("user://saves/auto.json"))
	change_scene_to_file(Session.MENU)
	m = await _scene(Session.MENU)
	await _click(m._buttons["continue"])
	b = await _scene(Session.FIGHT)
	_expect(b.state.turn == 17 and b.state.level == 0 and b.hud._buttons["stop"].visible, "旧版的存档能继续，已经得到的胜利还在")
	await _shot("a_old_save")
	for f in ["saves/manual.json", "saves/auto.json", "saves/luodian_manual.json", "saves/luodian_auto.json", "saves/dachang_manual.json", "saves/dachang_auto.json", "saves/hangzhouwan_manual.json", "saves/hangzhouwan_auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	print("流程测试：", "全部通过" if ok else "有没通过的")
	change_scene_to_file(Session.MENU)
	m = await _scene(Session.MENU)
	await _click(m._buttons["quit"])
