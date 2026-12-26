extends SceneTree
## Opens the real game, plays it with real mouse input and saves pictures to the folder in SHOTS.

var s: Node


func _init() -> void:
	_run.call_deferred()


func _wait(sec := 0.0) -> void:
	var t := Time.get_ticks_msec() + int(sec * 1000)
	for i in 900:
		await process_frame
		if i > 5 and Time.get_ticks_msec() >= t and not s.ground.is_loading() and not s._busy:
			break
	await process_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + n + ".png")


func _click(at: Vector2, right := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
		e.button_mask = (MOUSE_BUTTON_MASK_RIGHT if right else MOUSE_BUTTON_MASK_LEFT) if down else 0
		e.pressed = down
		root.push_input(e, true)
		await process_frame


func _hover(at: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	root.push_input(m, true)


func _on_screen(c: Vector2i) -> Vector2:
	return (s.map.center(c) - s.cam.visible_rect().position) * s.cam.zoom.x


func _button(id: String) -> void:
	var b: Button = s.hud._buttons[id]
	await _click(b.get_global_rect().get_center())


func _expect(ok: bool, what: String) -> void:
	print("通过  " if ok else "没通过  ", what)


func _center(c: Vector2i, z := 0.5) -> void:
	s.cam.set_view(s.map.center(c) + Vector2(190.0 / z, 0), z)
	await _wait()


func _run() -> void:
	DirAccess.remove_absolute("user://saves/manual.json")
	DirAccess.remove_absolute("user://settings.cfg")
	s = load("res://scenes/battle_map.tscn").instantiate()
	root.add_child(s)
	await _wait()
	var st: BattleState = s.state
	st.rng.seed = 5
	await _shot("1_deploy")
	await _click(s.hud._levels[2].get_global_rect().get_center())
	_expect(st.level == BattleState.Level.HARD, "选困难")
	await _click(s.hud._levels[1].get_global_rect().get_center())
	await _button("start")
	await _button("card_ok")
	st.mines.clear()
	# walk up and attack
	var u := st.unit("c527")
	await _center(Vector2i(6, 11))
	await _click(_on_screen(u.cell))
	var to := Vector2i(6, 11)
	_expect(s.over.marks.get(to, "") == "stop", "爱国女校可以走到，要停下")
	await _click(_on_screen(to), true)
	await _wait(0.5)
	_expect(u.cell == to and st.owners["aiguo"] == "CN", "占领爱国女校")
	var foe := st.unit("j1")
	_expect(s.over.marks.get(foe.cell, "") == "hit", "日军第1大队可以进攻")
	await _click(_on_screen(foe.cell), true)
	await _wait(0.3)
	_expect(s.hud._ask.visible and foe.strength == 10, "先显示预测，不直接打")
	await _shot("2_forecast")
	await _button("ask_no")
	_expect(not s.hud._ask.visible and not u.acted, "取消")
	await _click(_on_screen(foe.cell), true)
	await _wait(0.2)
	_click(s.hud._buttons["ask_yes"].get_global_rect().get_center())
	await _wait_time(0.75)
	await _shot("3_fight")
	await _wait(0.5)
	_expect(u.acted and foe.strength < 10, "进攻，日军剩 %d，我军剩 %d" % [foe.strength, u.strength])
	# heavy guns with an observer
	await _button("guns")
	_expect(s._mode == "guns" and s.over.marks.size() >= 9, "重炮选目标")
	await _wait()
	await _click(_on_screen(foe.cell), true)
	await _wait(0.3)
	await _shot("4_guns")
	var before := foe.strength
	_click(s.hud._buttons["ask_yes"].get_global_rect().get_center())
	await _wait_time(1.75)
	await _shot("5_shells")
	await _wait(0.5)
	_expect(st.guns_left == 1 and foe.strength < before, "重炮开火，还剩1次")
	# engineers
	var w := st.unit("c523")
	await _center(w.cell)
	await _click(_on_screen(w.cell))
	await _button("lay")
	_expect(s._mode == "lay" and s.over.marks.size() > 2, "选埋雷的格子")
	await _click(_on_screen(Vector2i(4, 14)), true)
	await _wait(0.5)
	_expect(st.mines_left == 5 and st.mines.has(Vector2i(4, 14)), "埋地雷")
	var v := st.unit("c524")
	await _center(v.cell)
	await _click(_on_screen(v.cell))
	await _button("build")
	await _wait(0.5)
	_expect(not st.fort_for(v.cell, "CN").is_empty(), "修街垒")
	await _shot("6_works")
	# the enemy's turn with all effects, timed
	var t0 := Time.get_ticks_msec()
	_click(s.hud._buttons["end"].get_global_rect().get_center())
	await _wait_time(7.0)
	await _shot("7_enemy")
	while s._busy:
		await process_frame
	_expect(st.turn == 2 and st.phase == BattleState.Phase.PLAY, "日军行动完，进入夜间，用时 %.0f 秒" % ((Time.get_ticks_msec() - t0) / 1000.0))
	await _wait(0.8)
	await _shot("8_night")
	await _button("save")
	var saved := st.to_dict()
	# settings
	await _button("settings")
	await _wait()
	await _shot("9_settings")
	s.settings.speed = 2
	await _button("settings_ok")
	# the rest of the game by the test player, turns ended with the real button
	var bot := TestBot.new(st, "careful", "minor")
	var ruins := false
	while st.phase != BattleState.Phase.OVER:
		if s.hud.card_open():
			await _button("card_ok")
		bot.play()
		s._refresh()
		if st.phase == BattleState.Phase.OVER:
			s._show_result()
			break
		if st.turn == 11:
			for c in st.shelled:
				if st.map.terrain_key(c) == "L" and not ruins:
					ruins = true
					st.shelled[c] = 3
					s._refresh()
					await _center(c, 0.55)
					await _wait(0.8)
					await _shot("10_ruins")
			s.cam.set_view(Vector2(4700, 4300), 0.2)
			await _wait()
			await _shot("11_mid")
		await _button("end")
		while s._busy:
			await process_frame
		await ChoiceAnswer.answer(s)
	await _wait(0.5)
	_expect(s._result.visible, "分出胜负：%s，%s" % [st.result, st.reason])
	await _shot("12_result")
	await _click(s._result.buttons["look"].get_global_rect().get_center())
	await _button("load")
	_expect(JSON.stringify(st.to_dict()) == JSON.stringify(saved), "结束后读取第2回合的存档")
	DirAccess.remove_absolute("user://settings.cfg")
	SoundDesk.of(self).quit()


func _wait_time(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout
