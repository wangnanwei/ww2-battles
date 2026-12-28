extends "res://tests/field_shots.gd"
## The plan before the battle on the real screen, with the mouse: a unit moved, a barricade put down and taken away
## again, a unit kept back as the reserve, the start, the reserve brought up in the second turn; saving and loading on
## the way; "回到历史上的位置" puts everything back. Then the trenches before the Luodian battle.
## mkdir -p /tmp/dp /tmp/xdg_dp && XDG_DATA_HOME=/tmp/xdg_dp SHOTS=/tmp/dp timeout 900 xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/deploy_flow.gd

var ok := true
var st: BattleState


func _expect(good: bool, what: String) -> void:
	ok = ok and good
	print("通过  " if good else "没通过  ", what)


func _cell(c: Vector2i, right := false) -> void:
	if not s.flow.on_screen(s, c):
		await _center(c, 0.42)
	await _click(_on_screen(c), right)
	await _wait(0.2)
	while s._busy:
		await process_frame
	await _wait(0.3)


func _open(battle: String) -> void:
	Session.battle = battle
	Session.course = "history"
	Session.campaign = false
	Session.solo = ""
	Session.teach = false
	Session.slot = ""
	s = load("res://scenes/battle_map.tscn").instantiate()
	root.add_child(s)
	await _wait(0.8)
	st = s.state


func _close_cards() -> void:
	for i in 20:
		await ChoiceAnswer.answer(s)
		if s.hud._card.visible:
			await _button("card_ok")
			await _wait(0.3)
		elif s.choice == null and not s.choice_wait:
			return


