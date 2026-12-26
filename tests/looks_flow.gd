extends "res://tests/field_shots.gd"
## The armies look different: Guangxi and Sichuan counters in the third and fourth battles, and divisions on the march.


func _open(battle: String) -> void:
	if s:
		s.queue_free()
		await process_frame
	Session.battle = battle
	Session.campaign = false
	s = load("res://scenes/battle_map.tscn").instantiate()
	root.add_child(s)
	await _wait()


func _art(id: String) -> String:
	var p: Piece = s.units._pieces[id]
	var names := []
	for c in p.art.get_children():
		if c is Sprite2D and c.texture:
			names.append(c.texture.resource_path.get_file())
	return " ".join(names)


## The side panel must not grow wider than its place: on a Mac its right edge was cut off by the screen.
func _panel_fits(b: String) -> void:
	for c in s.hud.get_children():
		if c is PanelContainer and is_equal_approx(c.anchor_left, 1.0):
			var w: float = c.get_combined_minimum_size().x
			_expect(w <= Hud.WIDTH + 0.5, "%s：右边面板不比屏幕上留的位置宽（%d / %d）" % [b, w, Hud.WIDTH])


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	for b in ["shanghai_1937", "luodian_1937", "dachang_1937", "hangzhouwan_1937"]:
		await _open(b)
		await _wait(0.2)
		_panel_fits(b)
		await _button("start")
		if s.hud.card_open():
			await _button("card_ok")
		_panel_fits(b + " 开战后")
	await _open("dachang_1937")
	var st: BattleState = s.state
	_expect(s.units._look(st.unit("c517")) == "south", "桂军第173师是南方部队")
	_expect(s.units._look(st.unit("c133")) == "sichuan", "川军是川军")
	_expect(s.units._look(st.unit("c1")) == "", "其他部队是中央军的样子")
	_expect(s.units._kit(st.unit("c517")) == "gx", "桂军用桂军的画")
	_expect("sc_" in _art("c133") and not "cn_" in _art("c133"), "川军用川军的画")
	_expect("cn_" in _art("c1") and not "gx_" in _art("c1"), "中央军用中央军的画")
	_expect("xiang_" in _art("c55") and not "cn_" in _art("c55"), "湘军（第19师）用湘军的画")
	_expect("de_" in _art("c87") and not "cn_" in _art("c87"), "德械师（第87师）用德械师的画")
	var ids := {}
	for u in st.side_units("CN"):
		var k: String = s.units._look(u)
		if k != "" and u.cell.x >= 0 and not ids.has(k):
			ids[k] = u.id
	print("画面上的：", ids)
	for k: String in ids:
		await _center(st.unit(ids[k]).cell, 0.9)
		await _shot("dachang_" + k)
	# a company of small groups close up, men in proportion to strength; a crowd far away
	var u55 := st.unit("c55")
	var men := func(id: String) -> int:
		return (s.units.piece(id).art.get_children().filter(func(c: Node) -> bool: return c is Sprite2D and "units/" in c.texture.resource_path) as Array).size()
	_expect(men.call("c55") == UnitLayer.near_men(u55.strength), "近看：兵力%d的部队画%d个人" % [u55.strength, men.call("c55")])
	u55.strength = 3
	s.units.refresh()
	await _wait(0.1)
	_expect(men.call("c55") == UnitLayer.near_men(3), "打残了，人就少：兵力3只剩%d个人" % UnitLayer.near_men(3))
	u55.strength = 9
	s.units.refresh()
	await _center(st.unit("c133").cell, 0.6)
	await _shot("near_groups")
	await _center(st.unit("c133").cell, 0.2)
	await _wait(0.3)
	_expect(not s.units.models_on and s.units.piece("c133").visible and not s.units.piece("c133").art.visible and s.units._crowds["c133"].visible, "远看：步兵变成一团人潮")
	await _shot("far_crowds")
	await _center(st.unit("c133").cell, 0.6)
	_expect(s.units.models_on and s.units.piece("c133").art.visible and not s.units._crowds["c133"].visible, "再放大，回到分组的样子")
	await _open("hangzhouwan_1937")
	st = s.state
	var col: BattleUnit = null
	for u in st.side_units("CN"):
		if u.kind == "column" and col == null:
			col = u
	_expect(col != null and "march" in _art(col.id), "大部队画成行军队列")
	_expect("gx_march" in _art("m173"), "桂军的大部队戴斗笠")
	for id in ["m173", col.id]:
		var u := st.unit(id)
		if u.cell.x >= 0:
			await _center(u.cell, 1.0)
			await _shot("hz_" + id)
	quit()
