extends SceneTree
## The Japanese intentions on the screen, in all four battles (BattleAI.intentions, MapOverlay._arrows):
## - by day at the start of the player's turn: red arrows from the Japanese units toward the places they make for, the
##   first broader, a ring and a plate at each place ("日军主攻：罗店镇（约3股）" and "你在这里：…"), a line in the panel
##   and in the message of the turn; in the city the defender strikes back at a place it lost;
## - at night: only the rough direction of the first thrust, faded, without a count;
## - the setting "地图上标出日军意图" takes all of it away and brings it back;
## - the 3D sample of Luodian shows the arrows on the ground.
## XDG_DATA_HOME=/tmp/intent_xdg_flow SHOTS=/tmp/intent_shots/flow timeout 1200 xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/intent_flow.gd

const BATTLES := ["luodian_1937", "dachang_1937", "hangzhouwan_1937", "shanghai_1937"]

var ok := true
var b: BattleScreen


func _init() -> void:
	_run.call_deferred()


func _expect(good: bool, what: String) -> void:
	ok = ok and good
	print("通过  " if good else "没通过  ", what)


func _frames(n := 8) -> void:
	for i in n:
		await process_frame


func _shot(n: String) -> void:
	await _frames(6)
	if OS.get_environment("SHOTS") != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + n + ".png")


func _press(x: Button) -> void:
	await _frames(3)
	x.pressed.emit()
	await _frames(4)


func _scene(file: String) -> Node:
	for i in 600:
		await process_frame
		if current_scene and current_scene.scene_file_path == file and current_scene.is_node_ready():
			break
	await _frames(20)
	_expect(current_scene.scene_file_path == file, "到了画面 " + file.get_file())
	return current_scene


func _close_cards() -> void:
	for i in 60:
		await ChoiceAnswer.answer(b)
		if b.memorial:
			b.memorial.close()
		elif b.hud.card_shown():
			b._on_button("card_ok")
		else:
			break
		await process_frame
	await _frames(4)


## The camera over all the arrows, beside the panel.
func _frame_arrows() -> void:
	var box := Rect2()
	for t: Dictionary in b.over.intents:
		for c: Vector2i in t["cells"] + [t["target"]]:
			var p := b.map.center(c)
			box = Rect2(p, Vector2.ZERO) if box.size == Vector2.ZERO and box.position == Vector2.ZERO else box.expand(p)
	box = box.grow(b.map.hex * 1.6)
	var room := Vector2(1920 - Hud.WIDTH - 60, 1080 - 60)
	var z := clampf(minf(room.x / box.size.x, room.y / box.size.y), 0.1, 0.45)
	b.cam.set_view(box.get_center() + Vector2(Hud.WIDTH * 0.5 / z, 0), z)
	await create_timer(0.8).timeout


func _run() -> void:
	for f: String in ["settings.cfg", "campaign.json"]:
		DirAccess.remove_absolute("user://" + f)
	var set := GameSettings.new()
	set.seen = PackedStringArray(Campaign.open().order)
	set.taught = true
	set.save()
	for battle: String in BATTLES:
		await _battle(battle)
	print("日军意图界面测试：", "全部通过" if ok else "有没通过的")
	quit(0 if ok else 1)