func _run() -> void:
	for f in ["saves/manual.json", "saves/auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	var set := GameSettings.new()
	set.seen.append(BattleState.FIRST)
	set.taught = true
	set.speed = 2
	set.save()
	await _open(BattleState.FIRST)
	_expect(st.phase == BattleState.Phase.DEPLOY, "开局是战前部署")
	_expect(s.hud._buttons["plan_work"].visible and s.hud._buttons["plan_reserve"].visible, "有“战前修街垒”和“留作预备队”两个按钮")
	_expect(s.hud._buttons["restore"].text == "回到历史上的位置", "按钮叫“回到历史上的位置”")
	_expect(s.hud._event.text.contains("蓝色虚线") and s.hud._info.text.contains("留作预备队") and s.hud._info.text.contains("战前修街垒"), "面板上写了怎么布阵、预备队是什么")
	_expect(not s.hud._plan_text.visible, "还没留预备队时，按钮下面不多占地方")
	await _center(Vector2i(8, 12), 0.3)
	await _shot("1_deploy")

	# ---- a unit to another place
	var mover := st.unit("c527")
	var spots: Array = st.deploy_cells(mover).keys().filter(func(c: Vector2i) -> bool: return st.unit_at(c) == null and st.map.distance(c, mover.cell) <= 3)
	_expect(not spots.is_empty(), "527团有空格可以换")
	await _cell(mover.cell)
	_expect(s.over.selected == mover.id, "左键选中527团")
	var to: Vector2i = spots[0]
	await _cell(to, true)
	_expect(mover.cell == to, "右键把527团放到 %s" % str(to))

	# ---- a barricade put down and taken away again
	await _button("plan_work")
	await _wait(0.3)
	_expect(s._mode == "plan" and s.hud._buttons["plan_work"].button_pressed, "点“战前修街垒”进入修街垒")
	var free: Array[Vector2i] = PlanUI.free_cells(s)
	_expect(free.size() >= 3, "有虚线格可以修（%d）" % free.size())
	var a: Vector2i = HexMap.NONE
	var b: Vector2i = HexMap.NONE
	for c in free:          # two empty cells near the front, where the Japanese would come
		if st.unit_at(c) == null and st.map.distance(c, Vector2i(9, 13)) <= 3:
			if a == HexMap.NONE:
				a = c
			elif b == HexMap.NONE and st.map.distance(a, c) >= 2:
				b = c
	_expect(a != HexMap.NONE and b != HexMap.NONE, "找到两个格子")
	await _cell(a)
	_expect(a in st.planned and st.forts.get(a, {}).get("name", "") == "街垒", "点虚线格：街垒修好了")
	_expect(s._mode == "plan" and s.over.marks.get(a, "") == "unwork", "还在修街垒，修好的格子带叉")
	await _cell(b)
	_expect(st.planned.size() == 2 and st.works_left() == st.works_budget() - 2, "修了两处，还能修%d处" % st.works_left())
	await _shot("2_barricades")
	await _cell(a)
	_expect(not a in st.planned and not st.forts.has(a) and st.works_left() == st.works_budget() - 1, "点带叉的格子：拆掉了")
	await _cell(a)
	_expect(a in st.planned, "又修回来")
	var c3: Vector2i = HexMap.NONE
	for c in PlanUI.free_cells(s):
		if st.unit_at(c) != null and st.unit_at(c).side == "CN":
			c3 = c          # under a unit of ours
			break
	if c3 != HexMap.NONE:
		await _cell(c3)
		_expect(c3 in st.planned and st.works_left() == 0, "部队脚下也能修，名额用完")
		_expect(not st.fort_for(c3, "CN").is_empty(), "那个部队守在街垒里")
	await _button("plan_work")
	await _wait(0.2)
	_expect(s._mode == "", "再点一次按钮，不修了")

	# ---- the reserve
	var keep := st.unit("c524")
	await _cell(keep.cell)
	_expect(s.over.selected == keep.id and not s.hud._buttons["plan_reserve"].disabled, "选中524团，能留作预备队")
	await _button("plan_reserve")
	await _wait(0.3)
	_expect(st.is_reserve(keep), "524团留作预备队")
	_expect(s.hud._buttons["plan_reserve"].text == "取消预备队", "按钮变成“取消预备队”")
	_expect(s.hud._plan_text.text.contains(keep.name), "面板上写着预备队是谁")
	var other := st.unit("c523")
	await _cell(other.cell)
	_expect(s.hud._buttons["plan_reserve"].disabled, "名额只有一个：别的部队不能再留")
	var wait_at := keep.cell
	await _center(Vector2i(7, 14), 0.32)
	s.select(null)
	await _wait(0.3)
	await _shot("3_planned")
	if OS.get_environment("SHOTS") != "":
		DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOTS"))

	# ---- saved before the start and read back
	await _button("save")
	await _wait(0.3)
	await _button("restore")
	await _wait(0.3)
	_expect(st.planned.is_empty() and st.reserve.is_empty() and mover.cell == mover.home, "回到历史上的位置：全部放回1937年")
	_expect(st.works_left() == st.works_budget(), "战前工事的名额回来了")
	await _button("load")
	await _wait(0.5)
	_expect(st.planned.size() == 3 and st.is_reserve(st.unit("c524")) and st.unit("c527").cell == to, "读档：布阵都回来了")
	keep = st.unit("c524")
	mover = st.unit("c527")

	# ---- the start
	await _button("start")
	await _wait(0.5)
	_expect(st.phase == BattleState.Phase.PLAY, "开战了")
	_expect(not keep.on_map() and st.in_reserve(keep), "预备队不在地图上")
	_expect(s.hud._card.visible and s.hud._card_text.text.contains("预备队"), "第一天的卡片说了预备队")
	await _shot("4_day_card")
	await _close_cards()
	for c in st.planned:
		_expect(st.forts.has(c), "开战后街垒还在 %s" % str(c))
	_expect(s.hud._buttons["reserve"].visible and s.hud._buttons["reserve"].disabled, "“投入预备队”按钮在，第1回合还不能按")
	_expect(s.hud._buttons["reserve"].text.contains("第2回合"), "按钮上写着第2回合起能投入：" + s.hud._buttons["reserve"].text)
	await _center(wait_at, 0.42)
	await _shot("5_after_start")

	# ---- the next turn, the reserve brought up
	await _button("end")
	await _wait(0.5)
	for i in 600:
		if not s._busy:
			break
		await process_frame
	if s._busy or st.phase != BattleState.Phase.PLAY:       # the turn ends on the second press while units could still act
		await _button("end")
		await _wait(0.5)
	for i in 1800:
		if st.phase == BattleState.Phase.PLAY and st.turn == 2 and not s._busy:
			break
		await process_frame
	await _close_cards()
	_expect(st.turn == 2 and st.phase == BattleState.Phase.PLAY, "到了第2回合")
	_expect(st.in_reserve(keep), "预备队还在待命")
	_expect(not s.hud._buttons["reserve"].disabled, "第2回合能投入预备队")
	await _button("save")
	await _wait(0.3)
	await _button("reserve")
	await _wait(0.5)
	while s._busy:
		await process_frame
	await _wait(0.4)
	_expect(keep.on_map() and keep.arrived and not st.in_reserve(keep), "预备队上了地图")
	_expect(st.map.distance(keep.cell, wait_at) <= 2, "在集结地附近（%s，集结地 %s）" % [str(keep.cell), str(wait_at)])
	_expect(keep.left == st.full_move(keep) + int(st.plan["dash"]), "这一回合移动力加%d（%d）" % [int(st.plan["dash"]), keep.left])
	_expect(s.over.selected == keep.id, "投入以后选中了它")
	_expect(not s.hud._buttons["reserve"].visible, "按钮收起来了")
	await _shot("6_reserve_in")
	# it can walk further than an ordinary unit
	var far := 0
	for c in s._reach:
		far = maxi(far, int(s._reach[c]["cost"]))
	_expect(far > st.full_move(keep), "能走的格子比平时远（最远花%d）" % far)
	await _button("load")
	await _wait(0.5)
	keep = st.unit("c524")
	_expect(st.turn == 2 and st.in_reserve(keep) and not s.hud._buttons["reserve"].disabled, "读第2回合的存档：预备队还在待命，能投入")
	s.queue_free()
	for i in 10:
		await process_frame

	# ---- Luodian: trenches instead of barricades
	await _open("luodian_1937")
	_expect(s.hud._buttons["plan_work"].text.contains("战壕"), "罗店：战前修的是战壕")
	await _button("plan_work")
	await _wait(0.3)
	var fc: Array[Vector2i] = PlanUI.free_cells(s)
	_expect(not fc.is_empty(), "罗店有能挖战壕的格子")
	if not fc.is_empty():
		await _cell(fc[0])
		_expect(st.forts.get(fc[0], {}).get("name", "") == "战壕", "罗店：挖好了战壕")
		await _center(fc[0], 0.42)
		await _shot("7_luodian")
	print("没通过的：0" if ok else "有没通过的")
	quit(0 if ok else 1)
