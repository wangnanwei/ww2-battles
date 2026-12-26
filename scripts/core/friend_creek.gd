extends FriendAI
## Friends between the two creeks: the "plan" player of tests/creek_bot.gd. They hold the south bank from trenches, rest
## the weak, strike together on the night of the 21st (unless the player has given the order already), and from the
## 24th go off by the exits by turns, as the army did when Dachang fell. The "history" player of the tests stays to the
## last turns and loses most games with nearly everybody; this one ends near history as a rule.
## The tax police brigade stays where it is, as in the tests.

const LEAVE_FROM := 18
const ALL_FROM := 20             ## from this turn everybody goes; before it seven at a time
const PUSH_TURN := 12
## The line in front of Dachang, and the line along the Zouma Creek behind it.
const FRONT: Array[Vector2i] = [Vector2i(8, 6), Vector2i(6, 7), Vector2i(10, 8), Vector2i(15, 10), Vector2i(13, 10), Vector2i(17, 8), Vector2i(12, 10), Vector2i(9, 9), Vector2i(16, 9), Vector2i(19, 7), Vector2i(22, 5), Vector2i(6, 4), Vector2i(17, 10), Vector2i(8, 9)]
const BACK: Array[Vector2i] = [Vector2i(18, 13), Vector2i(17, 12), Vector2i(16, 12), Vector2i(19, 12), Vector2i(15, 12), Vector2i(14, 12), Vector2i(20, 11), Vector2i(12, 12), Vector2i(10, 12), Vector2i(17, 14)]

var c_: CreekState
var ai: CreekAI
var _tired: Dictionary[String, bool] = {}
var _post: Dictionary[String, Vector2i] = {}
var _prey: BattleUnit


func _init(state: BattleState) -> void:
	super(state)
	c_ = state as CreekState
	ai = CreekAI.new(c_)


func _plan() -> void:
	if ai._seen != c_.version:
		ai._seen = c_.version
		ai._way.clear()
	if c_.can_push() and s.turn == PUSH_TURN:
		_steps.append(func() -> void: _do(c_.order_push()))
	_prey = _find_prey()
	_assign()
	var list := friends().filter(func(u: BattleUnit) -> bool: return u.id != "ctax")
	list.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return a.cell.y < b.cell.y)
	for u: BattleUnit in list:
		_steps.append(_unit.bind(u))
	_steps.append(_guns)


func _assign() -> void:
	_post.clear()
	for u in friends():
		if u.strength <= 3:
			_tired[u.id] = true
		elif u.strength >= mini(7, u.full_strength):
			_tired.erase(u.id)
	var fixed := {"c88": Vector2i(29, 22), "c36": Vector2i(25, 6), "c87": Vector2i(22, 4), "c18a": Vector2i(18, 13)}
	if s.turn >= 17:
		fixed = {"c88": Vector2i(28, 23), "c36": Vector2i(20, 14), "c87": Vector2i(21, 11), "c18a": Vector2i(18, 13)}
	var men: Array = friends().filter(func(u: BattleUnit) -> bool: return u.id != "ctax" and not _tired.has(u.id) and not fixed.has(u.id))
	for k: String in fixed:
		_post[k] = fixed[k]
	var want: Array[Vector2i] = (FRONT if s.turn < 15 else BACK).duplicate()
	for c in want:
		var best: BattleUnit = null
		for u: BattleUnit in men:
			if best == null or ai._far(u.cell, c) < ai._far(best.cell, c):
				best = u
		if best:
			_post[best.id] = c
			men.erase(best)
	for u: BattleUnit in men:
		_post[u.id] = Vector2i(17, 13)
	if s.turn >= LEAVE_FROM:
		var go := friends().filter(func(u: BattleUnit) -> bool: return u.id != "ctax")
		go.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return _foe(a) > _foe(b))
		_send(go, 0 if s.turn >= ALL_FROM else 7)


