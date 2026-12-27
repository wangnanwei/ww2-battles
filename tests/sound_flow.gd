extends "res://tests/field_shots.gd"
## The narrator of the history film and the soldiers' voices in battle.
## This machine has no text-to-speech voices: the computer's speech is replaced by a stand-in that records what it is
## asked and says "finished" only when the test tells it to. So the order, the waiting, pause, resume and stop are tested,
## not the sound of a real voice.

var bad := 0


class FakeSpeech:
	extends Narrator.Speech
	var calls: Array[String] = []
	var said: Array[String] = []
	var ids: Array[int] = []
	var end: Callable
	var list := [
		{"name": "Li-mu", "id": "com.apple.voice.compact.zh-CN.Li-mu", "language": "zh_CN"},
		{"name": "Samantha", "id": "com.apple.voice.compact.en-US.Samantha", "language": "en_US"},
		{"name": "Tingting", "id": "com.apple.voice.compact.zh-CN.Tingting", "language": "zh_CN"},
		{"name": "Meijia", "id": "com.apple.voice.compact.zh-TW.Meijia", "language": "zh_TW"},
		{"name": "Kyoko", "id": "com.apple.voice.compact.ja-JP.Kyoko", "language": "ja_JP"},
	]

	func can() -> bool:
		return true

	func voices() -> Array:
		return list

	func speak(text: String, _voice: String, _volume: int, _rate: float, id: int) -> void:
		calls.append("speak")
		said.append(text)
		ids.append(id)

	func pause() -> void:
		calls.append("pause")

	func resume() -> void:
		calls.append("resume")

	func stop() -> void:
		calls.append("stop")

	func on_end(call: Callable) -> void:
		end = call

	## The line being read comes to its end, as the computer would say.
	func finish() -> void:
		if end.is_valid() and not ids.is_empty():
			end.call(ids[-1])


func _check(ok: bool, what: String) -> void:
	_expect(ok, what)
	if not ok:
		bad += 1


func _open(battle: String, watch: bool) -> void:
	if s:
		s.queue_free()
		await process_frame
	Session.battle = battle
	Session.campaign = false
	Session.watch = watch
	s = load("res://scenes/battle_map.tscn").instantiate()
	root.add_child(s)
	await _wait()


func _until(f: Callable, most: float) -> bool:
	var end := Time.get_ticks_msec() + int(most * 1000)
	while not f.call() and Time.get_ticks_msec() < end:
		var r: Replay = s.replay if s and "replay" in s else null
		if r and r.memorial and r.memorial.open:
			r.memorial.close()
		await process_frame
	return f.call()


func _run() -> void:
	_check(not BattleVoices.enabled, "游戏里先不放士兵喊声、军号和撤退的乱声")
	BattleVoices.enabled = true          # the machinery is kept and checked, for real recordings later
	DirAccess.remove_absolute("user://settings.cfg")
	var shots := OS.get_environment("SHOTS")
	_words()
	await _narration(shots)
	await _battle(shots)
	print("声音测试：%s" % ("全部通过" if bad == 0 else "%d 项没通过" % bad))
	Narrator.stand_in = null
	await _time(1.0)
	SoundDesk.of(self).quit()


## What is read: no tags, no sources, numbers in words; and which voice is picked.
func _words() -> void:
	_check(Narrator.clean("1937年8月13日，第88师第262旅【史实】（来源：《申报》1937年8月14日）") == "一九三七年八月十三日，第八十八师第二六二旅",
			"读出来的：年份逐字读，日期和师按数读，长番号逐字读，不读【史实】和来源（%s）"
			% Narrator.clean("1937年8月13日，第88师第262旅【史实】（来源：《申报》1937年8月14日）"))
	_check(Narrator.clean("伤亡10000多人，损失60%，约420人，2-3天，3.5公里，下午3时") == "伤亡一万多人，损失百分之六十，约四百二十人，二到三天，三点五公里，下午三时",
			"数字读成中文（%s）" % Narrator.clean("伤亡10000多人，损失60%，约420人，2-3天，3.5公里，下午3时"))
	_check(Narrator.clean("[color=#c9a24a]后来[/color]") == "后来", "不读画面上的颜色标记")
	var f := FakeSpeech.new()
	_check(Narrator.pick(f.list).get("name", "") == "Tingting", "选中文女声婷婷，不选男声、不选英语日语")
	var better := f.list + [{"name": "Tingting (Enhanced)", "id": "com.apple.voice.enhanced.zh-CN.Tingting", "language": "zh_CN"}]
	_check(Narrator.pick(better).get("name", "") == "Tingting (Enhanced)", "装了婷婷增强版，就用增强版")
	_check(Narrator.pick([f.list[0], f.list[1], f.list[3]]).get("name", "") == "Meijia", "没有大陆的女声，用台湾的美佳")
	_check(Narrator.pick([f.list[1], f.list[4]]).is_empty(), "没有中文声音，就不读")


