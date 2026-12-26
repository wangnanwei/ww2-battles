extends "res://tests/looks_flow.gd"
## The weight of the fighting: men firing, shots landing, men falling, heavy bursts, a destroyed unit scattering,
## the loss numbers, and a unit falling back. Pictures go to the folder in SHOTS; men drawn must match strength afterwards.

const SLOW := 0.15

var bad := 0
var _most := 0


func _check(ok: bool, what: String) -> void:
	_expect(ok, what)
	if not ok:
		bad += 1


## Men of a unit standing in the picture (close up): the falling ones are gone once their animation is over.
func _standing(id: String) -> int:
	var n := 0
	for c in s.units.piece(id).art.get_children():
		if c is Sprite2D and "units/" in c.texture.resource_path and not c.is_queued_for_deletion() and not c.has_meta("down"):
			n += 1
	return n


func _all_men(id: String) -> int:
	var n := 0
	for c in s.units.piece(id).art.get_children():
		if c is Sprite2D and "units/" in c.texture.resource_path and not c.is_queued_for_deletion():
			n += 1
	return n


func _crowd_men(id: String) -> int:
	var n := 0
	for c in s.units._crowds[id].get_children():
		if c is Sprite2D and not c.is_queued_for_deletion():
			n += 1
	return n


## Waits by the game's own clock, as the animations do: on the test machine a picture takes a second to save,
## and the game's clock does not jump that second.
func _game(sec: float) -> void:
	await create_timer(sec).timeout


## How many effects are alive at once during the animation: what the frame time depends on.
func _watch() -> void:
	_most = 0
	while s.show_._playing:
		var fx: Fx = s.show_.fx
		_most = maxi(_most, fx._solid.size() + fx._light.size() + fx._shots.size())
		await process_frame


## Plays an event as the game does, taking pictures at the given seconds after its start.
func _play(e: Dictionary, shots: Dictionary) -> void:
	s.show_.play(e)
	_watch()
	Engine.time_scale = SLOW       # the test machine draws a frame in about a tenth of a second: slowed down, the pictures
	var keys := shots.keys()       # catch what lasts a few frames on a real screen, like the flash at a rifle's muzzle
	keys.sort()
	var was := 0.0
	for k: float in keys:       # in the game's own time: a picture takes long to save on the test machine
		await _game(k - was)
		was = k
		await _shot(shots[k])
	while s.show_._playing:
		await process_frame
	Engine.time_scale = 1.0
	print("　　%s：同时最多 %d 个烟、火、土块和子弹" % [e["k"], _most])
	await _game(2.7)       # the men who fell have faded


func _fight(a: BattleUnit, o: BattleUnit, hit: int, back: int) -> Dictionary:
	hit = mini(hit, o.strength)
	var e := {"k": "attack", "id": a.id, "target": o.id, "from": a.cell, "at": o.cell, "hit": hit, "back": back, "fort": 0, "broke": false}
	var st: BattleState = s.state
	st._hurt(o, hit)
	st._hurt(a, back)
	e["dead"] = o.strength <= 0
	e["lost"] = a.strength <= 0
	return e


