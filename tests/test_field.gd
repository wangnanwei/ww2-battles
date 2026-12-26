extends SceneTree
## The rules that only the battle for Luodian has: godot --headless -s tests/test_field.gd

const F := "res://battles/luodian_1937"
var bad := 0
var n := 0


func check(ok: bool, what: String) -> void:
	n += 1
	if not ok:
		bad += 1
		if bad < 40:
			print("没通过  ", what)


func _new(course := "history") -> FieldState:
	var s: FieldState = BattleState.load_battle(F, 7, course)
	s.plain_armies()
	return s


func _init() -> void:
	_data()
	_time()
	_night()
	_town()
	_works()
	_landing()
	_rear()
	_pause()
	_winning()
	_saving()
	_blind()
	_games()
	print("罗店规则测试：%d 项，%d 项没通过" % [n, bad])
	quit()


## An empty field with only the units that are put on it.
func _bare(turn := 1) -> FieldState:
	var s := _new()
	s.start()
	for u in s.units:
		s._by_cell.erase(u.cell)
		u.cell = HexMap.NONE
		u.turn = 99
		u.fresh = false
	s.turn = turn
	return s


func _put(s: FieldState, id: String, c: Vector2i, strength := 10) -> BattleUnit:
	var u := s.unit(id)
	s._by_cell.erase(u.cell)
	u.cell = c
	u.arrived = true
	u.strength = strength
	u.left = s.full_move(u)
	u.acted = false
	u.moved = false
	u.tired = false
	s._by_cell[c] = u
	return u


func _data() -> void:
	for course: String in ["history", "early"]:
		var s := _new(course)
		check(s is FieldState and s.units.size() == 24, "24个部队")
		check(s.units.filter(func(u: BattleUnit) -> bool: return u.side == "JP").size() == 9, "日军9个大队")
		check(s.total("CN") == 143 and s.total("JP") == 90, "总兵力")
		var seen: Array[Vector2i] = []
		for u in s.units:
			check(u.tag in ["史实", "推定", "玩法", "待核实"] and u.note != "", u.id + " 有标注和说明")
			check(s.map.can_enter(u.home, HexMap.Mover.INFANTRY), u.id + " 的位置能进入")
			check(u.turn <= s.turns, u.id + " 会到达")
			if u.on_map():
				check(not u.cell in seen, u.id + " 没有和别人重叠")
				seen.append(u.cell)
			if u.side == "JP" and u.turn > 1:
				check(s.map.terrain_key(u.home) == "B", u.id + " 从江滩上岸")
		for id in s.objectives:
			check(not s.map.place(id).is_empty() and s.owners.has(id), id + " 是地图上的地点")
		for d in s.days:
			check(d["text"] != "" and d["source"] != "", "每天有文字和来源")
		for t in range(1, s.turns + 1):
			s.turn = t
			check(not s.day_info().is_empty(), "第%d回合有历史" % t)
	var e := _new("early")
	check(e.unit("c61").cell == Vector2i(13, 20) and e.forts.size() == 3 and e.unit("c79").turn == 15, "提前设防：61团在镇里，3处战壕，14师晚到")
	check(e.use_variant("history") and e.unit("c61").turn == 2 and e.forts.is_empty() and e.unit("c79").turn == 13, "换回历史路线")
	var s := _new()
	check(s.deploy_cells(s.unit("c0")).has(Vector2i(13, 21)) and not s.deploy_cells(s.unit("c0")).has(Vector2i(15, 26)), "守军只能在镇上移动")
	check(s.deploy_cells(s.unit("c62")).has(Vector2i(15, 26)) and not s.deploy_cells(s.unit("c62")).has(Vector2i(13, 20)), "62团只能在南面摆放")


func _time() -> void:
	var s := _new()
	var want := {1: 823, 2: 823, 13: 829, 14: 829, 15: 902, 16: 902, 22: 905}
	for t: int in want:
		check(s.date(t) == want[t], "第%d回合是%d" % [t, want[t]])
	check(s.is_night(2) and not s.is_night(15), "昼夜")


