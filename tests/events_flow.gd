extends "res://tests/field_shots.gd"
## Battlefield choices on the real screen: the card comes after the card of the day, waits for an answer, tells what
## was done in 1937, and the choice works in the game; a saved game with a choice waiting asks again; in the
## single-division mode the army decides what does not concern the player's division.
## SHOTS=/tmp/ev xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/events_flow.gd

const FILES := ["saves/manual.json", "saves/auto.json", "saves/dachang_manual.json", "saves/dachang_auto.json", "solo.json"]

var failed := 0


func _expect(ok: bool, what: String) -> void:
	failed += 0 if ok else 1
	print("通过  " if ok else "没通过  ", what)


func _open(battle: String, slot := "") -> void:
	if s:
		s.queue_free()
		s = null
		await process_frame
	Session.battle = battle
	Session.campaign = false
	Session.watch = false
	Session.teach = false
	Session.slot = slot
	s = load("res://scenes/battle_map.tscn").instantiate()
	root.add_child(s)
	await _wait()
	s.settings.speed = 2           # no animations: the computer's turns go by quickly


func _save(n: String) -> void:
	if OS.get_environment("SHOTS") != "":
		await _time(0.7)
		await _shot(n)


## Closes the cards of the day, the farewells and the memorials, but not a choice.
func _close_cards() -> void:
	for i in 20:
		await _wait(0.2)
		if s.choice or s.choice_wait and not (s.hud._card.visible or s.memorial):
			return
		if s.memorial:
			s.memorial.close()
		elif s.hud.card_open():
			await _button("card_ok")
		else:
			return


## Ends turns until the turn `t` begins, or a choice comes up.
func _to(t: int) -> void:
	var st: BattleState = s.state
	var guard := 0
	while st.turn < t and st.phase == BattleState.Phase.PLAY and guard < 60:
		guard += 1
		await _close_cards()
		if s.choice or s.choice_wait:
			return
		await s._end_turn()
		await _wait(0.3)


func _city() -> void:
	await _open("shanghai_1937")
	var st: BattleState = s.state
	_expect(st.choices.ask and st.choices.events.size() == 2, "第一场有两个战场抉择，由玩家回答")
	await _button("start")
	var early := false
	for t in [2, 3]:
		await _to(t)
		early = early or s.choice != null or s.choice_wait
	_expect(not early and st.choices.picked.is_empty(), "头两个回合没有抉择，教学不受打扰")
	await _to(7)
	_expect(st.turn == 7 and st.choices.pending == "s36", "8月17日白天：第36师从哪里投入（第%d回合）" % st.turn)
	await _wait(0.5)
	_expect(s.hud._card.visible and s.choice == null and s.choice_wait, "当天的卡片先出来，抉择等它关上")
	await _save("1_day_first")
	await _button("card_ok")
	await _close_cards()
	await _wait(0.8)
	_expect(s.choice != null and s.choice.buttons.size() == 3, "关上当天的卡片，抉择卡片出来，三个选项")
	await _save("2_choice_ask")
	var turn := st.turn
	await _button("end")
	await _wait(0.4)
	_expect(st.turn == turn and s.choice != null and st.choices.pending == "s36", "没回答以前不能结束回合")
	var k := InputEventKey.new()
	k.keycode = KEY_ESCAPE
	k.pressed = true
	root.push_input(k)
	await _wait(0.3)
	_expect(s.choice != null and s.choice.answer == "", "Esc 关不掉，必须选")
	await _click(s.choice.buttons[0].get_global_rect().get_center())
	await _wait(0.5)
	_expect(st.choices.picked.get("s36") == "west" and s.choice.answer == "west", "点第一个选项：加强闸北正面")
	await _save("3_choice_answer")
	_expect(s.choice.ok != null, "回答以后讲1937年的经过，有“继续”")
	await _click(s.choice.ok.get_global_rect().get_center())
	await _wait(0.6)
	_expect(s.choice == null and not s.hud.card_open(), "按“继续”关上，地图又能用了")
	await _to(8)
	await _close_cards()
	var u: BattleUnit = st.unit("c215")
	_expect(u.on_map() and s.map.distance(u.cell, Vector2i(4, 10)) <= 2, "第215团在闸北到达（%s）" % u.cell)
	s.select(u)
	await _center(u.cell, 0.45)
	await _save("4_arrived_west")
	await _to(13)
	_expect(st.choices.pending == "s216", "8月20日白天：今夜就攻汇山码头吗")
	await _close_cards()
	await _wait(0.8)
	_expect(s.choice != null, "第二个抉择的卡片")
	k = InputEventKey.new()
	k.keycode = KEY_2
	k.pressed = true
	root.push_input(k)
	await _wait(0.5)
	_expect(st.choices.picked.get("s216") == "night", "按数字键2选第二个")
	await _save("5_choice_history")
	k = InputEventKey.new()
	k.keycode = KEY_ENTER
	k.pressed = true
	root.push_input(k)
	await _wait(0.6)
	_expect(s.choice == null, "回车关上")


