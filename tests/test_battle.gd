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
			check(s.map.can_enter(u.cell, u.mover()), when + "：站在不能进入的地方 " + u.name)
			check(s.unit_at(u.cell) == u, when + "：位置记录不一致 " + u.name)
			check(s.map.terrain_key(u.cell) != "X", when + "：进了英美防区 " + u.name)


func _init() -> void:
	var s := BattleState.load_battle(F)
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
	check(s.unit("c528").left == 3, "白天步兵3点")
	var u := s.unit("c527")
	var r := s.reach(u)
	for c in r:
		var p := s.path(u, r, c)
		var cost := 0
		for i in range(1, p.size()):
			check(s.map.distance(p[i - 1], p[i]) == 1, "路线相连")
			cost += s.map.move_cost(p[i], u.mover())
			check(i == p.size() - 1 or not s.near_enemy(p[i], "CN"), "经过敌军旁边必须停下")
		check(cost == r[c]["cost"] and cost <= 3, "移动点数")
	var before := s.to_dict()
	for c in r:
		if s.can_stop(r, c):
			check(s.move(u, c).size() > 1, "能走就能到")
			check(not r[c]["stop"] or u.left == 0, "停在敌军旁边后不能再走")
			s.undo()
			check(s.to_dict() == before, "撤销后完全恢复")
	check(s.move(u, Vector2i(20, 20)).is_empty(), "走不到的地方拒绝")
	# saving through JSON
	s.move(u, r.keys().filter(func(c: Vector2i) -> bool: return s.can_stop(r, c))[0])
	var saved: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var s2 := BattleState.load_battle(F)
	check(s2.from_dict(saved) and s2.to_dict() == s.to_dict(), "保存再读取一致")
	check(not s2.from_dict({"version": 9}), "不认识的存档要拒绝")
	# arrivals, with nobody moving
	var q := BattleState.load_battle(F)
	q.start()
	var log := {}
	while q.phase == BattleState.Phase.PLAY:
		for x in q.end_turn():
			log[x.id] = q.date_text()
			check(x.side != "CN" or x.left == q.full_move(x), "到达当回合可以行动 " + x.name)
		sane(q, q.date_text())
	check(q.turn == 18 and q.date_text() == "8月22日　夜间", "18回合到22日夜间")
	print("到达：", log)
	check(log["t1"].begins_with("8月15日　白天") and log["c216"].begins_with("8月17日　夜间") and log["t2"].begins_with("8月20日　白天") and log["j7"].begins_with("8月18日　白天") and log["jr1"].begins_with("8月21日"), "到达日期")
	# taking the wharf keeps the last reinforcement away
	var w := BattleState.load_battle(F)
	w.start()
	w.owners["huishan"] = "CN"
	for i in 17:
		w.end_turn()
	check(not w.unit("jr1").on_map() and w.unit("j7").on_map(), "占了码头，21日的增援不来")
	# every player unit can walk to every objective it may enter, enemies aside
	for pu: String in ["c523", "c522", "c216", "t1"]:
		for id in s.objectives:
			var m := BattleState.load_battle(F)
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
	# random play
	var rng := RandomNumberGenerator.new()
	rng.seed = 1937
	for g in 200:
		var z := BattleState.load_battle(F)
		for x in z.side_units("CN"):
			var cells := z.deploy_cells(x).keys()
			z.deploy(x, cells[rng.randi() % cells.size()])
		sane(z, "随机部署")
		z.start()
		while z.phase == BattleState.Phase.PLAY:
			for x in z.side_units("CN"):
				var rr := z.reach(x)
				var ok := rr.keys().filter(func(c: Vector2i) -> bool: return z.can_stop(rr, c))
				if not ok.is_empty() and rng.randf() < 0.9:
					z.move(x, ok[rng.randi() % ok.size()])
					if rng.randf() < 0.1:
						z.undo()
			z.end_turn()
			sane(z, "随机对局 %d" % g)
	print("部队测试：%d 项，%d 项没通过" % [_n, _bad])
	quit(1 if _bad else 0)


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
