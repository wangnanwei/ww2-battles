extends SceneTree
## Looks at the map of the second battle as a player would. Pictures go to the folder in SHOTS.

var ok := true


func _init() -> void:
	_run.call_deferred()


func _expect(good: bool, what: String) -> void:
	ok = ok and good
	print("通过  " if good else "没通过  ", what)


func _shot(n: String, wait := 0.4) -> void:
	await create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	if OS.get_environment("SHOTS") != "":
		root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + n + ".png")


func _run() -> void:
	change_scene_to_file(Session.MENU)
	await create_timer(1.0).timeout
	var m := current_scene
	m._buttons["new"].pressed.emit()
	await _shot("m0_battles")
	m._buttons["battle_luodian_1937"].pressed.emit()
	await create_timer(2.0).timeout
	var b := current_scene
	_expect(b.scene_file_path == Session.FIGHT and b.state.battle == "luodian_1937", "从主菜单打开罗店地图")
	_expect(not b.hud._deploy.visible and b.hud._buttons["save"].disabled, "只看地图时没有战斗按钮")
	b._on_button("all")
	await create_timer(1.2).timeout
	await _shot("m1_all")
	for k: Array in [["m2_middle", "luodian", 0.3], ["m3_town", "luodian", 0.62], ["m4_landing", "chuanshazhen", 0.45], ["m5_yuepu", "yuepu", 0.45], ["m6_west", "caowang", 0.45]]:
		b.cam.set_view(b.map.place(k[1])["pos"], k[2])
		await _shot(k[0], 1.2)
	var p: Dictionary = b.map.place("luodian")
	b._go(p)
	await create_timer(1.5).timeout
	_expect(b.hud._info.text.contains("罗店镇") and b.hud._info.text.contains("集镇"), "点地名跳过去，显示地形")
	await _shot("m7_info")
	b._on_button("menu")
	await create_timer(1.0).timeout
	_expect(current_scene.scene_file_path == Session.MENU and Session.battle == BattleState.FIRST, "回到主菜单")
	print("看地图：", "全部通过" if ok else "有没通过的")
	SoundDesk.of(self).quit()
