extends SceneTree
## Run without a window: godot --headless -s tests/test_battle.gd

const F := "res://battles/shanghai_1937"
var _bad := 0
var _n := 0


func check(ok: bool, what: String) -> void:
	_n += 1
	if not ok:
		_bad += 1
		if _bad < 30:
			print("没通过：", what)


func sane(s: BattleState, when: String) -> void:
	var seen := {}
	for u in s.units:
		if u.on_map():
			check(not seen.has(u.cell), when + "：两个部队在同一格 " + u.name)
			seen[u.cell] = true
			check(s.can_enter(u.cell, u) or s.is_ruin(u.cell), when + "：站在不能进入的地方 " + u.name)
			check(s.unit_at(u.cell) == u, when + "：位置记录不一致 " + u.name)
			check(s.map.terrain_key(u.cell) != "X", when + "：进了英美防区 " + u.name)


func _init() -> void:
	var s := BattleState.load_battle(F, 1937)
	sane(s, "开局")
	var start := s.to_dict()
	for u in s.units:
		check(s.map.can_enter(u.home, u.mover()), "初始位置不能进入 " + u.name)
		if u.side == "CN" and u.turn == 1:
			check(s.deploy_cells(u).size() > 100 and not s.near_enemy(u.cell, "CN"), "部署范围 " + u.name)
	# deployment: move, swap, refuse, restore
	var a := s.unit("c523")
	var b := s.unit("c524")
	var ca := a.cell
	var cb := b.cell
	check(s.deploy(a, cb) and a.cell == cb and b.cell == ca, "两个部队互换")
	check(not s.deploy(a, s.unit("j3").cell), "不能部署到敌人身上")
	check(not s.deploy(a, Vector2i(5, 21)), "不能部署到英美防区")
	check(not s.deploy(a, Vector2i(10, 16)), "不能部署到日军控制区")
	for u in s.side_units("CN"):
		for c in s.deploy_cells(u):
			check(not s.near_enemy(c, "CN") and s.map.can_enter(c, u.mover()), "部署格")
	s.restore_deployment()
	check(s.to_dict() == start, "恢复历史部署")
	# movement rules
	s.start()
	check(s.unit("c528").left == 4, "白天步兵4点")
	var u := s.unit("c527")
	var r := s.reach(u)
	for c in r:
		var p := s.path(u, r, c)
		var cost := 0
		for i in range(1, p.size()):
			check(s.map.distance(p[i - 1], p[i]) == 1, "路线相连")
			cost += s.enter_cost(p[i], u)
			check(i == p.size() - 1 or not s.near_enemy(p[i], "CN"), "经过敌军旁边必须停下")
		check(cost == r[c]["cost"] and cost <= 4, "移动点数")
	var before := s.to_dict()
	for c in r:
		if s.can_stop(r, c):
			var hidden := s.mines
			s.mines = {}
			var e := s.move(u, c)
			check((e["path"] as Array).size() > 1 and u.cell == c, "能走就能到")
			check(not r[c]["stop"] or u.left == 0, "停在敌军旁边后不能再走")
			s.undo()
			s.mines = hidden
			check(s.to_dict() == before, "撤销后完全恢复")
	check(s.move(u, Vector2i(20, 20)).is_empty(), "走不到的地方拒绝")
	# saving through JSON
	s.move(u, r.keys().filter(func(c: Vector2i) -> bool: return s.can_stop(r, c))[0])
	var saved: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var s2 := BattleState.load_battle(F, 1937)
	check(s2.from_dict(saved) and s2.to_dict() == s.to_dict(), "保存再读取一致")
	check(not s2.from_dict({"version": 1}), "不认识的存档要拒绝")
	check(s2.rng.randi() == s.rng.randi(), "读取后随机数接着走")
	_fighting()
	# arrivals, with nobody moving
	var q := BattleState.load_battle(F, 1937)
	q.start()
	var log := {}
	while q.phase == BattleState.Phase.PLAY:
		q.end_turn()
		for x in q.finish_enemy():
			log[x.id] = q.date_text()
			check(x.side != "CN" or x.left == q.full_move(x), "到达当回合可以行动 " + x.name)
		sane(q, q.date_text())
	check(q.turn == 18 and q.date_text() == "8月22日　夜间", "18回合到22日夜间")
	print("到达：", log)
	check(log["t1"].begins_with("8月15日　白天") and log["c216"].begins_with("8月17日　夜间") and log["t2"].begins_with("8月20日　白天") and log["j7"].begins_with("8月18日　白天") and log["jr1"].begins_with("8月21日"), "到达日期")
	# taking the wharf keeps the last reinforcement away
	var w := BattleState.load_battle(F, 1937)
	w.start()
	w.owners["huishan"] = "CN"
	for i in 17:
		w.end_turn()
		w.finish_enemy()
	check(not w.unit("jr1").on_map() and w.unit("j7").on_map(), "占了码头，21日的增援不来")
	# every player unit can walk to every objective it may enter, enemies aside
	for pu: String in ["c523", "c522", "c216", "t1"]:
		for id in s.objectives:
			var m := BattleState.load_battle(F, 1937)
			var mu := m.unit(pu)
			for e in m.units:
				if e != mu:
					e.cell = HexMap.NONE
			mu.cell = mu.home
			m._by_cell.clear()
			m._by_cell[mu.cell] = mu
			var goal: Vector2i = m.map.place(id)["cell"]
			if not m.map.can_enter(goal, mu.mover()):
				continue
			m.phase = BattleState.Phase.PLAY
			var turns := 0
			while mu.cell != goal and turns < 40:
				m.turn = turns + 1
				mu.left = m.full_move(mu)
				_step_to(m, mu, goal)
				turns += 1
			check(mu.cell == goal, "%s 走不到 %s" % [mu.name, id])
			print("%s → %s：%d 回合" % [mu.name, m.map.place(id)["name"], turns])
	# whole games, computer against computer, checked after every turn
	for g in 40:
		var z := BattleState.load_battle(F, g + 1)
		z.level = (g % 3) as BattleState.Level
		z.start()
		var bot := TestBot.new(z, "history" if g % 4 == 0 else "careful", ["minor", "hq", "wharf"][g % 3])
		var ai := BattleAI.new(z)
		var rounds := 0
		while z.phase != BattleState.Phase.OVER and rounds < 30:
			rounds += 1
			bot.play()
			sane(z, "对局 %d 我方" % g)
			z.end_turn()
			ai.begin()
			while not ai.next().is_empty():
				pass
			sane(z, "对局 %d 日军" % g)
			z.finish_enemy()
			for c in z.forts:
				check(z.forts[c]["hp"] >= 0 and z.forts[c]["hp"] <= z.forts[c]["max"], "工事值范围")
			check(z.guns_left >= 0 and z.mines_left >= 0, "次数不能是负的")
		check(z.phase == BattleState.Phase.OVER and z.result != "", "对局 %d 要分出胜负" % g)
	_courses()
	print("部队测试：%d 项，%d 项没通过" % [_n, _bad])
	quit(1 if _bad else 0)


