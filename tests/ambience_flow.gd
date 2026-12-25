extends "res://tests/looks_flow.gd"
## The sounds of the battlefield: wind and distant guns by day, insects at night, water beside a river; none after the battle.


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	await _open("dachang_1937")
	var st: BattleState = s.state
	var desk := SoundDesk.of(self)
	await _button("start")
	if s.hud.card_open():
		await _button("card_ok")
	await _time(3.5)
	_expect(desk.bed_level("wind") > 0.3 and desk.bed_level("guns") > 0.3, "白天有风声和远处的炮声")
	_expect(desk.bed_level("insects") == 0.0, "白天没有虫鸣")
	# beside the creek, close up
	var water := HexMap.NONE
	for y in st.map.rows:
		for x in st.map.cols:
			if water == HexMap.NONE and st.map.terrain_key(Vector2i(x, y)) == "W":
				water = Vector2i(x, y)
	await _center(water, 0.6)
	await _time(3.5)
	_expect(desk.bed_level("water") > 0.4, "镜头到了河边，听得见水声")
	await _center(water + Vector2i(12, 0) if st.map.has_cell(water + Vector2i(12, 0)) else water - Vector2i(12, 0), 0.6)
	st.turn += 1
	s._refresh()
	await _time(3.5)
	_expect(desk.bed_level("insects") > 0.3, "夜里有虫鸣")
	_expect(desk.bed_level("wind") < 0.5, "夜里风小了")
	# the music follows the fighting: drums when fights come one after another, silence when a key place falls
	st.turn += 1
	s._refresh()
	await _time(3.0)
	_expect(desk.playing() == "dachang_day" and desk.drums_level() == 0.0, "第三场白天放自己的变奏，平时没有鼓")
	for i in 6:
		desk.hush()
		await _time(0.3)
	await _time(2.0)
	_expect(desk.drums_level() > 0.5, "接连几场战斗，鼓点进来")
	await _time(30.0)
	_expect(desk.drums_level() < 0.2, "战斗停了，鼓点慢慢退下去")
	desk.fall_silent(3.0)
	await _time(1.6)
	_expect(desk.quiet_level() < 0.05, "丢了要地，音乐停下")
	await _time(10.0)
	_expect(desk.quiet_level() > 0.9, "过一会儿音乐慢慢回来")
	desk.play("menu")
	await _time(3.5)
	_expect(desk.bed_level("wind") == 0.0 and desk.bed_level("guns") == 0.0, "回到主菜单，战场的声音停了")
	# every battle has its own variation by day
	for b: String in ["shanghai_1937", "luodian_1937", "hangzhouwan_1937"]:
		await _open(b)
		_expect(s._day_piece() == b.get_slice("_", 0) + "_day", b + "：白天放自己的变奏")
	# the summary film at the very end has music; the openings have none
	s.queue_free()
	Session.battle = "hangzhouwan_1937"
	Session.film = "ending.json"
	change_scene_to_file(Session.OPENING)
	await _time(1.0)
	_expect(current_scene._score.playing, "结尾总结短片配了乐")
	current_scene._leave()
	await _time(1.0)
	Session.film = "opening.json"
	change_scene_to_file(Session.OPENING)
	await _time(1.0)
	_expect(not current_scene._score.playing and desk.playing() == "", "开场片仍然不配乐")
	quit()
