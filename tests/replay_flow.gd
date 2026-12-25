extends "res://tests/field_shots.gd"
## The history film: it plays by itself, can be stopped, skipped, sent back and to a day, and clicking a unit tells its story.


func _open(battle: String) -> void:
	if s:
		s.queue_free()
		await process_frame
	Session.battle = battle
	Session.campaign = false
	Session.watch = true
	s = load("res://scenes/battle_map.tscn").instantiate()
	root.add_child(s)
	await _wait()


func _until(r: Replay, step: int, most := 60.0) -> bool:
	var end := Time.get_ticks_msec() + int(most * 1000)
	while r.at < step and Time.get_ticks_msec() < end:
		if r.memorial and r.memorial.open:      # the film waits at a memorial until the viewer goes on
			r.memorial.close()
		await process_frame
	return r.at >= step


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	var shots := OS.get_environment("SHOTS")
	for b in ["shanghai_1937", "luodian_1937", "dachang_1937", "hangzhouwan_1937"]:
		if not Replay.exists("res://battles/" + b):
			continue
		await _open(b)
		var r: Replay = s.replay
		_expect(r != null and not s.hud.visible, "%s：打开的是历史经过，不是对局" % b)
		_expect(not Session.watch, "%s：下一次开战役还是对局" % b)
		var st: BattleState = s.state
		_expect(st.units.all(func(u: BattleUnit) -> bool: return u.turn <= 1 or not u.on_map()), "%s：后到的部队开头不在地图上" % b)
		await _time(1.5)
		if shots != "":
			await _shot(b + "_1")
		r.skip()
		_expect(await _until(r, 1, 20), "%s：下一段" % b)
		r.go_to(r.steps.size() - 1)
		_expect(await _until(r, r.steps.size() - 1, 30), "%s：一下跳到最后一段" % b)
		await _time(2.0)
		if shots != "":
			await _shot(b + "_last")
		var on := st.units.filter(func(u: BattleUnit) -> bool: return u.on_map()).size()
		r.go_to(0)
		await _time(1.0)
		_expect(r.at == 0 and st.turn == int(r.steps[0]["turn"]), "%s：回到第一段" % b)
		var again := st.units.filter(func(u: BattleUnit) -> bool: return u.on_map()).size()
		_expect(again <= on or again == st.units.filter(func(u: BattleUnit) -> bool: return u.turn <= 1).size(), "%s：回到开头时部队也回到开头" % b)
		# played through at speed, every step
		r.fast = true
		s.settings.speed = 2
		var errors := 0
		r.go_to(0)
		for i in r.steps.size():
			r.skip()
			await _time(0.05)
		_expect(await _until(r, r.steps.size() - 1, 120), "%s：一段一段放到底" % b)
		r.toggle_pause()
		_expect(r.paused, "%s：可以暂停" % b)
		r.toggle_pause()
		var u: BattleUnit = st.units.filter(func(x: BattleUnit) -> bool: return x.on_map() and s.stories.has(x.id)).front() if not s.stories.is_empty() else null
		if u:
			r.clicked(u.cell)
			_expect(r._info.text.contains("1937年的经过"), "%s：点部队看它的经历" % b)
	quit()
