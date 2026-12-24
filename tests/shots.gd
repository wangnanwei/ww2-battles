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


func _click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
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


func _run() -> void:
	DirAccess.remove_absolute("user://saves/manual.json")
	s = load("res://scenes/battle_map.tscn").instantiate()
	root.add_child(s)
	await _wait()
	await _shot("1_deploy")
	var st: BattleState = s.state
	# deployment by mouse
	s.cam.set_view(s.map.center(Vector2i(8, 11)), 0.42)
	await _wait()
	await _click(_on_screen(st.unit("c527").cell))
	_expect(s.over.selected == "c527", "点选部队")
	await _wait()
	await _shot("2_deploy_pick")
	await _click(_on_screen(Vector2i(8, 9)))
	_expect(st.unit("c527").cell == Vector2i(8, 9), "点格子重新部署")
	await _button("restore")
	_expect(st.unit("c527").cell == st.unit("c527").home, "恢复历史部署")
	await _button("start")
	_expect(st.phase == BattleState.Phase.PLAY and s.hud.card_open(), "开始战役，显示日期卡")
	await _wait(3.5)
	await _shot("3_day")
	await _button("card_ok")
	# move by mouse
	await _click(_on_screen(st.unit("c527").cell))
	var r := st.reach(st.unit("c527"))
	var to := HexMap.NONE
	for c in r:
		if st.can_stop(r, c) and (to == HexMap.NONE or st.map.center(c).distance_to(st.map.center(Vector2i(6, 11))) < st.map.center(to).distance_to(st.map.center(Vector2i(6, 11)))):
			to = c
	_hover(_on_screen(to))
	await _wait()
	await _shot("4_move")
	await _click(_on_screen(to))
	await _wait(1.0)
	_expect(st.unit("c527").cell == to, "点格子移动 %s" % to)
	await _button("undo")
	_expect(st.unit("c527").cell == st.unit("c527").home, "撤销移动")
	await _button("save")
	await _click(_on_screen(st.unit("c527").cell))
	await _click(_on_screen(to))
	await _wait(1.0)
	await _button("load")
	_expect(st.unit("c527").cell == st.unit("c527").home, "读取存档")
	await _button("next")
	await _wait(1.0)
	_expect(s.over.selected != "", "下一个部队")
	await _wait(3.0)
	s.cam.set_view(s.map.center(Vector2i(8, 13)), 0.56)
	await _wait()
	await _shot("5_front")
	await _button("end")
	await _wait(1.0)
	s.cam.set_view(s.map.center(Vector2i(16, 14)), 0.36)
	await _wait(0.6)
	await _shot("6_night")
	while st.phase == BattleState.Phase.PLAY:
		if s.hud.card_open():
			await _button("card_ok")
		if st.turn == 9:
			s.cam.set_view(s.map.size * 0.5, 0.0)
			await _wait(3.5)
			await _shot("7_all")
			s.cam.set_view(s.map.center(Vector2i(14, 18)), 0.45)
			await _wait()
			await _shot("8_wharf")
		await _button("end")
		await process_frame
	_expect(st.turn == 18 and s.hud.card_open(), "走完18回合，显示本章结束")
	await _wait()
	await _shot("9_end")
	quit()
