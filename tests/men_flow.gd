extends "res://tests/feel_flow.gd"
## The men of a company look alive: mixed poses (lying, kneeling, standing, a machine gun team, an officer by the flag),
## not in rows, a little smaller further back, turned towards the enemy; low behind sandbags in cover, lying more at
## night; stepping when they march, raising their rifles when they fire, and shifting now and then at rest.
## Close-up pictures of each army go to the folder in SHOTS. Run (one UI test at a time, with a data folder of its own):
## XDG_DATA_HOME=/tmp/xdg_men SHOTS=/tmp/mn xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/men_flow.gd

var A := HexMap.NONE         ## the cell where each army's unit stands for its pictures
var B := HexMap.NONE         ## the Japanese unit facing it, to the east
var foe: BattleUnit


func _sprites(id: String) -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	for c in s.units.piece(id).art.get_children():
		if c is Sprite2D and "units/" in c.texture.resource_path and not c.is_queued_for_deletion():
			out.append(c)
	return out


func _poses(id: String) -> Dictionary:
	var n := {}
	for m in _sprites(id):
		var k := UnitLayer.pose_of(m)
		n[k] = n.get(k, 0) + 1
	return n


func _bags(id: String) -> int:
	var n := 0
	for c in s.units.piece(id).art.get_children():
		if c is Sprite2D and "sandbags" in c.texture.resource_path and not c.is_queued_for_deletion():
			n += 1
	return n


## Puts `u` at A with the Japanese unit at B, both whole, and looks at them close up.
func _stage(u: BattleUnit, z := 0.8) -> void:
	var st: BattleState = s.state
	for c in [A, B]:
		var o := st.unit_at(c)
		if o and o != u and o != foe:
			st.put(o, HexMap.NONE)
	st.put(u, A)
	st.put(foe, B)
	u.strength = 10
	foe.strength = 10
	s._refresh()
	for i in 2:          # once more after a moment: the camera may still be flying somewhere
		s.cam.set_view((s.map.center(A) + s.map.center(B)) * 0.5 + Vector2(190.0 / z, -40), z)
		await _wait(0.4)


func _check_company(u: BattleUnit, what: String) -> Dictionary:
	var p := _poses(u.id)
	var all := _sprites(u.id)
	_check(all.size() == UnitLayer.near_men(u.strength), "%s：画%d个人" % [what, all.size()])
	_check(p.size() >= 3, "%s：至少三种姿势（%s）" % [what, p])
	_check(p.has("officer"), what + "：旗旁有一个军官")
	_check(p.has("mg"), what + "：有一挺轻机枪")
	var want := signf(s.map.center(B).x - s.map.center(A).x) * (1.0 if u.side == "CN" else -1.0)
	_check(s.units.piece(u.id).facing == want, what + "：朝着敌人")
	# further back (higher on the screen) a little smaller; not standing in rows
	var back := 0.0
	var front := 0.0
	var nb := 0
	var nf := 0
	var ys := {}
	var feet: Array[float] = []
	for m in all:
		feet.append(m.position.y + m.texture.get_height() * m.scale.y * 0.5)
	feet.sort()
	var mid := feet[feet.size() / 2]
	for m in all:
		if m.position.y + m.texture.get_height() * m.scale.y * 0.5 < mid:
			back += m.scale.y * m.texture.get_height()
			nb += 1
		else:
			front += m.scale.y * m.texture.get_height()
			nf += 1
		ys[roundi(m.position.y)] = true
	_check(nb > 0 and nf > 0 and back / nb < front / nf, what + "：远处的人小一点")
	_check(ys.size() >= all.size() * 0.7, what + "：人不排成整齐的一行一行（%d个人，%d种高低）" % [all.size(), ys.size()])
	return p


func _low(p: Dictionary) -> float:
	var n := 0
	var all := 0
	for k: String in p:
		all += p[k]
		if k in UnitLayer.LOW:
			n += p[k]
	return float(n) / maxi(all, 1)


