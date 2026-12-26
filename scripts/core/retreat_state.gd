class_name RetreatState
extends CreekState
## The rules of the last battle: long columns that have to get away over few roads and bridges, and a few brigades that
## hold the pursuers up. Only the columns count in the end.

const FERRY := "F"
const EASY := ["R", "D", "Q", "P", "T"]        ## ground on which carts and guns get along

var passed: Array[Array] = []                  ## [bridge, unit id] for every column that has used a bridge in this turn
var slowed: Dictionary[String, bool] = {}      ## enemy units that were held up by a fighting withdrawal
var falling: Dictionary[String, bool] = {}     ## units that are falling back; they suffer half until their next turn
var fell_on: Dictionary[String, int] = {}      ## unit id -> date of its last fighting withdrawal
var work: Dictionary[Vector2i, int] = {}       ## turns that the enemy has worked on a crossing
var _worked_at: Dictionary[Vector2i, bool] = {}       ## crossings that were worked on in this turn
var _dist: Dictionary[Vector2i, Dictionary] = {}      ## goal -> cost from every cell, for columns
var _dist_for := -1


func use_variant(id: String) -> bool:
	passed.clear()
	slowed.clear()
	falling.clear()
	fell_on.clear()
	work.clear()
	if not super(id):
		return false
	bound = main_units().size()
	return true


# ---- the columns

func is_main(u: BattleUnit) -> bool:
	return u.kind == "column"


## Every column of the battle, wherever it is.
func main_units() -> Array[BattleUnit]:
	return units.filter(func(u: BattleUnit) -> bool: return is_main(u))


## The order reaches the right wing first. Before that a column stays in its trenches.
func go_turn(u: BattleUnit) -> int:
	return int(variant["go"][u.zone])


## Once the retreat has begun a column does not wait for its own order when the enemy is upon it.
func ordered(u: BattleUnit) -> bool:
	return turn >= go_turn(u) or withdrawing() and u.on_map() and units.any(func(o: BattleUnit) -> bool: return o.on_map() and o.side != u.side and map.distance(o.cell, u.cell) <= 2)


func withdrawing() -> bool:
	return turn >= mini(int(variant["go"]["S"]), int(variant["go"]["N"]))


func full_move(u: BattleUnit) -> int:
	if is_main(u):
		if not ordered(u):
			return 0
		var free := int(_f["march_free"])
		var alone := not units.any(func(o: BattleUnit) -> bool: return o.on_map() and o.side != u.side and map.distance(o.cell, u.cell) <= free)
		return int(_f["column"]["move"]) + (int(_f["column"]["march"]) if alone else 0) - (int(_f["column"]["night"]) if is_night() else 0)
	var n := super(u)
	return maxi(1, n / 2) if slowed.has(u.id) else n


## How many columns have gone over this bridge in this turn.
func bridge_use(c: Vector2i) -> int:
	return passed.filter(func(p: Array) -> bool: return p[0] == c).size()


func bridge_full(c: Vector2i) -> bool:
	return is_bridge(c) and bridge_use(c) >= int(_f["column"]["bridge"])


## A column has carts and guns: off the roads it is slow, and it cannot get past others on the same road.
func enter_cost(c: Vector2i, u: BattleUnit) -> int:
	var cost := super(c, u)
	if cost == 0 or not is_main(u):
		return cost
	if unit_at(c) != null or bridge_full(c):
		return 0
	return cost if map.terrain_key(c) in EASY else cost + 1


func move(u: BattleUnit, to: Vector2i) -> Dictionary:
	var n := passed.size()
	var e := super(u, to)
	if not e.is_empty() and is_main(u):
		for c: Vector2i in (e["path"] as Array).slice(1):
			if is_bridge(c):
				passed.append([c, u.id])
	if not e.is_empty() and u.side == PLAYER and not _undo.is_empty():
		_undo[-1]["passed"] = n
	return e


func undo() -> BattleUnit:
	if can_undo():
		passed.resize(int(_undo[-1].get("passed", passed.size())))
	return super()


## Columns march; they neither attack nor dig nor blow anything up.
func can_attack(u: BattleUnit) -> bool:
	return super(u) and not is_main(u)


func can_work(u: BattleUnit) -> bool:
	return super(u) and not is_main(u)


func waiting() -> Array[BattleUnit]:
	return super().filter(func(u: BattleUnit) -> bool: return not is_main(u) or ordered(u) and not may_leave(u))