func _put(s: BattleState, id: String, c: Vector2i, strength := 10) -> BattleUnit:
	var u := s.unit(id)
	if u.on_map():
		s._by_cell.erase(u.cell)
	u.cell = c
	u.arrived = true
	u.strength = strength
	u.acted = false
	u.tired = false
	u.left = s.full_move(u)
	s._by_cell[c] = u
	return u


func _bare() -> BattleState:
	var s := BattleState.load_battle(F, 7)
	s.plain_armies()
	s.start()
	for u in s.units:
		if u.on_map():
			s._by_cell.erase(u.cell)
			u.cell = HexMap.NONE
	s.mines.clear()
	s.forts.clear()
	return s


func _fighting() -> void:
	# the example in the design document: 3 x 1 x 0.7 = 2.1
	var s := _bare()
	var a := _put(s, "c527", Vector2i(3, 16))
	var b := _put(s, "j1", Vector2i(4, 16))
	check(absf(s._attack_force(a, b) - 2.1) < 0.001, "例子：满员步兵打里弄里的步兵是2.1")
	check(s.forecast(a, b)["hit"] == [2, 2], "预测约2点")
	# works halve the damage, and a strongpoint keeps its garrison alive
	s.forts[b.cell] = {"hp": 5, "max": 5, "side": "JP", "kind": "fort", "name": "x"}
	check(absf(s._attack_force(a, b) - 1.05) < 0.001, "工事没破，伤害减半")
	b.strength = 1
	check(s.forecast(a, b)["hit"] == [0, 0], "工事没破，守军不会被消灭")
	s.attack(a, b)
	check(b.strength == 1 and a.acted and s.attack(a, b).is_empty(), "每回合只能进攻一次")
	# tank alone or with infantry
	s = _bare()
	var t := _put(s, "t1", Vector2i(3, 16))
	b = _put(s, "j1", Vector2i(4, 16))
	var alone := s._answer_force(t, b)
	_put(s, "c528", Vector2i(2, 16))
	check(absf(alone / s._answer_force(t, b) - 1.5) < 0.001, "战车单独行动，损失多一半")
	# forecast always covers what happens
	for i in 300:
		s = _bare()
		s.rng.seed = i + 1
		a = _put(s, "c527", Vector2i(3, 16), 1 + i % 10)
		b = _put(s, "j1", Vector2i(4, 16), 1 + i / 10 % 10)
		if i % 3 == 0:
			s.forts[b.cell] = {"hp": 6, "max": 6, "side": "JP", "kind": "fort", "name": "x"}
		a.tired = false
		var f := s.forecast(a, b)
		var e := s.attack(a, b)
		check(e["hit"] >= f["hit"][0] and e["hit"] <= f["hit"][1] and e["back"] >= f["back"][0] and e["back"] <= f["back"][1], "实际损失在预测范围内")
		check(e["fort"] >= f["fort"][0] and e["fort"] <= f["fort"][1], "工事损失在预测范围内")
	# heavy guns: observers, number of shots, night
	s = _bare()
	b = _put(s, "j1", Vector2i(10, 16))
	var far: Array = s.gun_forecast(b.cell)["hit"]
	_put(s, "c527", Vector2i(9, 16))
	check(s.observed(b.cell) and s.gun_forecast(b.cell)["hit"][1] > far[1], "有步兵观察打得更准")
	_strongpoint()
	check(not s.fire_guns(b.cell).is_empty() and not s.fire_guns(b.cell).is_empty() and s.fire_guns(b.cell).is_empty(), "重炮每个白天2次")
	check(s.fire_guns(Vector2i(2, 25)).is_empty(), "不能炮击英美防区")
	s.end_turn()
	s.finish_enemy()
	check(s.is_night() and s.gun_targets().is_empty(), "夜间重炮不能开火")
	# lane blocks become ruins
	s = _bare()
	var lane := Vector2i(10, 17)
	s.shelled[lane] = 3
	check(s.is_ruin(lane) and s.terrain(lane)["cover"] == 40 and not s.can_enter(lane, s.unit("t1")), "废墟：减伤40%，战车不能进")
	# taking a Japanese barricade and going back must not leave it in Chinese hands
	s = _bare()
	a = _put(s, "c523", Vector2i(12, 15))
	s.forts[Vector2i(12, 16)] = {"hp": 2, "max": 2, "side": "JP", "kind": "barricade", "name": "x"}
	var was := s.to_dict()
	check(not s.move(a, Vector2i(12, 16)).is_empty() and s.fort_side(a.cell) == "CN", "走进街垒就占为己有")
	s.undo()
	check(s.to_dict() == was and s.fort_side(Vector2i(12, 16)) == "JP", "撤销以后街垒还给日军")
	# barricade
	s = _bare()
	a = _put(s, "c527", Vector2i(3, 16))
	check(not s.build(a).is_empty() and s.enter_cost(a.cell, s.unit("j1")) == 4 and s.enter_cost(a.cell, s.unit("c528")) == 2, "街垒让敌人多花2点")
	# mines: the player's stop and hurt the Japanese, the Japanese ones are found by infantry beside them
	s = _bare()
	a = _put(s, "c527", Vector2i(3, 16))
	check(not s.lay_mine(a, Vector2i(4, 16)).is_empty() and s.mines_left == 5, "埋一处地雷")
	b = _put(s, "j1", Vector2i(6, 16))
	s.phase = BattleState.Phase.ENEMY
	b.left = 9
	var m := s.move(b, Vector2i(4, 16))
	check(m["mine"] and b.strength == 7 and b.left == 0 and b.cell == Vector2i(4, 16), "日军踩雷损失3点并停下")
	s = _bare()
	s.mines[Vector2i(6, 16)] = {"side": "JP", "known": false}
	a = _put(s, "c527", Vector2i(3, 16))
	a.left = 4
	m = s.move(a, Vector2i(5, 16))
	check((m["found"] as Array).size() == 1 and not s.can_undo(), "走到旁边发现地雷，之后不能撤销")
	a.left = 4
	check(not s.reach(a).has(Vector2i(6, 16)), "知道有雷就不会走上去")
	check(not s.sweep(a, Vector2i(6, 16)).is_empty() and s.mines.is_empty(), "排雷")
	# weak units
	s = _bare()
	a = _put(s, "c527", Vector2i(3, 16), 3)
	s._hurt(a, 1)
	check(a.tired and not s.can_attack(a), "兵力降到3点以下不能进攻")
	s.end_turn()
	s.finish_enemy()
	check(not a.tired and a.strength == 3 and s.can_attack(a), "休整一回合后可以进攻，恢复1点")
	# ships
	s = _bare()
	a = _put(s, "c527", Vector2i(14, 18))
	b = _put(s, "c528", Vector2i(8, 1))
	check(s.in_ship_range(a.cell) and not s.in_ship_range(b.cell), "舰炮射程8格")
	for lv: int in 3:
		s.level = lv as BattleState.Level
		s.turn = 1
		check(s.ship_shots() == (3 if lv == 2 else 2), "白天舰炮次数")
		s.turn = 2
		check(s.ship_shots() == 1, "夜间舰炮1次")
	# the computer must not know about the player's mines
	for g in 25:
		var plain := BattleState.load_battle(F, g + 1)
		plain.start()
		TestBot.new(plain, "careful").play()
		var mined := BattleState.load_battle(F, g + 1)
		mined.from_dict(JSON.parse_string(JSON.stringify(plain.to_dict())))
		for y in plain.map.rows:
			for x in plain.map.cols:
				var c := Vector2i(x, y)
				if mined.unit_at(c) == null and not mined.mines.has(c) and mined.map.can_enter(c, HexMap.Mover.INFANTRY):
					mined.mines[c] = {"side": "CN", "known": true}
		var one := _enemy_log(plain)
		var two := _enemy_log(mined)
		for i in mini(one.size(), two.size()):
			if two[i].get("mine", false):
				check((one[i]["path"] as Array).slice(0, two[i]["path"].size()) == two[i]["path"], "电脑不知道地雷：路线应当一样")
				break
			check(one[i] == two[i], "电脑不知道地雷：行动应当一样")
	# results
	s = _bare()
	s.owners["huishan"] = "CN"
	s.owners["hq"] = "CN"
	s._check_end()
	check(s.result == "decisive", "决定性胜利")
	s = _bare()
	s.owners["north"] = "JP"
	s._check_end()
	check(s.result == "defeat", "丢失北站就失败")
	for k: Array in [[[], "defeat"], [["bazi"], "near"], [["bazi", "hujiang", "aiguo", "chizhi"], "partial"], [["bazi", "hujiang", "gongda"], "near"], [["huishan"], "near"], [["huishan", "bazi"], "near"]]:
		s = _bare()
		for id: String in k[0]:
			s.owners[id] = "CN"
		s.turn = 18
		s.end_turn()
		s.finish_enemy()
		check(s.result == k[1], "结算 %s 应为 %s，得到 %s" % [k[0], k[1], s.result])
		check(not ("huishan" in k[0] and s.reason.contains("没有拿下")), "码头在手里，不能说没有拿下：" + s.reason)
	# losses over 60%: "near" if a Japanese strongpoint or the wharf was taken, else a defeat
	for k: Array in [[[], "defeat"], [["bazi"], "defeat"], [["chizhi"], "near"], [["bazi", "gongda"], "near"], [["huishan"], "near"]]:
		s = _bare()
		for id: String in k[0]:
			s.owners[id] = "CN"
		for u in s.units:
			if u.side == "CN":
				u.strength = 0
		s._check_end()
		check(s.phase == BattleState.Phase.OVER and s.result == k[1], "损失过六成 %s 应为 %s，得到 %s" % [k[0], k[1], s.result])
		check(not "{" in s.reason, "说明完整：" + s.reason)
	s = _bare()
	s.owners["huishan"] = "CN"
	for i in 2:
		s.end_turn()
		s.finish_enemy()
	check(s.marks["cut"] and s.can_stop_here(), "守住码头2回合")
	s.stop_here()
	check(s.result == "campaign", "战役胜利")
	# a victory already won is kept when the battle turns afterwards
	for first: String in ["cut", "hq_taken"]:
		for how: String in ["station", "losses", "losses_near"]:
			s = _bare()
			s.marks[first] = true
			if how == "station":
				s.owners["north"] = "JP"
			else:
				if how == "losses_near":
					s.owners["chizhi"] = "CN"
				for u in s.units:
					if u.side == "CN":
						u.strength = 0
			s._check_end()
			check(s.phase == BattleState.Phase.OVER and s.result == "campaign", "先胜利，后来 %s：胜利保留，得到 %s" % [how, s.result])


