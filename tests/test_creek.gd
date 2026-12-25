extends SceneTree
## Rules of the battle between the two creeks: godot --headless -s tests/test_creek.gd

var bad := 0
var n := 0


func _init() -> void:
	_bridges()
	_push()
	_grenades()
	_leave()
	_marks()
	_keep()
	_games()
	print("蕰藻浜与大场：%d项，%s" % [n, "全部通过" if bad == 0 else "%d项没通过" % bad])
	quit(bad)


func _ok(good: bool, what: String) -> void:
	n += 1
	if not good:
		bad += 1
		if bad < 40:
			print("没通过  ", what)


func _new(course := "history") -> CreekState:
	return BattleState.load_battle("res://battles/dachang_1937", 5, course)


func _put(s: CreekState, id: String, c: Vector2i) -> BattleUnit:
	var u := s.unit(id)
	if u.on_map():
		s._by_cell.erase(u.cell)
	u.cell = c
	s._by_cell[c] = u
	return u


func _bridges() -> void:
	var s := _new()
	s.start()
	_ok(s.map.terrain_key(Vector2i(17, 4)) == "P", "开局有一座浮桥")
	_ok(s.map.move_cost(Vector2i(17, 4), HexMap.Mover.VEHICLE) == 0, "战车不能走浮桥")
	var bridge := Vector2i(15, 4)
	_ok(s.is_bridge(bridge), "塘桥是桥")
	for u in s.side_units("JP"):
		if s.map.distance(u.cell, bridge) <= 2:
			s._by_cell.erase(u.cell)
			u.cell = HexMap.NONE
	var by := HexMap.NONE
	for c in s.map.neighbors(bridge):
		if s.map.can_enter(c, HexMap.Mover.INFANTRY) and not s.is_bridge(c) and s.unit_at(c) == null:
			by = c
	var u := _put(s, "c3", by)
	u.acted = false
	_ok(bridge in s.blow_cells(u), "站在桥边可以炸桥")
	var e := s.blow(u, bridge)
	_ok(e.get("k") == "blow" and s.map.terrain_key(bridge) == "W" and u.acted, "桥炸断了")
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var t := _new()
	_ok(t.from_dict(d) and t.map.terrain_key(bridge) == "W" and t.changed_cells() == s.changed_cells(), "断桥能存能读")
	_ok(JSON.stringify(t.to_dict()) == JSON.stringify(s.to_dict()), "存档前后一样")
	var fresh := _new("gather")
	_ok(fresh.map.terrain_key(bridge) == "Q", "新的一局，桥是好的")
	_put(s, "c3", Vector2i(17, 13) if s.unit_at(Vector2i(17, 13)) == null else Vector2i(12, 16))
	s.end_turn()
	var j := _put(s, "j34", by)
	j.acted = false
	_ok(s.repair_cell(j) == bridge, "日军步兵在断桥边可以修")
	_ok(s.repair(j).get("k") == "repair" and s.map.terrain_key(bridge) == "Q", "修好了")
	var broken := d.duplicate(true)
	broken["creek"]["ground"] = [[1, 2]]
	_ok(not _new().from_dict(broken), "坏存档读不进来")


func _push() -> void:
	var s := _new()
	s.start()
	_ok(not s.can_push() and s.order_push().is_empty(), "第1回合不能总反攻")
	s.turn = 10
	_ok(s.can_push(), "第10回合可以")
	var foe := s.unit("j68")
	var u := s.unit("c55")
	var before := s._attack_force(u, foe)
	s.order_push()
	_ok(s.pushing() and s.guns_left == 4 and not s.can_push(), "下令以后有炮，而且只有一次")
	s._blows["j68"] = 2
	_ok(absf(s._attack_force(u, foe) - before * 1.5) < 0.01, "第三次进攻加五成")
	s._blows["j68"] = 9
	_ok(absf(s._attack_force(u, foe) - before * 1.75) < 0.01, "最多算三次")
	s.turn = 11
	_ok(not s.pushing(), "只管一个回合")
	s = _new("gather")
	s.start()
	s.turn = 10
	_ok(not s.can_push(), "集中反攻最早第11回合")
	s.turn = 17
	_ok(not s.can_push(), "24日起不能再反攻")


func _grenades() -> void:
	var s := _new()
	s.start()
	var u := s.unit("c55")
	var t := s.unit("jt1")
	var x := s._attack_force(u, t)
	s._f["grenades"] = 1.0
	_ok(absf(x - 2.0 * s._attack_force(u, t)) < 0.01, "集束手榴弹加倍")


func _leave() -> void:
	var s := _new()
	s.start()
	var cells: Array[Vector2i] = [Vector2i(10, 34), Vector2i(9, 35), Vector2i(10, 35)]
	_put(s, "ctax", Vector2i(12, 34) if s.map.can_enter(Vector2i(12, 34), HexMap.Mover.INFANTRY) else Vector2i(11, 33))
	var i := 0
	for id: String in ["c133", "c134", "c1"]:
		_put(s, id, cells[i])
		i += 1
	s.unit("c1").strength = 2
	s.turn = 16
	s.end_turn()
	_ok(s.saved.is_empty(), "24日以前不能撤")
	s.finish_enemy()
	_ok(s.turn == 17 and s.bound == s.side_units("CN").size() - 1, "应撤的数目不算税警总团")
	s.end_turn()
	_ok(s.saved.size() == 2 and s.saved.has("c1") and not s.unit("c1").on_map(), "一座桥每回合撤2个，弱的先走")
	_ok(s.losses("CN") < s.total("CN"), "撤走的不算损失")
	s.finish_enemy()
	var t := _new()
	_ok(t.from_dict(JSON.parse_string(JSON.stringify(s.to_dict()))) and t.saved.size() == 2 and t.bound == s.bound, "撤走的部队能存能读")


