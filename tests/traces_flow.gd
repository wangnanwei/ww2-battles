extends "res://tests/looks_flow.gd"
## What the fighting leaves on the map: craters, smoke over the ruins, fires and flares at night; kept in saved games.


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	DirAccess.remove_absolute("user://saves/dachang_manual.json")
	await _open("dachang_1937")
	var st: BattleState = s.state
	await _button("start")
	if s.hud.card_open():
		await _button("card_ok")
	# a cell of ours beside one of theirs: the front
	var front := HexMap.NONE
	for u in st.side_units("CN"):
		for n in st.map.neighbors(u.cell):
			var o := st.unit_at(n)
			if o and o.side != "CN" and front == HexMap.NONE:
				front = u.cell
	_expect(front != HexMap.NONE, "找到了前线")
	# ten days of shelling around it, and fights
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in 60:
		var c := front + Vector2i(r.randi_range(-4, 4), r.randi_range(-3, 3))
		if st.map.has_cell(c):
			st.shelled[c] = st.shelled.get(c, 0) + r.randi_range(1, 3)
	for i in 12:
		s.traces.note({"k": "attack", "at": front + Vector2i(r.randi_range(-2, 2), r.randi_range(-2, 2))})
	s._refresh()
	await _center(front, 0.55)
	await _time(1.5)
	await _shot("1_day")
	_expect(s.traces._ground.get_child_count() > 20, "炸过、打过的格子留下了弹坑和焦土")
	_expect(not s.traces._burning().is_empty(), "炸了几次的地方冒烟")
	st.turn += 1
	s._refresh()
	s.traces._next_flare = 0.0
	await _time(2.5)
	_expect(not s.traces._flares.is_empty(), "夜里前线打照明弹")
	await _shot("2_night")
	await _time(2.0)
	await _shot("3_night_later")
	await _center(front, 0.3)
	await _time(0.8)
	await _shot("4_night_far")
	var had: Dictionary = s.traces.fought.duplicate()
	_expect(s._save("manual"), "存档")
	s.traces.fought.clear()
	s._load(Session.save_name("manual"), "")
	_expect(s.traces.fought == had, "读档以后，打过仗的地方还在")
	st.turn += 1
	s._refresh()
	await _time(1.2)
	_expect(s.traces._flares.is_empty() or s.traces._night < 1.0, "天亮了，不再打照明弹")
	quit()