func _men_match(u: BattleUnit, what: String) -> void:
	var want := UnitLayer.near_men(u.strength)
	_check(_all_men(u.id) == want and _standing(u.id) == want, "%s：兵力%d，画着%d个人（应为%d）" % [what, u.strength, _all_men(u.id), want])
	_check(s.units._drawn.get(u.id, "") == s.units._men_key(u), what + "：画面记着的和兵力一致，refresh 不会再整个重画")


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	await _open("shanghai_1937")
	var st: BattleState = s.state
	s.settings.speed = 0
	await _button("start")
	if s.hud.card_open():
		await _button("card_ok")
	# one of ours and one of theirs side by side, both infantry and nearly whole
	var cn: BattleUnit = null
	for u in st.side_units("CN"):
		if u.kind == "infantry" and u.on_map() and u.strength >= 8 and cn == null:
			cn = u
	var jp: BattleUnit = null
	for u in st.side_units("JP"):
		if u.kind == "infantry" and u.on_map() and u.strength >= 7 and jp == null:
			jp = u
	_check(cn != null and jp != null, "找到两个步兵部队")
	var spot := HexMap.NONE
	for n in st.map.neighbors(cn.cell):
		if st.unit_at(n) == null and st.map.center(n).x > st.map.center(cn.cell).x and spot == HexMap.NONE:
			spot = n
	st.put(jp, spot)
	jp.strength = 8
	s._refresh()
	await _center(cn.cell, 0.62)
	await _game(0.5)
	_men_match(cn, "开打之前，我军")
	# 1. a fight: firing, the hits landing, men falling, the numbers
	var e := _fight(cn, jp, 4, 2)
	await _play(e, {0.45: "1_firing", 0.75: "1_answer", 1.3: "2_hit_falling", 1.65: "2_numbers"})
	_men_match(cn, "打完一仗，我军（损失2）")
	_men_match(jp, "打完一仗，日军（损失4）")
	# two numbers at one place do not cover each other
	s.show_.losses.show_loss(s.units.spot(jp.cell), 3, "JP", "重创")
	s.show_.losses.show_loss(s.units.spot(jp.cell), 1, "CN")
	await _game(0.3)
	var boxes: Array[Rect2] = s.show_.losses._layout()
	_check(boxes.size() == 2 and not boxes[0].intersects(boxes[1]), "同一处两个伤亡数字上下错开，不重叠")
	await _shot("3_numbers_stacked")
	await _game(2.4)
	# 2. heavy shells by day
	var guns := {"k": "guns", "at": jp.cell, "target": jp.id, "hit": 2, "fort": 0, "broke": false}
	st._hurt(jp, 2)
	guns["dead"] = false
	await _play(guns, {1.22: "4_shell_burst", 1.42: "4_shell_ring", 2.0: "4_shell_after"})
	_men_match(jp, "挨了炮，日军")
	# 3. at night: the bursts light up the dark
	st.turn += 1
	s._refresh()
	await _game(0.8)
	var night := {"k": "ships", "at": cn.cell, "target": cn.id, "hit": 1, "fort": 0, "broke": false}
	st._hurt(cn, 1)
	night["dead"] = false
	await _play(night, {1.25: "5_night_burst", 1.6: "5_night_after"})
	_men_match(cn, "夜里挨了舰炮，我军")
	st.turn += 1
	s._refresh()
	await _game(0.8)
	# 4. the hit unit falls back: away from the enemy, hurrying
	var from := cn.cell
	var away := HexMap.NONE
	for n in st.map.neighbors(cn.cell):
		if st.unit_at(n) == null and st.map.center(n).x < st.map.center(cn.cell).x and away == HexMap.NONE:
			away = n
	st.put(cn, away)
	var walk := {"k": "move", "id": cn.id, "path": [from, away] as Array[Vector2i], "mine": false, "hit": 0, "dead": false, "found": [] as Array[Vector2i], "took": ""}
	await _play(walk, {0.15: "6_falling_back"})
	_men_match(cn, "后撤以后，我军")
	# the retreat's "fall back while fighting": a last volley towards the enemy, then away
	st.put(cn, from)
	s._refresh()
	await _game(0.3)
	st.put(cn, away)
	await _play({"k": "fall", "id": cn.id, "from": from, "at": away}, {0.25: "6_fall_volley", 0.75: "6_fall_moving"})
	_check(cn.cell == away and s.units.piece(cn.id).position.distance_to(s.units.spot(away)) < 1.0, "边打边退：部队走到后面的格子")
	_men_match(cn, "边打边退以后，我军")
	st.put(cn, from)
	s._refresh()
	await _game(0.3)
	# 5. the enemy unit is destroyed: men fall and scatter, the flag goes down
	e = _fight(cn, jp, 9, 1)
	_check(e["dead"], "日军部队被打光")
	await _play(e, {1.5: "7_rout_a", 1.95: "7_rout_b", 2.35: "7_rout_c"})
	_check(not s.units.piece(jp.id).visible, "打光的部队从地图上消失")
	_check(s.units.piece(jp.id)._flag_node.rotation == 0.0, "倒下的旗子复原，部队再回来时旗子是立着的")
	_check(not s.units._drawn.has(jp.id), "打光的部队，回来时会重新画人")
	_men_match(cn, "打光对方以后，我军")
	# 6. far away: the crowd thins as well
	var jp2: BattleUnit = null
	for u in st.side_units("JP"):
		if u.kind == "infantry" and u.on_map() and u.strength >= 4 and jp2 == null:
			jp2 = u
	if jp2:
		st.put(jp2, spot)
		s._refresh()
		await _center(cn.cell, 0.22)
		await _game(0.5)
		_check(not s.units.models_on, "远看是人潮")
		e = _fight(cn, jp2, 2, 1)
		await _play(e, {0.6: "8_far_firing", 1.5: "8_far_hit"})
		await _game(0.5)
		_check(_crowd_men(jp2.id) == UnitLayer.crowd_men(jp2.strength), "远看：人潮的人数跟着兵力变（%d / %d）" % [_crowd_men(jp2.id), UnitLayer.crowd_men(jp2.strength)])
	# 7. the flashes setting: bursts stay, the strong light is held down
	s.settings.flashes = false
	s.show_.apply_settings()
	_check(s.show_.fx._layers[2].modulate.a < 0.5, "关了强闪光，闪光层变暗")
	s.settings.flashes = true
	s.show_.apply_settings()
	print("打击感测试：%s" % ("全部通过" if bad == 0 else "%d 项没通过" % bad))
	await _game(3.0)          # the last sounds and smoke end before the window closes
	quit()