## The "what if" course and the record for the result page.
func _courses() -> void:
	var h := BattleState.load_battle(F, 1937)
	var e := BattleState.load_battle(F, 1937, "early")
	check(not h.is_hypothesis() and e.is_hypothesis(), "哪条路线是历史假设")
	check(h.turns == 18 and h.day() == 14 and e.turns == 20 and e.day() == 13, "两条路线的开始日期和回合数")
	check(h.day(h.turns) == 22 and e.day(e.turns) == 22, "两条路线都在22日结束")
	for u in h.units:
		var v := e.unit(u.id)
		if u.id in ["c521", "c522"]:
			check(v.turn == 2 and not v.on_map() and e.date_text(2).contains("13日") and e.is_night(2), "两个团13日夜间到 " + u.name)
		elif u.turn > 1:
			check(e.day(v.turn) == h.day(u.turn) and e.is_night(v.turn) == h.is_night(u.turn), "援军日期不变 " + u.name)
		else:
			check(v.turn == 1 and v.cell == u.cell, "开局部队相同 " + u.name)
	var walls := [0, 0]
	for c in h.forts:
		walls[0] += int(h.forts[c]["kind"] == "barricade")
	for c in e.forts:
		walls[1] += int(e.forts[c]["kind"] == "barricade")
		if e.forts[c]["kind"] == "fort":
			check(absf(e.forts[c]["hp"] - h.forts[c]["hp"] * 2.0 / 3.0) < 0.5, "据点工事少三分之一")
	check(walls == [12, 6], "街垒少一半")
	e.start()
	for t in range(1, 5):
		check((e.guns_left > 0) == (t == 3), "重炮14日白天才能开火，第%d回合" % t)
		check(e.log.is_empty() or t > 1, "开局不记录")
		e.end_turn()
		e.finish_enemy()
	check(e.unit("c521").on_map() and e.unit("c522").on_map(), "两个团已经到达")
	# reinforcements and the counterattack keep their dates
	while e.phase == BattleState.Phase.PLAY:
		check(e.counterattack_time() == (e.day() in [18, 19]), "反攻日期 %s" % e.date_text())
		e.end_turn()
		e.finish_enemy()
	check(e.unit("j7").arrived and e.unit("jr1").arrived, "日军援军都到了")
	# the record: captures and losses, taken back by undo, kept by saving
	var s := BattleState.load_battle(F, 7)
	s.start()
	s.mines.clear()
	s.move(s.unit("c527"), Vector2i(6, 11))
	check(s.log.size() == 1 and s.log[0]["id"] == "aiguo" and s.log[0]["side"] == "CN", "记录占领")
	s.undo()
	check(s.log.is_empty(), "撤销以后不记录")
	s.move(s.unit("c527"), Vector2i(6, 11))
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var q := BattleState.load_battle(F, 1, "early")
	check(q.from_dict(d) and q.to_dict() == s.to_dict() and q.turns == 18 and not q.is_hypothesis(), "在另一条路线里读取存档")
	# games saved in step three have neither course nor record
	d.erase("variant")
	d.erase("log")
	check(q.from_dict(d) and q.log.is_empty() and q.unit("c527").cell == Vector2i(6, 11), "第三步的旧存档还能读")
	d["variant"] = "nothing"
	check(not q.from_dict(d), "不认识的路线")
	_old_saves()
	_months()
	_bad_saves()


