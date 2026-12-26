extends "res://tests/field_flow.gd"
## The short levels on the screen: the list in the menu, Baoshan from the first order to the stars, the history and
## the memorial page, the best result on the card; then the Sihang Warehouse from the same list. Pictures go to SHOTS.
## Run with your own data folder (XDG_DATA_HOME), so that the best results of other runs do not count.


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	DirAccess.remove_absolute(Stars.file)
	Session.battle = "dachang_1937"
	change_scene_to_file(Session.MENU)
	var m := await _scene(Session.MENU)
	await _press(m._buttons["short"])
	await _shot("h_list")
	_expect(m._buttons.has("short_baoshan") and m._buttons.has("short_sihang"), "短关卡列表里有宝山和四行仓库")
	_expect(_card_text(m, "short_baoshan").contains("还没有打过"), "没打过时，卡片上写“还没有打过”")
	await _press(m._buttons["short_baoshan"])
	var w := await _scene(Session.LAST)
	_expect(w.data["id"] == "baoshan" and w._goals.visible, "打开的是宝山，面板上有星级目标")
	await _shot("h_how")
	await _press(w.buttons["ok"])
	await _shot("h_day1")
	await _press(w.buttons["ok"])
	await _shot("h_ready")
	w.click(w._pieces["k8"].position + Vector2(0, -30))
	_expect(w.picked == "k8", "点人能选中")
	await _shot("h_pick")
	w.click((w.ZONES["east"] as Rect2).get_center())
	_expect(w.state.post["k8"] == "east" and w.picked == "", "点城墙能调过去")
	var minutes := Time.get_ticks_msec()
	w.state.rng.seed = 3           # a game that gets to the last turn, so its card is seen too
	var last_seen := false
	while w.state.result == "":
		var t: int = w.state.turn
		_think(w.state)
		w._arrange()
		w._update()
		w.settings.speed = 0 if t in [2, 4, 6] else 2         # the air raid, the warships, the big day, seen as they are
		if t == 4:
			await _shot("h_turn4")
		w._end()
		if w.settings.speed == 0:
			await create_timer(1.0).timeout
			await _shot("h_fight%d" % t)
			await create_timer(2.4).timeout
			await _shot("h_attack%d" % t)
		while w.busy:
			await process_frame
		if w.state.result == "":
			if t == 4:
				await _shot("h_night")       # the card of the night of the 4th, with the telegram
			if w.state.is_last():
				last_seen = w._card_text.text.contains("最后一回合")
				await _shot("h_last")
			await _press(w.buttons["ok"])
	print("宝山一局（三个回合有动画）用了 %.0f 秒，守住 %d 个回合" % [(Time.get_ticks_msec() - minutes) / 1000.0, w.state.held_turns()])
	_expect(last_seen, "最后一回合的卡片说明这是最后一回合")
	_expect(w.buttons["home"].is_visible_in_tree() and w.buttons["history"].is_visible_in_tree(), "打完出结算：" + w.state.result)
	var stars: int = Stars.count(w.met)
	_expect(w._card_text.text.contains("★") and w.met.size() == 3, "结算上有星，三个目标各写做到没有（%d星）" % stars)
	await _shot("h_result")
	await _press(w.buttons["history"])
	_expect(w._card_text.text.contains("历史上") and w._card_text.text.contains("人民政协网"), "历史上：真实的经过和来源")
	await _shot("h_history")
	await _press(w.buttons["hero"])
	await create_timer(0.8).timeout
	var mem: Memorial = w.get_node_or_null("Memorial")
	_expect(mem != null and mem.people[0]["id"] == "yao_ziqing", "纪念页：姚子青")
	await _shot("h_memorial")
	if mem:
		await _press(mem.ok)
	await create_timer(0.5).timeout
	await _press(w.buttons["result"])
	await _press(w.buttons["home"])
	m = await _scene(Session.MENU)
	await _shot("h_list_after")
	_expect(m._buttons.has("short_baoshan"), "回到短关卡列表")
	var best: Dictionary = Stars.best("baoshan")
	_expect(not best.is_empty() and best["stars"] == stars and _card_text(m, "short_baoshan").contains(Stars.marks(stars)), "卡片上显示最好成绩：" + Stars.marks(stars))
	# the Sihang Warehouse from the same list, played quickly
	await _press(m._buttons["short_sihang"])
	w = await _scene(Session.LAST)
	_expect(w.data["id"] == "sihang", "从列表打开四行仓库")
	await _press(w.buttons["ok"])
	await _press(w.buttons["ok"])
	while w.state.result == "":
		_orders(w.state)
		w._arrange()
		w.settings.speed = 2
		w._end()
		while w.busy:
			await process_frame
		if w.state.result == "":
			await _press(w.buttons["ok"])
	await _shot("h_sihang_result")
	_expect(not Stars.best("sihang").is_empty(), "四行仓库也记下了星级")
	await _press(w.buttons["hero"])
	await create_timer(0.8).timeout
	mem = w.get_node_or_null("Memorial")
	_expect(mem != null and mem.people[0]["id"] == "xie_jinyuan", "纪念页：谢晋元")
	if mem:
		await _press(mem.ok)
	await _press(w.buttons["home"])
	m = await _scene(Session.MENU)
	_expect(_card_text(m, "short_sihang").contains("最好成绩"), "四行仓库的卡片上也有最好成绩")
	await _press(m._buttons["back"])
	await _shot("h_menu")
	print("短关卡流程：", "全部通过" if ok else "有没通过的")
	SoundDesk.of(self).quit()


## Like a player who reads the how-to: the heavy weapons where they help every side, the others where the attacks are biggest.
func _orders(s: WarehouseState) -> void:
	var ids := s.strength.keys().filter(func(id: String) -> bool: return s.strength[id] > 0)
	var heavy: String = s.data.get("support_fire", {"mg": 0.6}).keys().filter(func(k: String) -> bool: return k != "*")[0]
	if s.support != "" and heavy in ids:
		s.place(heavy, s.support)
		ids.erase(heavy)
	var order := s.sides.duplicate()
	order.sort_custom(func(a: String, b: String) -> bool: return s.attack_on(a) > s.attack_on(b))
	for i in ids.size():
		s.place(ids[i], order[i] if i < order.size() and s.attack_on(order[i]) > 0 else "inside")


## A careful player: every way of placing the companies, the one that looks safest (as tests/short_games.gd "think").
func _think(s: WarehouseState) -> void:
	var ids := s.strength.keys()
	var n_posts := s.posts.size()
	var best := {}
	var top := -INF
	for k in int(pow(n_posts, ids.size())):
		var n := k
		for id: String in ids:
			s.post[id] = s.posts[n % n_posts]
			n /= n_posts
		var x := 0.0
		for side in s.sides:
			var a := s.attack_on(side)
			if a > 0:
				var r := a / maxf(1.0, s.defence(side))
				x -= r * r + (6.0 if s.outlook(side) == "bad" else 0.0)
		x += s.at("inside").size() * (0.5 if s.wall.values().min() < 8 else 0.1)
		if x > top:
			top = x
			best = s.post.duplicate()
	s.post.assign(best)


## All the text on the card whose button has this id.
func _card_text(m: Node, id: String) -> String:
	var t := ""
	var box: Node = m._buttons[id].get_parent()
	for c in box.get_children():
		if c is Label:
			t += c.text + "\n"
		elif c is RichTextLabel:
			t += c.text + "\n"
	return t
