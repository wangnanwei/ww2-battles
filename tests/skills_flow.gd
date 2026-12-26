extends "res://tests/field_shots.gd"
## The special actions on the real screen: the buttons in the side panel, bundled grenades against an armoured car,
## holding to the death, a night raid, saving and loading; then the panel in the other three battles.
## mkdir -p /tmp/sk && SHOTS=/tmp/sk xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/skills_flow.gd


func _open(battle: String) -> void:
	if s:
		s.queue_free()
		await process_frame
	Session.battle = battle
	Session.campaign = false
	Session.solo = ""
	Session.teach = false
	s = load("res://scenes/battle_map.tscn").instantiate()
	root.add_child(s)
	await _wait()


func _panel_fits(b: String) -> void:
	for c in s.hud.get_children():
		if c is PanelContainer and is_equal_approx(c.anchor_left, 1.0):
			var w: float = c.get_combined_minimum_size().x
			_expect(w <= Hud.WIDTH + 0.5, "%s：右边面板不比留的位置宽（%d / %d）" % [b, w, Hud.WIDTH])
			_expect(c.get_combined_minimum_size().y <= c.size.y + 0.5, "%s：右边面板没有超出屏幕下边（%d / %d）" % [b, c.get_combined_minimum_size().y, c.size.y])


## A free cell beside `c` where infantry may stand and no enemy is near but the one at `c`.
func _beside(c: Vector2i, avoid: Array[Vector2i] = []) -> Vector2i:
	var st: BattleState = s.state
	for n in st.map.neighbors(c):
		if st.unit_at(n) == null and st.map.can_enter(n, HexMap.Mover.INFANTRY) and not n in avoid:
			return n
	return HexMap.NONE


func _place(id: String, c: Vector2i, strength := 10) -> BattleUnit:
	var st: BattleState = s.state
	var u := st.unit(id)
	st.put(u, c)
	u.arrived = true
	u.strength = strength
	u.acted = false
	u.moved = false
	u.tired = false
	u.left = st.full_move(u)
	s.units.refresh()
	return u


func _pick(u: BattleUnit) -> void:
	await _center(u.cell, 0.55)
	await _click(_on_screen(u.cell))
	await _wait(0.1)


