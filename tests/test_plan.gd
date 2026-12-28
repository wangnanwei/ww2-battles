extends SceneTree
## The plan before the battle (battles/plan.json): works put down before the start, the reserve kept back and brought
## up, saving and loading. godot --headless -s tests/test_plan.gd

const B := "res://battles/"
const ALL := ["shanghai_1937", "luodian_1937", "dachang_1937", "hangzhouwan_1937"]
var _bad := 0
var _n := 0


func check(ok: bool, what: String) -> void:
	_n += 1
	if not ok:
		_bad += 1
		if _bad < 40:
			print("没通过：", what)


func _init() -> void:
	for b: String in ALL:
		_works(b)
		_reserve(b)
		_due(b)
		_reset(b)
		_saves(b)
	_fixed()
	_barricade_slows()
	_nothing_changed()
	print("战前布阵测试：%d 项，%d 项没通过" % [_n, _bad])
	quit(1 if _bad else 0)


func _load(battle: String, seed_ := 7) -> BattleState:
	return BattleState.load_battle(B + battle, seed_)


## A unit that may be kept back, the first one of the player's that may be placed.
func _pick(s: BattleState, but: Array = []) -> BattleUnit:
	for u in s.units:
		if s.reserve_pick_why(u) == "" and not u.id in but:
			return u
	return null


func _works(b: String) -> void:
	var s := _load(b)
	var n := s.works_budget()
	check(n > 0, b + "：有战前工事的名额")
	check(s.works_left() == n, b + "：开始时名额都没用")
	var cells := s.work_cells()
	check(cells.size() >= n, b + "：有足够的格子能修（%d）" % cells.size())
	var zone := s.plan_zone()
	var probe := BattleUnit.new()
	for c in cells:
		check(zone.has(c), b + "：只在布阵区里 %s" % c)
		check(not s.near_enemy(c, BattleState.PLAYER), b + "：不贴着日军 %s" % c)
		check(not s.forts.has(c), b + "：那里还没有工事 %s" % c)
		check(s.can_enter(c, probe), b + "：步兵能进 %s" % c)
		if s is FieldState:
			check((s as FieldState).can_dig(c), b + "：乡下只在能挖战壕的地方 %s" % c)
	var put: Array[Vector2i] = []
	for i in n:
		var c: Vector2i = s.work_cells()[i * 3 % s.work_cells().size()]
		check(s.place_work(c), b + "：修第%d处" % (i + 1))
		put.append(c)
		var f: Dictionary = s.forts.get(c, {})
		check(f.get("kind", "") == "barricade" and f.get("side", "") == BattleState.PLAYER, b + "：成了中国军队的工事")
		check(f.get("name", "") == ("战壕" if s is FieldState else "街垒"), b + "：工事的名字 " + str(f.get("name", "")))
		check(int(f.get("hp", 0)) == (FieldState.TRENCH if s is FieldState else BattleState.BARRICADE), b + "：工事的强度和打仗时修的一样")
	check(s.works_left() == 0, b + "：名额用完")
	check(s.work_cells().is_empty(), b + "：用完以后没有能修的格子")
	check(not s.place_work(cells[-1]), b + "：用完以后不能再修")
	check(not s.place_work(put[0]), b + "：同一格不能修两次")
	check(s.remove_work(put[0]), b + "：能拆掉")
	check(not s.forts.has(put[0]) and s.works_left() == 1, b + "：拆掉以后格子空了，名额回来")
	check(not s.remove_work(put[0]), b + "：拆过的不能再拆")
	var old: Array = s.forts.keys().filter(func(c: Vector2i) -> bool: return not c in s.planned)
	if not old.is_empty():
		check(not s.remove_work(old[0]), b + "：原有的工事不能拆")
	check(s.place_work(put[0]), b + "：拆了能再修")
	s.start()
	for c in put:
		check(not s.fort_for(c, BattleState.PLAYER).is_empty() or s.unit_at(c) != null and s.unit_at(c).side != BattleState.PLAYER, b + "：开战以后工事还在 %s" % c)
	check(not s.remove_work(put[0]), b + "：开战以后不能拆")
	check(s.work_cells().is_empty() and not s.place_work(cells[0]), b + "：开战以后不能再按战前的名额修")


