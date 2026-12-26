extends "res://tests/field_shots.gd"
## Fewer clicks, on the real screen with mouse and keys: the next unit is chosen after a unit has moved and attacked,
## the view glides only when that unit is off the screen, hold (H), the line and the glow when everybody has acted,
## Enter twice to end a turn, undo of several moves in reverse order after choosing another unit, Ctrl+Z and Cmd+Z,
## no undo after an attack, Esc one layer at a time, a right click on empty ground, and the setting that turns it off.
## mkdir -p /tmp/ck /tmp/xdg_ck && XDG_DATA_HOME=/tmp/xdg_ck SHOTS=/tmp/ck timeout 900 xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/clicks_flow.gd

var ok := true
var st: BattleState


func _expect(good: bool, what: String) -> void:
	ok = ok and good
	print("通过  " if good else "没通过  ", what)


func _key(code: Key, ctrl := false, meta := false) -> void:
	for down: bool in [true, false]:
		var k := InputEventKey.new()
		k.keycode = code
		k.physical_keycode = code
		k.ctrl_pressed = ctrl
		k.meta_pressed = meta
		k.pressed = down
		root.push_input(k)
		await process_frame
	await _wait(0.1)


func _sel() -> String:
	return s.over.selected


## Left click on a unit where it is now (the view first comes to it if it is not on the screen).
func _choose(u: BattleUnit) -> void:
	if not s.flow.on_screen(s, u.cell):
		await _center(u.cell, 0.5)
	await _click(_on_screen(u.cell))
	await _wait(0.1)


## Right click: an order.
func _order(c: Vector2i) -> void:
	if not s.flow.on_screen(s, c):
		await _center(c, 0.5)
	await _click(_on_screen(c), true)
	await _wait(0.2)
	while s._busy:
		await process_frame
	await _wait(0.3)


func _toast() -> String:
	return s.hud._toast.text if s.hud._toast.visible else ""


## A cell next to an enemy that the unit can walk to this turn, or NONE.
func _beside_enemy(u: BattleUnit) -> Vector2i:
	var r := st.reach(u)
	for c in r:
		if st.can_stop(r, c) and r[c]["stop"] and st.map.neighbors(c).any(func(n: Vector2i) -> bool:
				var o := st.unit_at(n)
				return o != null and o.side != u.side):
			return c
	return HexMap.NONE


## A cell the unit can walk to and still go on from, away from the enemy.
func _short_step(u: BattleUnit) -> Vector2i:
	var r := st.reach(u)
	for c in r:
		if st.can_stop(r, c) and not r[c]["stop"] and int(r[c]["cost"]) < u.left - 1 and st.place_at(c) == "":
			return c
	return HexMap.NONE


## The player's units that can do something, not counting `but`.
func _movers(but: Array[String] = []) -> Array[BattleUnit]:
	return s.flow.left(s).filter(func(u: BattleUnit) -> bool: return not u.id in but)


