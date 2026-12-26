extends SceneTree
## The player's special actions (battles/skills.json): godot --headless -s tests/test_skills.gd

const B := "res://battles/"
var _bad := 0
var _n := 0


func check(ok: bool, what: String) -> void:
	_n += 1
	if not ok:
		_bad += 1
		if _bad < 40:
			print("没通过：", what)


func _init() -> void:
	_data()
	_storm()
	_raid()
	_raid_field()
	_stand()
	_columns()
	_saves()
	_unused()
	print("特别行动测试：%d 项，%d 项没通过" % [_n, _bad])
	quit(1 if _bad else 0)


func _load(battle: String, seed_ := 7) -> BattleState:
	var s := BattleState.load_battle(B + battle, seed_)
	s.plain_armies()
	return s


## Everything off the map, no works or mines: only the units a test puts down count.
func _bare(battle: String) -> BattleState:
	var s := _load(battle)
	s.start()
	for u in s.units:
		if u.on_map():
			s._by_cell.erase(u.cell)
			u.cell = HexMap.NONE
	s.mines.clear()
	s.forts.clear()
	return s


func _put(s: BattleState, id: String, c: Vector2i, strength := 10) -> BattleUnit:
	var u := s.unit(id)
	if u.on_map():
		s._by_cell.erase(u.cell)
	u.cell = c
	u.arrived = true
	u.strength = strength
	u.acted = false
	u.moved = false
	u.tired = false
	u.left = s.full_move(u)
	s._by_cell[c] = u
	return u


## Two cells side by side where both may stand, near the unit's own starting place.
func _pair(s: BattleState, u: BattleUnit) -> Array[Vector2i]:
	for y in s.map.rows:
		for x in s.map.cols:
			var c := Vector2i(x, y)
			if not s.map.can_enter(c, HexMap.Mover.INFANTRY) or s.map.distance(c, u.home) > 6:
				continue
			for n in s.map.neighbors(c):
				if s.map.can_enter(n, HexMap.Mover.INFANTRY) and s.map.can_enter(n, HexMap.Mover.VEHICLE):
					return [c, n]
	return []


func _first(s: BattleState, side: String, kind: String) -> BattleUnit:
	for u in s.units:
		if u.side == side and u.kind == kind:
			return u
	return null


func _data() -> void:
	var d: Dictionary = TacticsUI.data()
	for k: String in d["order"]:
		for f: String in ["name", "how", "cost", "cost_short", "rule", "history", "source", "tag", "pick"]:
			check(d["kinds"][k].has(f), "资料：%s 有 %s" % [k, f])
		check(d["kinds"][k]["tag"] in ["史实", "推定", "玩法"], "资料：%s 标了史实或推定" % k)
	for b: String in d["battles"]:
		check(FileAccess.file_exists(B + b + "/units.json"), "资料里的战役存在：" + b)
		for k: String in d["battles"][b]:
			check(k in d["order"], "资料：%s 的 %s 是认识的" % [b, k])
	var want := {"shanghai_1937": ["storm", "raid", "stand"], "luodian_1937": ["raid", "stand"], "dachang_1937": ["storm", "raid", "stand"], "hangzhouwan_1937": ["raid", "stand"]}
	for b: String in want:
		var s := _load(b)
		check(TacticsUI.offered(s) == want[b], "%s 有这几项：%s" % [b, TacticsUI.offered(s)])
		# no tanks to blow up in Luodian and Hangzhou Bay
		var tanks := s.units.any(func(u: BattleUnit) -> bool: return u.side == "JP" and u.is_vehicle())
		check(tanks == s.tactics.has("storm"), "%s：有日军战车才有敢死队" % b)
	# every reason the rules give has words
	for why: String in ["absent", "not_now", "infantry_only", "used_up", "night_only", "night_used", "acted", "tired", "weak", "no_vehicle", "no_enemy", "standing"]:
		check(d["why_not"].has(why), "说明不能用的原因：" + why)


