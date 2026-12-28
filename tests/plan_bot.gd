class_name PlanBot
extends RefCounted
## For the automatic games with PLAN=1: the plan before the battle (battles/plan.json) as a plain player might make it.
## The works go under the units nearest the enemy, then on the empty cells nearest the enemy; the unit farthest from the
## enemy is kept back and brought up as soon as that is allowed. The other bots then play on as usual.


static func _near_enemy(s: BattleState, c: Vector2i) -> int:
	var best := 999
	for u in s.side_units(BattleState.ENEMY):
		best = mini(best, s.map.distance(u.cell, c))
	return best


## Before the start.
## PLAN_PART=works or reserve uses only that part; PLAN_DATA='{"works": 1, ...}' tries other numbers.
static func use(s: BattleState) -> void:
	var part := OS.get_environment("PLAN_PART")
	if OS.get_environment("PLAN_DATA") != "":
		s.plan = JSON.parse_string(OS.get_environment("PLAN_DATA"))
	var cells: Array[Vector2i] = []
	if part != "reserve":
		cells = s.work_cells()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var ka := _near_enemy(s, a) * 2 - (1 if s.unit_at(a) != null else 0)
		var kb := _near_enemy(s, b) * 2 - (1 if s.unit_at(b) != null else 0)
		return ka < kb if ka != kb else a < b)
	for c in cells:
		if s.works_left() <= 0:
			break
		s.place_work(c)
	var list := s.units.filter(func(u: BattleUnit) -> bool: return s.reserve_pick_why(u) == "" and part != "works")
	list.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool:
		var da := _near_enemy(s, a.cell)
		var db := _near_enemy(s, b.cell)
		return da > db if da != db else a.id < b.id)
	for u: BattleUnit in list:
		if s.reserve.size() >= s.reserve_most():
			break
		s.toggle_reserve(u)


## At the start of each of the player's turns.
static func turn(s: BattleState) -> void:
	if s.reserve_why() == "":
		s.commit_reserve()