func _marks() -> void:
	var s := _new()
	s.start()
	s.owners["dachang"] = "JP"
	s._count_marks()
	s._count_marks()
	_ok(s.phase != BattleState.Phase.OVER, "丢两回合还没有输")
	s._count_marks()
	_ok(s.phase == BattleState.Phase.OVER and s.result == "defeat", "早早丢了大场就输")
	for share: Array in [[14, "partial"], [8, "near"], [2, "defeat"]]:
		s = _new()
		s.start()
		s.turn = s.turns
		s.owners["dachang"] = "JP"
		s.bound = 20
		for u in s.units.slice(0, share[0]):
			s.saved[u.id] = true
			if u.on_map():
				s._by_cell.erase(u.cell)
				u.cell = HexMap.NONE
		s.phase = BattleState.Phase.ENEMY
		s._finish()
		_ok(s.result == share[1], "撤出%d/20 → %s，得到%s" % [share[0], share[1], s.result])
		_ok(s.reason.contains(str(int(share[0]))) and not s.reason.contains("{"), "结算的话写了数目：" + s.reason)


## Holding Dachang is a victory only when enough got away; of those who stay only six count.
func _keep() -> void:
	for gone: int in [0, 5, 6, 9]:
		for bank: bool in [false, true]:
			var s := _new()
			s.start()
			s.turn = s.turns
			s.phase = BattleState.Phase.ENEMY
			for u in s.units:
				if u.on_map() and u.side == "JP":
					s._by_cell.erase(u.cell)
					u.cell = HexMap.NONE
			s.bound = 20
			_ok(s.keep_goal() == 12, "20个里要保住12个")
			for u: BattleUnit in s.units:
				if u.side == "CN" and not u.on_map() and s.saved.size() < gone:
					s.saved[u.id] = true
			_ok(s.staying() > 6 and s.kept() == gone + 6, "撤走%d个，留守只算6个：%d" % [gone, s.kept()])
			s.owners["dachang"] = "CN"
			for id: String in ["chenjiahang", "dunwusi", "zhaojiajiao", "heidahuang", "gejiapailou"]:
				s.owners[id] = "CN" if bank else "JP"
			s._finish()
			# fewer than 45% kept (9 of 20): holding to the last man is no victory
			var want := "near" if gone + 6 < 9 else "partial" if gone < 6 else "decisive" if bank else "campaign"
			_ok(s.result == want, "守住大场，撤走%d：该是%s，得到%s" % [gone, want, s.result])
			_ok(gone >= 6 or s.reason.contains("保住的部队不够" if want == "partial" else "拼在了阵地上"), "写明保住的不够")
	var t := _new()
	t.start()
	t.bound = 20
	var few := t.side_units("CN").filter(func(u: BattleUnit) -> bool: return u.id != "ctax")
	for u: BattleUnit in few.slice(4):
		t._by_cell.erase(u.cell)
		u.cell = HexMap.NONE
	_ok(t.kept() == t.staying() and t.staying() <= 4, "留守不到6个，有几个算几个")


func _games() -> void:
	for g in 9:
		var s := _new("gather" if g % 3 == 2 else "history")
		s.level = (g % 3) as BattleState.Level
		s.start()
		var bot := CreekBot.new(s, ["history", "plan", "hold"][g % 3])
		var ai := BattleAI.for_battle(s)
		while s.phase != BattleState.Phase.OVER:
			bot.play()
			_check(s)
			if s.phase == BattleState.Phase.OVER:
				break
			s.end_turn()
			ai.begin()
			while true:
				var list := ai.next()
				if list.is_empty():
					break
				_check(s)
			s.finish_enemy()
			_check(s)
			if s.phase == BattleState.Phase.PLAY and s.turn % 5 == 0:
				var t := _new()
				_ok(t.from_dict(JSON.parse_string(JSON.stringify(s.to_dict()))) and JSON.stringify(t.to_dict()) == JSON.stringify(s.to_dict()), "中途存读")
		_ok(s.result != "" and s.reason != "", "打完有结果")


func _check(s: CreekState) -> void:
	var seen := {}
	for u in s.units:
		if u.on_map():
			_ok(not seen.has(u.cell) and s.unit_at(u.cell) == u, "一格一个部队 " + u.id)
			_ok(s.map.can_enter(u.cell, HexMap.Mover.VEHICLE if u.is_vehicle() else HexMap.Mover.INFANTRY), "%s 站在进不去的格子 %s %s" % [u.id, u.cell, s.map.terrain_key(u.cell)])
			_ok(u.strength > 0 and not s.saved.has(u.id), "在图上的部队是活的 " + u.id)
			seen[u.cell] = true