## Games saved before there was a choice of battles; written by the program of that time.
func _old_saves() -> void:
	for k: Array in [["deploy", 1, ""], ["middle", 7, ""], ["held", 17, ""], ["early", 6, ""], ["over", 18, "partial"], ["step3", 7, ""]]:
		var text := FileAccess.get_file_as_string("res://tests/golden/saves/%s.json" % k[0])
		var d: Dictionary = JSON.parse_string(text)
		var s := BattleState.load_battle(F, 1)
		check(s.from_dict(d) and s.turn == k[1] and s.result == k[2], "旧存档能读：" + k[0])
		var now: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
		for key: String in d:
			if key != "when":
				check(JSON.stringify(now[key]) == JSON.stringify(d[key]), "旧存档读进来再写出去不变：%s %s" % [k[0], key])
		check(s.can_stop_here() == (k[0] == "held"), "旧存档里已经得到的胜利还在：" + k[0])
		check(now["battle"] == F.get_file(), "新存档写明是哪场战役")
		now["battle"] = "luodian_1937"
		check(not s.from_dict(now), "别的战役的存档不能读进来")


## A battle that runs on into the next month.
func _months() -> void:
	var s := BattleState.load_battle(F, 1)
	s._first_day = 30
	s.turns = 8
	check(s.date_text(4) == "8月31日　夜间" and s.date_text(5) == "9月1日　白天" and s.date(5) > s.date(4), "8月31日以后是9月1日，得到 " + s.date_text(5))
	check(s.day_text(5) == "9月1日" and s.day_key(3) == "31" and s.day_key(5) == "9-1", "跨月时日期带月份")