func deploy_cells(u: BattleUnit) -> Dictionary[Vector2i, bool]:
	var none: Dictionary[Vector2i, bool] = {}
	return none if is_main(u) else super(u)


# ---- crossings

func is_bridge(c: Vector2i) -> bool:
	return map.has_cell(c) and map.terrain_key(c) in ["Q", "P", FERRY]


func is_ferry(c: Vector2i) -> bool:
	return map.has_cell(c) and _ground[c.y][c.x] == FERRY


func _blown(c: Vector2i) -> bool:
	return map.has_cell(c) and _ground[c.y][c.x] in ["Q", FERRY] and map.terrain_key(c) == "W"


## Turns the enemy's engineers need: a pontoon bridge over the Huangpu takes longer than mending a small bridge.
func mend_turns(c: Vector2i) -> int:
	return int(_f["mend"]["ferry" if is_ferry(c) else "bridge"])


func repair_cell(u: BattleUnit) -> Vector2i:
	if u.side == ENEMY and can_work(u):
		for c in map.neighbors(u.cell):
			if _blown(c) and not near_enemy(c, ENEMY) and not _worked_at.has(c):
				return c
	return HexMap.NONE


## Event: {k = "repair", id, at, done}
func repair(u: BattleUnit) -> Dictionary:
	var c := repair_cell(u)
	if c == HexMap.NONE:
		return {}
	_worked(u)
	_worked_at[c] = true
	work[c] = work.get(c, 0) + 1
	var done: bool = work[c] >= mend_turns(c)
	if done:
		work.erase(c)
		_set_key(c, "P")
	return {"k": "repair", "id": u.id, "at": c, "done": done}


func blow(u: BattleUnit, c: Vector2i) -> Dictionary:
	var e := super(u, c)
	if not e.is_empty():
		work.erase(c)
	return e


# ---- a fighting withdrawal

## Cells to which a brigade in contact may fall back: one step, once a day.
func fall_cells(u: BattleUnit) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if phase != Phase.PLAY or u.side != PLAYER or is_main(u) or not u.on_map() or u.acted or u.moved or pinned(u) or not near_enemy(u.cell, PLAYER) or fell_on.get(u.id, 0) == date():
		return out
	for c in map.neighbors(u.cell):
		if can_enter(c, u) and unit_at(c) == null:
			out.append(c)
	return out


## Event: {k = "fall", id, from, at, held}: whoever stood against it is held up for a turn.
func fall_back(u: BattleUnit, c: Vector2i) -> Dictionary:
	if not c in fall_cells(u):
		return {}
	var from := u.cell
	var foes: Array[String] = []
	for n in map.neighbors(from):
		var o := unit_at(n)
		if o and o.side != u.side:
			slowed[o.id] = true
			foes.append(o.id)
	_by_cell.erase(from)
	u.cell = c
	_by_cell[c] = u
	u.moved = true
	falling[u.id] = true
	fell_on[u.id] = date()
	_worked(u)
	_take(u)
	return {"k": "fall", "id": u.id, "from": from, "at": c, "held": foes}


func _force(base: float, strength: int, target: BattleUnit, cover_share_ := 1.0) -> float:
	return super(base, strength, target, cover_share_) * (0.5 if falling.has(target.id) else 1.0)


# ---- aeroplanes against the roads

## The guns of the army that has landed come up later than its infantry.
func battery_shots() -> int:
	return super() if date() >= int(_f["battery"]["from"]) else 0


## In the open, on a road or a bridge, a column is an easy target.
func _bomb(kind: String, c: Vector2i, g: Dictionary, share: float) -> Dictionary:
	var o := unit_at(c)
	return super(kind, c, g, share * (float(_f["column"]["bombed"]) if o and is_main(o) and map.terrain_key(c) in ["R", "D", "Q", "P"] else 1.0))


# ---- arrivals and the way to the rear

func _entry(u: BattleUnit) -> Vector2i:
	u.fresh = u.side == ENEMY and map.terrain_key(u.home) == "B"
	return _free_cell(u)


