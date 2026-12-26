extends "res://tests/field_shots.gd"
## A unit that has moved as far as it can but could still build a barricade waits for the player: two buttons beside
## it, 修街垒 (B) and 不修 (Space). B builds and goes on to the next unit, Space goes on without building, a click on
## either button does the same, and the buttons go away when the move is taken back.
## mkdir -p /tmp/ba /tmp/xdg_ba && XDG_DATA_HOME=/tmp/xdg_ba SHOTS=/tmp/ba timeout 900 xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/build_ask_flow.gd

var ok := true
var st: BattleState


func _expect(good: bool, what: String) -> void:
	ok = ok and good
	print("通过  " if good else "没通过  ", what)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var k := InputEventKey.new()
		k.keycode = code
		k.physical_keycode = code
		k.pressed = down
		root.push_input(k)
		await process_frame
	await _wait(0.2)


func _order(c: Vector2i) -> void:
	if not s.flow.on_screen(s, c):
		await _center(c, 0.5)
	await _click(_on_screen(c), true)
	await _wait(0.2)
	while s._busy:
		await process_frame
	await _wait(0.4)


## A unit of the player's and a cell it can walk to where it can then neither move on nor attack.
func _pick(but: Array[String]) -> Array:
	for u in s.flow.left(s):
		if u.id in but or u.is_vehicle() or not st.can_build(u):
			continue
		var r := st.reach(u)
		for c in r:
			if not st.can_stop(r, c) or c == u.cell or st.place_at(c) != "":
				continue
			if not (r[c]["stop"] or int(r[c]["cost"]) >= u.left):
				continue
			if st.map.neighbors(c).any(func(n: Vector2i) -> bool:
					var o := st.unit_at(n)
					return o != null and o.side != u.side):
				continue
			if not st.fort_for(c, u.side).is_empty():
				continue
			return [u, c]
	return []


func _box() -> Control:
	return s.flow._ask if is_instance_valid(s.flow._ask) else null


func _run() -> void:
	for f in ["saves/manual.json", "saves/auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	var set := GameSettings.new()
	set.seen.append(BattleState.FIRST)
	set.taught = true
	set.speed = 2
	set.save()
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
	await _key(KEY_SPACE)
	var used: Array[String] = []

	# ---- 1. B: build, then the next unit
	var p := _pick(used)
	_expect(not p.is_empty(), "找到一个走完就不能再动、还能修街垒的部队")
	if p.is_empty():
		quit(1)
		return
	var u: BattleUnit = p[0]
	used.append(u.id)
	s.select(u)
	await _order(p[1])
	_expect(u.cell == p[1] and s.over.selected == u.id, "走到 %s 以后不跳走，部队还选着" % str(p[1]))
	_expect(s.flow.asking == u.id and _box() != null and _box().visible, "部队旁边出现“修街垒（B）”和“不修（空格）”")
	await _wait(0.4)
	await _shot("1_ask")
	if _box():
		var r: Rect2 = _box().get_global_rect()
		var at: Rect2 = s._cell_on_screen(u.cell)
		_expect(absf(r.get_center().x - at.get_center().x) < 200 and r.end.y <= at.position.y + 10, "按钮在部队上方")
	await _key(KEY_B)
	_expect(not st.fort_for(u.cell, u.side).is_empty(), "按 B：街垒修好了")
	_expect(s.over.selected != u.id and s.over.selected != "", "修完自动选下一个部队（%s）" % s.over.selected)
	_expect(s.flow.asking == "" and _box() == null, "按钮收起来了")

	# ---- 2. Space: no barricade, the next unit
	p = _pick(used)
	_expect(not p.is_empty(), "再找一个")
	u = p[0]
	used.append(u.id)
	s.select(u)
	await _order(p[1])
	_expect(s.flow.asking == u.id, "第二个部队也停下来问")
	await _key(KEY_SPACE)
	_expect(st.fort_for(u.cell, u.side).is_empty(), "按空格：不修")
	_expect(s.over.selected != u.id and s.over.selected != "", "直接选下一个部队")
	_expect(_box() == null, "按钮收起来了")

	# ---- 3. undo takes the buttons away; the button "不修" works by mouse
	p = _pick(used)
	_expect(not p.is_empty(), "第三个")
	u = p[0]
	used.append(u.id)
	var home: Vector2i = u.cell
	s.select(u)
	await _order(p[1])
	_expect(s.flow.asking == u.id, "第三个部队也停下来问")
	await _key(KEY_Z)
	await _wait(0.2)
	_expect(u.cell == home and _box() == null, "撤销移动：部队回到原处，按钮收起来了")
	s.select(u)
	await _order(p[1])
	_expect(_box() != null, "再走一次，又问")
	if _box():
		await _click(_box().no.get_global_rect().get_center())
		await _wait(0.3)
	_expect(st.fort_for(u.cell, u.side).is_empty() and s.over.selected != u.id, "用鼠标点“不修”：不修，选下一个")

	# ---- 4. the setting off: no question, the next unit as before
	s.settings.auto_next = false
	p = _pick(used)
	if not p.is_empty():
		u = p[0]
		s.select(u)
		await _order(p[1])
		_expect(s.flow.asking == "" and _box() == null, "关掉“自动选下一个”：不弹按钮")
	await _shot("2_done")
	print("没通过的：0" if ok else "有没通过的")
	quit(0 if ok else 1)
