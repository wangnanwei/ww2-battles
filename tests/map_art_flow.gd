extends "res://tests/looks_flow.gd"
## The painted map: fields of the season, villages of white-walled houses with yards, bamboo and trees, towns and the
## dense lanes of the city, all drawn from assets/map_art/atlas.png (scripts/ui/map_art.gd); and the camps that grow
## where a unit holds its ground and stay behind when it leaves (scripts/ui/camps.gd).
## Run: XDG_DATA_HOME=/tmp/xdg_mp SHOTS=/tmp/mp timeout 900 xvfb-run -a -s "-screen 0 1920x1080x24" godot
##      --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/map_art_flow.gd
## VIEWS_ONLY=1 takes only the views of the four maps (used for the picture before the change).

const SPOTS := [["shanghai_1937", "bazi"], ["luodian_1937", "luodian"], ["dachang_1937", "dachang"], ["hangzhouwan_1937", "songjiang"]]


func _start(b: String) -> void:
	await _open(b)
	await _button("start")
	if s.hud.card_open():
		await _button("card_ok")


## A view closer than the camera allows today: the closer camera that is coming lets the player go about twice as near.
func _force(c: Vector2i, z: float) -> void:
	s.cam.zoom = Vector2(z, z)
	s.cam.position = s.map.center(c) + Vector2(190.0 / z, 0)
	s.cam.force_update_scroll()
	s.cam.view_changed.emit()
	await _wait(0.2)


func _views(b: String, place: String) -> void:
	var c: Vector2i = s.map.place(place)["cell"]
	await _center(c, s.cam.limits().x)
	await _time(0.3)
	await _shot(b + "_1_far")
	await _center(c, 0.42)
	await _time(0.3)
	await _shot(b + "_2_normal")
	await _center(c, 0.8)
	await _time(0.3)
	await _shot(b + "_3_near")
	await _force(c, 1.6)
	await _time(0.5)
	await _shot(b + "_4_closer")


func _camp_at(c: Vector2i) -> Dictionary:
	for k: Dictionary in s.camps.camps():
		if Vector2i(k["cell"][0], k["cell"][1]) == c:
			return k
	return {}


