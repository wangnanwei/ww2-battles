extends SceneTree
## The way through the second battle: menu, film, choice, fight, leaving and going on, sources. Pictures go to SHOTS.

var ok := true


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
	for i in 4:
		await process_frame
	_expect(b.is_visible_in_tree() and not b.disabled, "可以按“%s”" % b.text)
	b.pressed.emit()
	for i in 4:
		await process_frame


func _scene(file: String) -> Node:
	for i in 400:
		await process_frame
		if current_scene and current_scene.scene_file_path == file and current_scene.is_node_ready():
			break
	for i in 20:
		await process_frame
	_expect(current_scene.scene_file_path == file, "到了画面 " + file.get_file())
	return current_scene


func _run() -> void:
	for f in ["saves/manual.json", "saves/auto.json", "saves/luodian_manual.json", "saves/luodian_auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	Session.battle = BattleState.FIRST
	change_scene_to_file(Session.MENU)
	var m := await _scene(Session.MENU)
	await _press(m._buttons["new"])
	await _shot("a_battles")
	await _press(m._buttons["battle_luodian_1937"])
	var film := await _scene(Session.OPENING)
	for t: float in [3.0, 11.0, 20.0, 29.0, 36.5, 39.5]:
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
	_expect(m._buttons.has("course_early") and Session.battle == "luodian_1937", "看完动画，选路线")
	await _shot("c_choice")
	await _press(m._buttons["back"])
	await _press(m._buttons["back"])
	await _shot("c_menu")
	await _press(m._buttons["history"])
	for i in 6:
		await _press(m._buttons["page%d" % i])
		await _shot("d_history%d" % i)
	await _press(m._buttons["back"])
	await _press(m._buttons["new"])
	await _press(m._buttons["battle_luodian_1937"])
	await _press(m._buttons["course_early"])
	var b := await _scene(Session.FIGHT)
	_expect(b.state is FieldState and b.state.is_hypothesis() and b.state.forts.size() == 3, "提前设防：3处战壕")
	await _shot("e_early")
	b.settings.speed = 2
	await _press(b.hud._buttons["start"])
	await _press(b.hud._buttons["card_ok"])
	await _press(b.hud._buttons["end"])
	while b._busy:
		await process_frame
	_expect(b.state.turn == 2, "日军行动完")
	await _press(b.hud._buttons["card_ok"])
	var saved := JSON.stringify(b.state.to_dict())
	await _press(b.hud._buttons["menu"])
	m = await _scene(Session.MENU)
	Session.battle = BattleState.FIRST          # as after starting the program again
	await _press(m._buttons["continue"])
	b = await _scene(Session.FIGHT)
	_expect(b.state.battle == "luodian_1937" and JSON.stringify(b.state.to_dict()) == saved, "继续以后和离开时一样")
	_expect(not SaveFile.exists("auto"), "没有碰第一场的存档")
	await _press(b.hud._buttons["menu"])
	await _scene(Session.MENU)
	for f in ["saves/luodian_manual.json", "saves/luodian_auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	print("罗店流程测试：", "全部通过" if ok else "有没通过的")
	SoundDesk.of(self).quit()
