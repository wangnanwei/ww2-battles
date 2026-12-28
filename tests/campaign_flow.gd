extends SceneTree
## The four battles one after another: from the menu into the first battle, its end, the roster of the divisions,
## and the second battle with what the first left. Pictures go to the folder in SHOTS.

var ok := true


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


const FILES := ["saves/manual.json", "saves/auto.json", "saves/luodian_manual.json", "saves/luodian_auto.json", "saves/dachang_manual.json", "saves/dachang_auto.json", "saves/hangzhouwan_manual.json", "saves/hangzhouwan_auto.json", "settings.cfg", "campaign.json"]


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
	await _click(m._buttons["new"])
	_expect(m._buttons["campaign"].text == "从第一场开始" and m._buttons["campaign_roster"].disabled, "还没打：从第一场开始")
	await _shot("c1_battles")
	await _click(m._buttons["campaign"])
	await _frames(10)
	_expect(Session.campaign and m._page != null, "会战：先选路线")
	await _shot("c2_choice1")
	await _click(m._buttons["course_history"])
	var b: BattleScreen = await _scene(Session.FIGHT)
	var st := b.state
	_expect(b.camp != null and st.veterans.is_empty(), "第一场没有老部队")
	await _click(b.hud._buttons["start"])
	await _click(b.hud._buttons["card_ok"])
	# what a battle might leave: the 88th took a place and lost half, the 98th came and was hardly touched
	b.deeds = {"c528": {"took": ["爱国女校"], "kills": 1}, "c98": {"took": [], "kills": 1}}
	for id: String in ["c523", "c524", "c527", "c528"]:
		st.unit(id).strength = 9
	var late := st.unit("c98")
	late.arrived = true
	late.cell = Vector2i(2, 2)
	st._by_cell[late.cell] = late
	st._end("partial", "测试：在这里结束")
	b._refresh()
	b._show_result()
	await _frames(10)
	_expect(b._result.buttons.has("camp") and b._result.buttons["camp"].text.contains("第2场"), "结算页：部队战绩，接着打第2场")
	await _shot("c3_result")
	await _click(b._result.buttons["camp"])
	m = await _scene(Session.MENU)
	_expect(m._buttons.has("campaign_next") and Session.battle == "luodian_1937", "部队战绩页，下一场是罗店")
	await _shot("c4_roster")
	var c := Campaign.open()
	_expect(is_equal_approx(float(c.done[BattleState.FIRST]["kept"]["88"]["kept"]), 0.9) and c.done[BattleState.FIRST]["kept"]["88"]["took"] == ["爱国女校"], "记下了第88师：保住90%，攻占爱国女校")
	await _click(m._buttons["campaign_next"])
	m = await _scene(Session.MENU)
	_expect(m._buttons.has("course_history"), "第2场：选路线")
	await _shot("c5_choice2")
	await _click(m._buttons["course_history"])
	b = await _scene(Session.FIGHT)
	st = b.state
	_expect(st.battle == "luodian_1937" and st.veterans.get("c584") == 2 and st.unit("c584").full_strength == 12 and st.unit("c584").strength == 12, "第98师带着战绩来：兵力+2（保住100%，比历史好得多，也打过仗）")
	_expect(b.over.vets.has("c584") and b.over.vets.has("c587") and not b.over.vets.has("c62"), "地图上只有第98师有老部队的记号")
	var vet := st.unit("c584")
	vet.cell = Vector2i(14, 22)
	vet.arrived = true
	st._by_cell[vet.cell] = vet
	_expect(b._unit_text(vet).contains("老部队"), "部队说明里写着老部队")
	await _click(b.hud._buttons["start"])
	_expect(b.hud._card_text.text.contains("从前面几场带来的部队") and b.hud._card_text.text.contains("第98师"), "第一天的卡片列出带来的部队")
	await _shot("c6_day1")
	await _click(b.hud._buttons["card_ok"])
	_expect(not b.over.intents.is_empty() and b.over.intents.any(func(t: Dictionary) -> bool: return t["place"] == "罗店镇") and b.hud._toast.text.contains("侦察"), "白天：侦察看到日军往罗店镇去（红箭头）")
	b.cam.set_view(b.map.center(b.over.intents[0]["target"]), 0.3)
	await create_timer(0.6).timeout
	await _shot("c6b_scout")
	b.settings.speed = 2
	await _click(b.hud._buttons["end"])
	while b._busy:
		await process_frame
	await _frames(10)
	_expect(b.state.is_night() and b.over.intents_night and b.over.intents.size() <= 1, "夜里：只看到大概的主攻方向，颜色变淡")
	await _shot("c6c_scout_night")
	if b.hud._card.visible:
		await _click(b.hud._buttons["card_ok"])
	await _click(b.hud._buttons["save"])
	await _click(b.hud._buttons["menu"])
	m = await _scene(Session.MENU)
	_expect(m._buttons["continue"].text.contains("会战"), "继续上次：写着会战")
	Session.campaign = false
	await _click(m._buttons["continue"])
	b = await _scene(Session.FIGHT)
	_expect(b.camp != null and b.state.unit("c584").full_strength == 12 and Session.campaign, "继续以后仍是会战，第98师仍是加强的")
	vet = b.state.unit("c584")
	vet.cell = Vector2i(14, 22)
	vet.arrived = true
	b.state._by_cell[vet.cell] = vet
	b.select(vet)
	b._refresh()
	b.cam.set_view(b.map.center(vet.cell), 0.55)
	await create_timer(0.5).timeout
	await _shot("c7_vets")
	b.cam.set_view(b.map.center(vet.cell), 0.22)
	await create_timer(0.5).timeout
	await _shot("c8_vets_far")
	# the same battle alone has no veterans
	await _click(b.hud._buttons["menu"])
	m = await _scene(Session.MENU)
	await _click(m._buttons["new"])
	_expect(m._buttons["campaign"].text.begins_with("继续：第2场"), "会战卡片：继续第2场")
	await _click(m._buttons["battle_luodian_1937"])
	await _frames(10)
	await _click(m._buttons["course_history"])
	b = await _scene(Session.FIGHT)
	_expect(b.camp == null and b.state.unit("c584").full_strength == 10, "单独打罗店：没有老部队")
	await _click(b.hud._buttons["menu"])
	m = await _scene(Session.MENU)
	await _click(m._buttons["new"])
	await _click(m._buttons["campaign_again"])
	await _click(m._buttons["campaign_again"])
	_expect(not Campaign.open().started(), "从头再来：点两次清掉战绩")
	for f: String in FILES:
		DirAccess.remove_absolute("user://" + f)
	print("会战流程：", "全部通过" if ok else "有没通过的")
	change_scene_to_file(Session.MENU)
	m = await _scene(Session.MENU)
	await _click(m._buttons["quit"])
