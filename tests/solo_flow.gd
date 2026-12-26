extends SceneTree
## The single-division mode: choosing the 88th Division in the menu, the first battle played to its end with the
## division's counters moved automatically and the friends moved by the computer, then the film of the battle it was
## not in, the third battle with what the first left, a saved game taken up again, and the summary at the end.
## Pictures go to the folder in SHOTS.

var ok := true
const FILES := ["saves/manual.json", "saves/auto.json", "saves/luodian_manual.json", "saves/luodian_auto.json", "saves/dachang_manual.json", "saves/dachang_auto.json", "saves/hangzhouwan_manual.json", "saves/hangzhouwan_auto.json", "settings.cfg", "campaign.json", "solo.json"]


func _init() -> void:
	_run.call_deferred()


func _frames(n := 8) -> void:
	for i in n:
		await process_frame


func _shot(n: String) -> void:
	await _frames(4)
	if OS.get_environment("SHOTS") != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + n + ".png")


func _click(b: Button) -> void:
	await _frames(3)
	var at := b.get_global_rect().get_center()
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.pressed = down
		root.push_input(e, true)
		await process_frame
	await _frames(4)


func _expect(good: bool, what: String) -> void:
	ok = ok and good
	print("通过  " if good else "没通过  ", what)


func _scene(file: String) -> Node:
	for i in 400:
		await process_frame
		if current_scene and current_scene.scene_file_path == file and current_scene.is_node_ready():
			break
	await _frames(20)
	_expect(current_scene.scene_file_path == file, "到了画面 " + file.get_file())
	return current_scene


## Closes the cards and memorials that wait for the player.
func _clear(b: BattleScreen) -> void:
	for i in 10:
		if b.memorial or b.hud.card_open() and not (b._result and b._result.visible):
			b._on_button("card_ok")
			await _frames(2)
		else:
			return


## Ends the turn and waits for the friends and the enemy.
func _end(b: BattleScreen) -> void:
	await _clear(b)
	b._calm = 0
	b._on_button("end")
	var until := Time.get_ticks_msec() + 120000
	while b._busy and Time.get_ticks_msec() < until:
		await process_frame
	await _frames(3)


