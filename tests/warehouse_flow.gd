extends "res://tests/field_flow.gd"
## The Sihang Warehouse on the screen, from the menu to the end card.


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	Session.battle = "dachang_1937"
	change_scene_to_file(Session.MENU)
	var m := await _scene(Session.MENU)
	await _press(m._buttons["new"])
	await _shot("s_choice")
	await _press(m._buttons["last"])
	var w := await _scene(Session.LAST)
	await _shot("s_how")
	await _press(w.buttons["ok"])
	await _shot("s_day")
	await _press(w.buttons["ok"])
	await _shot("s_ready")
	w.click(w._pieces["k2"].position + Vector2(0, -30))
	_expect(w.picked == "k2", "点人能选中")
	await _shot("s_pick")
	w.click(Vector2(700, 610))
	_expect(w.state.post["k2"] == "west" and w.picked == "", "点位置能调过去")
	await create_timer(0.5).timeout
	w._end()
	await create_timer(1.6).timeout
	await _shot("s_fight")
	while w.busy:
		await process_frame
	await _press(w.buttons["ok"])
	for i in 6:
		if w.state.result != "":
			break
		w.settings.speed = 0 if w.state.turn in [3, 7] else 2
		w.state.place("k1", "north")
		w.state.place("k2", "west")
		w.state.place("k3", "inside" if w.state.turn == 6 else "gate" if w.state.turn == 5 else "west")
		w._arrange()
		w._update()
		if w.state.turn == 5:
			await _shot("s_flag")
		w._end()
		if w.settings.speed == 0:
			await create_timer(0.9).timeout
			await _shot("s_guns%d" % w.state.turn)
		while w.busy:
			await process_frame
		if w.state.result == "":
			await _press(w.buttons["ok"])
	if w.state.result == "":
		w.settings.speed = 0
		w.state.place("k3", "inside")
		w._arrange()
		w._update()
		await _shot("s_last")
		w._end()
		while w.busy:
			await create_timer(2.0).timeout
			await _shot("s_cross")
	_expect(w.state.result != "" and w.buttons["home"].is_visible_in_tree(), "打完有结尾：" + w.state.result)
	await _shot("s_end")
	await _press(w.buttons["home"])
	await _scene(Session.MENU)
	print("四行仓库流程：", "全部通过" if ok else "有没通过的")
	SoundDesk.of(self).quit()