func _night() -> void:
	for night: bool in [false, true]:
		var s := _bare(2 if night else 1)
		var a := _put(s, "c62", Vector2i(14, 25))
		var b := _put(s, "j431", Vector2i(13, 25))
		check(s.full_move(a) == 4 and s.full_move(b) == (3 if night else 4), "中国步兵夜里不减速，日军减1")
		var plain := s._attack_force(a, b)
		s._dig(b.cell, "JP")
		var dug := s._attack_force(a, b)
		check(is_equal_approx(dug, plain * (1.0 if night else 0.5)), "工事%s" % ("夜袭时不起作用" if night else "白天减半"))
		check(is_equal_approx(plain, 3.0 * (1.0 - s.terrain(b.cell)["cover"] / 100.0 * (0.5 if night else 1.0))), "地形掩护%s" % ("夜袭时减半" if night else "白天照常"))
		var back := s._answer_force(a, b)
		check(is_equal_approx(back, 3.0 * (0.95 if s.map.terrain_key(a.cell) == "A" else 1.0) * (0.5 if night else 1.0)), "还击%s" % ("减半" if night else "照常"))
		s.phase = BattleState.Phase.ENEMY
		s._refresh("JP")
		check(s.air_left == (0 if night else 2), "飞机%s" % ("夜里不来" if night else "白天2次"))
		check(s.battery_left == 0, "8月28日以前没有山炮")
	for lv in 3:
		var s := _bare(11)
		s.level = lv as BattleState.Level
		s.phase = BattleState.Phase.ENEMY
		s._refresh("JP")
		check(s.air_left == [2, 2, 3][lv] and s.battery_left == 1, "难度%d的飞机，8月28日起有山炮" % lv)


func _town() -> void:
	var s := _bare()
	s.phase = BattleState.Phase.ENEMY
	var sum := {true: 0.0, false: 0.0}
	for i in 200:
		for town: bool in [true, false]:
			var u := _put(s, "c62", Vector2i(13, 20) if town else Vector2i(13, 25))
			s.shelled.clear()
			s.air_left = 1
			var e := s.fire_air(u.cell)
			check(e["k"] == "air" and u.strength == 10 - int(e["hit"]), "轰炸的损失")
			sum[town] += e["hit"]
			s._by_cell.erase(u.cell)
			s.forts.clear()
	check(sum[true] > sum[false] * 1.7, "镇里挨炸重得多：%.1f 对 %.1f" % [sum[true] / 200, sum[false] / 200])
	var u := _put(s, "c62", Vector2i(13, 20))
	for i in 3:
		u.strength = 10
		s.air_left = 1
		s.fire_air(u.cell)
	check(s.is_ruin(u.cell) and s.terrain(u.cell)["cover"] == 40, "炸3次成废墟")
	check(s.fire_air(Vector2i(0, 0)).is_empty(), "不能炸空地")
	s.battery_left = 1
	check(s.fire_battery(u.cell).is_empty(), "旁边没有日军，山炮打不到")
	_put(s, "j431", Vector2i(13, 19))
	u.strength = 10
	check(not s.fire_battery(u.cell).is_empty() and s.battery_left == 0, "旁边有日军，山炮能打")
	# whoever enters last holds the town
	var t := _bare()
	var a := _put(t, "c62", Vector2i(13, 21))
	t.owners["luodian"] = "JP"
	t.move(a, Vector2i(13, 20))
	check(t.owners["luodian"] == "CN" and t.flips("luodian") == 1, "进镇就占领")
	t.end_turn()
	t.finish_enemy()
	t.end_turn()
	t.finish_enemy()
	t.move(a, Vector2i(13, 22))
	check(a.cell != Vector2i(13, 20) and t.owners["luodian"] == "CN", "不留兵也算在手里")