## The unit stays where it is through `n` more turns: each end of turn is noted as the game notes it.
func _hold(n: int) -> void:
	var st: BattleState = s.state
	for i in n:
		s.chronicle.snap(st, st.turn)
		st.turn += 1
	s._refresh()
	await _wait(0.2)


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	var t0 := Time.get_ticks_msec()
	for p in SPOTS:
		await _start(p[0])
		if OS.get_environment("VIEWS_ONLY") != "1":
			var art: MapArt = s.ground.art
			_expect(art != null and art.get_parent() == s._world, "%s：地图上的房子、树单独一层，在水面波光上面" % p[0])
			if art:
				_expect(art.count("houses") > 3000 and art.count("trees") > 1500, "%s：房子%d座，树和竹子%d丛，坟、草垛、院子%d个" % [p[0], art.count("houses"), art.count("trees"), art.count("low")])
				_expect(s.ruins._houses.size() > 100 and s.ruins.art == art, "%s：废墟读到了画上的房子（%d格有房子）" % [p[0], s.ruins._houses.size()])
		await _views(p[0], p[1])
	print("四张地图打开、截图用了 %.1f 秒" % ((Time.get_ticks_msec() - t0) / 1000.0))
	if OS.get_environment("VIEWS_ONLY") == "1":
		quit()
		return
	# night over the same view
	await _start("luodian_1937")
	var st: BattleState = s.state
	var town: Vector2i = s.map.place("luodian")["cell"]
	st.turn += 1
	s._refresh()
	await _time(1.0)
	await _center(town, 0.42)
	await _shot("luodian_5_night")
	await _force(town, 1.6)
	await _shot("luodian_6_night_closer")
	st.turn -= 1
	s._refresh()
	# houses wrecked by shelling are gone from the picture and the rubble shows; a saved game brings them back
	st.shelled[town] = 4
	for n in st.map.neighbors(town):
		st.shelled[n] = 2
	s._refresh()
	await _wait(0.3)
	var art: MapArt = s.ground.art
	var gone := 0
	for i in art.count("houses"):
		gone += 1 if art.stage_of(i) == 2 else 0
	_expect(gone > 10 and gone == s.ruins.count().y, "炸成废墟的房子从画上拿掉了（%d座），和废墟的断墙一样多" % gone)
	await _force(town, 1.2)
	await _shot("luodian_7_ruins_closer")
	_expect(s._save("manual"), "存档")
	st.shelled.clear()
	s._refresh()
	await _wait(0.1)
	var back := 0
	for i in art.count("houses"):
		back += 1 if art.stage_of(i) != 0 else 0
	_expect(back == 0, "清掉以后房子都回来了")
	s._load(Session.save_name("manual"), "")
	await _wait(0.3)
	art = s.ground.art
	var again := 0
	for i in art.count("houses"):
		again += 1 if art.stage_of(i) == 2 else 0
	_expect(again == gone, "读档以后同样的房子是废墟（%d / %d）" % [again, gone])
	# a camp grows where a unit holds; the works of the rules count as dug in
	await _start("dachang_1937")
	st = s.state
	var u: BattleUnit = null
	for v in st.side_units("CN"):
		if u == null and v.on_map() and v.kind == "infantry" and st.fort_for(v.cell, "CN").is_empty():
			u = v
	_expect(u != null, "找到一个没有工事的中国部队")
	var c := u.cell
	s.chronicle = Chronicle.new()
	s.chronicle.snap(st, 0)
	s._refresh()
	await _wait(0.2)
	_expect(_camp_at(c).is_empty(), "刚到的部队没有营地")
	await _center(c, 0.8)
	await _shot("camp_0_arrived")
	var seen := []
	for step in [1, 1, 1, 2]:
		await _hold(step)
		if st.is_night():          # the pictures by day; skipping a night adds no turn held (none is noted)
			st.turn += 1
			s._refresh()
			await _time(0.8)
		var k := _camp_at(c)
		seen.append(k.get("level", 0))
		await _center(c, 0.8)
		await _time(0.4)
		await _shot("camp_%d_level%d" % [seen.size(), k.get("level", 0)])
	_expect(seen == [1, 2, 3, 4], "守得越久营地越大：%s（散兵坑、战壕和弹药箱、帐篷和炊烟、第二道战壕和旗杆）" % [seen])
	await _force(c, 1.6)
	await _time(0.4)
	await _shot("camp_5_closer")
	# night: the cooking fire glows
	if not st.is_night():
		st.turn += 1
	s._refresh()
	await _time(1.0)
	await _center(c, 0.8)
	await _shot("camp_6_night")
	_expect(s.camps._night and not s.camps._fires().is_empty(), "夜里营地的火在发光")
	st.turn += 1
	s._refresh()
	# the unit leaves: what was dug stays
	var to := HexMap.NONE
	for n in st.map.neighbors(c):
		if to == HexMap.NONE and st.unit_at(n) == null and st.can_enter(n, u):
			to = n
	st.put(u, to)
	s.units.refresh()
	await _hold(1)
	var left := _camp_at(c)
	_expect(not left.is_empty() and left["left"] and left["level"] >= 3, "部队走了，留下战壕、坑和熄了的火：%s" % [left])
	await _center(c, 0.8)
	await _time(0.4)
	await _shot("camp_7_left")
	# the same after a saved game is read
	var before: Array = s.camps.camps().duplicate(true)
	_expect(s._save("manual"), "存档")
	s._load(Session.save_name("manual"), "")
	await _wait(0.3)
	_expect(JSON.stringify(s.camps.camps()) == JSON.stringify(before), "读档以后营地和痕迹一样")
	# a Japanese camp, and works the rules built
	var j: BattleUnit = null
	for v in st.side_units("JP"):
		if j == null and v.on_map() and v.kind == "infantry":
			j = v
	if j:
		for i in 3:
			await _hold(1)
		var kj := _camp_at(j.cell)
		_expect(not kj.is_empty() and kj["side"] == "JP", "日军也有营地（黄色帐篷、草袋）：%s" % [kj])
		await _center(j.cell, 0.8)
		await _time(0.4)
		await _shot("camp_8_japanese")
	await _start("luodian_1937")
	st = s.state
	var fu: BattleUnit = null
	for v in st.side_units("CN"):
		if fu == null and v.on_map() and v.kind == "infantry":
			fu = v
	st.forts[fu.cell] = {"hp": 6, "max": 6, "side": "CN", "kind": "barricade", "name": "战壕"}
	s._refresh()
	await _wait(0.2)
	_expect(_camp_at(fu.cell).get("level", 0) >= 2, "挖了战壕的格子马上有战壕和沙袋")
	await _center(fu.cell, 0.8)
	await _shot("camp_9_trench_dug")
	# a full battle on screen, far away: how long a frame takes on this machine
	await _start("dachang_1937")
	await _center(s.map.place("dachang")["cell"], s.cam.limits().x)
	await _time(0.5)
	var f0 := Engine.get_frames_drawn()
	var m0 := Time.get_ticks_msec()
	await _time(3.0)
	var ms := (Time.get_ticks_msec() - m0) / float(maxi(1, Engine.get_frames_drawn() - f0))
	print("远看整场大场：一帧 %.1f 毫秒（软件渲染的测试机），显存里的贴图 %.0f MB" % [ms, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1e6])
	await _center(s.map.place("dachang")["cell"], 0.8)
	await _time(1.0)
	f0 = Engine.get_frames_drawn()
	m0 = Time.get_ticks_msec()
	await _time(3.0)
	ms = (Time.get_ticks_msec() - m0) / float(maxi(1, Engine.get_frames_drawn() - f0))
	print("近看大场镇：一帧 %.1f 毫秒，显存里的贴图 %.0f MB" % [ms, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1e6])
	s.ground.art.visible = false        # the same view without the houses and trees: what they cost
	s.camps.visible = false
	await _time(1.0)
	f0 = Engine.get_frames_drawn()
	m0 = Time.get_ticks_msec()
	await _time(3.0)
	print("同一个画面不画房子、树和营地：一帧 %.1f 毫秒" % ((Time.get_ticks_msec() - m0) / float(maxi(1, Engine.get_frames_drawn() - f0))))
	s.ground.art.visible = true
	s.camps.visible = true
	await _force(s.map.place("dachang")["cell"], 1.6)
	f0 = Engine.get_frames_drawn()
	m0 = Time.get_ticks_msec()
	await _time(3.0)
	print("再近一倍（1.6）：一帧 %.1f 毫秒" % ((Time.get_ticks_msec() - m0) / float(maxi(1, Engine.get_frames_drawn() - f0))))
	quit()
