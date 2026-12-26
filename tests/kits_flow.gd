extends "res://tests/kits_lineup.gd"
## Each army can be told at a glance (docs/改动记录.md, "一眼认出各军"): every unit wears its own army's pictures, the
## better armed armies show more machine guns and throw more grenades, the Japanese have grenade dischargers, the label
## carries the army's name; then pictures of the line-up of all armies (tests/kits_lineup.gd) at four distances.
## Run alone: XDG_DATA_HOME=/tmp/xdg_kt SHOTS=/tmp/kt timeout 900 xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/kits_flow.gd

const OF_KIT := {"de": ["de"], "cn": ["cn", "cnc"], "db": ["db"], "xiang": ["xiang"], "yue": ["yue"], "gx": ["gx"],
		"sc": ["sc", "scd"], "bao": ["bao"], "jp": ["jp"], "jpn": ["jpn"]}


func _men_of(id: String) -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	for c in s.units.piece(id).art.get_children():
		if c is Sprite2D and c.texture and "units/" in c.texture.resource_path and not c.is_queued_for_deletion():
			out.append(c)
	return out


func _kits_worn(list: Array) -> Dictionary:
	var n := {}
	for m: Sprite2D in list:
		var k := m.texture.resource_path.get_file().get_slice("_", 0)
		n[k] = n.get(k, 0) + 1
	return n


