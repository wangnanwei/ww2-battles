extends SceneTree
## Rules of the retreat from Shanghai: godot --headless -s tests/test_retreat.gd

var bad := 0
var n := 0


func _init() -> void:
	_map()
	_columns()
	_bridges()
	_ferries()
	_fall()
	_leave()
	_ends()
	_march()
	_games()
	print("杭州湾与大撤退：%d项，%s" % [n, "全部通过" if bad == 0 else "%d项没通过" % bad])
	quit(bad)


func _ok(good: bool, what: String) -> void:
	n += 1
	if not good:
		bad += 1
		if bad < 40:
			print("没通过  ", what)


func _new(course := "history") -> RetreatState:
	return BattleState.load_battle("res://battles/hangzhouwan_1937", 5, course)


func _started(turn := 1, course := "history") -> RetreatState:
	var s := _new(course)
	s.start()
	s.turn = turn
	return s


## An empty field with only the units that a test needs.
func _clear(s: RetreatState) -> void:
	for u in s.units:
		if u.on_map():
			s._by_cell.erase(u.cell)
			u.cell = HexMap.NONE


func _put(s: RetreatState, id: String, c: Vector2i) -> BattleUnit:
	var u := s.unit(id)
	if u.on_map():
		s._by_cell.erase(u.cell)
	u.cell = c
	s._by_cell[c] = u
	u.moved = false
	u.acted = false
	u.left = s.full_move(u)
	return u


func _again(s: RetreatState) -> RetreatState:
	var t := _new()
	_ok(t.from_dict(JSON.parse_string(JSON.stringify(s.to_dict()))), "能读档")
	_ok(JSON.stringify(t.to_dict()) == JSON.stringify(s.to_dict()), "存档前后一样")
	return t


func _map() -> void:
	var s := _new()
	var goals: Array[Vector2i] = []
	for e: Dictionary in s._f["exits"]:
		for a: Array in e["cells"]:
			goals.append(Vector2i(int(a[0]), int(a[1])))
			_ok(s.map.can_enter(goals[-1], HexMap.Mover.INFANTRY), "撤退口能站人 %s" % goals[-1])
	for u in s.units:
		_ok(s.map.can_enter(u.home, HexMap.Mover.INFANTRY), "开局位置能站人 " + u.id)
		if s.is_main(u):
			_ok(goals.all(func(g: Vector2i) -> bool: return s.way_out(g).has(u.home)), "%s 能走到每个撤退口" % u.name)
	var beach := s.way_out(goals[0])
	_ok(beach.has(s.map.place("jinshanwei")["cell"]) and beach.has(s.map.place("songjiang")["cell"]), "从金山卫到昆山走得通")
	for id: String in ["baihe", "zhaotun", "huangdu", "shihudang", "kunshanqiao", "kunshantie"]:
		_ok(s.is_bridge(s.map.place(id)["cell"]) and not s.is_ferry(s.map.place(id)["cell"]), "是桥 " + id)
	for id: String in ["mishidu", "desheng", "minhang"]:
		var c: Vector2i = s.map.place(id)["cell"]
		_ok(s.is_ferry(c) and s.map.move_cost(c, HexMap.Mover.INFANTRY) == 3 and s.map.move_cost(c, HexMap.Mover.VEHICLE) == 0, "是渡口 " + id)


func _columns() -> void:
	var s := _started()
	var u := s.unit("m88")
	_ok(s.is_main(u) and not s.is_main(s.unit("c45")) and s.main_units().size() == 14 and s.bound == 14, "14支纵队")
	_ok(not s.ordered(u) or s.units.any(func(o: BattleUnit) -> bool: return o.side == "JP" and o.on_map() and s.map.distance(o.cell, u.cell) <= 2), "没有命令不能动")
	_ok(s.full_move(s.unit("m66")) == 0 and not s.can_attack(u) and not s.can_build(u), "没有命令，不能动；纵队不进攻、不挖战壕")
	_ok(s.deploy_cells(u).is_empty(), "纵队不能重新摆放")
	_ok(_new("early").go_turn(u) == 3 and s.go_turn(u) == 9 and s.go_turn(s.unit("m66")) == 12, "两条路线的命令时间")
	s = _started(9)
	_clear(s)
	u = _put(s, "m88", Vector2i(12, 13))
	_ok(s.full_move(u) == 6, "附近没有敌人走得快")
	_put(s, "j6", Vector2i(12, 15))
	_ok(s.full_move(u) == 3, "敌人近了走得慢")
	s.turn = 10
	_ok(s.full_move(u) == 2, "夜里再少一点")
	_put(s, "j6", Vector2i(0, 40))
	s.turn = 9
	u.left = s.full_move(u)
	for c in s.map.neighbors(u.cell):
		if s.map.can_enter(c, HexMap.Mover.INFANTRY):
			var plain := s.enter_cost(c, u)
			_ok(plain == s.map.move_cost(c, HexMap.Mover.INFANTRY) + (0 if s.map.terrain_key(c) in RetreatState.EASY else 1), "离开道路多花1点 %s" % c)
			_put(s, "m87", c)
			_ok(s.enter_cost(c, u) == 0, "不能穿过别的纵队")
			_ok(s.enter_cost(c, s.unit("c45")) > 0, "掩护部队可以穿过")
			s._by_cell.erase(c)
			s.unit("m87").cell = HexMap.NONE