func _narration(shots: String) -> void:
	var fake := FakeSpeech.new()
	Narrator.stand_in = fake
	await _open("shanghai_1937", true)
	var r: Replay = s.replay
	_check(r != null and r.narr != null, "历史经过有解说")
	_check(r.narr.voice_name == "Tingting", "用婷婷的声音")
	_check(await _until(func() -> bool: return fake.said.size() >= 1, 10), "第一段开始就读")
	_check(fake.said[0] == Narrator.clean(r.steps[0]["say"]), "读的是第一段的字幕")
	_check(fake.said.all(func(t: String) -> bool: return not "【" in t and not "来源" in t), "不读标注和来源")
	await _time(1.0)
	_check(SoundDesk.of(self).duck_level() < -1.0, "读的时候，枪炮声和音乐让一让（%.1f dB）" % SoundDesk.of(self).duck_level())
	# the film waits for her: far longer than the time it gives to read a line, and still on the first step
	await _time(maxf(Replay.LEAST, String(r.steps[0]["say"]).length() * Replay.READ) + 4.0)
	_check(r.at == 0 and fake.said.size() == 1, "没读完，不放下一段（已等%.0f秒）" % (maxf(Replay.LEAST, String(r.steps[0]["say"]).length() * Replay.READ) + 5.0))
	if shots != "":
		await _shot("narr_1_reading")
	# pause and go on
	r.toggle_pause()
	_check(fake.calls[-1] == "pause", "暂停时声音也停")
	await _time(0.5)
	r.toggle_pause()
	_check(fake.calls[-1] == "resume", "继续时接着读")
	fake.finish()
	_check(await _until(func() -> bool: return r.at == 1, 6), "读完了才放下一段")
	_check(await _until(func() -> bool: return fake.said.size() == 2, 10), "下一段接着读")
	_check(fake.said[1] == Narrator.clean(r.steps[1]["say"]), "按顺序读第二段")
	await _time(1.0)
	# jumping on cuts the line short and starts the next
	var n := fake.said.size()
	r.skip()
	_check(fake.calls.has("stop"), "跳到下一段，正在读的停下")
	_check(await _until(func() -> bool: return fake.said.size() == n + 1, 10) and fake.said[-1] == Narrator.clean(r.steps[2]["say"]),
			"跳过去以后读新的一段")
	r.go_to(0)
	_check(await _until(func() -> bool: return r.at == 0 and fake.said[-1] == Narrator.clean(r.steps[0]["say"]), 10), "回到第一段，重新读第一段")
	# the memorial holds her
	r.narr.set_held(true)
	_check(fake.calls[-1] == "pause", "纪念画面打开时，解说停下等")
	r.narr.set_held(false)
	_check(fake.calls[-1] == "resume", "纪念画面关上，接着读")
	# the narration off from the film's own button: the film goes on by reading time
	var b: Button = r.buttons["voice"]
	_check(b.text == "解说：正常", "按钮写着解说正常")
	b.pressed.emit()
	_check(b.text == "解说：轻" and s.settings.narration == 1, "按一下变轻")
	if shots != "":
		await _shot("narr_2_panel")
	b.pressed.emit()
	_check(b.text == "解说：关闭" and s.settings.narration == 0, "再按一下关掉")
	_check(GameSettings.new().narration == 0, "关掉解说记下来了")
	n = fake.said.size()
	var was := r.at
	fake.finish()
	r.skip()
	_check(await _until(func() -> bool: return r.at >= was + 2, 40), "关了解说，片子照样按字幕的时间往下放")
	_check(fake.said.size() == n, "关了解说，不再读")
	await _time(1.5)
	_check(SoundDesk.of(self).duck_level() > -0.5, "不读的时候，声音回来")
	b.pressed.emit()
	_check(s.settings.narration == 2, "再按一下，回到正常")
	# no voice at all: only the subtitles, and a line that says so
	fake.list = [{"name": "Samantha", "id": "x", "language": "en_US"}]
	await _open("shanghai_1937", true)
	r = s.replay
	_check(r.narr.voice == "" and r._voice_note.text.contains("没有中文朗读声音"), "电脑没有中文声音：只有字幕，写一句说明")
	var said := fake.said.size()
	_check(await _until(func() -> bool: return r.at >= 1, 40), "没有声音也照常放")
	_check(fake.said.size() == said, "没有声音就不读")
	Narrator.stand_in = null
	s.queue_free()
	s = null
	await process_frame


