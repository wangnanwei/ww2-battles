class_name TestBot
extends RefCounted
## Plays the Chinese side for automatic games.
## "history": everybody straight at the strongpoints, guns fired at once without waiting for observers.
## "dated": the same frontal attacks, but with the dates of 1937: a pause in the typhoon of the 15th and 16th, the
## 36th Division against the wharf from the 19th, worn units taken out of the line.
## "careful": guns only with observers, several units on one target, worn units go back to rest, the outer
## strongpoints first; then plan "hq", "wharf", or "minor" (hold what has been taken).

const WEST := ["c523", "c527", "c528", "t1", "c524"]
const EAST := ["c521", "c522", "c518", "c517"]

var s: BattleState
var style := "careful"
var plan := "minor"
var _resting: Dictionary[String, bool] = {}
var tactics := false          ## use the special actions (tests/tactic_bot.gd)


func _init(state: BattleState, p_style: String, p_plan := "minor") -> void:
	s = state
	style = p_style
	plan = p_plan


func _at(id: String) -> Vector2i:
	return s.map.place(id)["cell"]


func _mine(id: String) -> bool:
	return s.owners[id] == "CN"


func _pause() -> bool:
	return style == "dated" and s.day() in [15, 16]


func _goal(u: BattleUnit) -> Vector2i:
	if style == "dated":
		if u.id == "c524" and s.day() != 17:
			return Vector2i(5, 19)
		if u.id in ["c215", "c216", "t2"]:
			return _at("huishan") if s.day() >= 19 else Vector2i(15, 11)
		if u.id == "c522" and not _mine("hujiang"):
			return _at("hujiang")
		return _at("hq") if u.id in WEST else _at("gongda")
	if style == "history":
		if u.id in WEST:
			return _at("hq")
		return _at("gongda") if u.id in ["c521", "c522", "c518"] else _at("huishan")
	if u.id == "c524" and not (plan == "hq" and s.turn - s.shift > 5):
		return Vector2i(5, 19)
	if u.id in WEST:
		for id: String in ["aiguo", "chizhi", "bazi"]:
			if not _mine(id):
				return _at(id)
		return _at("hq") if plan == "hq" else _hold(u)
	if u.id in EAST:
		if u.id == "c522" and not _mine("hujiang"):
			return _at("hujiang")
		if plan == "wharf":       # straight for the wharf, before the reinforcements land there
			return _at("huishan")
		if not _mine("gongda"):
			return _at("gongda")
		return _hold(u)
	# fresh troops of the 17th and later
	if plan == "wharf":
		return _at("huishan") if s.turn - s.shift >= 9 else Vector2i(13, 13)
	if plan == "hq" or not _mine("chizhi"):
		return _at("hq") if _mine("chizhi") else _at("chizhi")
	return _at("gongda") if not _mine("gongda") else Vector2i(11, 11)


## Stand on a captured place, one unit each; the others wait out of reach of the ships.
func _hold(u: BattleUnit) -> Vector2i:
	for id: String in ["aiguo", "chizhi", "bazi", "gongda", "hujiang"]:
		var c := _at(id)
		var o := s.unit_at(c)
		if _mine(id) and (o == null or o == u) and s.map.distance(u.cell, c) < 6:
			return c
	return Vector2i(6, 8) if u.id in WEST else Vector2i(22, 7)


func play() -> void:
	_guns()
	var list := s.side_units("CN")
	list.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return s.map.distance(a.cell, _goal(a)) < s.map.distance(b.cell, _goal(b)))
	for u in list:
		if s.phase != BattleState.Phase.PLAY:
			return
		if u.on_map():
			_unit(u)
	_guns()


func _guns() -> void:
	while s.phase == BattleState.Phase.PLAY and s.guns_left > 0:
		var best := HexMap.NONE
		var top := -INF
		for c in s.gun_targets():
			var see := s.observed(c)
			if style == "careful" and not see:
				continue
			var x := 5.0 - s.map.distance(c, _at("hq")) * 0.6
			if style == "careful":
				var o := s.unit_at(c)
				x = 3.0 if s.place_at(c) != "" else 0.0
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
		s.fire_guns(best)


func _unit(u: BattleUnit) -> void:
	var goal := _goal(u)
	var careful := style == "careful"
	if _pause() and u.strength > 4:
		return
	if style != "history":
		if u.strength <= 4:
			_resting[u.id] = true
		elif u.strength >= 8:
			_resting.erase(u.id)
	var rest := _resting.has(u.id)
	if rest and not s.near_enemy(u.cell, "CN") and not s.in_ship_range(u.cell):
		return
	var r := s.reach(u)
	var here := u.cell
	var best := here
	var foe: BattleUnit = null
	var top := -INF
	var spots: Array[Vector2i] = [here]
	for c in r:
		if s.can_stop(r, c):
			spots.append(c)
	for c in spots:
		var cover: float = s.terrain(c)["cover"] / 100.0
		var x := -1.2 * s.map.distance(c, goal) + cover * (1.0 if not careful else 3.0)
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
			var v := hit - back * (0.7 if careful else 0.2) + (3.0 if hit >= s._most(o) + 0.6 else 0.0) + (10 - o.strength) * 0.15
			if careful:
				for k in s.map.neighbors(o.cell):
					var f := s.unit_at(k)
					if f and f.side == "CN" and f != u:
						v += 0.5
				if o.cell == goal:
					v += 1.5
			elif n == goal:
				v += 2.0
			if v > hit_best:
				hit_best = v
				hit_foe = o
		x += hit_best
		if careful:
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
		s.move(u, best)
	if u.on_map() and s.phase == BattleState.Phase.PLAY and not rest:
		if tactics and TacticBot.act(s, u, foe if foe in s.targets(u) else null):
			pass
		elif foe in s.targets(u):
			s.attack(u, foe)
		elif tactics and TacticBot.dig(s, u):
			pass
		elif careful and s.can_build(u) and s.near_enemy(u.cell, "CN"):
			s.build(u)