## A card with three options in the third battle, saved while it waits, and asked again after loading.
func _creek() -> void:
	await _open("dachang_1937")
	var st: BattleState = s.state
	await _button("start")
	await _close_cards()
	st.turn = 8                   # straight to the evening before the counter-attack was to be decided
	await s._end_turn()
	await _wait(0.5)
	_expect(st.turn == 9 and st.choices.pending == "push", "10月20日：总反攻定在哪一天")
	await _close_cards()
	await _wait(0.8)
	_expect(s.choice != null and s.choice.buttons.size() == 3, "三个选项")
	await _save("6_creek_ask")
	_expect(s._save("manual"), "抉择开着时可以存档（自动存档也已存好）")
	await _click(s.choice.buttons[0].get_global_rect().get_center())
	await _wait(0.5)
	_expect(st.choices.picked.get("push") == "now" and (st as CreekState).can_push(), "选了今天就反攻：现在就能下令总反攻")
	await _save("7_creek_answer")
	await _click(s.choice.ok.get_global_rect().get_center())
	await _wait(0.6)
	# the saved game still has the question
	await _open("dachang_1937", Session.save_name("manual", "dachang_1937"))
	st = s.state
	await _wait(1.0)
	_expect(st.turn == 9 and st.choices.pending == "push", "读档：抉择还没有回答")
	await _close_cards()
	await _wait(0.8)
	_expect(s.choice != null, "读档以后又问一次")
	await _click(s.choice.buttons[1].get_global_rect().get_center())
	await _wait(0.4)
	await _click(s.choice.ok.get_global_rect().get_center())
	await _wait(0.6)
	_expect(st.choices.picked.get("push") == "wait" and not (st as CreekState).can_push(), "这次选等部队到齐：今天还不能下令")
	s.select(st.unit("c88"))
	await _wait(0.3)
	_expect(s.choice == null, "关上了")


## The single-division mode: the 36th Division's arrival is not the 88th's to decide.
func _solo() -> void:
	Session.solo = "88"
	await _open("shanghai_1937")
	var st: BattleState = s.state
	_expect(s.friend != null, "单支部队：第88师")
	await _button("start")
	st.turn = 6
	await s._end_turn()
	await _wait(0.5)
	await _close_cards()
	await _wait(0.8)
	_expect(s.choice == null and st.choices.picked.get("s36") == "east" and st.choices.pending == "", "第36师的事由上级决定，按历史，不弹卡片")
	await _save("8_solo_decided")
	Session.solo = ""


func _run() -> void:
	for f: String in FILES:
		DirAccess.remove_absolute("user://" + f)
	DirAccess.remove_absolute("user://settings.cfg")
	await _city()
	await _creek()
	await _solo()
	for f: String in FILES:
		DirAccess.remove_absolute("user://" + f)
	print("战场抉择界面测试：%s" % ("全部通过" if failed == 0 else "%d项没通过" % failed))
	if s:
		s.queue_free()
	await process_frame
	quit(failed)