func _works() -> void:
	var s := _bare()
	var a := _put(s, "c62", Vector2i(13, 20))
	check(not s.can_build(a), "镇里不能挖")
	a = _put(s, "c66", Vector2i(13, 25))
	check(s.can_build(a), "村里能挖")
	check(s.build(a)["k"] == "build" and s.forts[a.cell]["name"] == "战壕" and a.acted, "挖好战壕")
	for c: Vector2i in [Vector2i(18, 2), Vector2i(12, 21), Vector2i(10, 21)]:
		if s.map.terrain_key(c) in ["B", "C", "T"]:
			check(not s.can_dig(c), "江滩、河浜、镇里不能挖")
	var j := _put(s, "j431", Vector2i(14, 17))
	check(not s.can_build(j), "没轮到日军")
	s.end_turn()
	check(s.can_build(j) and not s.can_build(a), "轮到日军才能挖")
	s.air_left = 1
	var hp: int = s.forts[a.cell]["hp"]
	s.fire_air(a.cell)
	check(s.forts[a.cell]["hp"] < hp, "飞机能炸坏战壕")


func _landing() -> void:
	var s := _new()
	check(s.unit("j441").fresh == false, "路上的日军不算刚上岸")
	s.start()
	s.end_turn()
	var come := s.finish_enemy()
	var j := s.unit("j433")
	check(j in come and j.fresh and s.map.terrain_key(j.cell) == "B", "第2回合上岸")
	var a := _put(s, "c62", Vector2i(17, 3))
	var plain: float = 3.0 * (1.0 - s.terrain(j.cell)["cover"] / 100.0)
	check(is_equal_approx(s._attack_force(a, j), plain * 1.5), "刚上岸，损失多一半")
	s.end_turn()
	check(not j.fresh, "过一回合就站稳了")
	# somebody waits on the beach
	s = _bare()
	_put(s, "c62", Vector2i(18, 3))
	var k := s.unit("j433")
	k.turn = 2
	k.arrived = false
	s.end_turn()
	s.finish_enemy()
	check(k.on_map() and k.strength == 8, "被堵在江边，损失2点，不会取消：%d" % k.strength)
	check(not s.near_enemy(k.cell, "JP") and s.map.terrain_key(k.cell) == "B", "改在旁边上岸")
	check(not s.notices.is_empty(), "告诉玩家")


func _rear() -> void:
	var s := _bare()
	var j := _put(s, "j431", Vector2i(13, 15), 5)
	check(s.cut_off("JP").is_empty(), "后路通")
	s.phase = BattleState.Phase.ENEMY
	s._refresh("JP")
	s._rest("JP")
	check(j.strength == 6, "日军也能恢复1点")
	var ring := [Vector2i(13, 13), Vector2i(11, 14), Vector2i(11, 16), Vector2i(13, 17), Vector2i(15, 16), Vector2i(15, 14)]
	var ids := ["c62", "c66", "c61", "c65", "c401", "c402"]
	for i in 6:
		_put(s, ids[i], ring[i])
	check(s.cut_off("JP") == [j], "六个团围住，后路断了")
	s._rest("JP")
	check(j.strength == 6, "后路断了不恢复")
	check(s.cut_off("CN").is_empty(), "我军后路通")
	# the camps
	var t := _bare()
	for i in 4:
		_put(t, ids[i], Vector2i(2 + i, 28), 4)
	_put(t, "c401", Vector2i(13, 25), 4)
	t._rest("CN")
	var got := ids.slice(0, 4).map(func(id: String) -> int: return t.unit(id).strength)
	check(got.count(6) == 3 and got.count(5) == 1, "集结地每回合3个部队恢复2点：%s" % str(got))
	check(t.unit("c401").strength == 5, "别处恢复1点")