func _storm() -> void:
	var s := _bare("shanghai_1937")
	var a := _put(s, "c527", Vector2i(3, 16))
	var car := _put(s, "ja", Vector2i(4, 16))
	var inf := _put(s, "j1", Vector2i(2, 16))
	check(s.storm_targets(a).size() == 1 and s.storm_targets(a)[0] == car, "敢死队只打战车和装甲车")
	check(s.tactic_why(a, "storm") == "", "挨着装甲车可以派敢死队")
	check(s.tactic_why(s.unit("t1"), "storm") == "not_now", "不在地图上的部队不能用")
	var t1 := _put(s, "t1", Vector2i(5, 16))
	check(s.tactic_why(t1, "storm") == "infantry_only", "战车自己不能派敢死队")
	var alone := s._storm_force(car)
	var side_cell := HexMap.NONE
	for n in s.map.neighbors(car.cell):
		if s.unit_at(n) == null and s.map.can_enter(n, HexMap.Mover.INFANTRY) and side_cell == HexMap.NONE:
			side_cell = n
	_put(s, "j2", side_cell)
	var guarded := s._storm_force(car)
	check(s.infantry_beside(car.cell, "JP", car) == true and absf(alone / guarded - 1.5) < 0.001, "战车旁边没有步兵，敢死队伤害多一半")
	check(guarded > s._attack_force(a, car) * 2.0, "敢死队比普通进攻战车狠得多")
	var f := s.storm_forecast(a, car)
	var before := int(s.tactic_left["storm"])
	var e := s.storm(a, car)
	check(e["k"] == "storm" and e["hit"] >= f["hit"][0] and e["hit"] <= f["hit"][1], "实际损失在预测范围内")
	var cost := int(s.tactics["storm"]["cost"])
	check(cost >= 1 and a.strength == 10 - cost and e["back"] == cost and car.strength == 10 - e["hit"], "部队兵力按资料减少，战车受损")
	check(a.acted and a.left == 0 and int(s.tactic_left["storm"]) == before - 1, "用掉一次，这个部队本回合不能再行动")
	check(s.storm(a, car).is_empty() and s.tactic_why(a, "storm") == "acted", "一回合只能一次")
	check(s.attack(a, inf).is_empty(), "派了敢死队就不能再进攻")
	# too weak, used up, the forecast always covers what happens
	var b := _put(s, "c528", Vector2i(4, 15), cost + 1)
	check(s.tactic_why(b, "storm") == "weak", "兵力太少派不出敢死队")
	for i in 200:
		s = _bare("shanghai_1937")
		s.rng.seed = i + 1
		a = _put(s, "c527", Vector2i(3, 16), 3 + i % 8)
		car = _put(s, "ja", Vector2i(4, 16), 1 + i / 7 % 10)
		if i % 2 == 0:
			_put(s, "j2", side_cell)
		f = s.storm_forecast(a, car)
		e = s.storm(a, car)
		check(e["hit"] >= f["hit"][0] and e["hit"] <= f["hit"][1] and e["back"] == f["back"][0], "敢死队：实际在预测范围内")
		check(e["dead"] == (car.strength == 0) and not car.on_map() == e["dead"], "炸毁的战车离开地图")
	s = _bare("shanghai_1937")
	s.tactic_left["storm"] = 0
	a = _put(s, "c527", Vector2i(3, 16))
	_put(s, "ja", Vector2i(4, 16))
	check(s.tactic_why(a, "storm") == "used_up", "次数用完就不能用")
	s = _bare("shanghai_1937")
	a = _put(s, "c527", Vector2i(3, 16))
	_put(s, "j1", Vector2i(4, 16))
	check(s.tactic_why(a, "storm") == "no_vehicle", "旁边只有步兵，不能派敢死队")