func _run() -> void:
	for f in ["saves/manual.json", "saves/auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	var set := GameSettings.new()
	set.seen.append(BattleState.FIRST)
	set.taught = true
	set.speed = 2                 # no animations: the test is about choosing, not about showing
	set.save()
	_expect(set.auto_next, "设置里“行动完自动选下一个”默认开着")
	Session.battle = BattleState.FIRST
	Session.course = "history"
	Session.campaign = false
	Session.solo = ""
	Session.teach = false
	s = load("res://scenes/battle_map.tscn").instantiate()
	root.add_child(s)
	await _wait(0.5)
	st = s.state
	await _button("start")
	await _wait(0.3)
	_expect(s.hud.card_shown(), "开始：日期卡片")
	await _key(KEY_SPACE)
	_expect(not s.hud.card_shown(), "空格关上日期卡片")
	_expect(not s.flow.left(s).is_empty() and s.hud._glow == null, "回合开始：有部队能行动，结束回合按钮不发光")
	var n0: int = s.flow.left(s).size()
	_expect(s.hud._buttons["next"].text.contains("（%d）" % n0), "“下一个部队”数的是还能行动的部队（%d）" % n0)

	# ---- 1. space: the next unit, the view comes only if needed
	await _key(KEY_SPACE)
	var first: String = _sel()
	_expect(first != "" and st.unit(first).side == "CN", "空格：选中第一个能行动的部队 %s" % first)
	await _wait(1.0)
	_expect(s.flow.on_screen(s, st.unit(first).cell), "选中的部队在屏幕上")
	await _key(KEY_SPACE)
	_expect(_sel() != first, "再按空格：换下一个")
	await _key(KEY_N)
	await _key(KEY_TAB)
	_expect(_sel() != "", "N、Tab 也能换下一个")

	# ---- 2. Esc, one layer at a time; a right click on empty ground keeps the unit
	var a: BattleUnit = null
	var spot := HexMap.NONE
	for u in s.flow.left(s):
		spot = _beside_enemy(u)
		if spot != HexMap.NONE and u.strength >= 5:
			a = u
			break
	_expect(a != null, "找到能走到日军旁边的部队")
	await _choose(a)
	_expect(_sel() == a.id, "左键选中 %s" % a.name)
	s.cam.set_view(s.map.center(a.cell) + Vector2(190.0 / 0.5, 0), 0.5)
	await _wait(0.2)
	var miss: Vector2i = a.cell
	var r := st.reach(a)
	for dy in range(-6, 7):                     # empty ground on the screen that the unit cannot reach this turn
		for dx in range(-6, 7):
			var n: Vector2i = a.cell + Vector2i(dx, dy)
			if miss == a.cell and st.map.has_cell(n) and not r.has(n) and st.unit_at(n) == null and st.map.distance(n, a.cell) >= 3 and s.flow.on_screen(s, n):
				miss = n
	_expect(miss != a.cell, "找到一格走不到的空地")
	await _click(_on_screen(miss), true)
	await _wait(0.2)
	_expect(_sel() == a.id and a.cell != miss and _toast() != "", "右键点走不到的空地：部队还选着，没有动（提示：%s）" % _toast())
	await _shot("0_miss")
	await _button("guns")
	_expect(s._mode == "guns", "按重炮：选目标")
	await _key(KEY_ESCAPE)
	_expect(s._mode == "" and _sel() == a.id, "Esc：退出选目标，部队还选着")
	await _key(KEY_ESCAPE)
	_expect(_sel() == "", "再按 Esc：不选了")
	await _choose(a)

	# ---- 3. move beside the enemy and attack: the next unit is chosen by itself
	var before_rng: int = st.rng.state
	await _order(spot)
	_expect(a.cell == spot and _sel() == a.id, "右键走到日军旁边：部队还选着（还能进攻）")
	var foe: BattleUnit = null
	for o in st.targets(a):
		foe = o
	await _order(foe.cell)
	_expect(s._asked_cell == foe.cell, "右键点日军：先看预计损失")
	await _key(KEY_ESCAPE)
	_expect(s._asked_cell == HexMap.NONE and _sel() == a.id, "Esc：关上预计损失，部队还选着")
	await _order(foe.cell)
	await _shot("1_forecast")
	await _order(foe.cell)
	_expect(a.acted, "第二次右键：进攻了")
	_expect(st.rng.state != before_rng, "进攻抽了随机数")
	var next: BattleUnit = st.unit(_sel())
	_expect(next != null and next != a and next.side == "CN" and not next.moved, "进攻以后自动选中下一个没行动的部队：%s" % (next.name if next else "没有"))
	var nearest := true
	for u in _movers([next.id]):
		if st.map.distance(a.cell, u.cell) < st.map.distance(a.cell, next.cell):
			nearest = false
	_expect(nearest, "选的是离刚才那个部队最近的")
	await _wait(1.0)
	_expect(s.flow.on_screen(s, next.cell), "镜头里能看到它")
	await _shot("2_jumped")
	_expect(not st.can_undo() and s.hud._buttons["undo"].text == "不能撤销" and s.hud._buttons["undo"].tooltip_text.contains("进攻以后不能撤销"), "进攻以后：按钮写着“不能撤销”，提示里写原因（%s）" % s.hud._buttons["undo"].text)
	await _button("undo")
	_expect(_toast().contains("进攻以后不能撤销"), "点“不能撤销”：说清楚原因")
	var where := a.cell
	await _key(KEY_Z)
	_expect(_toast().contains("进攻以后不能撤销") and a.cell == where, "按Z：说进攻以后不能撤销，什么都没变")
	await _shot("3_no_undo")

	# ---- 4. the view glides only when the chosen unit is off the screen
	var c1: BattleUnit = _movers()[0]
	s.cam.set_view(s.map.center(c1.cell) + Vector2(190.0 / 0.5, 0), 0.5)
	await _wait(0.2)
	var p0: Vector2 = s.cam.position
	s.flow.show(s, c1.cell)
	await _wait(1.0)
	_expect(s.cam.position.distance_to(p0) < 1.0, "部队在屏幕上：镜头不动")
	s.cam.set_view(s.map.center(c1.cell) + Vector2(3000, 1800), 0.5)
	await _wait(0.2)
	_expect(not s.flow.on_screen(s, c1.cell), "把镜头挪开，部队不在屏幕上")
	var z0: float = s.cam.zoom.x
	s.flow.show(s, c1.cell)
	await _wait(1.0)
	_expect(s.flow.on_screen(s, c1.cell) and is_equal_approx(s.cam.zoom.x, z0), "部队不在屏幕上：镜头滑过去，远近不变")

	# ---- 5. undo: several moves in reverse order, after choosing other units; Ctrl+Z and Cmd+Z
	var movers := _movers()
	var x: BattleUnit = null
	var y: BattleUnit = null
	for u in movers:
		if _short_step(u) != HexMap.NONE:
			if x == null:
				x = u
			elif y == null and st.map.distance(u.cell, x.cell) > 1:
				y = u
	_expect(x != null and y != null, "找到两个能走一小步的部队")
	var saved := JSON.stringify(st.to_dict())
	var x_from := x.cell
	var y_from := y.cell
	await _choose(x)
	await _order(_short_step(x))
	_expect(x.cell != x_from and _sel() == x.id, "%s 走了一小步，还能走：还选着它，不跳" % x.name)
	await _choose(y)
	var y_to := _short_step(y)
	await _order(y_to)
	_expect(y.cell == y_to, "%s 也走了" % y.name)
	var z: BattleUnit = null
	for u in _movers([x.id, y.id]):
		z = u
	await _choose(z)
	_expect(_sel() == z.id and st.undo_steps() == 2 and s.hud._buttons["undo"].text == "撤销（Z）" and not s.hud._buttons["undo"].disabled, "又选了第三个部队；能撤销两步")
	await _shot("4_two_moves")
	await _key(KEY_Z, true)
	_expect(y.cell == y_from and x.cell != x_from and _sel() == y.id, "Ctrl+Z：先退回后走的 %s，并选中它" % y.name)
	_expect(_toast().contains("还能再撤销1步"), "提示还能再撤销1步")
	await _key(KEY_Z, false, true)
	_expect(x.cell == x_from and _sel() == x.id, "Cmd+Z：再退回 %s" % x.name)
	_expect(JSON.stringify(st.to_dict()) == saved, "撤销两步以后，战场和走之前一模一样（包括随机数）")
	await _key(KEY_Z)
	_expect(_toast().contains("进攻以后不能撤销") and JSON.stringify(st.to_dict()) == saved, "再按Z：没有可撤销的了，说清楚原因")
	await _shot("5_undone")

	# ---- 6. hold: the unit is skipped this turn
	await _choose(x)
	var count_before: int = s.flow.left(s).size()
	await _key(KEY_H)
	_expect(s.flow.held.has(x.id) and _sel() != x.id and _sel() != "", "H：%s 待命，跳到下一个" % x.name)
	_expect(s.flow.left(s).size() == count_before - 1 and s.hud._buttons["next"].text.contains("（%d）" % (count_before - 1)), "“下一个部队”少数了一个")
	_expect(not x.moved and not x.acted, "待命不改规则里的东西（原地不动，照样能休整）")
	await _choose(x)
	_expect(s.hud._buttons["hold"].text == "取消待命", "再选中它：按钮写“取消待命”")
	await _button("hold")
	_expect(not s.flow.held.has(x.id) and _sel() == x.id, "按“取消待命”：不待命了")

	# ---- 7. Enter: twice while units can still act
	var turn: int = st.turn
	await _key(KEY_ENTER)
	_expect(st.turn == turn and st.phase == BattleState.Phase.PLAY and _toast().contains("再按一次回车"), "还有部队能行动：按一次回车只提醒（%s）" % _toast())
	await _shot("6_enter_once")

	# ---- 8. everybody has acted: the line and the glow
	var guard := 0
	while not s.flow.left(s).is_empty() and guard < 40:
		guard += 1
		if _sel() == "" or s.flow.held.has(_sel()) or not s.flow.can_do(s, st.unit(_sel())):
			await _key(KEY_SPACE)
		await _key(KEY_H)
	await _wait(0.2)
	_expect(s.flow.left(s).is_empty(), "都待命了")
	_expect(_toast().contains("都已行动，可以结束回合"), "提示：都已行动，可以结束回合（%s）" % _toast())
	_expect(s.hud._glow != null and s.hud._buttons["next"].text == "都已行动", "结束回合按钮发光，“下一个部队”写着都已行动")
	await _wait(0.5)
	await _shot("7_all_done")
	await _key(KEY_SPACE)
	_expect(s.flow.held.has(_sel()), "都待命时空格还能轮着看待命的部队")
	await _key(KEY_ENTER)
	while s._busy or st.phase != BattleState.Phase.PLAY:
		await process_frame
	await _wait(0.5)
	_expect(st.turn == turn + 1, "都行动了：按一次回车就结束回合")
	_expect(s.flow.held.is_empty() and s.hud._glow == null, "新回合：没有待命的，按钮不发光")
	if s.hud.card_shown():
		await _key(KEY_ENTER)
	_expect(not s.hud.card_shown(), "回车也能关上卡片")

	# ---- 9. the setting off: the unit stays chosen after it has attacked
	s.settings.auto_next = false
	var b: BattleUnit = null
	var go := HexMap.NONE
	for u in s.flow.left(s):
		if u.strength >= 4 and not st.targets(u).is_empty():
			b = u
			go = u.cell
			break
	if b == null:
		for u in s.flow.left(s):
			go = _beside_enemy(u)
			if go != HexMap.NONE and u.strength >= 4:
				b = u
				break
	_expect(b != null, "第二回合找到能进攻的部队")
	if b:
		await _choose(b)
		if go != b.cell:
			await _order(go)
		var o: BattleUnit = st.targets(b)[0]
		await _order(o.cell)
		await _order(o.cell)
		_expect(b.acted and _sel() == b.id, "设置里关掉以后：进攻完还选着 %s，不自动跳" % b.name)
	s.settings.auto_next = true
	await _shot("8_setting_off")
	s.hud.show_settings(true)
	await _wait(0.2)
	await _shot("9_settings")
	s.hud.show_settings(false)
	print("少点几下：", "全部通过" if ok else "有没通过的")
	s.queue_free()
	await process_frame
	for f in ["saves/manual.json", "saves/auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	quit()