func _at_rest(id: String) -> bool:
	for m in _sprites(id):
		if m.has_meta("rest") and UnitLayer.pose_of(m) != m.get_meta("rest"):
			return false
	return true


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	await _open("dachang_1937")
	var st: BattleState = s.state
	s.settings.speed = 0
	await _button("start")
	if s.hud.card_open():
		await _button("card_ok")
	# the stage: a cell with an empty cell east of it, out in the open
	var cn := st.unit("c55")
	for u in st.side_units("JP"):
		if u.kind == "infantry" and u.on_map() and foe == null:
			foe = u
	for y in range(st.map.rows / 3, st.map.rows - 2):
		for x in range(2, st.map.cols - 2):
			var c := Vector2i(x, y)
			if A != HexMap.NONE or st.fort_side(c) != "" or st.map.terrain_key(c) != "A":
				continue
			var ok := true
			for n in st.map.neighbors(c):
				ok = ok and not st.map.terrain_key(n) in ["W", "X", "N"] and st.unit_at(n) == null
			var e := c + Vector2i(1, 0)
			if ok and st.map.terrain_key(e) == "A" and st.fort_side(e) == "":
				A = c
				B = e
	_check(A != HexMap.NONE and foe != null, "找到摆部队的地方")
	var day := st.turn
	var night := day
	while not st.is_night(night):
		night += 1
	var kits := {"cn": st.unit("c1"), "gx": st.unit("c517"), "sc": st.unit("c133")}
	for k: String in kits:
		var u: BattleUnit = kits[k]
		st.turn = day
		await _stage(u)
		_check(s.units._kit(u) == k, "%s：用自己那一军的画" % k)
		var open := _check_company(u, k + " 白天在野地")
		await _shot("men_%s_open" % k)
		# in cover: low behind sandbags
		st.forts[A] = {"hp": 3, "max": 3, "side": "CN", "kind": "barricade", "name": "街垒"}
		s._refresh()
		await _wait(0.3)
		var cov := _check_company(u, k + " 在工事里")
		_check(_low(cov) >= 0.7 and _low(cov) > _low(open), "%s：在工事里多半趴着跪着（%.0f%%，野地 %.0f%%）" % [k, _low(cov) * 100, _low(open) * 100])
		_check(_bags(u.id) >= 8, "%s：趴着跪着的人前面有沙袋（%d堆）" % [k, _bags(u.id)])
		await _shot("men_%s_cover" % k)
		st.forts.erase(A)
		# at night in the open: more men lying down
		st.turn = night
		s._refresh()
		await _wait(0.6)
		var nig := _check_company(u, k + " 夜里在野地")
		_check(nig.get("prone", 0) + nig.get("mg", 0) > open.get("prone", 0) + open.get("mg", 0)
				and nig.get("rifle", 0) + nig.get("ready", 0) <= open.get("rifle", 0) + open.get("ready", 0), "%s：夜里趴下的人更多" % k)
		await _shot("men_%s_night" % k)
		st.turn = day
		s._refresh()
		await _wait(0.6)
	# the Japanese: always some cover; turned towards the Chinese
	var jp_p := _check_company(foe, "日军")
	_check(_low(jp_p) >= 0.7, "日军：多半趴着跪着")
	await _shot("men_jp")
	# turned the other way when the enemy is on the other side
	await _stage(cn)
	var W := HexMap.NONE
	for n in st.map.neighbors(A):
		if absf(st.map.center(n).y - st.map.center(A).y) < 1.0 and st.map.center(n).x < st.map.center(A).x and st.unit_at(n) == null:
			W = n
	if W != HexMap.NONE:
		st.put(foe, W)
		s._refresh()
		_check(s.units.piece(cn.id).facing == -1.0, "敌人在西边，就朝西")
		st.put(foe, B)
		s._refresh()
		_check(s.units.piece(cn.id).facing == 1.0, "敌人回到东边，又朝东")
	# at rest: now and then a man shifts or raises his rifle
	var moved := false
	for i in 40:
		await _game(0.1)
		for u in st.units:
			if u.kind != "infantry" or not u.on_map():
				continue
			for m in _sprites(u.id):
				if m.offset.x != 0.0 or (m.has_meta("rest") and UnitLayer.pose_of(m) != m.get_meta("rest")):
					moved = true
	_check(moved, "平时也有人动一动（挪一下脚，举一下枪）")
	s.units._idle_timer.paused = true          # from here on, the poses checked are those of firing and marching
	await _wait(3.5)
	# firing: the men raise their rifles, then lower them
	await _stage(cn)
	var e := _fight(cn, foe, 1, 1)
	s.show_.play(e)
	Engine.time_scale = SLOW
	await _game(0.4 + (ActionShow.PUSH if s.show_.is_close() else 0.0))        # the view pushes in first (close_flow.gd)
	var p := _poses(cn.id)
	_check(not p.has("ready") and not p.has("crouch"), "开火时站着跪着的人都举枪瞄准（%s）" % p)
	await _shot("men_cn_firing")
	while s.show_._playing:
		await process_frame
	Engine.time_scale = 1.0
	await _game(2.5)
	_check(_at_rest(cn.id), "打完以后放下枪，回到原来的样子")
	_men_match(cn, "开火以后")
	# marching: men step, each on his own foot; with the enemy close, they run bent low
	for far: bool in [true, false]:
		await _stage(cn, 0.7)
		var to := HexMap.NONE
		for n in st.map.neighbors(A):
			if st.unit_at(n) == null and st.map.center(n).x < st.map.center(A).x and to == HexMap.NONE:
				to = n
		if far:
			st.put(foe, HexMap.NONE)
		st.put(cn, to)
		var walk := {"k": "move", "id": cn.id, "path": [A, to] as Array[Vector2i], "mine": false, "hit": 0, "dead": false, "found": [] as Array[Vector2i], "took": ""}
		s.show_.play(walk)
		Engine.time_scale = SLOW
		var key := "walk" if far else "advance"
		for i in 100:          # until the unit sets off
			await _game(0.03)
			if _poses(cn.id).keys().any(func(k2: String) -> bool: return k2.begins_with(key)):
				break
		await _game(0.06)
		var q := _poses(cn.id)
		var steps := 0
		var kinds := {}
		for k2: String in q:
			if k2.begins_with(key):
				steps += q[k2]
				kinds[k2] = true
		_check(steps == _sprites(cn.id).size() and kinds.size() >= 2, "%s：走的时候人人迈步，步子不齐（%s）" % ["行军" if far else "冲向敌人", q])
		await _shot("men_cn_" + key)
		while s.show_._playing:
			await process_frame
		Engine.time_scale = 1.0
		await _game(0.3)
		_check(_at_rest(cn.id), "走到了，回到原来的样子")
		_men_match(cn, "走完以后")
		st.put(cn, A)
		st.put(foe, B)
		s._refresh()
	# far away: the crowd mixes poses and faces the enemy
	await _stage(cn)
	s.cam.set_view(s.map.center(A), 0.22)
	await _wait(0.6)
	var tex := {}
	var facing_ok := true
	for c in s.units._crowds[cn.id].get_children():
		if c is Sprite2D:
			tex[c.texture.resource_path] = true
			facing_ok = facing_ok and signf(c.scale.x) == s.units.piece(cn.id).facing
	_check(tex.size() >= 3 and facing_ok, "远看人潮也有几种姿势，都朝着敌人（%d种）" % tex.size())
	await _shot("men_far")
	print("兵活起来测试：%s" % ("全部通过" if bad == 0 else "%d 项没通过" % bad))
	await _game(1.0)
	quit()
