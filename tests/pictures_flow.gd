extends "res://tests/looks_flow.gd"
## The silhouette pictures of the key days come on top of the card of that day; every picture listed exists.


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://battles/pictures.json"))
	for k: String in all:
		if k.begins_with("_"):
			continue
		for p: Dictionary in all[k]:
			_expect(ResourceLoader.exists("res://assets/pictures/%s.png" % p["image"]), "有这张图：" + p["image"])
	for b: String in ["shanghai_1937", "luodian_1937", "dachang_1937", "hangzhouwan_1937"]:
		await _open(b)
		var st: BattleState = s.state
		var shown := 0
		for t in range(1, st.turns + 1):
			st.turn = t
			s._show_day([] as Array[BattleUnit])
			var has: bool = "[img=" in s.hud._card_text.text
			if has:
				shown += 1
				if shown == 1:
					await _wait(0.3)
					await _shot("%s_%d" % [b, t])
			s.hud.hide_card()
		var want := 0
		for p: Dictionary in all[b]:
			want += 1
		_expect(shown == want, "%s：%d 张插图都在当天的卡片上（看到 %d）" % [b, want, shown])
	# the warehouse: the morning the flag goes up
	s.queue_free()
	Session.battle = "dachang_1937"
	change_scene_to_file(Session.LAST)
	for i in 30:
		await process_frame
	var w := current_scene
	while not w.state.now().get("flag", false):
		w.state.turn += 1
	w._tell()
	await _time(0.4)
	_expect("[img=" in w._card_text.text, "四行仓库升旗的早上有插图")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/sihang.png")
	quit()