## Every man of every unit on the map wears his army's pictures, close up and far away.
func _all_wear_their_own(b: String) -> void:
	var armies: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://battles/armies.json")) as Dictionary)["units"][b]
	var wrong := []
	var n := 0
	for u: BattleUnit in s.state.units:
		if not u.kind in ["infantry", "column"] or not armies.has(u.id):
			continue
		var want: String = UnitLayer.KITS[s.units.army(u)]          # the army in armies.json, or the one lent in the line-up
		if s.units.army(u) != armies[u.id]["army"] and not s.units.army_of.has(u.id):
			wrong.append(u.id + ":army")
		var list: Array = _men_of(u.id)
		if s.units._crowds.has(u.id):
			for c in s.units._crowds[u.id].get_children():
				if c is Sprite2D:
					list.append(c)
		if list.is_empty():
			continue          # not yet on the map, never drawn
		n += 1
		for k: String in _kits_worn(list):
			if not k in OF_KIT[want]:
				wrong.append("%s:%s" % [u.id, k])
	_check(n > 0 and wrong.is_empty(), "%s：%d支部队，每个兵都穿自己那一军的衣服（不对的：%s）" % [b, n, wrong])


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	# ---- 1. every battle: each unit in its own army's kit ----
	for b in ["shanghai_1937", "luodian_1937", "hangzhouwan_1937"]:
		await _open(b)
		await _wait(0.3)
		s.units._show_models()
		_all_wear_their_own(b)
		if b == "shanghai_1937":
			_check(s.units._kit(s.state.unit("j1")) == "jpn" and s.units._kit(s.state.unit("c523")) == "de", "第一场：日军是海军陆战队，第88师是德械师")
		if b == "hangzhouwan_1937":
			_check(s.units._kit(s.state.unit("c321")) == "db" and s.units._kit(s.state.unit("cbao")) == "bao", "第四场：第67军是东北军，松江保安队是保安队")
			var marching := ""
			for c in s.units.piece("mtax").art.get_children():
				if c is Sprite2D:
					marching += c.texture.resource_path.get_file() + " "
			_check("de_march" in marching, "第四场：税警总团的大部队按德械的样子行军（%s）" % marching)
	# ---- 2. the line-up of all armies ----
	await _lineup()
	_all_wear_their_own("dachang_1937")
	var st: BattleState = s.state
	var guns := {}
	for e: Array in LINEUP:
		var u := st.unit(e[1])
		var kit: String = s.units._kit(u)
		var worn := _kits_worn(_men_of(u.id))
		_check(worn.keys().all(func(k: String) -> bool: return k in OF_KIT[kit]), "%s：用%s的画（%s）" % [e[0], kit, worn])
		var poses := {}
		for m in _men_of(u.id):
			var p := UnitLayer.pose_of(m)
			poses[p] = poses.get(p, 0) + 1
		guns[e[0]] = poses.get("mg", 0) + poses.get("hmg", 0)
		print("　　", e[0], " 火力", s.units.fire_of(u), "：", poses)
		if e[0].begins_with("japan"):
			_check(poses.get("mortar", 0) >= 2 and poses.get("mg", 0) >= 2 and poses.get("hmg", 0) == 1, "%s：两挺轻机枪、一挺重机枪、掷弹筒（%s）" % [e[0], poses])
		else:
			_check(not poses.has("mortar"), e[0] + "：中国部队没有掷弹筒")
	for e: Array in LINEUP:
		var f: int = s.units.fire_of(st.unit(e[1]))
		if e[0].begins_with("japan"):
			continue
		var want: Array = [[0, 1], [1, 2], [4, 4]][f - 1]
		_check(guns[e[0]] >= want[0] and guns[e[0]] <= want[1], "%s：火力%d，满员时画%d挺机枪（应在%d到%d之间）" % [e[0], f, guns[e[0]], want[0], want[1]])
	_check(guns["german"] > guns["central"] and guns["central"] >= guns["sichuan"] and guns["tax"] > guns["hunan"], "火力强的军，机枪多：德械%d、中央%d、川%d" % [guns["german"], guns["central"], guns["sichuan"]])
	var cn_worn := _kits_worn(_men_of("c1"))
	_check(cn_worn.get("cn", 0) > cn_worn.get("cnc", 0) and cn_worn.get("cnc", 0) > 0, "中央军：多数戴德式钢盔，也有人戴布军帽（%s）" % cn_worn)
	var sc_worn := _kits_worn(_men_of("c133"))
	_check(sc_worn.get("scd", 0) > 0 and sc_worn.get("scd", 0) < sc_worn.get("sc", 0), "川军：一部分人背大刀（%s）" % sc_worn)
	# the machine guns fire in a fight: every gun a burst
	await _look_all(0.6)
	_check(s.units.gunners("c87").size() == guns["german"] and s.units.gunners("c57").size() == guns["local"], "开火时每挺机枪都打（德械%d挺、保安队%d挺）" % [guns["german"], guns["local"]])
	# grenades: the better armed throw more
	var thrown := {"german": 0, "sichuan": 0, "local": 0}
	var ids := {"german": "c87", "sichuan": "c133", "local": "c57"}
	await _look_all(0.6)
	var base := st.turn
	for a: String in thrown:
		for t in 12:
			st.turn = base + t * 2
			s.units.aim(ids[a], true)
			for m in _men_of(ids[a]):
				if UnitLayer.pose_of(m) == "throw":
					thrown[a] += 1
			s.units.settle(ids[a])
	st.turn = base
	_check(thrown["german"] > thrown["sichuan"] and thrown["german"] > thrown["local"] and thrown["german"] >= 12, "扔手榴弹的人，火力强的多：德械%d、川%d、保安%d（12次开火）" % [thrown["german"], thrown["sichuan"], thrown["local"]])
	# faces still on the new pictures
	var any_face := 0
	for m in _men_of("c87"):
		m.set_meta("act", "shout")
		UnitLayer._wear(m)
		if m.has_meta("face_on"):
			any_face += 1
	_check(any_face == _men_of("c87").size(), "德械师的兵也会喊（%d/%d）" % [any_face, _men_of("c87").size()])
	for m in _men_of("c87"):
		UnitLayer._look_of(m, "")
	# the label: the army's name under it
	for e: Array in LINEUP:
		_check(MapOverlay.BADGES.has(e[0]), e[0] + "：番号牌下有军别")
	# ---- 3. pictures: the line-up at four distances, and each army's cell ----
	await _pictures()
	# far away: the crowds wear their army's pictures too
	await _look_all(0.25)
	await _wait(0.3)
	var crowd_ok := true
	for e: Array in LINEUP:
		var kit: String = s.units._kit(st.unit(e[1]))
		for c in s.units._crowds[e[1]].get_children():
			if c is Sprite2D:
				crowd_ok = crowd_ok and c.texture.resource_path.get_file().get_slice("_", 0) in OF_KIT[kit]
	_check(crowd_ok and not s.units.models_on, "远看的人潮也穿各军自己的衣服")
	await _shot("lineup_0.25")
	print("没通过的：", bad)
	quit()
