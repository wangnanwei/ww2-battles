class_name FieldAI
extends BattleAI
## The Japanese side when it attacks: ashore, down the road, bombs first and then two or three battalions together.
## At night it digs in and pulls the weak back. It sees the units and works on the map, as the player does, and never
## reads the player's mines.

const SPENT := 4               ## at or below this strength a battalion leaves the front when it can
const GROUP := 3               ## battalions that gather before the town is attacked
const NEAR := 8                ## movement points from which a battalion counts as gathered

var f: FieldState
var _town := Vector2i.ZERO
var _line: Array[Vector2i] = []
var _beach := Vector2i.ZERO
var _aim := HexMap.NONE         ## what the main attack goes for this turn
var _attack := false            ## is there a main attack this turn
var _pool: Array[BattleUnit] = []       ## the battalions of the main attack
var _way: Dictionary[Vector2i, Dictionary] = {}      ## goal -> movement points from every cell to it, by land
var _homeward: Dictionary[Vector2i, int] = {}
var _rear: Dictionary[Vector2i, bool] = {}
var _rescue := false
var _dig_next: BattleUnit


func _init(state: BattleState) -> void:
	s = state
	f = state as FieldState
	var d: Dictionary = s.enemy_plan()
	_town = _at(d["town"])
	_beach = _at(d["beach"])
	for id: String in d["line"]:
		_line.append(_at(id))
	_homeward = _paths(_beach)


## Movement points from every cell to the goal, over land and without regard to units. The straight distance would lead
## a battalion into the bend of a creek.
func _paths(goal: Vector2i) -> Dictionary[Vector2i, int]:
	if _way.has(goal):
		return _way[goal]
	var best: Dictionary[Vector2i, int] = {goal: 0}
	var rings: Array = [[goal]]
	var i := 0
	while i < rings.size():
		for c: Vector2i in rings[i]:
			if best[c] != i:
				continue
			var step := s.map.move_cost(c, HexMap.Mover.INFANTRY)
			for n in s.map.neighbors(c):
				if s.map.move_cost(n, HexMap.Mover.INFANTRY) == 0 or best.get(n, 1 << 20) <= i + step:
					continue
				best[n] = i + step
				while rings.size() <= i + step:
					rings.append([])
				rings[i + step].append(n)
		i += 1
	_way[goal] = best
	return best


## The easy level errs less often than in the first battle: an attacker that stands still is no enemy at all.
func _slip() -> bool:
	return not dry and s.level == BattleState.Level.EASY and s.rng.randf() < 0.1


func _far(c: Vector2i, goal: Vector2i) -> int:
	return _paths(goal).get(c, 99)


func begin() -> void:
	_goal.clear()
	_guard.clear()
	_blow.clear()
	_pool.clear()
	_dig_next = null
	_rear = f.rear(BattleState.ENEMY)
	_queue = s.side_units(BattleState.ENEMY)
	_plan()
	_queue.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return _order(a) < _order(b))


## Those in contact first, then by the way they still have to go.
func _order(u: BattleUnit) -> int:
	return _far(u.cell, _goal[u.id]) - _contact(u) * 20


# ---- the plan for this turn

func _plan() -> void:
	var night := s.is_night()
	var ours := s.owners[s.place_at(_town)] == BattleState.ENEMY
	var fit: Array[BattleUnit] = []
	for u in _queue:
		_goal[u.id] = u.cell
		if u.strength > SPENT:
			fit.append(u)
	# a cut line of retreat comes before everything else
	var lost := f.cut_off(BattleState.ENEMY)
	_rescue = not lost.is_empty()
	var block := _blocker(lost) if _rescue else HexMap.NONE
	# one battalion stays near the beach as long as the player can threaten it
	if fit.size() > 4 and _foe_near(_beach, 7):
		fit.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return _far(a.cell, _beach) < _far(b.cell, _beach))
		_goal[fit[0].id] = _beach
		_guard_near(fit[0])
		fit.remove_at(0)
	_aim = _town
	if ours:                          # the town is taken: hold it, and go for the villages around it and the line behind
		_aim = _next_aim()
		fit.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return _far(a.cell, _town) < _far(b.cell, _town))
		var keep := mini(fit.size(), 1 if fit.size() < 4 else 2)
		for i in keep:
			_goal[fit[0].id] = _town
			fit.remove_at(0)
	if block != HexMap.NONE:
		fit.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return _far(a.cell, block) < _far(b.cell, block))
		for i in mini(2, fit.size()):
			_goal[fit[0].id] = block
			fit.remove_at(0)
	for u in fit:
		_goal[u.id] = _aim
		_pool.append(u)
	# the main attack starts when enough have come up; a weakly held place is rushed at once
	var up := 0
	var men := 0
	for u in _pool:
		if _far(u.cell, _aim) <= NEAR:
			up += 1
			men += u.strength
	var foe := 0
	for u in s.side_units(BattleState.PLAYER):
		if s.map.distance(u.cell, _aim) <= 1:
			foe += u.strength
	_attack = (up >= GROUP and men >= 16) or men >= foe * 2 or (up > 0 and up == _pool.size() and men >= foe)
	if night:
		_attack = false
		_pushing = s.level == BattleState.Level.HARD and not ours and up >= 2      # only the hard level strikes in the dark
	else:
		_pushing = _attack
	if _slip():
		_attack = false


