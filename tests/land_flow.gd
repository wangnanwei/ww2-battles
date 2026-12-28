extends "res://tests/looks_flow.gd"
## The Jiangnan look of the map: creeks with banks, reeds and willows, glinting water; houses that turn to ruins where
## the fighting was, and come back as ruins after a saved game is read; the typhoon of 15 and 16 August; the moonlit night.
## Run: XDG_DATA_HOME=/tmp/xdg_land SHOTS=/tmp/ld xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3
##      --audio-driver Dummy --resolution 1920x1080 -s tests/land_flow.gd


func _start(b: String) -> void:
	await _open(b)
	await _button("start")
	if s.hud.card_open():
		await _button("card_ok")


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	DirAccess.remove_absolute("user://saves/luodian_manual.json")
	for p in [["shanghai_1937", "bazi"], ["luodian_1937", "luodian"], ["dachang_1937", "dachang"], ["hangzhouwan_1937", "songjiang"]]:
		await _start(p[0])
		_expect(s.land.visible and s.land.texture != null, "%s：有水面图层" % p[0])
		_expect(s.ruins._houses.size() > 50, "%s：读到了房子（%d格有房子）" % [p[0], s.ruins._houses.size()])
		var c: Vector2i = s.map.place(p[1])["cell"]
		await _center(c, 0.8)
		await _time(0.6)
		await _shot(p[0] + "_1_near")
		await _center(c, 0.3)
		await _shot(p[0] + "_2_far")
	# a town before and after days of shelling and fighting; the ruins come back from a saved game
	await _start("luodian_1937")
	var st: BattleState = s.state
	var town: Vector2i = s.map.place("luodian")["cell"]
	await _center(town, 0.8)
	await _shot("town_1_before")
	_expect(s.ruins.count() == Vector2i.ZERO, "开战前没有废墟")
	st.shelled[town] = 4
	for n in st.map.neighbors(town):
		st.shelled[n] = 1 + (n.x + n.y) % 3
		s.traces.note({"k": "attack", "at": n})
	s.traces.note({"k": "attack", "at": town})
	s._refresh()
	await _wait(0.3)
	var hit: Vector2i = s.ruins.count()
	_expect(st.is_ruin(town) and hit.y > 10, "炸成废墟的镇子：%d座房子烧过，%d座只剩断墙" % [hit.x, hit.y])
	await _shot("town_2_after")
	await _center(town, 0.45)
	await _shot("town_3_after_far")
	# less shelled cells are only partly hit
	var light := HexMap.NONE
	for n in st.map.neighbors(town):
		if s.ruins._houses.has(n) and s.ruins.damage(n) <= 4:
			light = n
	if light != HexMap.NONE:
		var sh := Ruins.shares(s.ruins.damage(light))
		_expect(sh.y < 0.3, "挨炸少的格子只毁了一小部分（%.2f）" % sh.y)
	_expect(s._save("manual"), "存档")
	st.shelled.clear()
	s.traces.fought.clear()
	s._refresh()
	await _wait(0.1)
	_expect(s.ruins.count() == Vector2i.ZERO, "清掉以后没有废墟")
	s._load(Session.save_name("manual"), "")
	await _wait(0.3)
	_expect(s.ruins.count() == hit, "读档以后废墟一样不少（%s / %s）" % [s.ruins.count(), hit])
	# night over the burning town: moonlit blue, fires and flares brighter
	st.turn += 1
	s._refresh()
	_expect(s.light._tween != null and s.light._tween.is_running() and not s.light.dawn, "天黑时先放一段黄昏")
	s.traces._next_flare = 0.0
	await _time(3.5)          # the dusk plays first, then the moonlit night (scripts/ui/day_light.gd)
	_expect(s.traces._light.modulate.r > 1.5, "夜里火光更亮")
	_expect(s._world.modulate.b > s._world.modulate.r + 0.2, "夜里是月光的蓝色")
	await _center(town, 0.7)
	await _time(0.5)
	await _shot("night_1_town")
	await _center(town, 0.3)
	await _shot("night_2_far")
	# the typhoon: only on the days the history gives it
	await _start("shanghai_1937")
	st = s.state
	_expect(s.rain_now() == 0.0, "8月13日没有雨")
	var c2: Vector2i = s.map.place("bazi")["cell"]
	while st.date() < 815:
		st.turn += 1
	s._refresh()
	await _center(c2, 0.8)
	await _time(2.5)
	_expect(st.day_info().get("weather", "") == "台风" and s.weather.raining() and s.land.rain() > 0.9, "8月15日台风：下雨")
	await _shot("typhoon_1_day")
	await _center(c2, 0.3)
	await _shot("typhoon_2_far")
	st.turn += 1
	s._refresh()
	await _center(c2, 0.8)
	await _time(3.5)
	await _shot("typhoon_3_night")
	var m: Color = s._world.modulate
	_expect(m.r < DayLight.NIGHT.r and m.b > m.r + 0.3, "台风的夜里更暗、更蓝")
	var u: Color = m * s.units.modulate
	_expect(absf(u.r - DayLight.NIGHT_UNITS.r) < 0.02 and absf(u.b - DayLight.NIGHT_UNITS.b) < 0.02, "雨夜里棋子和平常的夜里一样亮，看得清")
	s.light.motion = false          # "reduce motion": no flashes in the stormy night
	s.light._next_flash = 0.0
	var lit := 0.0
	for i in 6:
		await _time(0.1)
		lit = maxf(lit, s.light.flash)
	_expect(lit == 0.0, "关掉动画以后，雨夜里没有远处的闪光")
	s.light.motion = true
	while st.date() < 817:
		st.turn += 1
	s._refresh()
	for i in 16:          # the rain eases off over a second or two; this machine draws slowly
		await _time(0.5)
		if not s.weather.raining():
			break
	_expect(not s.weather.raining() and s.land.rain() == 0.0, "8月17日雨停了")
	# ruined lane blocks in the city
	var hq: Vector2i = s.map.place("hq")["cell"]
	for n in [hq] + st.map.neighbors(hq):
		if st.map.terrain_key(n) == "L":
			st.shelled[n] = 3
	s._refresh()
	await _center(hq, 0.7)
	await _time(0.5)
	await _shot("city_ruins")
	_expect(s.ruins.count().y > 0, "市区炸成废墟的街区有断墙")
	# the setting: the water stands still
	s.settings.motion = false
	s.hud.settings_changed.emit()
	var t: float = s.land._clock
	await _time(0.5)
	_expect(s.land._clock == t and not s.weather.motion, "关掉动画以后水面不动")
	s.settings.motion = true
	s.hud.settings_changed.emit()
	quit()
