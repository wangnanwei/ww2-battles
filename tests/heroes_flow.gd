extends "res://tests/field_shots.gd"
## Commanders and the fallen: the data matches the battles, a destroyed unit with people to remember shows the memorial
## once, the history film stops for it, and the gallery in the main menu opens each person.


func _open(battle: String, watch := false) -> void:
	if s:
		s.queue_free()
		await process_frame
	Session.battle = battle
	Session.campaign = false
	Session.watch = watch
	s = load("res://scenes/battle_map.tscn").instantiate()
	root.add_child(s)
	await _wait()


func _save(n: String) -> void:
	if OS.get_environment("SHOTS") != "":
		await _shot(n)


func _data() -> void:
	var all := Heroes.all()
	_expect(all.size() == 23, "名录里有23人（%d）" % all.size())
	var seen := {}
	var bad: Array[String] = []
	for h: Dictionary in all:
		if seen.has(h["id"]):
			bad.append("重复的编号 " + h["id"])
		seen[h["id"]] = true
		for k in ["name", "rank", "army", "date", "fate", "story", "tag", "src"]:
			if String(h.get(k, "")) == "":
				bad.append("%s 缺 %s" % [h["id"], k])
		if h["battle"] == "":
			if not (h["units"] as Array).is_empty():
				bad.append(h["id"] + " 没有战役却有部队")
			continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://battles/%s/units.json" % h["battle"]))
		var ids: Array = (d["units"] as Array).map(func(u: Dictionary) -> String: return u["id"])
		for id: String in h["units"]:
			if not id in ids:
				bad.append("%s 的部队 %s 不在 %s" % [h["id"], id, h["battle"]])
	_expect(bad.is_empty(), "每个人物的部队编号都在那一场里：" + "；".join(bad))
	var missing: Array[String] = []
	var n := 0
	for b in ["shanghai_1937", "luodian_1937", "dachang_1937", "hangzhouwan_1937"]:
		var r: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://battles/%s/replay.json" % b))
		for st: Dictionary in r["steps"]:
			for a: Dictionary in st.get("do", []):
				if a["k"] == "remember":
					for id: String in (a["hero"] if a["hero"] is Array else [a["hero"]]):
						n += 1
						if Heroes.one(id).is_empty():
							missing.append(id)
	_expect(missing.is_empty() and n >= 15, "历史经过里纪念的%d人都在名录里：%s" % [n, "、".join(missing)])


## Destroys a unit as the computer would and lets the turn end.
func _destroy(id: String) -> void:
	var st: BattleState = s.state
	var u := st.unit(id)
	u.arrived = true
	u.strength = 0
	st.put(u, HexMap.NONE)
	await s._end_turn()
	await _wait(0.6)


func _game() -> void:
	await _open("shanghai_1937")
	s.settings.speed = 2
	await _button("start")
	if s.hud.card_open():
		await _button("card_ok")
	_expect(s.memorial == null, "开局没有纪念画面")
	await _destroy("c528")
	_expect(s.memorial != null, "第528团被打光，出现纪念画面")
	if s.memorial:
		_expect(s.memorial.people.size() == 1 and s.memorial.people[0]["id"] == "huang_meixing", "纪念的是黄梅兴")
		_expect(s.hud.card_open(), "纪念画面开着时，地图和按钮都等着")
		await _time(0.8)
		await _save("1_game_memorial")
	var turn: int = s.state.turn
	await _button("end")
	await _wait(0.3)
	_expect(s.state.turn == turn, "纪念画面开着时不能结束回合")
	await _wait(0.5)
	if s.memorial:            # the click on "end" may have closed it; then this click closes the card under it
		await _button("card_ok")
		await _wait(0.6)
	_expect(s.memorial == null, "点一下就关上")
	while s.hud.card_open():
		await _button("card_ok")
		await _wait(0.3)
	await _destroy("c527")
	_expect(s.memorial == null, "第527团也打光时，黄梅兴不再出现第二次")
	while s.hud.card_open():
		await _button("card_ok")
		await _wait(0.3)
	# two people of one unit, in the second battle
	await _open("luodian_1937")
	s.settings.speed = 2
	await _button("start")
	if s.hud.card_open():
		await _button("card_ok")
	await _destroy("c402")
	_expect(s.memorial != null and s.memorial.people.size() == 2, "第402团两位：蔡炳炎、李维藩")
	await _time(0.8)
	await _save("2_game_two")
	if s.memorial:
		s._on_button("card_ok")
		await _wait(0.6)
	_expect(s.memorial == null, "“继续”也能关上")