func rear(side: String) -> Dictionary[Vector2i, bool]:
	var foes: Dictionary[Vector2i, bool] = {}
	for u in units:
		if u.on_map() and u.side != side:
			foes[u.cell] = true
			for n in map.neighbors(u.cell):
				var o: BattleUnit = _by_cell.get(n)
				if o == null or o.side != side:
					foes[n] = true
	var out: Dictionary[Vector2i, bool] = {}
	var open: Array[Vector2i] = []
	for y in map.rows:
		for x in map.cols:
			var c := Vector2i(x, y)
			var door: bool = (map.terrain_key(c) == "B" or x == map.cols - 1 and y < 20) if side == ENEMY else not exit_at(c).is_empty()
			if door and not foes.has(c) and map.can_enter(c, HexMap.Mover.INFANTRY):
				out[c] = true
				open.append(c)
	while not open.is_empty():
		for n in map.neighbors(open.pop_back()):
			if not out.has(n) and not foes.has(n) and map.can_enter(n, HexMap.Mover.INFANTRY):
				out[n] = true
				open.append(n)
	return out


func is_camp(_c: Vector2i) -> bool:
	return false


# ---- getting away

func may_leave(u: BattleUnit) -> bool:
	return u.side == PLAYER and u.on_map() and not exit_at(u.cell).is_empty() and (ordered(u) if is_main(u) else withdrawing())


## Columns go before the brigades that cover them. A brigade that is still fit stays until it is moved there.
func _leave() -> void:
	for e: Dictionary in _f["exits"]:
		var list := side_units(PLAYER).filter(func(u: BattleUnit) -> bool: return may_leave(u) and exit_at(u.cell) == e)
		list.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return is_main(a) and not is_main(b))
		var gone: PackedStringArray = []
		for i in mini(int(e["limit"]), list.size()):
			var u: BattleUnit = list[i]
			_by_cell.erase(u.cell)
			u.cell = HexMap.NONE
			saved[u.id] = true
			gone.append(u.name)
		if not gone.is_empty():
			notices.append("从%s撤走：%s" % [e["name"], "、".join(gone)])


func saved_main() -> int:
	return main_units().filter(func(u: BattleUnit) -> bool: return saved.has(u.id)).size()


func dead_main() -> int:
	return main_units().filter(func(u: BattleUnit) -> bool: return u.dead()).size()


func main_left() -> int:
	return bound - saved_main() - dead_main()


func kept() -> int:
	return saved_main()


func keep_goal() -> int:
	return ceili(bound * float(_f["goal"]))


func saved_share() -> float:
	return float(saved_main()) / maxi(1, bound)


func cover_units() -> Array[BattleUnit]:
	return units.filter(func(u: BattleUnit) -> bool: return u.side == PLAYER and not is_main(u))


## Covering brigades that got away or can still get away.
func cover_safe() -> int:
	var ok := rear(PLAYER)
	return cover_units().filter(func(u: BattleUnit) -> bool: return saved.has(u.id) or u.on_map() and ok.has(u.cell)).size()


## Costs for a column from every cell to a way out, over whole bridges, without regard to units.
func way_out(goal: Vector2i) -> Dictionary:
	if _dist_for != version:
		_dist_for = version
		_dist.clear()
	if _dist.has(goal):
		return _dist[goal]
	var best := {goal: 0}
	var rings: Array = [[goal]]
	var i := 0
	while i < rings.size():
		for c: Vector2i in rings[i]:
			if best[c] != i:
				continue
			var step := map.move_cost(c, HexMap.Mover.INFANTRY) + (0 if map.terrain_key(c) in EASY else 1)
			for n in map.neighbors(c):
				if map.move_cost(n, HexMap.Mover.INFANTRY) == 0 or best.get(n, 1 << 20) <= i + step:
					continue
				best[n] = i + step
				while rings.size() <= i + step:
					rings.append([])
				rings[i + step].append(n)
		i += 1
	_dist[goal] = best
	return best


## One step of the ordinary withdrawal: the next column that has its order and has not marched yet goes as far as it can
## towards the way out that suits it best. Empty when there is nobody left. The screen calls it again and again.
func march_next() -> Dictionary:
	if phase != Phase.PLAY:
		return {}
	var plan: Array[Dictionary] = []
	for u in side_units(PLAYER):
		if is_main(u) and ordered(u) and not u.moved and u.left > 0 and not may_leave(u):
			plan.append(_way_for(u))
	plan.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["far"] < b["far"])
	for p in plan:
		var u: BattleUnit = p["unit"]
		var way: Dictionary = p["way"]
		var r := reach(u)
		var best := u.cell
		var top: float = way.get(u.cell, 999) + _danger(u.cell)
		for c in r:
			if can_stop(r, c):
				var x: float = way.get(c, 999) + _danger(c)
				if x < top - 0.01:
					top = x
					best = c
		if best != u.cell:
			var e := move(u, best)
			if not e.is_empty():
				return e
	return {}


