extends FriendAI
## Friends in the first battle, the city assault: the "careful" player of tests/bot.gd with the plan "minor".
## Guns only with observers, several units on one target, worn units go back to rest, the outer strongpoints first,
## then they hold what has been taken. Not the frontal attacks of 1937 ("history" in the tests): played that way the
## friends lose six tenths of all Chinese strength within a few days, which ends the battle before the 36th Division
## and the brigade of the 98th arrive. The heavy guns that the player has left are fired at the end of the turn.

const WEST := ["c523", "c527", "c528", "t1", "c524"]
const EAST := ["c521", "c522", "c518", "c517"]

var _resting: Dictionary[String, bool] = {}


func _plan() -> void:
	_steps.append(_guns)
	var list := friends()
	list.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return s.map.distance(a.cell, _goal(a)) < s.map.distance(b.cell, _goal(b)))
	for u in list:
		_steps.append(_unit.bind(u))
	_steps.append(_guns)


func _at(id: String) -> Vector2i:
	return s.map.place(id)["cell"]


func _mine(id: String) -> bool:
	return s.owners[id] == "CN"


func _goal(u: BattleUnit) -> Vector2i:
	if u.id == "c524":
		return Vector2i(5, 19)
	if u.id in WEST:
		for id: String in ["aiguo", "chizhi", "bazi"]:
			if not _mine(id):
				return _at(id)
		return _hold(u)
	if u.id in EAST:
		if u.id == "c522" and not _mine("hujiang"):
			return _at("hujiang")
		if not _mine("gongda"):
			return _at("gongda")
		return _hold(u)
	# fresh troops of the 17th and later
	if not _mine("chizhi"):
		return _at("chizhi")
	return _at("gongda") if not _mine("gongda") else Vector2i(11, 11)


## Stand on a captured place, one unit each; the others wait out of reach of the ships.
func _hold(u: BattleUnit) -> Vector2i:
	for id: String in ["aiguo", "chizhi", "bazi", "gongda", "hujiang"]:
		var c := _at(id)
		var o := s.unit_at(c)
		if _mine(id) and (o == null or o == u) and s.map.distance(u.cell, c) < 6:
			return c
	return Vector2i(6, 8) if u.id in WEST else Vector2i(22, 7)


## One salvo of the heavy guns at a time, only where infantry can see the target.
func _guns() -> void:
	if s.phase != BattleState.Phase.PLAY or s.guns_left <= 0:
		return
	var best := HexMap.NONE
	var top := -INF
	for c in s.gun_targets():
		if not s.observed(c):
			continue
		var o := s.unit_at(c)
		var x := 3.0 if s.place_at(c) != "" else 0.0
		if o:
			x += (3.0 if s._sheltered(o) else 0.0) + (10 - o.strength) * 0.2
		else:
			x -= 2.0
		for n in s.map.neighbors(c):
			if s.unit_at(n) and s.unit_at(n).side == "CN":
				x += 1.0
		if x > top:
			top = x
			best = c
	if best == HexMap.NONE:
		return
	_do(s.fire_guns(best))
	if s.guns_left > 0:
		_steps.push_front(_guns)


func _unit(u: BattleUnit) -> void:
	if not u.on_map():
		return
	var goal := _goal(u)
	if u.strength <= 4:
		_resting[u.id] = true
	elif u.strength >= 8:
		_resting.erase(u.id)
	var rest := _resting.has(u.id)
	if rest and not s.near_enemy(u.cell, "CN") and not s.in_ship_range(u.cell):
		return
	var here := u.cell
	var best := here
	var foe: BattleUnit = null
	var top := -INF
	for c in _spots(u):
		var cover: float = s.terrain(c)["cover"] / 100.0
		var x := -1.2 * s.map.distance(c, goal) + cover * 3.0
		if rest:      # away from the enemy and out of reach of the ships
			x = -c.y * 1.0 + cover
		var near := 0
		var hit_best := 0.0
		var hit_foe: BattleUnit = null
		for n in s.map.neighbors(c):
			var o := s.unit_at(n)
			if o == null or o.side == u.side:
				continue
			near += 1
			if u.tired or rest:
				continue
			u.cell = c
			var hit := s._attack_force(u, o)
			var back := s._answer_force(u, o)
			u.cell = here
			var v := hit - back * 0.7 + (3.0 if hit >= s._most(o) + 0.6 else 0.0) + (10 - o.strength) * 0.15
			for k in s.map.neighbors(o.cell):
				var f := s.unit_at(k)
				if f and f.side == "CN" and f != u:
					v += 0.5
			if o.cell == goal:
				v += 1.5
			if v > hit_best:
				hit_best = v
				hit_foe = o
		x += hit_best
		x -= maxi(0, near - 1) * 0.9
		if s.in_ship_range(c):
			x -= 1.4 * (1.0 - cover)
		if u.is_vehicle() and not s.infantry_beside(c, "CN", u):
			x -= 2.0
		var id := s.place_at(c)
		if id != "" and not _mine(id) and not rest:
			x += 3.0
		if x > top:
			top = x
			best = c
			foe = hit_foe
	if best != here:
		_do(s.move(u, best))
	if u.on_map() and s.phase == BattleState.Phase.PLAY and not rest:
		if foe in s.targets(u):
			_do(s.attack(u, foe))
		elif s.can_build(u) and s.near_enemy(u.cell, "CN"):
			_do(s.build(u))