## A whole game of the second battle played by the bot: whoever is remembered, is remembered once.
func _real() -> void:
	await _open("luodian_1937")
	var st: FieldState = s.state
	st.rng.seed = 5
	s.settings.speed = 2
	await _button("start")
	var bot := FieldBot.new(st, "history")
	var seen: Array[String] = []
	var twice := false
	while st.phase != BattleState.Phase.OVER:
		if s.memorial:
			for h: Dictionary in s.memorial.people:
				twice = twice or h["id"] in seen
				seen.append(h["id"])
			if seen.size() == s.memorial.people.size():
				await _save("9_real_game")
			await _button("card_ok")
			await _wait(0.5)
			continue
		if s.hud.card_open():
			await _button("card_ok")
			continue
		bot.play()
		s._refresh()
		if st.phase == BattleState.Phase.OVER:
			break
		await _time(0.9)
		await _button("end")
		while s._busy:
			await process_frame
		await _wait(0.6)
		await ChoiceAnswer.answer(s)
	print("这一局纪念了：", seen)
	_expect(not twice, "整局打下来，每个人只纪念一次")


func _film() -> void:
	for want: Array in [["shanghai_1937", "huang_meixing", "3_film"], ["dachang_1937", "liao_xiong", "4_film_three"], ["dachang_1937", "xie_jinyuan", "5_film_last"]]:
		await _open(want[0], true)
		var r: Replay = s.replay
		await _time(1.0)
		var at := -1
		for i in r.steps.size():
			for a: Dictionary in r.steps[i].get("do", []):
				if a["k"] == "remember" and want[1] in (a["hero"] if a["hero"] is Array else [a["hero"]]):
					at = i
		r.fast = true
		r.go_to(at)
		var end := Time.get_ticks_msec() + 40000
		while (r.memorial == null or not want[1] in r.memorial.people.map(func(h: Dictionary) -> String: return h["id"])) and Time.get_ticks_msec() < end:
			await process_frame
		_expect(r.memorial != null, "%s：历史经过放到第%d段时停下来纪念" % [want[0], at + 1])
		if r.memorial == null:
			continue
		await _time(3.0)
		_expect(r.at == at and r.memorial != null, "%s：纪念画面开着时，影片等着" % want[0])
		await _save(want[2])
		if want[1] == "liao_xiong":
			r.skip()            # the next step closes it
			await _time(1.0)
			_expect(r.memorial == null and r.at == at + 1, "%s：按“下一段”就关上，接着放" % want[0])
		else:
			await _click(r.memorial.ok.get_global_rect().get_center())
			await _time(0.6)
			_expect(r.memorial == null, "%s：按“继续”关上" % want[0])
	# jumping back from the memorial
	await _open("luodian_1937", true)
	var r: Replay = s.replay
	await _time(1.0)
	r.fast = true
	var at := -1
	for i in r.steps.size():
		for a: Dictionary in r.steps[i].get("do", []):
			if a["k"] == "remember" and at < 0:
				at = i
	r.go_to(at)
	var end := Time.get_ticks_msec() + 30000
	while r.memorial == null and Time.get_ticks_msec() < end:
		await process_frame
	_expect(r.memorial != null, "罗店：韩应斌")
	r.go_to(0)
	await _time(1.0)
	_expect(r.memorial == null and r.at == 0, "纪念画面开着时也能跳回第一段")


func _gallery() -> void:
	if s:
		s.queue_free()
		s = null
		await process_frame
	Session.battle = "shanghai_1937"
	var m: Node = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(m)
	await _time(1.5)
	await _save("6_menu")
	var b: Button = m._buttons["heroes"]
	await _click(b.get_global_rect().get_center())
	await _time(0.8)
	_expect(m._page != null and m._buttons.has("hero_xie_jinyuan"), "主菜单打开“将领与英烈”")
	var n := 0
	for k: String in m._buttons:
		n += 1 if k.begins_with("hero_") else 0
	_expect(n == 23, "列出了全部23人（%d）" % n)
	await _save("7_gallery")
	for id in ["wu_keren", "xie_jinyuan", "sun_liren", "zhu_yaohua"]:
		await _click(m._buttons["hero_" + id].get_global_rect().get_center())
		await _time(1.0)
		_expect(m.memorial != null and m.memorial.people[0]["id"] == id, "点名字看到 " + id)
		await _save("8_one_" + id)
		var k := InputEventKey.new()
		k.keycode = KEY_ESCAPE
		k.pressed = true
		root.push_input(k)
		await _time(0.6)
		_expect(m.memorial == null and m._page != null, "Esc 只关上纪念画面，名录还在")
	m.queue_free()


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	_data()
	await _game()
	await _real()
	await _film()
	await _gallery()
	quit()