## Gives the first `most` of these units a way out (0: all of them), spread over the exits.
func _send(go: Array, most: int) -> void:
	var used := {}
	for i in (go.size() if most == 0 else mini(most, go.size())):
		var u: BattleUnit = go[i]
		var way := HexMap.NONE
		var near := 1 << 20
		for e: Dictionary in c_._f["exits"]:
			for k: Array in e["cells"]:
				var c := Vector2i(int(k[0]), int(k[1]))
				var d: int = ai._far(u.cell, c) + int(used.get(e["id"], 0)) * 3
				if d < near:
					near = d
					way = c
		used[c_.exit_at(way)["id"]] = int(used.get(c_.exit_at(way)["id"], 0)) + 1
		_post[u.id] = way
		_tired.erase(u.id)


func _foe(u: BattleUnit) -> int:
	var d := 99
	for o in s.side_units("JP"):
		d = mini(d, s.map.distance(o.cell, u.cell))
	return d


func _find_prey() -> BattleUnit:
	var best: BattleUnit = null
	var top := 0.0
	for o in s.side_units("JP"):
		var near := 0
		var men := 0.0
		for u in s.side_units("CN"):
			if s.map.distance(u.cell, o.cell) <= 3 and u.strength >= 3 and not u.acted and not u.tired:
				near += 1
				men += u.strength
		if near < 2 or o.is_vehicle() and near < 3:
			continue
		var x := minf(men * 0.3 * (1.0 - s.terrain(o.cell)["cover"] / 100.0), o.strength) + (3.0 if men * 0.25 >= o.strength else 0.0)
		if x > top:
			top = x
			best = o
	return best


## The heavy guns that the player has left: on the target that the most units are working on, if it can be seen.
func _guns() -> void:
	if s.phase != BattleState.Phase.PLAY or s.guns_left <= 0:
		return
	var best := HexMap.NONE
	if _prey and _prey.on_map() and s.observed(_prey.cell):
		best = _prey.cell
	else:
		for c in s.gun_targets():
			if best == HexMap.NONE or s.observed(c) and not s.observed(best):
				best = c
	if best == HexMap.NONE or not best in s.gun_targets():
		return
	_do(s.fire_guns(best))
	if s.guns_left > 0:
		_steps.push_front(_guns)


func _unit(u: BattleUnit) -> void:
	if not u.on_map():
		return
	if _prey and not _prey.on_map():
		_prey = _find_prey()
	var night := s.is_night()
	var rest := _tired.has(u.id)
	var leaving := s.turn >= LEAVE_FROM and not c_.exit_at(_post.get(u.id, Vector2i(18, 13))).is_empty()
	var goal: Vector2i = Vector2i(14, 22) if rest else _post.get(u.id, Vector2i(18, 13))
	if leaving and c_.may_leave(u):
		return
	var here := u.cell
	var best := here
	var foe: BattleUnit = null
	var top := -INF
	for c in _spots(u):
		var near := 0
		var gain := 0.0
		var target: BattleUnit = null
		for n in s.map.neighbors(c):
			var o := s.unit_at(n)
			if o == null or o.side == "CN":
				continue
			near += 1
			if u.tired or rest or u.acted or leaving:
				continue
			u.cell = c
			var hit := s._attack_force(u, o)
			var back := s._answer_force(u, o)
			u.cell = here
			var v := hit - back * 0.8 + (3.0 if hit >= o.strength - 0.4 else 0.0) + (10 - o.strength) * 0.15
			if night and o == _prey:
				v += 2.0 + (1.5 if c_.pushing() else 0.0)
			elif not night and hit < o.strength - 0.4:
				v -= 1.6 + (1.5 if u.strength <= 5 else 0.0)
			if v > gain:
				gain = v
				target = o
		var x: float = gain + s.terrain(c)["cover"] * 0.02 - ai._far(c, goal) * (0.9 if leaving or rest else 0.5)
		if not s.fort_for(c, "CN").is_empty():
			x += 1.2
		if rest or leaving:
			x -= near * 3.0
		else:
			x -= maxi(0, near - 1) * 0.8
		if x > top + 0.001:
			top = x
			best = c
			foe = target
	if best != here:
		_do(s.move(u, best))
	if s.phase != BattleState.Phase.PLAY or not u.on_map():
		return
	if foe and foe.on_map() and s.can_attack(u) and foe in s.targets(u):
		_do(s.attack(u, foe))
	elif s.can_build(u) and not rest and not leaving and ai._far(u.cell, goal) <= 4:
		_do(s.build(u))