func _bridges() -> void:
	var s := _started(9)
	_clear(s)
	var bridge := Vector2i(9, 7)
	var south := HexMap.NONE
	var north := HexMap.NONE
	for c in s.map.neighbors(bridge):
		if s.map.can_enter(c, HexMap.Mover.INFANTRY):
			if c.y > bridge.y:
				south = c
			elif c.y < bridge.y:
				north = c
	_ok(south != HexMap.NONE and north != HexMap.NONE, "白鹤港桥两头有路")
	var done := 0
	for id: String in ["m88", "m87"]:
		var u := _put(s, id, south)
		var e := s.move(u, north)
		_ok(not e.is_empty() and s.bridge_use(bridge) == done + 1, "第%d支过桥" % (done + 1))
		done += 1
		if done == 1:
			_ok(s.undo() == u and s.bridge_use(bridge) == 0, "撤销以后，桥的名额退回来")
			u.left = s.full_move(u)
			_ok(not s.move(u, north).is_empty(), "撤销以后还能走")
		s._by_cell.erase(north)
		u.cell = HexMap.NONE
	var v := _put(s, "m36", south)
	_ok(s.bridge_full(bridge) and s.enter_cost(bridge, v) == 0 and not s.reach(v).has(bridge), "桥满了，第三支过不去")
	_ok(s.enter_cost(bridge, _put(s, "c174", Vector2i(9, 9))) > 0, "掩护部队不占名额")
	_again(s)
	s.end_turn()
	_ok(s.bridge_use(bridge) == 0, "下一回合重新算")


func _ferries() -> void:
	var s := _started(3)
	_clear(s)
	var ferry: Vector2i = s.map.place("mishidu")["cell"]
	var banks: Array[Vector2i] = []
	for c in s.map.neighbors(ferry):
		if s.map.can_enter(c, HexMap.Mover.INFANTRY):
			banks.append(c)
	var u := _put(s, "c45", banks[0])
	_ok(ferry in s.blow_cells(u) and not s.blow(u, ferry).is_empty() and s.map.terrain_key(ferry) == "W", "渡口能毁掉")
	_ok(s.way_out(Vector2i(0, 1)).get(ferry, -1) == -1, "毁了就不通")
	_again(s)
	s._by_cell.erase(u.cell)
	u.cell = HexMap.NONE
	s.end_turn()
	var j := _put(s, "j13", banks[-1])
	var e := s.repair(j)
	_ok(e.get("done") == false and s.map.terrain_key(ferry) == "W", "日军第一个回合没架好")
	_ok(s.repair_cell(_put(s, "j47", banks[-2] if banks.size() > 2 else banks[0])) == HexMap.NONE, "一个回合只算一次")
	s.finish_enemy()
	var t := _again(s)
	_ok(t.work.get(ferry) == 1, "架桥的进度能存")
	s.end_turn()
	j.acted = false
	j.moved = false
	_ok(s.repair(j).get("done") == true and s.map.terrain_key(ferry) == "P", "第二个回合架好浮桥")


func _fall() -> void:
	var s := _started(3)
	_clear(s)
	var u := _put(s, "c321", Vector2i(13, 27) + Vector2i(0, 3))
	var at := HexMap.NONE
	for y in range(28, 34):
		for x in range(8, 18):
			var c := Vector2i(x, y)
			if at == HexMap.NONE and s.map.neighbors(c).size() == 6 and s.map.can_enter(c, HexMap.Mover.INFANTRY) and s.map.neighbors(c).all(func(q: Vector2i) -> bool: return s.map.can_enter(q, HexMap.Mover.INFANTRY)):
				at = c
	_put(s, "c321", at)
	_ok(s.fall_cells(u).is_empty(), "没有敌人，不能边打边退")
	var j := _put(s, "j13", s.map.neighbors(at)[0])
	var full := s.full_move(j)
	var hurt := s._force(5.0, 10, u)
	_ok(s.fall_cells(u).size() == 5, "五个格子能退")
	var to := s.fall_cells(u)[2]
	var e := s.fall_back(u, to)
	_ok(e.get("k") == "fall" and u.cell == to and s.unit_at(to) == u and s.unit_at(at) == null, "退了一格")
	_ok(e["held"] == ["j13"] and s.full_move(j) == maxi(1, full / 2), "日军被拖慢")
	_ok(s.falling.has("c321") and s._force(5.0, 10, u) < hurt, "受到的伤害减少")
	_ok(s.fall_cells(u).is_empty(), "一天一次")
	_again(s)
	s.end_turn()
	_ok(s.falling.has("c321") and s.slowed.has("j13"), "管到日军的回合")
	s.finish_enemy()
	_ok(s.falling.is_empty() and s.slowed.is_empty(), "过后取消")