func _pause() -> void:
	var s := _bare(14)
	_put(s, "c62", Vector2i(5, 28), 4)
	_put(s, "c66", Vector2i(13, 25), 4)
	_put(s, "c61", Vector2i(20, 24), 4)
	_put(s, "j441", Vector2i(14, 17), 4)
	s.unit("j441").moved = true
	_put(s, "j431", Vector2i(18, 4), 7)
	s.end_turn()
	check(s.regroup_left == 0, "休整以前不能调动")
	var before := s.unit("c62").strength
	s.finish_enemy()
	check(s.date() == 902 and s.after_pause(), "跳到9月2日")
	check(s.unit("c62").strength == before + 3 and s.unit("c66").strength == 6, "休整：集结地3点，别处1点")
	check(s.unit("j441").strength == 6, "日军恢复：这一回合1点，休整1点：%d" % s.unit("j441").strength)
	check(not s.fort_for(Vector2i(14, 17), "JP").is_empty(), "日军修好战壕")
	check(s.regroup_left == 3, "可以调动3个")
	check(not s.unit("j431").on_map() and s.unit("j431").strength == 8 and s.log.is_empty(), "第43联队的大队调走，不算被消灭")
	var u := s.unit("c61")
	var to := s.regroup_cells(u)
	check(not to.is_empty() and to.all(func(c: Vector2i) -> bool: return not s.near_enemy(c, "CN") and s.unit_at(c) == null), "调动的位置都安全")
	check(not s.regroup(u, to[0]).is_empty() and u.cell == to[0] and s.regroup_left == 2 and s.reach(u).is_empty(), "调动")
	check(s.regroup(u, to[1]).is_empty(), "同一个部队不能调两次")
	s.end_turn()
	check(s.regroup_left == 0, "只有这一回合能调动")


func _winning() -> void:
	# result by what is held at the end: [town, turns held, cut off, places of the line, losses, expected]
	for c: Array in [["CN", 13, true, 3, 0, "decisive"], ["CN", 13, false, 3, 0, "campaign"], ["CN", 6, false, 3, 0, "partial"], ["JP", 12, false, 3, 0, "partial"],
			["JP", 8, false, 3, 0, "near"], ["JP", 8, false, 1, 0, "defeat"], ["JP", 4, false, 3, 0, "defeat"], ["CN", 13, false, 3, 120, "partial"], ["CN", 6, false, 3, 120, "near"], ["JP", 8, false, 3, 120, "near"], ["CN", 13, true, 3, 120, "campaign"],
			["CN", 13, true, 3, 130, "near"], ["CN", 13, false, 3, 130, "near"], ["JP", 12, false, 3, 130, "near"]]:
		var s := _bare(22)
		s.owners["luodian"] = c[0]
		s.held["held12"] = c[1] - (1 if c[0] == "CN" else 0)       # this turn counts too
		s.held["held5"] = s.held["held12"]
		s.marks["cut"] = c[2]
		for i in 3 - int(c[3]):
			s.owners[["shixianggong", "nanzhuzhai", "xiqianzhai"][i]] = "JP"
		if c[3] == 1:
			s.held["line_lost"] = 0
		for u in s.units:
			u.arrived = true
		var left: int = c[4]
		for u in s.units:
			if u.side == "CN" and left > 0:
				var k := mini(left, u.strength)
				u.strength -= k
				left -= k
		s.end_turn()
		s.finish_enemy()
		check(s.phase == BattleState.Phase.OVER and s.result == c[5], "%s → %s（%s）" % [str(c), s.result, s.reason])
		check(not "{" in s.reason and s.reason != "", "说明完整")
	var s := _bare(6)
	s.owners["shixianggong"] = "JP"
	s.owners["nanzhuzhai"] = "JP"
	for i in 2:
		check(s.phase == BattleState.Phase.PLAY, "丢两处的第一回合还没输")
		s.end_turn()
		s.finish_enemy()
	check(s.phase == BattleState.Phase.OVER and s.result == "defeat", "丢两处满2回合，防线被突破")
	var t := _bare(3)
	t.owners["luodian"] = "CN"
	for i in 5:
		t.end_turn()
		t.finish_enemy()
	check(t.marks["held5"] and not t.marks["held12"] and t.held_turns() == 5, "累计坚守")