## The attacker's battalions: those of the main attack strike this turn, or come up and wait for the others; a battalion
## that has just come ashore is a landing; those sent to open a cut line of retreat attack.
func _intent(u: BattleUnit) -> String:
	var g: Vector2i = _goal.get(u.id, u.cell)
	if g == HexMap.NONE or g == u.cell or _guard.has(u.id) or not _threat(g):
		return ""
	if u.fresh:
		return "landing"
	if u in _pool and g == _aim:
		return ("night" if s.is_night() else "attack") if _pushing or _attack else "gather"
	return "night" if s.is_night() else "attack"


## The unit of the player that stands nearest to the way between those cut off and the beach.
func _blocker(lost: Array[BattleUnit]) -> Vector2i:
	var best := HexMap.NONE
	var top := 1 << 20
	for u in s.side_units(BattleState.PLAYER):
		var d := _far(u.cell, _beach) + _far(u.cell, lost[0].cell)
		if d < top:
			top = d
			best = u.cell
	return best


func _foe_near(c: Vector2i, far: int) -> bool:
	return s.side_units(BattleState.PLAYER).any(func(u: BattleUnit) -> bool: return s.map.distance(u.cell, c) <= far)


func _guard_near(u: BattleUnit) -> void:
	_guard[u.id] = true


## With the town taken: the player's nearest unit within reach of it, else the nearest place of the line.
func _next_aim() -> Vector2i:
	var best := HexMap.NONE
	var top := -INF
	for u in s.side_units(BattleState.PLAYER):
		var d := _far(u.cell, _town)
		if d <= 7:
			var x: float = -d * 1.0 - u.strength * 0.4 - s.terrain(u.cell)["cover"] * 0.03 - (1.5 if not s.fort_for(u.cell, u.side).is_empty() else 0.0)
			if x > top:
				top = x
				best = u.cell
	if best != HexMap.NONE:
		return best
	var near := 1 << 20
	for c in _line:
		if s.owners[s.place_at(c)] == BattleState.PLAYER and _far(c, _town) < near:
			near = _far(c, _town)
			best = c
	return best if best != HexMap.NONE else _town


# ---- one action after the other

func next() -> Array[Dictionary]:
	if s.phase != BattleState.Phase.ENEMY:
		return []
	if _dig_next:
		var u := _dig_next
		_dig_next = null
		if u.on_map() and s.can_build(u):
			return [s.build(u)]
	if f.air_left > 0:
		var c := _air_target()
		if c != HexMap.NONE:
			return [f.fire_air(c)]
		f.air_left = 0
	if f.battery_left > 0:
		var c := _air_target(true)
		if c != HexMap.NONE:
			return [f.fire_battery(c)]
		f.battery_left = 0
	return super()


## Whoever sits in the town, whoever stands in the way of the main attack, whoever has no cover.
func _air_target(seen_only := false) -> Vector2i:
	var list := s.side_units(BattleState.PLAYER)
	if seen_only:
		list = list.filter(func(u: BattleUnit) -> bool: return s.infantry_beside(u.cell, BattleState.ENEMY))
	if list.is_empty():
		return HexMap.NONE
	if _slip():
		return list[s.rng.randi() % list.size()].cell
	var best := HexMap.NONE
	var top := -INF
	for u in list:
		var hit := s._force(2.0 * (f.town_share() if f.is_town(u.cell) else 1.0), 10, u)
		var x := minf(hit, u.strength) * 1.2 + (2.0 if hit >= u.strength else 0.0)
		if _attack:
			x += maxf(0.0, 3.0 - s.map.distance(u.cell, _aim))
		x += minf(2.0, _contact(u) * 0.8)
		if _far(u.cell, _town) > 14 and not s.near_enemy(u.cell, u.side):
			x -= 1.0
		if x > top:
			top = x
			best = u.cell
	return best


# ---- one battalion