## A damaged or hand-edited file is refused, and the battle on the screen stays as it was.
func _bad_saves() -> void:
	var s := BattleState.load_battle(F, 7)
	s.start()
	s.move(s.unit("c527"), Vector2i(6, 11))
	s.shelled[Vector2i(6, 11)] = 1
	var text := JSON.stringify(s.to_dict())
	var q := BattleState.load_battle(F, 1, "early")
	var before := q.to_dict()
	for k: String in JSON.parse_string(text):
		for v: Variant in [null, "x", 77, [], {}, [1], [[1, 2]], [{"turn": 1}]]:
			var d: Dictionary = JSON.parse_string(text)
			if typeof(d[k]) == typeof(v) and (k in ["reason", "seed", "rng", "result"] or v is Array and (v as Array).is_empty() and k != "numbers"):
				continue        # still a possible position
			d[k] = v
			check(not q.from_dict(d) and q.to_dict() == before, "坏存档要拒绝，不改动现在的战局：%s = %s" % [k, v])
	for change: Callable in [
			func(d: Dictionary) -> void: d["units"].erase("c523"),
			func(d: Dictionary) -> void: d["units"]["c523"][0] = "x",
			func(d: Dictionary) -> void: d["units"]["c523"][0] = 500,
			func(d: Dictionary) -> void: d["units"]["c523"] = d["units"]["c524"],
			func(d: Dictionary) -> void: d["owners"].erase("hq"),
			func(d: Dictionary) -> void: d["phase"] = BattleState.Phase.ENEMY,
			func(d: Dictionary) -> void: d["phase"] = BattleState.Phase.OVER,
			func(d: Dictionary) -> void: d["log"][0]["id"] = "x",
			func(d: Dictionary) -> void: d["forts"][0].pop_back()]:
		var d: Dictionary = JSON.parse_string(text)
		change.call(d)
		check(not q.from_dict(d) and q.to_dict() == before, "手改过的存档要拒绝")
	check(q.from_dict(JSON.parse_string(text)) and JSON.stringify(q.to_dict()) == text, "好存档照常读取")
	# on disk; the player's own files are put back afterwards
	var mine := {}
	var files: Array[String] = [GameSettings.FILE]
	for b: Dictionary in Session.battles():
		for kind: String in ["auto", "manual"]:
			files.append("user://saves/%s%s.json" % [b["saves"], kind])
	for f in files:
		if FileAccess.file_exists(f):
			mine[f] = FileAccess.get_file_as_string(f)
			DirAccess.remove_absolute(f)
	check(SaveFile.newest() == "" and not SaveFile.exists("manual"), "没有存档")
	SaveFile.write("manual", s.to_dict())
	_write("user://saves/auto.json", "[1, 2]")
	check(SaveFile.newest() == "manual", "自动存档坏了，还能继续手动保存的那一局")
	check(SaveFile.battle_of("manual") == F.get_file(), "存档是哪场战役")
	# each battle has its own pair of files
	var kept := FileAccess.get_file_as_string("user://saves/manual.json")
	var names: Array[String] = []
	for b: Dictionary in Session.battles():
		for kind: String in ["auto", "manual"]:
			check(not Session.save_name(kind, b["id"]) in names, "两场战役的存档不同名")
			names.append(Session.save_name(kind, b["id"]))
	check(names[0] == "auto" and names[1] == "manual", "第一版的存档名不变，旧存档才找得到")
	SaveFile.write(names[3], {"x": 1})
	check(FileAccess.get_file_as_string("user://saves/manual.json") == kept and SaveFile.newest() == "manual", "罗店的存档不碰第一版的")
	DirAccess.remove_absolute("user://saves/%s.json" % names[3])
	_write(GameSettings.FILE, "[show]\nseen_opening=true\n")
	check(GameSettings.new().seen == PackedStringArray([F.get_file()]), "旧设置：第一场的开场动画已经看过")
	_write(GameSettings.FILE, "[show]\nspeed=\"x\"\nmusic=9\nsound=false\nshake=5\n")
	var g := GameSettings.new()
	check(g.speed == 0 and g.music == 2 and not g.sound and g.shake, "手改坏的设置用默认值，其余照旧")
	for f: String in ["user://saves/auto.json", "user://saves/manual.json", GameSettings.FILE]:
		if mine.has(f):
			_write(f, mine[f])
		else:
			DirAccess.remove_absolute(f)


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## Concrete: guns need an observer, infantry alone does little, and a garrison left in peace recovers.
func _strongpoint() -> void:
	var s := BattleState.load_battle(F, 3)
	s.start()
	var hq: Vector2i = s.map.place("hq")["cell"]
	check(not s.observed(hq) and s.gun_forecast(hq)["fort"][1] <= 1, "没人观察，重炮几乎打不动司令部")
	var worn := 0
	for i in 40:
		s.forts[hq]["hp"] = 10
		s.guns_left = 1
		worn += s.fire_guns(hq)["fort"]
	check(worn < 14, "没人观察的40次炮击，工事损失 %d" % worn)
	var u := s.unit("j10")
	u.strength = 5
	s.unit("j3").strength = 5
	s.end_turn()
	s.finish_enemy()
	check(u.strength == 6 and s.unit("j3").strength == 5, "只有据点里的守军会恢复")


func _enemy_log(s: BattleState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	s.end_turn()
	var ai := BattleAI.new(s)
	ai.begin()
	while true:
		var e := ai.next()
		if e.is_empty():
			return out
		check(e.size() == 1, "日军先走再打要分成两步，否则还没开打，被打的部队就从画面上消失")
		out.append_array(e)
	return out


## Walks along the cheapest road by looking ahead over the whole map.
func _step_to(m: BattleState, u: BattleUnit, goal: Vector2i) -> void:
	var dist: Dictionary[Vector2i, int] = {goal: 0}
	var open: Array[Vector2i] = [goal]
	while not open.is_empty():
		open.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return dist[p] < dist[q])
		var c: Vector2i = open.pop_front()
		for n in m.map.neighbors(c):
			var d := dist[c] + m.map.move_cost(c, u.mover())
			if m.map.can_enter(n, u.mover()) and (not dist.has(n) or dist[n] > d):
				dist[n] = d
				open.append(n)
	var r := m.reach(u)
	var best := u.cell
	for c in r:
		if dist.get(c, 999) < dist[best]:
			best = c
	if best != u.cell:
		m.move(u, best)
