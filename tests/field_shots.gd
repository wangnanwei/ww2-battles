extends SceneTree
## Opens the battle for Luodian on the real screen, plays it with the mouse and saves pictures to the folder in SHOTS.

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


func _time(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


## The computer's turn; a picture of the first event of each kind that has not been seen yet.
func _enemy(seen: Dictionary) -> void:
	_click(s.hud._buttons["end"].get_global_rect().get_center())
	await _time(0.3)
	var last := ""
	while s._busy:
		await process_frame
		if s.show_._playing and not s.over.held.is_empty():
			var st: FieldState = s.state
			var k := "air" if st.air_left < seen.get("a", 99) and st.air_left < st.air_shots() else ""
			if k != "" and not seen.has(k):
				seen[k] = true
				await _time(0.62)
				await _shot("5_air_a")
				await _time(0.35)
				await _shot("5_air_b")
	await _wait(0.6)


func _run() -> void:
	DirAccess.remove_absolute("user://saves/luodian_manual.json")
	DirAccess.remove_absolute("user://settings.cfg")
	Session.battle = "luodian_1937"
	s = load("res://scenes/battle_map.tscn").instantiate()
	root.add_child(s)
	await _wait()
	var st: FieldState = s.state
	st.rng.seed = 5
	await _shot("1_deploy")
	await _button("start")
	await _shot("2_day")
	await _button("card_ok")
	await _center(Vector2i(14, 18), 0.42)
	await _shot("3_town")
	var u := st.unit("c62")
	await _center(Vector2i(14, 21), 0.5)
	await _click(_on_screen(u.cell))
	await _shot("4_move")
	_expect(s.over.marks.has(Vector2i(14, 22)), "62团可以前进")
	await _click(_on_screen(Vector2i(14, 22)), true)
	await _wait(0.3)
	await _button("build")
	await _wait(0.4)
	_expect(st.fort_for(u.cell, "CN").get("name", "") == "战壕", "挖了战壕")
	var seen := {}
	await _enemy(seen)
	await _shot("6_night")
	_expect(st.turn == 2, "进入夜间")
	if s.hud.card_open():
		await _shot("6_night_card")
		await _button("card_ok")
	# a night attack with its forecast
	var foe: BattleUnit = null
	for a in st.side_units("CN"):
		for o in st.targets(a):
			if foe == null:
				foe = o
				await _center(o.cell, 0.55)
				await _click(_on_screen(a.cell))
				await _click(_on_screen(o.cell), true)
				await _wait(0.3)
				await _shot("7_raid")
				await _button("ask_yes")
				await _wait(0.4)
	print("夜袭目标：", foe.name if foe else "没有")
	s.settings.speed = 2
	var bot := FieldBot.new(st, "history")
	while st.phase != BattleState.Phase.OVER:
		if s.hud.card_open():
			if st.turn in [4, 15]:
				await _shot("8_card_%d" % st.turn)
			await _button("card_ok")
		if st.turn == 5:
			await _button("save")
		if st.turn == 11:
			s.cam.set_view(Vector2(4900, 4300), 0.17)
			await _wait()
			await _shot("9_far")
			await _center(Vector2i(13, 20), 0.42)
			await _shot("9_near")
		if st.turn == 15:
			for a in st.side_units("CN"):
				if not st.regroup_cells(a).is_empty():
					await _center(a.cell, 0.3)
					await _click(_on_screen(a.cell))
					await _button("regroup")
					await _wait()
					await _shot("10_regroup")
					_expect(s._mode == "regroup" and not s.over.marks.is_empty(), "可以选调动的位置")
					var to: Vector2i = s.over.marks.keys()[0]
					await _center(to, 0.3)
					await _click(_on_screen(to), true)
					await _wait(0.5)
					_expect(a.cell == to and st.regroup_left == 2, "调动到新位置")
					break
		bot.play()
		s._refresh()
		if st.phase == BattleState.Phase.OVER:
			s._show_result()
			break
		if st.turn == 18:
			await _shot("11_late")
		await _time(0.9)          # the button is deaf for a moment after a skipped turn
		await _button("end")
		while s._busy:
			await process_frame
		await ChoiceAnswer.answer(s)
	await _wait(0.5)
	_expect(s._result.visible, "分出胜负：%s，%s" % [st.result, st.reason])
	await _shot("12_result")
	await _click(s._result.buttons["look"].get_global_rect().get_center())
	await _button("load")
	_expect(st.turn == 5, "结束后读取第5回合的存档")
	DirAccess.remove_absolute("user://settings.cfg")
	SoundDesk.of(self).quit()
