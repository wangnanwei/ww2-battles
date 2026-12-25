extends SceneTree
## The map of the whole theatre, from the menu and in both battles. Pictures go to the folder in SHOTS.

var ok := true


func _init() -> void:
	_run.call_deferred()


func _expect(good: bool, what: String) -> void:
	ok = ok and good
	print("通过  " if good else "没通过  ", what)


func _shot(n: String) -> void:
	for i in 6:
		await process_frame
	if OS.get_environment("SHOTS") != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + n + ".png")


func _page(at: Node) -> TheatrePage:
	for c in at.get_children():
		if c is TheatrePage and not c.is_queued_for_deletion():
			return c
	return null


func _run() -> void:
	Session.battle = BattleState.FIRST
	change_scene_to_file(Session.MENU)
	for i in 30:
		await process_frame
	current_scene._buttons["theatre"].pressed.emit()
	var t := _page(current_scene)
	_expect(t != null and t.day == 0, "主菜单能打开战区全图")
	for i in t._d["days"].size():
		t.buttons["day%d" % i].pressed.emit()
		_expect(t.day == i and t._text.text.contains("来源"), "翻到" + t.buttons["day%d" % i].text)
		await _shot("t_day%d" % i)
	t.buttons["lost"].pressed.emit()
	await _shot("t_lost3")
	_expect(t._text.text.contains("为什么要守松江"), "讲清楚松江丢了会怎样")
	t.buttons["day7"].pressed.emit()
	t.buttons["lost"].pressed.emit()
	await _shot("t_lost2")
	_expect(t._text.text.contains("为什么要守大场"), "讲清楚大场丢了会怎样")
	t.buttons["day2"].pressed.emit()
	t.buttons["lost"].pressed.emit()
	await _shot("t_lost")
	_expect(t._text.text.contains("为什么要守罗店"), "讲清楚罗店丢了会怎样")
	t.buttons["day5"].pressed.emit()
	for i in 20:
		t.zoom_at(t._p(t._d["places"][3].slice(1)), 1.12)
	for i in 90:
		await process_frame
	await _shot("t_near")
	_expect(t._z > 0.3, "能放大")
	for i in 40:
		t.zoom_at(Vector2(10, 10), 0.8)
	var k: Array = t._d["ground"]
	_expect(t._p([k[0], k[1]]).x <= 0.5 and t._p([k[0], k[1]]).y <= 0.5, "缩到最小，也不露出边")
	t.buttons["back"].pressed.emit()
	for i in 4:
		await process_frame
	_expect(_page(current_scene) == null, "能返回")
	for id: String in ["luodian_1937", "shanghai_1937", "dachang_1937", "hangzhouwan_1937"]:
		Session.battle = id
		change_scene_to_file(Session.FIGHT)
		for i in 60:
			await process_frame
		var b := current_scene
		b._on_button("start")
		b._on_button("card_ok")
		var before := JSON.stringify(b.state.to_dict())
		b._on_button("theatre")
		t = _page(b)
		_expect(t != null and t._live() and b.hud.card_open(), "战场上能打开：" + id)
		await _shot("t_" + id)
		b._on_button("end")
		_expect(JSON.stringify(b.state.to_dict()) == before, "看图的时候，战局不变")
		t.closed.emit()
		for i in 4:
			await process_frame
		_expect(not b.hud.card_open(), "关掉以后可以继续打")
	print("战区全图测试：", "全部通过" if ok else "有没通过的")
	SoundDesk.of(self).quit()