func _leave() -> void:
	var s := _started(8)
	_clear(s)
	_put(s, "m88", Vector2i(0, 1))
	s.end_turn()
	_ok(s.saved.is_empty(), "没有命令不能撤走")
	s = _started(12)
	_clear(s)
	var i := 0
	for id: String in ["c62", "m88", "m87", "m36"]:
		_put(s, id, [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(10, 0)][i])
		i += 1
	s.end_turn()
	_ok(s.saved_main() == 3 and s.saved.has("m36"), "昆山和太仓公路都能走")
	s = _started(12)
	_clear(s)
	_put(s, "c62", Vector2i(0, 0))
	_put(s, "m88", Vector2i(0, 1))
	s._f["exits"][0]["limit"] = 1
	s.end_turn()
	_ok(s.saved.has("m88") and not s.saved.has("c62"), "大部队先走")
	s._f["exits"][0]["limit"] = 3
	s.finish_enemy()
	if s.phase == BattleState.Phase.PLAY:
		_again(s)


func _ends() -> void:
	for row: Array in [[12, 14, "decisive"], [12, 3, "campaign"], [10, 0, "campaign"], [8, 0, "partial"], [5, 0, "near"], [4, 0, "defeat"]]:
		var s := _started()
		s.turn = s.turns
		_clear(s)
		for i in 14:
			if i < row[0]:
				s.saved[s.main_units()[i].id] = true
			else:
				s.main_units()[i].strength = 0
			if i < row[1]:
				s.saved[s.cover_units()[i].id] = true
			else:
				s.cover_units()[i].strength = 0
		s.phase = BattleState.Phase.ENEMY
		s._finish()
		_ok(s.result == row[2], "撤出%d/14，掩护%d → %s，得到%s" % [row[0], row[1], row[2], s.result])
		_ok(not s.reason.contains("{") and s.reason.contains(str(row[0])), "结算的话写了数目：" + s.reason)


func _march() -> void:
	var s := _started(9)
	var far := {}
	var may := {}
	for u in s.main_units():
		u.left = s.full_move(u)
		may[u.id] = s.ordered(u)
		far[u.id] = s.way_out(Vector2i(0, 1)).get(u.cell, 999)
	var guard := 0
	while not s.march_next().is_empty() and guard < 60:
		guard += 1
	var went := s.main_units().filter(func(u: BattleUnit) -> bool: return u.moved)
	_ok(guard < 60 and went.size() >= 6, "照常撤退：%d支动了" % went.size())
	_ok(went.all(func(u: BattleUnit) -> bool: return may[u.id]), "没有命令的不动")
	_ok(went.filter(func(u: BattleUnit) -> bool: return s.way_out(Vector2i(0, 1)).get(u.cell, 999) < far[u.id]).size() >= went.size() - 2, "往撤退口走")


func _games() -> void:
	for g in 10:
		var s := _new("early" if g % 2 == 1 else "history")
		s.level = (g % 3) as BattleState.Level
		s.start()
		var bot := RetreatBot.new(s, ["plan", "history", "hold", "march", "idle"][g % 5])
		var ai := BattleAI.for_battle(s)
		while s.phase != BattleState.Phase.OVER:
			bot.play()
			_check(s)
			if s.phase == BattleState.Phase.OVER:
				break
			s.end_turn()
			ai.begin()
			while not ai.next().is_empty():
				_check(s)
			s.finish_enemy()
			_check(s)
			if s.phase == BattleState.Phase.PLAY and s.turn % 4 == 0:
				_again(s)
		_ok(s.result != "" and s.reason != "", "打完有结果")
		_ok(s.main_left() == 0 or s.turn == s.turns, "没走完就打到最后一回合")


func _check(s: RetreatState) -> void:
	var seen := {}
	for u in s.units:
		if u.on_map():
			_ok(not seen.has(u.cell) and s.unit_at(u.cell) == u, "一格一个部队 " + u.id)
			_ok(s.map.can_enter(u.cell, HexMap.Mover.INFANTRY), "%s 站在进不去的格子 %s %s" % [u.id, u.cell, s.map.terrain_key(u.cell)])
			_ok(u.strength > 0 and not s.saved.has(u.id), "在图上的部队是活的 " + u.id)
			seen[u.cell] = true
	for p in s.passed:
		_ok(s.bridge_use(p[0]) <= 2, "桥没有超过两支")