func _run() -> void:
	DirAccess.remove_absolute("user://saves/manual.json")
	DirAccess.remove_absolute("user://settings.cfg")
	await _open("shanghai_1937")
	var st: BattleState = s.state
	await _button("start")
	if s.hud.card_open():
		await _button("card_ok")
	_expect(not s.hud._tactics.visible, "没有选中部队时，不显示特别行动")
	# bundled grenades against the armoured car
	var car := st.unit("ja")
	var a := _place("c527", _beside(car.cell))
	await _pick(a)
	_expect(s.hud._tactics.visible, "选中部队，右边出现特别行动")
	_expect(not s.hud._buttons["storm"].disabled and s.hud._buttons["raid"].disabled and not s.hud._buttons["stand"].disabled, "敢死队、死守能用，白天不能夜袭")
	_expect(s.hud._buttons["storm"].text == "敢死队 剩2" and s.hud._buttons["raid"].text == "夜袭 夜里", "按钮上写着次数")
	_expect(not s.hud._tactics_text.visible, "能用的不另外写一行")
	_expect("只能在夜里" in s.hud._buttons["raid"].tooltip_text and "兵力减" in s.hud._buttons["storm"].tooltip_text, "按钮的提示写着代价和不能用的原因")
	_panel_fits("第一场选中部队")
	var far: BattleUnit = null
	for x in st.side_units("CN"):
		if far == null and x.kind == "infantry" and not st.near_enemy(x.cell, "CN"):
			far = x
	_expect(far != null, "有一个不挨着日军的部队")
	if far:
		await _pick(far)
		_expect(s.hud._tactics_text.visible and "旁边没有日军战车" in s.hud._tactics_text.text, "写着敢死队为什么不能用")
		await _shot("1b_bar_reason")
		await _pick(a)
	await _shot("1_bar")
	await _button("storm")
	_expect(s.over.marks.get(car.cell, "") == "hit", "装甲车上有准星")
	await _click(_on_screen(car.cell), true)
	await _wait(0.2)
	_expect(s.hud._ask.visible and "敢死队" in s.hud._ask_text.text and "来源" in s.hud._ask_text.text, "先看预计损失和历史说明")
	await _shot("2_storm_ask")
	var was := car.strength
	await _button("ask_yes")
	await _time(1.0)
	await _shot("3_storm_blast")
	await _wait(0.5)
	_expect(car.strength < was and a.strength == 10 - int(st.tactics["storm"]["cost"]) and int(st.tactic_left["storm"]) == 1, "装甲车受损，部队兵力按资料减少，还剩1次")
	await _shot("4_storm_done")
	# holding to the death
	var jp := st.unit("j1")
	var b := _place("c528", _beside(jp.cell, [a.cell]))
	await _pick(b)
	await _button("stand")
	await _wait(0.2)
	_expect(s.hud._ask.visible and "死守" in s.hud._ask_text.text, "死守先问一下")
	await _shot("5_stand_ask")
	await _button("ask_yes")
	await _wait(0.5)
	_expect(st.is_standing(b) and b.acted, "死守了")
	await _pick(b)
	_expect("正在死守" in s.hud._info.text, "面板上写着正在死守")
	await _shot("6_standing")
	# the enemy's turn, then night
	await _click(s.hud._buttons["end"].get_global_rect().get_center())
	await _time(0.3)
	while s._busy:
		await process_frame
	await _wait(0.5)
	if s.hud.card_open():
		await _button("card_ok")
	_expect(st.is_night(), "进入夜间")
	if b.on_map():
		await _pick(b)
		_expect(st.pinned(b) and not s.over.marks.values().any(func(m: String) -> bool: return m in ["go", "stop"]), "死守过的部队这一回合不能移动")
		_expect("不能移动" in s.hud._info.text, "面板上写着不能移动")
	# a night raid
	var foe: BattleUnit = null
	for o in st.side_units("JP"):
		if foe == null and not o.is_vehicle() and _beside(o.cell) != HexMap.NONE:
			foe = o
	var r := _place("c523", _beside(foe.cell))
	await _pick(r)
	_expect(not s.hud._buttons["raid"].disabled and s.hud._buttons["raid"].text == "夜袭 今夜1", "夜里可以夜袭")
	await _shot("7_night_bar")
	await _button("raid")
	await _click(_on_screen(foe.cell), true)
	await _wait(0.2)
	_expect(s.hud._ask.visible and "夜袭" in s.hud._ask_text.text, "夜袭先看预计损失")
	await _shot("8_raid_ask")
	await _button("ask_yes")
	await _time(0.5)
	await _shot("9_raid_flare")
	await _wait(0.5)
	_expect(r.tired and int(st.tactic_left["raid"]) == 0, "夜袭以后疲惫，今夜用完了")
	# saving and loading keep the uses
	await _button("save")
	var left := st.tactic_left.duplicate()
	st.tactic_left["stand"] = 0
	await _button("load")
	await _wait(0.3)
	_expect(st.tactic_left == left, "读档以后次数和存档时一样")
	# the other battles: the buttons fit in the panel
	for battle: String in ["luodian_1937", "dachang_1937", "hangzhouwan_1937"]:
		await _open(battle)
		st = s.state
		await _button("start")
		if s.hud.card_open():
			await _button("card_ok")
		var u: BattleUnit = null
		for x in st.side_units("CN"):
			if u == null and x.kind == "infantry":
				u = x
		await _pick(u)
		_expect(s.hud._tactics.visible and s.hud._buttons.has("stand") and s.hud._buttons.has("storm") == st.tactics.has("storm"), battle + "：有这一场的特别行动")
		_panel_fits(battle + " 选中部队")
		await _shot("10_" + battle)
	quit()