func _battle(battle: String) -> void:
	Session.battle = battle
	change_scene_to_file(Session.MENU)
	var m := await _scene(Session.MENU)
	await _press(m._buttons["new"])
	await _press(m._buttons["battle_" + battle])
	await _frames(10)
	if m._buttons.has("course_history") and is_instance_valid(m._buttons["course_history"]):
		await _press(m._buttons["course_history"])
	b = await _scene(Session.FIGHT)
	_expect(b.state.battle == battle, battle + "：开局")
	b.settings.speed = 2
	_expect(b.over.intents.is_empty() and not b.hud._event.text.contains("日军意图"), battle + "：部署时不标日军意图")
	await _press(b.hud._buttons["start"])
	await _close_cards()
	var st := b.state
	var list := b.over.intents
	_expect(list.size() <= 3 and (list.is_empty() or list[0]["main"]), battle + "：白天最多3路，第一路是主攻")
	if battle == "shanghai_1937":
		# the defender keeps to its strongpoints at first; once it loses one, it strikes back
		_expect(b.hud._event.text.contains("日军意图：侦察没看到要进攻的迹象"), "市区：开头日军只守据点，面板上这样写")
		await _shot("shanghai_day1")
		var p := st.map.place("aiguo")
		var u := st.side_units("CN")[0]
		var near: BattleUnit = null
		for x in st.side_units("CN"):
			if st.map.distance(x.cell, p["cell"]) < (st.map.distance(near.cell, p["cell"]) if near else 99) and st.unit_at(p["cell"]) == null:
				near = x
		u = near if near else u
		st._by_cell.erase(u.cell)
		u.cell = p["cell"]
		st._by_cell[u.cell] = u
		st.owners["aiguo"] = "CN"
		b._scout()
		b._refresh()
		list = b.over.intents
		_expect(not list.is_empty() and list[0]["kind"] == "counterattack" and list[0]["place"] == p["name"], "市区：中国军队拿下爱国女校，日军要反扑（%s）" % [list.map(func(t: Dictionary) -> String: return t["place"] + t["kind"])])
	else:
		_expect(not list.is_empty(), battle + "：白天看到日军的进攻方向：" + str(list.map(func(t: Dictionary) -> String: return "%s %s %d股" % [t["kind"], t["place"], t["n"]])))
	if list.is_empty():
		return
	_expect(b.hud._event.text.contains("日军意图：") and b.hud._event.text.contains(list[0]["place"]), battle + "：面板上写着日军意图")
	_expect(battle == "shanghai_1937" or b.hud._toast.text.contains("侦察：日军"), battle + "：回合开始的消息里有侦察")
	var plate := MapOverlay.intent_text([list[0]], false)
	_expect(plate.contains(list[0]["place"]) and plate.contains("股"), battle + "：牌子上写着 " + plate)
	_expect(b.over.held_text(list[0]["target"]).begins_with("你在这里："), battle + "：牌子下面一行写着你守在那里的部队：" + b.over.held_text(list[0]["target"]))
	_expect(b._hint().contains("红箭头：日军意图") and b._hint().contains("【玩法】"), battle + "：说明里讲红箭头是什么")
	await _frame_arrows()
	await _shot(battle.get_slice("_", 0) + "_day")
	b.cam.set_view(b.map.center(list[0]["target"]) + Vector2(Hud.WIDTH * 0.5 / 0.55, 0), 0.55)
	await create_timer(0.8).timeout
	await _shot(battle.get_slice("_", 0) + "_day_near")
	# the setting takes it away and brings it back
	b.settings.intents = false
	b.hud.settings_changed.emit()
	await _frames(4)
	_expect(b.over.intents.is_empty() and not b.hud._event.text.contains("日军意图"), battle + "：设置里关掉，箭头和那一行都没了")
	b.settings.intents = true
	b.hud.settings_changed.emit()
	await _frames(4)
	_expect(not b.over.intents.is_empty(), battle + "：再打开，箭头回来")
	if battle == "luodian_1937":
		await _three_d()
	# the night: only the rough direction
	await _press(b.hud._buttons["end"])
	while b._busy:
		await process_frame
	await _close_cards()
	if st.phase == BattleState.Phase.OVER:
		return
	_expect(st.is_night() and b.over.intents_night and b.over.intents.size() <= 1, battle + "：夜里只标大概的主攻方向")
	_expect(b.hud._event.text.contains("夜里"), battle + "：面板上写着夜里看不清")
	if not b.over.intents.is_empty():
		_expect(MapOverlay.intent_text(b.over.intents, true).begins_with("夜里看不清") and not MapOverlay.intent_text(b.over.intents, true).contains("股"), battle + "：夜里的牌子不写多少股")
		await _frame_arrows()
	await _shot(battle.get_slice("_", 0) + "_night")


func _three_d() -> void:
	var v: View3D = null
	for c in b.get_children():
		if c is View3D:
			v = c
	_expect(v != null, "罗店：有立体沙盘")
	if v == null:
		return
	v.turn(true)
	for i in 900:
		await process_frame
		if v.on and v.ground and not v.ground.is_loading():
			break
	await create_timer(1.0).timeout
	var t: Dictionary = b.over.intents[0]
	v.focus = b.map.center(t["target"]).lerp(b.over._intent_from(t), 0.4)
	v.dist = maxf(2600.0, b.map.center(t["target"]).distance_to(b.over._intent_from(t)) * 1.3)
	v._place()
	for i in 120:
		await process_frame
		if not v.ground.is_loading():
			break
	await _frames(10)
	await _shot("luodian_3d")
	_expect(v.on and v.marks != null, "罗店：立体沙盘里也标日军意图（箭头和红圈）")
	v.turn(false)
	await _frames(20)
