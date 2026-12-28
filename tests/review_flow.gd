extends SceneTree
## The review after a battle (scripts/ui/review.gd): the first battle played to the end, saved and loaded on the way
## (also as a game saved before the record was kept), the review opened from the result page, stepped and dragged along,
## what it shows checked against the record and the record against the game; the summary, a memorial, closing it
## leaves the field as it was; opened again from its file. Then the three other battles, a short game each, and the
## campaign and the single-division mode with their links. Pictures go to SHOTS.
## mkdir -p /tmp/rv /tmp/xdg_rv && XDG_DATA_HOME=/tmp/xdg_rv SHOTS=/tmp/rv xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/review_flow.gd

var ok := true


func _init() -> void:
	_run.call_deferred()


func _expect(good: bool, what: String) -> void:
	ok = ok and good
	print("通过  " if good else "没通过  ", what)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(n: String) -> void:
	await _frames(6)
	if OS.get_environment("SHOTS") != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + n + ".png")


func _press(b: Button) -> void:
	await _frames(3)
	_expect(b != null and b.is_visible_in_tree() and not b.disabled, "可以按“%s”" % (b.text if b else "?"))
	b.pressed.emit()
	await _frames(4)


func _scene(file: String) -> Node:
	for i in 600:
		await process_frame
		if current_scene and current_scene.scene_file_path == file and current_scene.is_node_ready():
			break
	await _frames(20)
	_expect(current_scene.scene_file_path == file, "到了画面 " + file.get_file())
	return current_scene