func _act(u: BattleUnit) -> Array[Dictionary]:
	var night := s.is_night()
	var weak := u.strength <= SPENT or not s.can_attack(u)
	var out: Array[Dictionary] = []
	var r := s.reach(u)
	var spots: Array[Vector2i] = [u.cell]
	if not _slip():
		for c in r:
			if s.can_stop(r, c):
				spots.append(c)
	var best := u.cell
	var foe: BattleUnit = null
	var top := -INF
	for c in spots:
		var hit := _best_attack(u, c)
		var x := (_safe_value(u, c) if weak else _place_value(u, c)) + maxf(0.0, hit[1])
		if x > top + 0.001:
			top = x
			best = c
			foe = hit[0] if hit[1] > 0.0 else null
	if best != u.cell:
		var e := s.move(u, best)
		if not e.is_empty():
			out.append(e)
		if u.cell != best:
			return out
		if foe and not out.is_empty():
			_blow = [u, foe]
			return out
	if foe and foe.on_map() and s.can_attack(u):
		var e := s.attack(u, foe)
		if not e.is_empty():
			out.append(e)
		return out
	# nothing to attack: dig in for the night, or where the enemy is close
	if s.can_build(u) and u.on_map() and (night or s.near_enemy(u.cell, u.side)) and (_far(u.cell, _town) <= 10 or s.near_enemy(u.cell, u.side)) \
			and not (weak and not s.near_enemy(u.cell, u.side)):
		if out.is_empty():
			out.append(s.build(u))
		else:
			_dig_next = u
	return out


## The weak go back along the way they came, out of contact.
func _safe_value(u: BattleUnit, c: Vector2i) -> float:
	var x: float = s.terrain(c)["cover"] * 0.02
	var foes := 0
	for o in s.side_units(BattleState.PLAYER):
		var d := s.map.distance(o.cell, c)
		if d == 1:
			foes += 1
		elif d <= 4:
			x -= (5 - d) * 0.4
	x -= foes * 4.0
	if not _rear.has(c):
		x -= 2.0
	if c == _town and s.owners[s.place_at(_town)] == BattleState.PLAYER:
		x += 6.0
	return x - 0.15 * _homeward.get(c, 40) - (0.3 if c != u.cell else 0.0)


func _best_attack(u: BattleUnit, c: Vector2i) -> Array:
	var best: BattleUnit = null
	var top := 0.0
	if not s.can_attack(u):
		return [best, top]
	var night := s.is_night()
	var was := u.cell
	for n in s.map.neighbors(c):
		var o := s.unit_at(n)
		if o == null or o.side == u.side:
			continue
		u.cell = c
		var hit := s._attack_force(u, o)
		var back := s._answer_force(u, o)
		u.cell = was
		var kill := hit >= o.strength - 0.4
		var x := hit - back * 0.75 + (3.0 if kill else 0.0) + (10 - o.strength) * 0.15
		if back >= u.strength:
			x -= 4.0
		var d := s.map.distance(n, _aim)
		if night and not _pushing:
			x -= 2.5 if not (_rescue and _goal[u.id] == n) else 0.0       # in the dark only a sure thing, or the way out
		elif _attack and _goal[u.id] == _aim and d <= 1:
			x += 2.4 - d * 0.6            # everybody against the same place
		elif _goal[u.id] == n:
			x += 1.6
		elif not _attack and u in _pool:
			x -= 1.2                      # wait for the others
		if f.is_town(n) or n == _town:
			x += 0.5
		if x > top:
			top = x
			best = o
	return [best, top]


func _place_value(u: BattleUnit, c: Vector2i) -> float:
	var goal := _goal[u.id]
	var night := s.is_night()
	var d := _far(c, goal)
	var x := 0.0
	var foes := 0
	for n in s.map.neighbors(c):
		var o := s.unit_at(n)
		if o and o.side != u.side:
			foes += 1
	if _guard.has(u.id):
		x -= 0.8 * maxi(0, d - 2)
	elif night and not _pushing and not _rescue:
		# short marches in the dark: up to the others, but not into contact
		x -= 0.55 * maxi(0, d - 3)
		x -= foes * (1.6 if f.is_town(c) else 2.2)
	elif u in _pool and not _attack:
		x -= 0.8 * absf(d - 4)          # gather outside
		x -= foes * 1.0
	else:
		x -= 0.8 * d
		x -= maxi(0, foes - 2) * 0.6
	x += s.terrain(c)["cover"] * 0.03
	if not s.fort_for(c, u.side).is_empty():
		x += 1.0
	if not _rear.has(c):
		x -= 1.0
	if s.map.terrain_key(c) == "C":
		x -= 0.6
	var id := s.place_at(c)
	if id != "" and s.owners[id] == BattleState.PLAYER:
		x += 6.0 if c == _town else 3.0
	elif c == _town and (s.unit_at(c) == null or s.unit_at(c) == u):
		x += 2.5
	return x