func _reserve(b: String) -> void:
	var s := _load(b)
	var most := s.reserve_most()
	check(most >= 1, b + "：有预备队名额")
	var picked: Array[BattleUnit] = []
	for i in most:
		var u := _pick(s, picked.map(func(x: BattleUnit) -> String: return x.id))
		check(u != null, b + "：有部队能留作预备队")
		if u == null:
			return
		check(s.toggle_reserve(u), b + "：留作预备队")
		picked.append(u)
	var more := _pick(s, picked.map(func(x: BattleUnit) -> String: return x.id))
	if more:
		check(s.reserve_pick_why(more) == "full" and not s.toggle_reserve(more), b + "：满了以后不能再留")
	check(s.toggle_reserve(picked[0]) and not s.is_reserve(picked[0]), b + "：能取消")
	check(s.toggle_reserve(picked[0]), b + "：取消了能再留")
	# moving a reserve before the start moves where it will wait
	var u := picked[0]
	var cells := s.deploy_cells(u).keys().filter(func(c: Vector2i) -> bool: return s.unit_at(c) == null)
	if not cells.is_empty():
		check(s.deploy(u, cells[-1]), b + "：预备队开战前也能换位置")
	var spot := {}
	for x in picked:
		spot[x.id] = x.cell
	check(s.reserve_why() == "none", b + "：开战前还不能投入")
	s.start()
	for x in picked:
		check(not x.on_map() and not x.arrived and s.unit_at(spot[x.id]) != x, b + "：开战时%s不在地图上" % x.name)
		check(s.reserve[x.id] == spot[x.id], b + "：记住了%s的集结地" % x.name)
		check(s.in_reserve(x), b + "：%s在后方待命" % x.name)
		check(not x in s.side_units(BattleState.PLAYER), b + "：待命的不算在场上的部队")
	check(s.held_reserve().size() == most, b + "：待命的数目")
	check(s.reserve_why() == ("early" if s.reserve_from() > 1 else ""), b + "：第1回合还不能投入")
	check(s.commit_reserve().is_empty() == (s.reserve_from() > 1), b + "：太早投入被拒绝")
	_next_turn(s)
	while s.turn < s.reserve_from() and s.phase == BattleState.Phase.PLAY:
		_next_turn(s)
	if s.phase != BattleState.Phase.PLAY:
		check(false, b + "：打到能投入的回合")
		return
	check(s.reserve_why() == "", b + "：第%d回合能投入" % s.turn)
	var e := s.commit_reserve()
	check(e.get("k", "") == "reserve" and (e["ids"] as Array).size() == most, b + "：投入了全部预备队")
	for x in picked:
		check(x.on_map() and x.arrived and s.unit_at(x.cell) == x, b + "：%s上了地图" % x.name)
		check(not s.near_enemy(x.cell, BattleState.PLAYER), b + "：%s不会直接出现在日军旁边" % x.name)
		check(x.left == s.full_move(x) + int(s.plan["dash"]), b + "：%s这一回合多走%d（%d）" % [x.name, int(s.plan["dash"]), x.left])
		check(not x.acted and not x.moved, b + "：%s这一回合还能行动" % x.name)
		check(s.map.distance(x.cell, spot[x.id]) <= 3 or s.unit_at(spot[x.id]) != null, b + "：%s在集结地附近出现" % x.name)
		check(not s.reach(x).is_empty() or x.left == 0, b + "：%s能走" % x.name)
	check(s.reserve_why() == "used" and s.commit_reserve().is_empty(), b + "：只能投入一次")
	check(not s.can_undo(), b + "：投入以后不能撤销前面的移动")
	_next_turn(s)
	for x in picked:
		check(not x.on_map() or x.left <= s.full_move(x), b + "：下一回合移动力恢复正常")


## Nobody brings the reserve up: it comes by itself at the start of the turn given.
func _due(b: String) -> void:
	var s := _load(b)
	var u := _pick(s)
	s.toggle_reserve(u)
	s.start()
	var by := s.reserve_by()
	while s.turn < by - 1 and s.phase == BattleState.Phase.PLAY:
		_next_turn(s)
		check(s.in_reserve(u), b + "：第%d回合还在待命" % s.turn)
	s.end_turn()
	var come := s.finish_enemy()
	if s.phase == BattleState.Phase.OVER:
		return
	check(s.turn == by, b + "：到了第%d回合" % by)
	check(u in come and u.on_map() and not s.in_reserve(u), b + "：最后期限到了自动投入")
	check(u.left == s.full_move(u) + int(s.plan["dash"]), b + "：自动投入也多走")
	check(s.reserve_why() == "used", b + "：自动投入以后不能再投入")


func _reset(b: String) -> void:
	var s := _load(b)
	var before := JSON.stringify(s.to_dict())
	var u := _pick(s)
	s.toggle_reserve(u)
	for c in s.work_cells().slice(0, s.works_budget()):
		s.place_work(c)
	var cells := s.deploy_cells(u).keys().filter(func(c: Vector2i) -> bool: return s.unit_at(c) == null)
	if not cells.is_empty():
		s.deploy(u, cells[0])
	check(JSON.stringify(s.to_dict()) != before, b + "：改过布阵")
	s.reset_plan()
	check(JSON.stringify(s.to_dict()) == before, b + "：回到历史上的位置，和没改过一样")


