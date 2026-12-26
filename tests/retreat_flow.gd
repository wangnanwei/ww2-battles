extends "res://tests/field_flow.gd"
## The way through the last battle on the screen: menu, films, sources, orders, a whole hurried game, result, closing film.


func _film(name_: String, times: Array) -> void:
	var film := await _scene(Session.OPENING)
	for t: float in times:
		film.set_process(false)
		film.time = t
		film._look(t)
		film._ground.show_view(film._view, film._z)
		for i in 60:
			await process_frame
			if not film._ground.is_loading():
				break
		await _shot("%s_%02d" % [name_, int(t)])
	film.set_process(true)
	film._leave()


func _look_at(b: Node, c: Vector2i, z: float) -> void:
	b.cam.set_view(b.map.center(c), z)


func _run() -> void:
	for f in ["saves/hangzhouwan_manual.json", "saves/hangzhouwan_auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	Session.battle = BattleState.FIRST
	change_scene_to_file(Session.MENU)
	var m := await _scene(Session.MENU)
	await _press(m._buttons["new"])
	await _shot("a_battles")
	await _press(m._buttons["battle_hangzhouwan_1937"])
	await _film("b_film", [3.0, 13.5, 22.0, 31.0, 41.5, 45.5])
	m = await _scene(Session.MENU)
	await _shot("c_choice")
	await _press(m._buttons["ending"])
	await _film("c_end", [3.0, 12.0, 20.5, 28.0, 35.5, 44.0, 54.0, 59.0, 66.0, 73.0])
	m = await _scene(Session.MENU)
	await _shot("c_menu")
	await _press(m._buttons["history"])
	for i in 6:
		await _press(m._buttons["page%d" % i])
		await _shot("d_history%d" % i)
	await _press(m._buttons["back"])
	await _press(m._buttons["new"])
	await _press(m._buttons["battle_hangzhouwan_1937"])
	await _press(m._buttons["course_history"])
	var b := await _scene(Session.FIGHT)
	_expect(b.state is RetreatState, "进了第四场")
	await _shot("e_deploy")
	b.settings.speed = 2
	b.state.level = BattleState.Level.EASY
	await _press(b.hud._buttons["start"])
	await _shot("e_day1")
	await _press(b.hud._buttons["card_ok"])
	var r: RetreatState = b.state
	b.select(r.unit("m88"))
	_look_at(b, r.unit("m88").cell, 0.6)
	await _shot("f_column")
	_expect(not b.hud._buttons["march"].visible, "没接到命令，没有“照常撤退”")
	var bot := RetreatBot.new(r, "plan")
	var marched := false
	var fell := false
	var blown := false
	while r.phase != BattleState.Phase.OVER:
		if not blown:
			for u in r.side_units("CN"):
				if not blown and not r.blow_cells(u).is_empty() and r.is_ferry(r.blow_cells(u)[0]):
					b.select(u)
					b._refresh()
					await _press(b.hud._buttons["blow"])
					_look_at(b, u.cell, 0.6)
					await _shot("g_blow_ask")
					b._on_cell(r.blow_cells(u)[0]) if b.has_method("_on_cell") else b._do(r.blow(u, r.blow_cells(u)[0]), u)
					while b._busy:
						await process_frame
					blown = true
					await _shot("g_blown")
		if not fell:
			for u in r.side_units("CN"):
				if not fell and not r.fall_cells(u).is_empty():
					b.select(u)
					b._refresh()
					_expect(b.hud._buttons["fall"].visible, "挨着日军，可以边打边退")
					await _press(b.hud._buttons["fall"])
					_look_at(b, u.cell, 0.6)
					await _shot("g_fall_ask")
					b._do(r.fall_back(u, r.fall_cells(u)[0]), u)
					while b._busy:
						await process_frame
					fell = r.falling.has(u.id)
					await _shot("g_fell")
		if r.turn >= 9 and not marched:
			b.select(null)
			b._refresh()
			_expect(b.hud._buttons["march"].visible, "接到命令，有“照常撤退”")
			b.cam.set_view(Vector2(4300, 3200), 0.24)
			await _shot("h_order")
			await _press(b.hud._buttons["march"])
			while b._busy:
				await process_frame
			marched = r.side_units("CN").any(func(u: BattleUnit) -> bool: return r.is_main(u) and u.moved)
			await _shot("h_marched")
		if r.turn == 12:
			b._refresh()
			b.cam.set_view(b.map.size * 0.5, b.cam.limits().x)
			await _shot("h_all")
			b.cam.set_view(Vector2(1300, 1500), 0.4)
			await _shot("h_exits")
		bot.play()
		if r.phase == BattleState.Phase.OVER:
			break
		b._refresh()
		b._calm = 0
		b._on_button("end")
		await process_frame
		while b._busy:
			await process_frame
		if b.hud.card_open() and b._result == null:
			if r.turn == 9:
				await _shot("h_card")
			b._on_button("card_ok")
		await ChoiceAnswer.answer(b)
		await process_frame
	if b._result == null:
		b._show_result()
	_expect(marched and fell and blown and b._result != null, "照常撤退、边打边退、毁渡口都用过，打完出结算")
	await _shot("i_result")
	await _press(b._result.buttons["ending"])
	await _scene(Session.OPENING)
	_expect(current_scene._file == "ending.json", "结算以后能看总结")
	print("第四场流程：", "全部通过" if ok else "有没通过的")
	SoundDesk.of(self).quit()
