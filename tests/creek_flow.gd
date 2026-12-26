extends "res://tests/field_flow.gd"
## The way through the third battle on the screen: menu, film, sources, orders, a whole hurried game, result.


func _run() -> void:
	for f in ["saves/dachang_manual.json", "saves/dachang_auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	Session.battle = BattleState.FIRST
	change_scene_to_file(Session.MENU)
	var m := await _scene(Session.MENU)
	await _press(m._buttons["new"])
	await _shot("a_battles")
	await _press(m._buttons["battle_dachang_1937"])
	var film := await _scene(Session.OPENING)
	for t: float in [3.0, 12.0, 22.0, 31.0, 40.5, 44.0]:
		film.set_process(false)
		film.time = t
		film._look(t)
		film._ground.show_view(film._view, film._z)
		for i in 60:
			await process_frame
			if not film._ground.is_loading():
				break
		await _shot("b_film_%02d" % int(t))
	film.set_process(true)
	film._leave()
	m = await _scene(Session.MENU)
	await _shot("c_choice")
	await _press(m._buttons["back"])
	await _press(m._buttons["back"])
	await _press(m._buttons["history"])
	for i in 6:
		await _press(m._buttons["page%d" % i])
		await _shot("d_history%d" % i)
	await _press(m._buttons["back"])
	await _press(m._buttons["new"])
	await _press(m._buttons["battle_dachang_1937"])
	await _press(m._buttons["course_history"])
	var b := await _scene(Session.FIGHT)
	_expect(b.state is CreekState, "进了第三场")
	await _shot("e_deploy")
	b.settings.speed = 2
	b.state.level = BattleState.Level.EASY
	await _press(b.hud._buttons["start"])
	await _shot("e_day1")
	await _press(b.hud._buttons["card_ok"])
	b.select(b.state.unit("c55"))
	await _shot("f_unit")
	b._ask_attack(b.state.unit("c55"), b.state.unit("jt1"))
	await _shot("f_ask")
	b._forget()
	b.cam.set_view(b.map.center(Vector2i(17, 4)), 0.6)
	await _shot("f_pontoon")
	var bot := CreekBot.new(b.state, "plan")
	var pushed := false
	while b.state.phase != BattleState.Phase.OVER:
		if b.state.can_push() and b.state.turn == 12:
			b.select(null)
			b._refresh()
			await _press(b.hud._buttons["push"])
			_expect(b.state.push_turn == 0, "第一下只是提醒")
			await _press(b.hud._buttons["push"])
			while b._busy:
				await process_frame
			_expect(b.state.pushing() and b.hud._buttons["guns"].visible, "总反攻下令，重炮能用")
			pushed = true
			await _shot("g_push")
		if b.state.turn == 9 or b.state.turn == 18:
			b._refresh()
			b.cam.set_view(b.map.size * 0.5, b.cam.limits().x)
			await _shot("h_turn%d" % b.state.turn)
		if b.state.turn == 18:
			b.cam.set_view(Vector2(4600, 9400), 0.3)
			await _shot("h_exits")
		bot.play()
		if b.state.phase == BattleState.Phase.OVER:
			break
		b._refresh()
		b._calm = 0
		b._on_button("end")
		await process_frame
		while b._busy:
			await process_frame
		if b.state.turn == 9:
			await _shot("h_pause")
		if b.hud.card_open() and b._result == null:
			b._on_button("card_ok")
		await ChoiceAnswer.answer(b)
		await process_frame
	if b._result == null:
		b._show_result()
	_expect(pushed and b._result != null, "打完，出结算")
	await _shot("i_result")
	await _press(b._result.buttons["last"])
	await _scene(Session.LAST)
	print("第三场流程：", "全部通过" if ok else "有没通过的")
	SoundDesk.of(self).quit()