func _raid() -> void:
	var s := _bare("shanghai_1937")
	var a := _put(s, "c527", Vector2i(3, 16))
	var o := _put(s, "j1", Vector2i(4, 16))
	check(s.tactic_why(a, "raid") == "night_only", "白天不能夜袭")
	check(s.raid(a, o).is_empty(), "白天夜袭不成")
	s.end_turn()
	s.finish_enemy()
	check(s.is_night() and int(s.tactic_left["raid"]) == 1, "夜里有一次夜袭")
	a = _put(s, "c527", Vector2i(3, 16))
	o = _put(s, "j1", Vector2i(4, 16))
	var plain := s.forecast(a, o)
	var f := s.raid_forecast(a, o)
	check(absf(s._attack_force(a, o) * 1.25 - s._attack_force(a, o) * s.tactics["raid"]["force"]) < 0.0001, "资料：第一场夜袭伤害乘1.25")
	check(f["hit"][1] > plain["hit"][1] and f["back"][1] < plain["back"][1], "夜袭：伤害更大，还击更小")
	check(s.forecast(a, o) == plain, "预测完了，普通进攻照旧")
	var e := s.raid(a, o)
	check(e["k"] == "attack" and e["tactic"] == "raid" and e["hit"] >= f["hit"][0] and e["hit"] <= f["hit"][1] and e["back"] >= f["back"][0] and e["back"] <= f["back"][1], "夜袭实际在预测范围内")
	check(a.tired and a.acted and int(s.tactic_left["raid"]) == 0, "夜袭以后疲惫，今夜用完")
	var b := _put(s, "c528", Vector2i(4, 15))
	check(s.tactic_why(b, "raid") == "night_used", "今夜的次数用完了")
	s.end_turn()
	s.finish_enemy()
	check(not s.is_night() and int(s.tactic_left["raid"]) == 0, "白天没有夜袭")
	s.end_turn()
	s.finish_enemy()
	check(s.is_night() and int(s.tactic_left["raid"]) == 1, "下一夜又有一次")
	# a raid is reckoned exactly as an attack multiplied: the dice come out the same way
	for i in 100:
		var p := _bare("shanghai_1937")
		var q := _bare("shanghai_1937")
		for t: BattleState in [p, q]:
			t.end_turn()
			t.finish_enemy()
			t.rng.seed = i + 3
		var pa := _put(p, "c527", Vector2i(3, 16), 2 + i % 9)
		var po := _put(p, "j1", Vector2i(4, 16), 1 + i / 9 % 10)
		var qa := _put(q, "c527", Vector2i(3, 16), 2 + i % 9)
		var qo := _put(q, "j1", Vector2i(4, 16), 1 + i / 9 % 10)
		var x := p.raid(pa, po)
		var y := q.attack(qa, qo)
		check(x["hit"] >= y["hit"] and x["back"] <= y["back"], "同样的骰子，夜袭不比普通进攻差")


## Night attacks in the battles after the first are raids already; the special one only adds its own numbers.
func _raid_field() -> void:
	for b: String in ["luodian_1937", "dachang_1937", "hangzhouwan_1937"]:
		var s := _bare(b)
		s.turn = 2
		s._refresh("CN")
		var a: BattleUnit = null
		for u in s.units:
			if u.side == "CN" and u.kind == "infantry" and a == null:
				a = u
		var o: BattleUnit = null
		for u in s.units:
			if u.side == "JP" and u.kind == "infantry" and o == null:
				o = u
		var c := _pair(s, a)
		_put(s, a.id, c[0])
		_put(s, o.id, c[1])
		var fs := s as FieldState
		check(fs.is_raid(a), b + "：夜里步兵进攻本来就是夜袭")
		var hit := s._attack_force(a, o)
		var back := s._answer_force(a, o)
		s._raider = a
		var hit2 := s._attack_force(a, o) * s._raid_share(a, "force")
		var back2 := s._answer_force(a, o) * s._raid_share(a, "back")
		s._raider = null
		check(absf(hit2 / hit - float(s.tactics["raid"]["force"])) < 0.0001 and absf(back2 / back - float(s.tactics["raid"]["back"])) < 0.0001, b + "：特别夜袭只在普通夜袭上乘自己的数，不重复算")
		check(s.tactic_why(a, "raid") == "", b + "：夜里可以夜袭")
		var e := s.raid(a, o)
		check(not e.is_empty() and a.tired, b + "：夜袭打完疲惫")