func _danger(c: Vector2i) -> float:
	var x := 0.0
	for o in side_units(ENEMY):
		var d := map.distance(o.cell, c)
		x += 9.0 if d <= 1 else 3.0 if d == 2 else 0.0
	return x


func _way_for(u: BattleUnit) -> Dictionary:
	var out := {"unit": u, "far": 9999.0, "way": {}}
	for e: Dictionary in _f["exits"]:
		var first := way_out(_cell(e["cells"][0]))
		var here: int = first.get(u.cell, 9999)
		var busy := side_units(PLAYER).filter(func(o: BattleUnit) -> bool: return is_main(o) and first.get(o.cell, 9999) < here).size()
		for a: Array in e["cells"]:
			var way := way_out(_cell(a))
			var far: float = way.get(u.cell, 9999) + (busy * 3.0 if int(e["limit"]) == 1 else 0.0)
			if far < out["far"]:
				out["far"] = far
				out["way"] = way
	return out


# ---- turns

func end_turn() -> void:
	if phase == Phase.PLAY:
		passed.clear()
		_worked_at.clear()
	super()


func finish_enemy() -> Array[BattleUnit]:
	if phase == Phase.ENEMY:
		slowed.clear()
		falling.clear()
	var come := super()
	if phase == Phase.PLAY:
		if withdrawing() and main_left() == 0:          # nobody is left to be covered
			_finish()
			return come
		for w: String in ["S", "N"]:
			if int(variant["go"][w]) == turn:
				notices.append(variant["order_text"][w])
	return come


func _true(c: Dictionary) -> bool:
	return (not c.has("cover") or cover_safe() >= cover_units().size() * float(c["cover"])) and super(c)


func progress() -> PackedStringArray:
	var out: PackedStringArray = []
	out.append("大部队　撤走 %d / %d%s" % [saved_main(), bound, "　被消灭 %d" % dead_main() if dead_main() > 0 else ""])
	if not withdrawing():
		out.append("还没有接到撤退命令。先挡住日军")
		return out
	var need := ceili(bound * float(_f["goal"]))
	if saved_main() < need:
		out.append("再撤走 %d 个，就是战役胜利" % (need - saved_main()))
	if turn < int(variant["go"]["N"]):
		out.append("右翼已奉命撤退，左翼还没有接到命令")
	var ok := rear(PLAYER)
	var n := main_units().filter(func(u: BattleUnit) -> bool: return u.on_map() and not ok.has(u.cell)).size()
	if n > 0:
		out.append("大部队里有 %d 个后路被切断" % n)
	return out


func _end(r: String, why: String) -> void:
	super(r, why.replace("{main}", str(saved_main())).replace("{all}", str(bound)).replace("{cover}", str(cover_safe())).replace("{covers}", str(cover_units().size())))


# ---- saving

func to_dict() -> Dictionary:
	var d := super()
	var w := []
	for c in work:
		w.append([c.x, c.y, work[c]])
	d["retreat"] = {"passed": passed.map(func(p: Array) -> Array: return [p[0].x, p[0].y, p[1]]), "slowed": slowed.keys(), "falling": falling.keys(), "fell": fell_on.duplicate(), "work": w}
	return d


func _fits(d: Dictionary) -> bool:
	var k: Variant = d.get("retreat")
	if not k is Dictionary or not k.get("fell") is Dictionary:
		return false
	for n: String in ["passed", "slowed", "falling", "work"]:
		if not k.get(n) is Array:
			return false
	return (k["passed"] as Array).all(func(p: Variant) -> bool: return _row(p, "nns")) and (k["work"] as Array).all(func(p: Variant) -> bool: return _row(p, "nnn")) and super(d)


func from_dict(d: Dictionary) -> bool:
	if not super(d):
		return false
	var k: Dictionary = d["retreat"]
	for p: Array in k["passed"]:
		passed.append([_cell(p), p[2]])
	for id: String in k["slowed"]:
		slowed[id] = true
	for id: String in k["falling"]:
		falling[id] = true
	for id: String in k["fell"]:
		fell_on[id] = int(k["fell"][id])
	for p: Array in k["work"]:
		work[_cell(p)] = int(p[2])
	return true