func _battle(shots: String) -> void:
	await _open("shanghai_1937", false)
	var st: BattleState = s.state
	s.settings.speed = 0
	await _button("start")
	if s.hud.card_open():
		await _button("card_ok")
	var v: BattleVoices = s.show_.voices
	_check(v != null, "战场上有士兵的声音")
	v.rng.seed = 1937
	var cn: BattleUnit = null
	for u in st.side_units("CN"):
		if u.kind == "infantry" and u.on_map() and cn == null:
			cn = u
	var jp: BattleUnit = null
	for u in st.side_units("JP"):
		if u.kind == "infantry" and u.on_map() and jp == null:
			jp = u
	# our attack: a charge (or the bugle first), and the defenders may shout back
	v.clock = 100.0
	var e := {"k": "attack", "id": cn.id, "target": jp.id, "from": cn.cell, "at": jp.cell, "hit": 0, "back": 0, "fort": 0, "broke": false,
			"dead": false, "lost": false}
	await _center(cn.cell, 0.6)
	var ours := func() -> bool: return v.heard.any(func(c: String) -> bool: return c.begins_with("cn_charge") or c == "bugle_cn")
	for i in 5:          # not every attack has a shout; over a few far apart, one does
		v.clock += 30.0
		s.show_.play(e)
		await _time(0.4)
		if shots != "" and i == 0:
			await _shot("voice_1_charge")
		while s.show_._playing:
			await process_frame
		if ours.call():
			break
	_check(ours.call(), "我军进攻：喊冲啊、杀，或者吹冲锋号（%s）" % [v.heard])
	_check(not v.heard.any(func(c: String) -> bool: return c.begins_with("jp_charge")), "我军进攻时日军不喊冲锋")
	# again at once: not another charge, the field is not a choir
	var n := v.heard.filter(func(c: String) -> bool: return c.contains("charge")).size()
	for i in 5:
		v.fight("CN", "JP")
	_check(v.heard.filter(func(c: String) -> bool: return c.contains("charge")).size() == n, "接连几次交战，不会每次都喊")
	_check(v.sounding() <= BattleVoices.MOST, "同时最多两段人声（%d）" % v.sounding())
	# their attack, some seconds later: Japanese cries
	var e2 := e.duplicate()
	e2["id"] = jp.id
	e2["target"] = cn.id
	e2["from"] = jp.cell
	e2["at"] = cn.cell
	var theirs := func() -> bool: return v.heard.any(func(c: String) -> bool: return c.begins_with("jp_charge") or c == "bugle_jp") \
			and v.heard.any(func(c: String) -> bool: return c.begins_with("cn_hold"))
	for i in 8:          # by chance a fight may be quiet; over several far apart it is not
		v.clock += 30.0
		await s.show_.play(e2)
		if theirs.call():
			break
	_check(v.heard.any(func(c: String) -> bool: return c.begins_with("jp_charge") or c == "bugle_jp"), "日军进攻：喊突撃、万歳（%s）" % [v.heard])
	_check(v.heard.any(func(c: String) -> bool: return c.begins_with("cn_hold")), "我军挨打时喊顶住、打")
	# a unit falling back: the din of a retreat
	v.clock += 30.0
	var to := HexMap.NONE
	for c in st.map.neighbors(cn.cell):
		if st.unit_at(c) == null and st.can_enter(c, cn) and to == HexMap.NONE:
			to = c
	await s.show_.play({"k": "fall", "id": cn.id, "from": cn.cell, "at": to, "held": []})
	_check(v.heard[-1] == "din_cn", "后撤时一片混乱的喊声、脚步、零星枪声")
	if shots != "":
		await _shot("voice_2_retreat")
	s._refresh()
	# the settings: off means nothing, and the bus is muted
	v.clock += 30.0
	var had := v.heard.size()
	s.settings.shouts = false
	s.show_.apply_settings()
	v.fight("CN", "JP", false, false, true)
	v.din("JP")
	_check(v.heard.size() == had, "关了士兵喊声，就一声也没有")
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Voices")), "关了士兵喊声，喊声那一路静音")
	s.settings.shouts = true
	s.settings.sound = false
	s.show_.apply_settings()
	v.fight("CN", "JP", false, false, true)
	_check(v.heard.size() == had and AudioServer.is_bus_mute(AudioServer.get_bus_index("Voices")), "关了枪炮声，喊声也关")
	s.settings.sound = true
	s.show_.apply_settings()
	_check(not AudioServer.is_bus_mute(AudioServer.get_bus_index("Voices")), "都打开，喊声那一路有声")
	# the settings window has the two new switches
	s.hud.show_settings(true)
	await _wait(0.3)
	var box := s.hud._set as SettingsBox
	var texts: Array[String] = []
	for c in box.find_children("*", "", true, false):
		if c is Label or c is Button:
			texts.append(c.text)
	_check("历史解说" in texts and not "士兵喊声、军号" in texts, "设置里有历史解说，没有士兵喊声（先不做）")
	var vp := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	_check(vp.encloses(box.get_global_rect()), "设置窗口在屏幕里放得下")
	if shots != "":
		await _shot("voice_3_settings")
	s.hud.show_settings(false)