func _round(s: BattleState) -> BattleState:
	var d: Variant = JSON.parse_string(JSON.stringify(s.to_dict()))
	var t := _load(s.battle, 99)
	check(t.from_dict(d), s.battle + "：存档能读")
	check(JSON.stringify(t.to_dict()) == JSON.stringify(s.to_dict()), s.battle + "：读回来一样（%s）" % BattleState.Phase.keys()[s.phase])
	return t


func _saves(b: String) -> void:
	var s := _load(b)
	var u := _pick(s)
	s.toggle_reserve(u)
	var works := s.work_cells().slice(0, s.works_budget())
	for c in works:
		s.place_work(c)
	var t := _round(s)
	check(t.planned == s.planned and t.reserve.has(u.id), b + "：战前部署时存的布阵读回来")
	t.remove_work(works[0])
	check(not t.forts.has(works[0]), b + "：读档以后还能拆")
	t.place_work(works[0])
	t.start()
	var held := _round(t)
	check(held.in_reserve(held.unit(u.id)) and held.reserve[u.id] == t.reserve[u.id], b + "：待命的预备队读回来还在待命")
	while held.turn < held.reserve_from() and held.phase == BattleState.Phase.PLAY:
		_next_turn(held)
	held.commit_reserve()
	var after := _round(held)
	check(after.reserve_why() == "used" and after.unit(u.id).on_map(), b + "：投入以后读回来不能再投入")
	# a game saved before there was a plan
	var d: Dictionary = JSON.parse_string(JSON.stringify(_load(b).to_dict()))
	d.erase("plan")
	var old := _load(b, 5)
	check(old.from_dict(d), b + "：没有布阵的旧存档能读")
	check(old.planned.is_empty() and old.reserve.is_empty() and old.reserve_turn == 0 and old.works_left() == old.works_budget(), b + "：旧存档没有布阵")
	var played := _load(b)
	played.start()
	_next_turn(played)
	var d2: Dictionary = JSON.parse_string(JSON.stringify(played.to_dict()))
	d2.erase("plan")
	var old2 := _load(b, 5)
	check(old2.from_dict(d2) and old2.reserve_why() == "none", b + "：打到一半的旧存档能读，没有预备队")
	# damaged ones are refused
	for bad: Variant in [{"works": [[1]], "reserve": {}, "turn": 0}, {"works": [], "reserve": {"nobody": [1, 1]}, "turn": 0}, {"works": [], "reserve": {}}, "x"]:
		var d3: Dictionary = JSON.parse_string(JSON.stringify(_load(b).to_dict()))
		d3["plan"] = bad
		check(not _load(b, 5).from_dict(d3), b + "：坏的布阵不读 " + str(bad))


## Units of a fixed historical post, columns and units still to come cannot be kept back.
func _fixed() -> void:
	var s := _load("dachang_1937")
	for id: String in ["c134", "c87", "c88", "ctax", "c26"]:
		check(s.reserve_pick_why(s.unit(id)) != "", "大场：%s不能留作预备队" % id)
	check(s.reserve_pick_why(s.unit("c133")) == "", "大场：第133师能留作预备队")
	var r := _load("hangzhouwan_1937")
	for u in r.units:
		if u.kind == "column":
			check(r.reserve_pick_why(u) != "", "杭州湾：撤退纵队不能留作预备队")
	for u in r.units:
		if u.side == BattleState.ENEMY:
			check(r.reserve_pick_why(u) != "", "日军部队不能留作预备队")
			break


## A barricade put down before the start holds the enemy up like one built in the battle.
func _barricade_slows() -> void:
	var s := _load("shanghai_1937")
	var c: Vector2i = s.work_cells()[0]
	var jp: BattleUnit = null
	for u in s.units:
		if u.side == BattleState.ENEMY and u.kind == "infantry":
			jp = u
			break
	var before := s.enter_cost(c, jp)
	s.place_work(c)
	check(s.enter_cost(c, jp) == before + BattleState.BARRICADE, "市区：战前街垒让日军多花%d点移动" % BattleState.BARRICADE)


## Nothing planned: the start leaves everything as before, and no reserve can be brought up.
func _nothing_changed() -> void:
	for b: String in ALL:
		var a := _load(b, 11)
		var c := _load(b, 11)
		c.reset_plan()
		a.start()
		c.start()
		check(JSON.stringify(a.to_dict()) == JSON.stringify(c.to_dict()), b + "：不改布阵，开战一样")
		check(a.reserve_why() == "none" and a.commit_reserve().is_empty(), b + "：没有预备队时按了也没用")


## Both sides do nothing: only the turn goes on.
func _next_turn(s: BattleState) -> void:
	s.end_turn()
	s.finish_enemy()