func _stand() -> void:
	var s := _bare("shanghai_1937")
	var a := _put(s, "c527", Vector2i(3, 16))
	var o := _put(s, "j1", Vector2i(4, 16))
	var hit := s._attack_force(o, a)
	var guns: float = s._force(3.0, 10, a)
	check(s.tactic_why(a, "stand") == "", "可以死守")
	var e := s.stand(a)
	check(e["k"] == "stand" and a.acted and a.left == 0 and s.is_standing(a), "下令死守，本回合不能再行动")
	check(absf(s._attack_force(o, a) / hit - 0.5) < 0.0001 and absf(s._force(3.0, 10, a) / guns - 0.5) < 0.0001, "死守：挨打、挨炮都只受一半")
	check(s.tactic_why(a, "stand") == "standing" and s.stand(a).is_empty(), "已经在死守")
	check(absf(s._attack_force(a, o) - s._attack_force(s.unit("c527"), o)) < 0.0001, "死守不影响自己打出去的伤害")
	s.end_turn()
	check(s.is_standing(a) and absf(s._attack_force(o, a) / hit - 0.5) < 0.0001, "日军回合里还在死守")
	s.finish_enemy()
	check(not s.is_standing(a) and s.pinned(a), "下一回合不再减伤")
	check(a.left == 0 and s.reach(a).is_empty(), "下一回合不能移动")
	check(o in s.targets(a), "下一回合还能进攻")
	check(absf(s._attack_force(o, a) - hit) < 0.0001, "减伤结束")
	s.end_turn()
	s.finish_enemy()
	check(not s.pinned(a) and a.left > 0 and not s.standing.has(a.id), "再下一回合一切照常")
	var n := int(s.tactics["stand"]["uses"])
	s = _bare("shanghai_1937")
	for i in n + 1:
		var u := _put(s, ["c527", "c528", "c523", "c524"][i], Vector2i(3 + i, 18))
		check(s.stand(u).is_empty() == (i >= n), "死守每场%d次：第%d次" % [n, i + 1])
	check(s.tactic_why(s.unit("c524"), "stand") == "used_up", "用完了")
	# a vehicle cannot
	check(s.tactic_why(_put(s, "t1", Vector2i(8, 18)), "stand") == "infantry_only", "战车不能死守")


## The columns of the last battle march; they neither fight nor dig in. A brigade that held cannot fall back next turn.
func _columns() -> void:
	var s := _bare("hangzhouwan_1937") as RetreatState
	var col := _first(s, "CN", "column")
	var c := _pair(s, col)
	_put(s, col.id, c[0])
	check(s.tactic_why(col, "stand") == "infantry_only" and s.tactic_why(col, "raid") != "", "大部队不能用特别行动")
	var r: BattleUnit = null
	for u in s.units:
		if u.side == "CN" and u.kind == "infantry" and r == null:
			r = u
	var o := _first(s, "JP", "infantry")
	var p := _pair(s, r)
	s._by_cell.erase(col.cell)
	col.cell = HexMap.NONE
	_put(s, r.id, p[0])
	_put(s, o.id, p[1])
	s.turn = 9
	s._refresh("CN")
	check(not s.fall_cells(r).is_empty(), "挨着日军可以边打边退")
	s.stand(r)
	s.end_turn()
	s.finish_enemy()
	if r.on_map() and o.on_map() and s.near_enemy(r.cell, "CN"):
		check(s.pinned(r) and s.fall_cells(r).is_empty(), "死守过的部队下一回合不能边打边退")