func _clean() -> void:
	for b in ["", "luodian_", "dachang_", "hangzhouwan_"]:
		for k in ["manual", "auto", "review", "review_camp", "review_solo"]:
			DirAccess.remove_absolute("user://saves/%s%s.json" % [b, k])
	for f in ["solo.json", "campaign.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)


func _new(battle: String) -> BattleScreen:
	Session.battle = battle
	Session.course = "history"
	Session.level = 1
	Session.slot = ""
	Session.review = ""
	Session.watch = false
	Session.teach = false
	change_scene_to_file(Session.FIGHT)
	var b: BattleScreen = await _scene(Session.FIGHT)
	b.settings.speed = 2
	return b


## One turn of the computer, with the cards that follow it closed.
func _end_turn(b: BattleScreen) -> void:
	if b.hud.card_open() and b.hud._card.visible:
		b._on_button("card_ok")
	b._refresh()
	b._calm = 0
	b._on_button("end")
	await process_frame
	while b._busy or b._friends:
		await process_frame
	if b.hud._card.visible and b._result == null:
		b._on_button("card_ok")
	await ChoiceAnswer.answer(b)
	if b.memorial:
		b.memorial.close()
	await process_frame


## Does the frame of the record agree with the field? Units that arrive after turn `key` are left out of it.
func _same(b: BattleScreen, f: Dictionary, key: int) -> bool:
	for u in b.state.units:
		var w := Chronicle.where(f, u.id)
		var due := u.arrived and u.turn <= maxi(1, key)
		if due != not w.is_empty():
			print("  不一致：", u.id, " 到达 ", u.arrived, " 记录 ", w)
			return false
		if due and (int(w[2]) != u.strength or (u.on_map() and Vector2i(int(w[0]), int(w[1])) != u.cell) or (not u.on_map() and int(w[0]) != -1)):
			print("  不一致：", u.id, " ", u.cell, " ", u.strength, " 记录 ", w)
			return false
	return true


## The map and the panel of the review show frame i as it was recorded.
func _shows(r: Review, i: int) -> bool:
	var f := r.frames[i]
	var good := r.at == i and r.state.turn == int(f["t"])
	for u in r.state.units:
		var w := Chronicle.where(f, u.id)
		var on := not w.is_empty() and int(w[0]) >= 0
		good = good and u.on_map() == on and (on or not r.bm.units.piece(u.id).visible)
		if on:
			good = good and u.cell == Vector2i(int(w[0]), int(w[1])) and u.strength == int(w[2])
	for id: String in r.rows:
		var w := Chronicle.where(f, id)
		good = good and (r.rows[id]["head"] as RichTextLabel).text.contains("兵力 %d / %d" % [int(w[2]), int(r.chron.full[id])])
	for id in r.mine:
		var w := Chronicle.where(f, id)
		var active: bool = not w.is_empty() and (int(w[0]) >= 0 or f.get("end", false) or i == 0 or Chronicle.where(r.frames[i - 1], id).is_empty() or int(Chronicle.where(r.frames[i - 1], id)[0]) >= 0)
		good = good and r.rows.has(id) == active
	if not good:
		print("  画面和记录不一致：第", i, "个")
	return good


func _run() -> void:
	_clean()
	await _first()
	for id: String in ["luodian_1937", "dachang_1937", "hangzhouwan_1937"]:
		await _short(id)
	await _campaign()
	await _solo()
	_clean()
	print("战后复盘流程测试：", "全部通过" if ok else "有没通过的")
	SoundDesk.of(self).quit()


# ---- the first battle, all of it

func _first() -> void:
	var b := await _new(BattleState.FIRST)
	await _press(b.hud._buttons["start"])
	_expect(b.chronicle.frames.keys() == [0] and _same(b, b.chronicle.frames[0], 0), "开战时记下了每个部队的位置和兵力")
	if b.hud._card.visible:
		b._on_button("card_ok")
	var by_hand := false             # one attack given on the screen, as a player gives it
	var bot := TestBot.new(b.state, "careful", "minor")
	var checked := 0
	var old_save := false
	while b.state.phase != BattleState.Phase.OVER:
		if not by_hand:
			by_hand = await _by_hand(b)
		bot.play()
		if b.state.phase == BattleState.Phase.OVER:
			break
		var was := b.state.turn
		await _end_turn(b)
		if b.state.phase == BattleState.Phase.PLAY and b.state.turn == was + 1:
			checked += 1
			if not _same(b, b.chronicle.frames.get(was, {"u": {}}), was):
				_expect(false, "第%d回合打完的记录和战场一样" % was)
		if b.state.turn == 5 and b.state.phase == BattleState.Phase.PLAY and not old_save:
			old_save = true
			var keys := b.chronicle.frames.keys()
			var n := b.chronicle.events.size()
			_expect(keys == [0, 1, 2, 3, 4] and n > 0, "打到第5回合：记下了%d个回合、%d件事" % [keys.size(), n])
			b._on_button("save")
			b._on_button("menu")
			await _scene(Session.MENU)
			Session.slot = Session.save_name("manual")
			change_scene_to_file(Session.FIGHT)
			b = await _scene(Session.FIGHT)
			b.settings.speed = 2
			_expect(b.chronicle.frames.keys() == keys and b.chronicle.events.size() == n and b.state.turn == 5, "存档读回来：前面4个回合的记录都在")
			var d := SaveFile.read(Session.save_name("manual"))           # as a game saved before the record was kept
			d.erase("chronicle")
			SaveFile.write(Session.save_name("manual"), d)
			b._on_button("load")
			await _frames(4)
			_expect(b.chronicle.frames.keys() == [4] and b.chronicle.events.is_empty() and _same(b, b.chronicle.frames[4], 4), "没有记录的旧存档也能读：从读档的回合记起")
			b._on_button("load_auto")
			await _frames(4)
			_expect(b.chronicle.frames.keys() == keys, "读自动存档：记录又回来了")
			bot = TestBot.new(b.state, "careful", "minor")
	b._refresh()
	if b._result == null:
		b._show_result()
	await _frames(10)
	_expect(by_hand, "有一次进攻是在画面上下的令")
	_expect(checked >= 8, "每回合打完都和战场核对过（%d次）" % checked)
	_expect(b._result != null and b._result.buttons.has("review"), "结算画面有“战后复盘”：%s" % b.state.result)
	_expect(SaveFile.exists(Review.slot_for(BattleState.FIRST, null)), "打完的一局存下来，以后还能复盘")
	print("  复盘文件大小：", FileAccess.get_file_as_bytes("%s/%s.json" % [SaveFile.DIR, Review.slot_for(BattleState.FIRST, null)]).size(), " 字节")
	var c := b.chronicle
	_expect(not c.final.is_empty() and c.final["t"] == b.state.turn and _same(b, c.final, 999), "战斗结束时的样子记下了")
	_expect(c.events.any(func(e: Dictionary) -> bool: return e["k"] == "fight") and c.events.any(func(e: Dictionary) -> bool: return e["k"] == "shell"), "记下了交战和炮击")
	var end_state := JSON.stringify(b.state.to_dict())
	var came := b.state.units.filter(func(u: BattleUnit) -> bool: return u.side == "CN" and u.arrived).size()
	await _press(b._result.buttons["review"])
	var r := b.review
	_expect(r != null and not b._result.visible and not b.hud.visible, "打开复盘，结算页先收起来")
	_expect(r.frames.size() == c.frames.size() + 1 and _shows(r, 0), "复盘从开战时开始，%d个画面" % r.frames.size())
	_expect(r.mine.size() == came, "列出到过战场的全部中国部队：%d个" % r.mine.size())
	_expect(r.rows.has("c523") and (r.rows["c523"]["real"] as RichTextLabel).text.contains("第88师第262旅的一个团"), "开战时：1937年一栏是部队的来历（stories.json）")
	_expect((r.rows["c523"]["real"] as RichTextLabel).text.contains("【推定】") and (r.rows["c523"]["real"] as RichTextLabel).text.contains("来源："), "1937年一栏带来源和标注")
	await _shot("a_start")
	for i in 3:
		await _press(r.buttons["next"])
	await create_timer(1.0).timeout
	_expect(_shows(r, 3), "按三次“下一回合”：地图和每个部队的兵力都是第3回合打完时的记录")
	await _press(r.buttons["back"])
	_expect(_shows(r, 2), "按“上一回合”回到第2回合")
	r.show_frame(1)
	var t1 := (r.rows["c523"]["real"] as RichTextLabel).text if r.rows.has("c523") else ""
	_expect(t1.contains("第262旅从八字桥方向攻日军据点") and t1.contains("【史实】"), "8月14日白天：第523团的1937年一栏是历史经过同一天的那一段")
	_expect(r.when(1).contains("8月14日") and r._day.text.contains("历史上的这一天") and r._day.text.contains("来源："), "上面是历史上的这一天，带来源")
	await _shot("b_turn1")
	var mid := r.frames.size() / 2
	var ev := InputEventMouseButton.new()           # a click on the bar of turns
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2((mid + 0.5) * r._strip.size.x / r.frames.size(), 30)
	r._strip._gui_input(ev)
	await _frames(4)
	_expect(_shows(r, mid), "点时间条，跳到第%d个画面" % mid)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = Vector2((mid + 2.5) * r._strip.size.x / r.frames.size(), 30)
	r._strip._gui_input(drag)
	await _frames(4)
	_expect(_shows(r, mid + 2), "拖时间条，跟着走")
	var moved := false
	for id in r.mine:
		moved = moved or r.mine_text(id, mid + 2).contains("从")
	_expect(moved or r.mine.any(func(id: String) -> bool: return r.mine_text(id, mid + 2).contains("守在")), "你的部队一栏说了去了哪里")
	await _shot("c_middle")
	r.toggle_play()
	await create_timer(Review.STEP_SECS * 2.5).timeout
	_expect(r.at >= mid + 3 and r.playing, "播放：一个回合一个回合往下走（到了第%d个）" % r.at)
	r.toggle_play()
	await _press(r.buttons["next"]) if r.at < r.frames.size() - 1 else await _frames(1)
	r.show_frame(r.frames.size() - 1)
	await _frames(4)
	_expect(_shows(r, r.frames.size() - 1) and r.when(r.at).contains("战斗结束"), "最后一个画面：战斗结束")
	var end_ok := r.rows.has("c524") and (r.rows["c524"]["real"] as RichTextLabel).text.contains("四行仓库")
	_expect(end_ok, "结束时：1937年一栏是部队的结局（第524团守四行仓库）")
	var fates := r.mine.all(func(id: String) -> bool:
		var t := r.mine_text(id, r.at)
		return t.contains("打到最后") or t.contains("被打光") or t.contains("撤出战场"))
	_expect(fates, "结束时：每个部队都写了这一局的结局")
	_expect(r.buttons.has("hero_huang_meixing"), "第264旅的黄梅兴：结束时有纪念的链接")
	await _shot("d_end")
	if r.buttons.has("hero_huang_meixing"):
		await _press(r.buttons["hero_huang_meixing"])
		_expect(r.memorial != null and r.memorial.people[0]["id"] == "huang_meixing", "点开纪念黄梅兴")
		await _shot("e_memorial")
		r.memorial.close()
		await _frames(4)
	await _press(r.buttons["sum"])
	var h: Dictionary = Session.json("history.json")
	_expect(r._sum.is_visible_in_tree() and not r._list.is_visible_in_tree(), "总结一页打开")
	_expect(r.summary.contains(h["losses"][0]) and r.summary.contains(h["compare"]["hq"][0]) and r.summary.contains("西点军校"), "总结：损失和要地放在1937年的史料旁边，带来源")
	_expect(r.summary.contains("打到最后还在战场上的"), "总结：哪些部队留到了最后")
	await _shot("f_summary")
	await _press(r.buttons["days"])
	b.cam.set_view(b.map.size * 0.5, b.cam.limits().x)
	r.pick("c88" if r.mine.has("c88") else r.mine[0])
	await _frames(30)
	await _shot("g_picked")
	await _compare(r, "shanghai_1937")
	await _press(r.buttons["close"])
	await _frames(6)
	_expect(b.review == null and b._result.visible and JSON.stringify(b.state.to_dict()) == end_state, "回到结算：战场和打开复盘前一模一样")
	await _press(b._result.buttons["menu"])
	await _scene(Session.MENU)
	Session.slot = Review.slot_for(BattleState.FIRST, null)
	Session.review = Session.slot
	Session.battle = BattleState.FIRST
	change_scene_to_file(Session.FIGHT)
	b = await _scene(Session.FIGHT)
	_expect(b.review != null and b.review.from_file and b.review.frames.size() == c.timeline().size(), "从存下的文件打开复盘：%d个画面" % b.review.frames.size())
	_expect(_shows(b.review, 0), "从文件打开：开战时的画面")
	await _press(b.review.buttons["close"])
	await _scene(Session.MENU)


## An attack ordered on the screen, as a player orders it (the bot moves through the rules alone). False if none can.
func _by_hand(b: BattleScreen) -> bool:
	if b.hud._card.visible:
		b._on_button("card_ok")
	for u in b.state.side_units("CN"):
		var list := b.state.targets(u)
		if list.is_empty():
			continue
		var o: BattleUnit = list[0]
		b.select(u)
		b._ask_attack(u, o)
		b._confirm()
		await process_frame
		while b._busy:
			await process_frame
		_expect(b.chronicle.events.any(func(e: Dictionary) -> bool: return e["t"] == b.state.turn and e["k"] == "fight" and e["a"] == u.id and e["o"] == o.id), "在画面上下令进攻：%s打%s，记下了" % [u.name, o.name])
		if b.memorial:
			b.memorial.close()
		return true
	return false


# ---- a short game of another battle

func _short(id: String) -> void:
	var b := await _new(id)
	await _press(b.hud._buttons["start"])
	for i in 3:
		await _end_turn(b)
	_expect(b.state.turn == 4 and b.chronicle.frames.keys() == [0, 1, 2, 3], "%s：打了三个回合，记下了" % id)
	b.state._end("near", "复盘测试：到此为止")
	b._show_result()
	await _frames(6)
	await _press(b._result.buttons["review"])
	var r := b.review
	_expect(r.frames.size() == 5 and not r.mine.is_empty(), "%s：复盘有5个画面，%d个部队" % [id, r.mine.size()])
	var good := true
	for i in r.frames.size():
		r.show_frame(i)
		await _frames(2)
		good = good and _shows(r, i)
	_expect(good, "%s：每个画面都和记录一样" % id)
	r.show_frame(1)
	await _frames(4)
	var named := r.mine.filter(func(u: String) -> bool: return not (r._named.get(u, []) as Array).is_empty())
	_expect(not named.is_empty(), "%s：历史经过写到了%d个部队" % [id, named.size()])
	_expect(r.summary.contains(Session.json("history.json")["losses"][0]), "%s：总结里有1937年的损失" % id)
	await _shot("h_" + id)
	await _compare(r, id)
	await _press(r.buttons["sum"])
	await _shot("i_" + id + "_summary")
	await _press(r.buttons["close"])
	_expect(b._result.visible, "%s：回到结算" % id)


## The map of 1937 beside the game: the same date in the history film, laid over or shown instead.
func _compare(r: Review, id: String) -> void:
	_expect(not r.track.is_empty() and r.buttons.has("view_both"), "%s：有“1937年”和“叠起来对照”" % id)
	var i := r.frames.size() - 2
	r.show_frame(i)
	await _press(r.buttons["view_real"])
	await _frames(4)
	var hf := r.history_frame(i)
	_expect(not hf.is_empty() and state_is(r, hf) and r._date.text.contains("1937年同一时间"), "%s：“1937年”：地图上每个部队都在历史上同一时间的位置（第%d回合）" % [id, r.history_turn(int(r.frames[i]["t"]))])
	_expect(r.state.history_date(r.history_turn(int(r.frames[i]["t"]))) == r.state.date(int(r.frames[i]["t"])), "%s：对的是同一天" % id)
	await _shot("m_" + id + "_real")
	r.key(_key(KEY_H))
	await _frames(4)
	_expect(r.view == "both" and r.buttons["view_both"].button_pressed and _shows(r, i), "%s：H 键换到“叠起来对照”：地图是你这一局" % id)
	_expect(not r.ghosts.marks.is_empty() and r.ghosts.get_parent() != null, "%s：叠起来对照：%d个金色虚线圈是1937年的位置" % [id, r.ghosts.marks.size()])
	var where := r.mine.filter(func(u: String) -> bool: return r.rows.has(u) and r.rows[u]["where"] != null and (r.rows[u]["where"] as RichTextLabel).text.contains("1937年："))
	_expect(not where.is_empty(), "%s：部队一栏写了这一局和1937年各在哪里" % id)
	_expect(r._day.text.contains("和1937年比"), "%s：上面写了要地的得失和1937年比" % id)
	await _shot("n_" + id + "_both")
	r.key(_key(KEY_H))
	await _frames(4)
	_expect(r.view == "mine" and r.ghosts.marks.is_empty() and _shows(r, i), "%s：再按 H 回到你这一局" % id)


func state_is(r: Review, f: Dictionary) -> bool:
	for u in r.state.units:
		var w := Chronicle.where(f, u.id)
		var on := not w.is_empty() and int(w[0]) >= 0
		if u.on_map() != on or (on and u.cell != Vector2i(int(w[0]), int(w[1]))):
			print("  1937年的地图不对：", u.id)
			return false
	return true


func _key(k: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	return e


# ---- the campaign and the single division

func _campaign() -> void:
	Campaign.open().clear()
	Session.campaign = true
	Session.solo = ""
	var b := await _new(BattleState.FIRST)
	_expect(b.camp != null and not b.camp is Solo, "会战模式的第1场")
	await _press(b.hud._buttons["start"])
	await _end_turn(b)
	b.state._end("near", "复盘测试：到此为止")
	b._show_result()
	await _frames(6)
	_expect(Review.saved(BattleState.FIRST, Campaign.open()) != "", "会战：第1场的复盘存下了")
	await _press(b._result.buttons["camp"])
	var m: Node = await _scene(Session.MENU)
	_expect(m._buttons.has("review_shanghai_1937"), "会战的部队战绩页有“战后复盘：第1场”")
	await _shot("j_campaign_page")
	await _press(m._buttons["review_shanghai_1937"])
	b = await _scene(Session.FIGHT)
	_expect(b.review != null and b.camp != null and not b.camp is Solo, "从会战页打开第1场的复盘")
	await _press(b.review.buttons["close"])
	m = await _scene(Session.MENU)
	_expect(m._buttons.has("campaign_next"), "关掉复盘，回到会战的部队战绩页")
	Campaign.open().clear()
	_expect(Review.saved(BattleState.FIRST, Campaign.open()) == "", "重新开始会战以后，旧的复盘不再列出")
	Session.campaign = false


func _solo() -> void:
	var c := Solo.begin("88")
	Session.solo = "88"
	var b := await _new(BattleState.FIRST)
	_expect(b.camp is Solo and b.friend != null, "单支部队：第88师打第1场")
	await _press(b.hud._buttons["start"])
	await _end_turn(b)
	await _end_turn(b)
	b.state._end("near", "复盘测试：到此为止")
	b._show_result()
	await _frames(6)
	await _press(b._result.buttons["review"])
	var r := b.review
	_expect(r.mine == ["c523", "c524", "c527", "c528"], "单支部队的复盘只列第88师的四个团")
	_expect(r.frames.size() == 4 and _shows(r, 0), "单支部队：4个画面")
	r.show_frame(2)
	await _shot("k_solo")
	await _press(r.buttons["close"])
	await _press(b._result.buttons["camp"])
	var m: Node = await _scene(Session.MENU)
	var p: SoloPage = m._page
	_expect(p != null and p.buttons.has("review_shanghai_1937"), "第88师的总结页有“战后复盘：第1场”")
	await _shot("l_solo_page")
	await _press(p.buttons["review_shanghai_1937"])
	b = await _scene(Session.FIGHT)
	_expect(b.review != null and b.review.mine.size() == 4, "从第88师的页面打开第1场的复盘")
	await _press(b.review.buttons["close"])
	m = await _scene(Session.MENU)
	_expect(m._page is SoloPage, "关掉复盘，回到第88师的页面")
	c = Solo.begin("87")
	_expect(Review.saved(BattleState.FIRST, c) == "", "换一个师：第88师的复盘不算它的")
	Session.solo = ""