func _run() -> void:
	for f: String in FILES:
		DirAccess.remove_absolute("user://" + f)
	var set := GameSettings.new()
	set.seen = PackedStringArray(Campaign.open().order)      # the films are tested elsewhere
	set.taught = true
	set.save()
	Session.battle = BattleState.FIRST
	change_scene_to_file(Session.MENU)
	var m := await _scene(Session.MENU)
	await _shot("s0_menu")
	await _click(m._buttons["solo"])
	var p: SoloPage = m._page
	_expect(p != null and p.buttons.has("solo_87") and p.buttons.has("solo_58") and p.buttons.size() == Solo.all().size() + 1, "主菜单：单支部队，%d个师可选" % Solo.all().size())
	_expect(Solo.all().filter(func(f: Dictionary) -> bool: return f["german"]).map(func(f: Dictionary) -> String: return f["key"]) == ["87", "88", "36"], "德械师是第87、88、36师")
	await _shot("s1_choice")
	# the data agrees with the units of each battle and with the campaign
	var camp := Campaign.open()
	var agree := true
	for f: Dictionary in Solo.all():
		var cf := camp.formation(f["key"])
		agree = agree and cf.get("units") == f["units"]
		for b: String in f["units"]:
			var st := BattleState.load_battle("res://battles/" + b, 0)
			for id: String in f["units"][b]:
				agree = agree and st.unit(id) != null and st.unit(id).side == "CN"
		for b: String in camp.order:
			agree = agree and (f["units"].has(b) or f["elsewhere"].has(b))
	_expect(agree, "每个师的部队编号都在那一场里，和会战的数据一致；不在的场都写了去向")
	await _click(p.buttons["solo_88"])
	await _frames(6)
	p = m._page
	_expect(Solo.read() != null and Solo.read().key == "88" and p.buttons.has("solo_next") and p.buttons["solo_next"].text.contains("第1场"), "选了第88师：下一场是第1场")
	await _shot("s2_division")
	await _click(p.buttons["solo_next"])
	var b: BattleScreen = await _scene(Session.FIGHT)
	var st := b.state
	_expect(b.camp is Solo and b.friend != null and b.friend.own.keys() == ["c523", "c524", "c527", "c528"], "第1场：只指挥第88师的四个团")
	# a friend can be looked at but not ordered
	var fr := st.unit("c517")
	b.select(fr)
	_expect(b.over.marks.is_empty() and b._selected() == null and b.hud._info.text.contains("友军"), "部署时：点友军只看说明，不能摆放")
	var own := st.unit("c523")
	b.select(own)
	_expect(not b.over.marks.is_empty() and b._selected() == own and b.hud._info.text.contains("你的部队"), "部署时：自己的团可以摆放")
	await _click(b.hud._buttons["start"])
	_expect(b.hud._card_text.text.contains("单支部队") and b.hud._card_text.text.contains("523团"), "第一天的卡片说明你指挥哪几个团")
	await _shot("s3_day1")
	await _clear(b)
	b.select(fr)
	var spot := HexMap.NONE
	for c in st.reach(fr):
		if st.can_stop(st.reach(fr), c) and c != fr.cell:
			spot = c
			break
	b._on_order(b.map.center(spot))
	await _frames(3)
	_expect(fr.cell != spot and not fr.moved, "右键给友军下命令：没有用")
	b.select(fr)
	b._on_button("build")
	await _frames(3)
	_expect(not fr.acted, "选中友军按“修工事”：没有用")
	_expect(b.hud._buttons["next"].text.contains("（4）"), "“下一个部队”只数自己的四个团")
	b.select(own)
	var go := HexMap.NONE
	for c in b.over.marks:
		if b.over.marks[c] in ["go", "stop"]:
			go = c
			break
	b._on_order(b.map.center(go))
	while b._busy:
		await process_frame
	_expect(own.cell == go, "右键给自己的团下命令：走过去了")
	b.cam.set_view(b.map.center(own.cell), 0.5)
	await create_timer(0.5).timeout
	await _shot("s4_own")
	# the friends' turn, shown on the screen
	var where := {}
	for u in b.friend.friends():
		where[u.id] = [u.cell, u.strength]
	await _clear(b)
	b._calm = 0
	b._on_button("end")
	var saw := false
	var until := Time.get_ticks_msec() + 60000
	while not saw and Time.get_ticks_msec() < until:
		await process_frame
		saw = b._friends
	_expect(saw, "结束回合以后：友军行动")
	await create_timer(1.2).timeout
	await _shot("s5_friends")
	while b._busy:
		await process_frame
	var moved := 0
	for id: String in where:
		var u := st.unit(id)
		moved += 1 if u.cell != where[id][0] or u.strength != where[id][1] else 0
	_expect(b.friend.done > 0 and moved > 0, "友军自己动了：%d个动作，%d个部队位置或兵力变了" % [b.friend.done, moved])
	# the rest of the battle: the division's counters by the computer standing in for the player
	b.settings.speed = 2
	var others: Array = st.units.filter(func(u: BattleUnit) -> bool: return u.side == "CN" and not b.friend.own.has(u.id)).map(func(u: BattleUnit) -> String: return u.id)
	var me := FriendAI.for_battle(st, others)
	var guard := 0
	while st.phase != BattleState.Phase.OVER and guard < 40:
		guard += 1
		await _clear(b)
		me.play()
		b._refresh()
		if st.phase != BattleState.Phase.OVER:
			await _end(b)
			await create_timer(0.5).timeout
	await _frames(10)
	_expect(st.phase == BattleState.Phase.OVER and b._result != null, "第1场打完：%s，第%d回合" % [ResultPage.NAMES.get(st.result, st.result), st.turn])
	_expect(b._result.buttons.has("camp") and b._result.buttons["camp"].text.contains("第88师"), "结算页：第88师的战绩，接着往下")
	await _clear(b)
	await _shot("s6_result")
	var c := Solo.read()
	_expect(c.done.has(BattleState.FIRST) and not c.kept(BattleState.FIRST).is_empty() and c.done[BattleState.FIRST]["kept"].size() == 1, "记下了第88师在第1场的战绩，只记这一个师：%s" % c.deeds_line(c.kept(BattleState.FIRST)))
	await _click(b._result.buttons["camp"])
	m = await _scene(Session.MENU)
	p = m._page
	_expect(p is SoloPage and p.buttons.has("solo_next") and p.buttons["solo_next"].text.contains("历史经过") and p.buttons.has("solo_skip"), "第88师不在罗店：第2场改看历史经过")
	await _shot("s7_after1")
	await _click(p.buttons["solo_next"])
	b = await _scene(Session.FIGHT)
	_expect(b.replay != null and b.state.battle == "luodian_1937" and b.replay.buttons.has("solo_next"), "罗店放的是历史经过，有“接着往下”")
	await create_timer(1.5).timeout
	await _shot("s8_film")
	await _click(b.replay.buttons["solo_next"])
	m = await _scene(Session.MENU)
	p = m._page
	c = Solo.read()
	_expect(c.done.get("luodian_1937", {}).get("result") == Solo.ELSEWHERE and p.buttons["solo_next"].text.contains("第3场"), "看完罗店，下一场是第3场大场")
	await _click(p.buttons["solo_next"])
	b = await _scene(Session.FIGHT)
	st = b.state
	var change := int(c.changes(BattleState.load_battle("res://battles/dachang_1937", 0)).get("c88", 0))
	_expect(st.battle == "dachang_1937" and b.friend.own.keys() == ["c88"] and int(st.veterans.get("c88", 0)) == change and st.veterans.size() == (1 if change != 0 or st.veterans.has("c88") else 0), "第3场：只指挥第88师，兵力按第1场的战绩变化 %+d，别的师不变" % change)
	_expect(b.over.vets.has("c88") and b.over.own.has("c88") and not b.over.own.has("c87"), "地图上第88师有老部队和自己部队的记号")
	await _click(b.hud._buttons["start"])
	await _clear(b)
	b.settings.speed = 2
	var before := b.friend.done
	await _end(b)
	_expect(b.friend.done > before, "大场：友军也会自己行动（%d个动作）" % (b.friend.done - before))
	b.cam.set_view(b.map.center(st.unit("c88").cell), 0.3)
	await create_timer(0.5).timeout
	await _clear(b)
	await _shot("s9_dachang")
	await _click(b.hud._buttons["save"])
	await _click(b.hud._buttons["menu"])
	m = await _scene(Session.MENU)
	_expect(m._buttons["continue"].text.contains("单支部队"), "继续上次：写着单支部队")
	await _click(m._buttons["continue"])
	b = await _scene(Session.FIGHT)
	_expect(b.camp is Solo and b.friend != null and b.friend.own.has("c88") and Session.solo == "88" and not Session.campaign, "读档以后仍是单支部队，只指挥第88师")
	await _click(b.hud._buttons["menu"])
	m = await _scene(Session.MENU)
	await _click(m._buttons["solo"])
	p = m._page
	_expect(p.buttons.has("solo_resume_battle") and p.buttons["solo_next"].text.contains("重新开始"), "第88师的页面：可以继续存档里的第3场")
	await _click(p.buttons["solo_resume_battle"])
	b = await _scene(Session.FIGHT)
	_expect(b.camp is Solo and b.state.battle == "dachang_1937" and b.state.turn >= 2, "继续第3场：从存档的地方接着打")
	await _click(b.hud._buttons["menu"])
	m = await _scene(Session.MENU)
	# an ordinary battle afterwards commands everybody
	await _click(m._buttons["new"])
	await _click(m._buttons["battle_shanghai_1937"])
	await _frames(10)
	if not is_instance_valid(m) or m != current_scene:      # the menu reloads with the backdrop of the first battle
		m = await _scene(Session.MENU)
	await _click(m._buttons["course_history"])
	b = await _scene(Session.FIGHT)
	_expect(b.camp == null and b.friend == null and b.over.own.is_empty(), "单独打第1场：所有部队都听指挥")
	await _click(b.hud._buttons["menu"])
	m = await _scene(Session.MENU)
	# the summary, once the last battle is done
	c = Solo.read()
	c.done["dachang_1937"] = {"result": "near", "level": 1, "kept": {"88": {"kept": 0.4, "start": 9, "end": 4, "lost": 0, "took": [], "kills": 1}}}
	c.done["hangzhouwan_1937"] = {"result": "partial", "level": 1, "kept": {"88": {"kept": 1.0, "start": 5, "end": 5, "lost": 0, "took": [], "kills": 0}}}
	c.save()
	await _click(m._buttons["solo"])
	p = m._page
	_expect(p.buttons.has("solo_film") and p.get_child(0).get_child(0).get_child(0).text.contains("打完了"), "四场打完：第88师的总结")
	await _shot("s10_summary")
	await _click(p.buttons["solo_other"])
	await _frames(4)
	p = m._page
	_expect(p.buttons.has("solo_resume"), "换一个师的页面：可以接着打原来的")
	await _click(p.buttons["solo_87"])
	_expect(Solo.read().key == "88" and p.buttons["solo_87"].text.contains("再点一次"), "选别的师：先提醒会放弃原来的进度")
	await _click(p.buttons["solo_87"])
	await _frames(4)
	_expect(Solo.read().key == "87" and not Solo.read().started(), "再点一次：换成第87师，从头开始")
	for f: String in FILES:
		DirAccess.remove_absolute("user://" + f)
	print("单支部队流程：", "全部通过" if ok else "有没通过的")
	change_scene_to_file(Session.MENU)
	m = await _scene(Session.MENU)
	await _click(m._buttons["quit"])