func _saves() -> void:
	var s := _bare("dachang_1937")
	var a: BattleUnit = null
	for u in s.units:
		if u.side == "CN" and u.kind == "infantry" and a == null:
			a = u
	_put(s, a.id, _pair(s, a)[0])
	s.stand(a)
	var d := s.to_dict()
	check(d["tactics"]["standing"] == {a.id: s.turn} and int(d["tactics"]["left"]["stand"]) == 3, "存档里有次数和死守")
	var q := _load("dachang_1937", 3)
	check(q.from_dict(JSON.parse_string(JSON.stringify(d))), "读得出来")
	check(int(q.tactic_left["stand"]) == 3 and q.standing.get(a.id, -1) == s.turn and q.is_standing(q.unit(a.id)), "读档以后次数和死守都在")
	check(JSON.stringify(q.to_dict()) == JSON.stringify(d), "存了再读，一模一样")
	# a game saved before there were special actions
	var old: Dictionary = JSON.parse_string(JSON.stringify(d))
	old.erase("tactics")
	q = _load("dachang_1937", 3)
	check(q.from_dict(old) and int(q.tactic_left["stand"]) == 4 and int(q.tactic_left["storm"]) == 3 and q.standing.is_empty(), "旧存档：次数是满的")
	for bad: Variant in [[], "x", {"left": {}}, {"left": {"x": 1}, "standing": {}}, {"left": {}, "standing": {"nobody": 1}}, {"left": {"stand": "x"}, "standing": {}}]:
		var w: Dictionary = JSON.parse_string(JSON.stringify(d))
		w["tactics"] = bad
		q = _load("dachang_1937", 3)
		var was := q.to_dict()
		check(not q.from_dict(w) and q.to_dict() == was, "坏的特别行动存档要拒绝：%s" % [bad])
	# a night raid's count is kept in the middle of the night
	s = _load("shanghai_1937")
	s.start()
	s.end_turn()
	s.finish_enemy()
	s.tactic_left["raid"] = 0
	q = _load("shanghai_1937")
	check(q.from_dict(JSON.parse_string(JSON.stringify(s.to_dict()))) and int(q.tactic_left["raid"]) == 0, "今夜已经夜袭过，读档以后还是用过了")
	old = JSON.parse_string(JSON.stringify(s.to_dict()))
	old.erase("tactics")
	check(q.from_dict(old) and int(q.tactic_left["raid"]) == 1, "旧存档在夜里：今夜有一次")


## While nobody uses them, a game comes out exactly as it did without them: the same bots, the same dice.
func _unused() -> void:
	for b: String in ["shanghai_1937", "luodian_1937", "dachang_1937", "hangzhouwan_1937"]:
		for g in 2:
			var ends: Array[String] = []
			for with: bool in [true, false]:
				var s := BattleState.load_battle(B + b, g + 11)
				if not with:
					s.tactics = {}
					s._reset_tactics()
				s.start()
				var bot: RefCounted = TestBot.new(s, "careful") if b == "shanghai_1937" else FieldBot.new(s, "village") if b == "luodian_1937" else CreekBot.new(s, "plan") if b == "dachang_1937" else RetreatBot.new(s, "plan")
				var ai := BattleAI.for_battle(s)
				var guard := 0
				while s.phase != BattleState.Phase.OVER and guard < 60:
					guard += 1
					bot.call("play")
					if s.phase == BattleState.Phase.OVER:
						break
					s.end_turn()
					ai.begin()
					var steps := 0
					while not ai.next().is_empty() and steps < 400:
						steps += 1
					s.finish_enemy()
				var d := s.to_dict()
				d.erase("tactics")
				ends.append(JSON.stringify(d))
			check(ends[0] == ends[1], "%s 第%d局：不用特别行动时，和没有特别行动的游戏一模一样" % [b, g + 1])
