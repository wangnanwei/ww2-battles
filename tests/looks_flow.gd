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
	_expect(s.units._look(st.unit("c55")) == "", "其他部队是中央军的样子")
	_expect("gx_rifle" in _art("c517"), "桂军用桂军的画")
	_expect("sc_rifle" in _art("c133"), "川军用川军的画")
	_expect("cn_rifle" in _art("c55"), "中央军不变")
	var ids := {}
	for u in st.side_units("CN"):
		var k: String = s.units._look(u)
		if k != "" and u.cell.x >= 0 and not ids.has(k):
			ids[k] = u.id
	print("画面上的：", ids)
	for k: String in ids:
		await _center(st.unit(ids[k]).cell, 0.9)
		await _shot("dachang_" + k)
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