func _saving() -> void:
	var s := _new()
	s.start()
	for i in 14:
		s.end_turn()
		s.finish_enemy()
	check(s.turn == 15, "到第15回合")
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var t := _new("early")
	check(t.from_dict(d) and JSON.stringify(t.to_dict()) == JSON.stringify(s.to_dict()), "存档读回一样")
	check(t.regroup_left == 3, "调动次数存下来了")
	for k: Array in [["field", null], ["field", {}], ["field", {"regroup": "x", "fresh": [], "turns": {}}], ["field", {"regroup": 0, "fresh": ["nobody"], "turns": d["field"]["turns"]}], ["field", {"regroup": 0, "fresh": [3], "turns": d["field"]["turns"]}], ["battle", "shanghai_1937"]]:
		var x := d.duplicate(true)
		x[k[0]] = k[1]
		var before := JSON.stringify(t.to_dict())
		check(not t.from_dict(x) and JSON.stringify(t.to_dict()) == before, "坏存档读不进来：%s" % str(k).left(60))
	var first := BattleState.load_battle("res://battles/shanghai_1937", 1)
	check(not first.from_dict(d), "罗店的存档不能读进第一场")
	check(not t.from_dict(first.to_dict()), "第一场的存档不能读进罗店")


## The player's mines do not change what the computer does until it steps on one.
func _blind() -> void:
	for g in 6:
		var a := _new()
		a.start()
		var bot := FieldBot.new(a, "history")
		for i in g + 2:
			bot.play()
			a.end_turn()
			var x := BattleAI.for_battle(a)
			x.begin()
			while not x.next().is_empty():
				pass
			a.finish_enemy()
		a.end_turn()
		a.phase = BattleState.Phase.PLAY         # positions are saved in the player's turn
		var b := _new()
		check(b.from_dict(a.to_dict()), "复制战局")
		for m: Vector2i in [Vector2i(14, 13), Vector2i(15, 14), Vector2i(14, 15), Vector2i(15, 12), Vector2i(14, 17), Vector2i(13, 18)]:
			if b.unit_at(m) == null:
				b.mines[m] = {"side": "CN", "known": true}
		var first: Array = []
		for s: FieldState in [a, b]:
			s.end_turn()
			var x := BattleAI.for_battle(s)
			x.begin()
			var said := []
			while true:
				var e := x.next()
				if e.is_empty():
					break
				if e[0]["k"] == "move" and e[0]["mine"]:
					break
				said.append(str(e))
			first.append(said)
		var both := mini(first[0].size(), first[1].size())
		check(first[0].slice(0, both) == first[1].slice(0, both), "踩上地雷以前，日军的行动不变")


## Whole games: nothing impossible may happen, and the computer never uses what it cannot know.
func _games() -> void:
	for g in 24:
		var s := _new("early" if g % 4 == 3 else "history")
		s.rng.seed = 100 + g
		s.level = (g % 3) as BattleState.Level
		s.start()
		var bot := FieldBot.new(s, ["history", "village", "cut", "line"][g % 4])
		var ai := BattleAI.for_battle(s)
		while s.phase != BattleState.Phase.OVER:
			bot.play()
			if s.phase == BattleState.Phase.OVER:
				break
			s.end_turn()
			ai.begin()
			var steps := 0
			while true:
				var list := ai.next()
				if list.is_empty():
					break
				steps += 1
				for e in list:
					check(not e.is_empty(), "日军的动作有效")
					if e["k"] in ["air", "battery"]:
						check(not s.is_night(), "夜里没有轰炸")
				if steps > 200:
					check(false, "日军停不下来")
					break
			s.finish_enemy()
			var seen: Dictionary = {}
			for u in s.units:
				if u.on_map():
					check(not seen.has(u.cell) and s.unit_at(u.cell) == u, "一格一个部队")
					seen[u.cell] = true
					check(u.strength > 0 and u.strength <= u.full_strength, "兵力在范围内")
					check(s.map.can_enter(u.cell, HexMap.Mover.INFANTRY), "没有站在长江里")
			for c in s.forts:
				check(s.can_dig(c), "战壕的位置")
		check(s.result != "" and not "{" in s.reason, "有结果")
		for u in s.units:
			check(u.arrived or s.phase != BattleState.Phase.OVER or s.turn < u.turn, u.id + " 按时到达")
