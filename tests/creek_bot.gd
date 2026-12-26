class_name CreekBot
extends RefCounted
## Plays the Chinese side between the two creeks, for tests and for balancing. Styles:
## history  holds the south bank, strikes on the night of the 21st along the whole line, leaves only on the last two turns
## plan     holds from trenches, rests the weak, strikes together at one place, sends the troops off from the 24th on by turns
## flee     lets go of everything as soon as the withdrawal is allowed
## hold     never leaves
## guard    holds Dachang to the end, but sends off the worn units from the 24th on
## idle     does nothing at all

var s: CreekState
var style := ""
var worn_from := 17             ## turn from which "guard" sends them off
var stay := 8                  ## so many are kept back for Dachang, however worn they are
var _off: Dictionary[String, bool] = {}
var worn := 5                   ## up to this strength a unit counts as worn out
var ai: CreekAI
var _tired: Dictionary[String, bool] = {}
var _post: Dictionary[String, Vector2i] = {}
var tactics := false          ## use the special actions (tests/tactic_bot.gd)
## The line in front of Dachang, and the line along the Zouma Creek behind it.
const FRONT: Array[Vector2i] = [Vector2i(8, 6), Vector2i(6, 7), Vector2i(10, 8), Vector2i(15, 10), Vector2i(13, 10), Vector2i(17, 8), Vector2i(12, 10), Vector2i(9, 9), Vector2i(16, 9), Vector2i(19, 7), Vector2i(22, 5), Vector2i(6, 4), Vector2i(17, 10), Vector2i(8, 9)]
const BACK: Array[Vector2i] = [Vector2i(18, 13), Vector2i(17, 12), Vector2i(16, 12), Vector2i(19, 12), Vector2i(15, 12), Vector2i(14, 12), Vector2i(20, 11), Vector2i(12, 12), Vector2i(10, 12), Vector2i(17, 14)]


func _init(state: CreekState, p_style: String) -> void:
	s = state
	style = p_style
	ai = CreekAI.new(state)


func _leave_from() -> int:
	return {"history": 21, "plan": 18, "flee": 17}.get(style, 99)


func play() -> void:
	if style == "idle":
		return
	if ai._seen != s.version:
		ai._seen = s.version
		ai._way.clear()
	if s.can_push() and s.turn == {"history": 12, "plan": 12}.get(style, 12):
		s.order_push()
	var prey := _prey()
	_assign()
	var list := s.side_units("CN")
	list.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return a.cell.y < b.cell.y)
	for u in list:
		if s.phase != BattleState.Phase.PLAY:
			return
		if prey and not prey.on_map():
			prey = _prey()
		if u.on_map() and u.id != "ctax":
			_unit(u, prey)
			while s.guns_left > 0 and prey and prey.on_map() and s.observed(prey.cell):
				s.fire_guns(prey.cell)
	while s.guns_left > 0 and not s.gun_targets().is_empty():
		var best := HexMap.NONE
		for c in s.gun_targets():
			if best == HexMap.NONE or s.observed(c) and not s.observed(best):
				best = c
		s.fire_guns(best)


func _assign() -> void:
	_post.clear()
	for u in s.side_units("CN"):
		if u.strength <= 3:
			_tired[u.id] = true
		elif u.strength >= mini(7, u.full_strength):
			_tired.erase(u.id)
	var fixed := {"c88": Vector2i(29, 22), "c36": Vector2i(25, 6), "c87": Vector2i(22, 4), "c18a": Vector2i(18, 13)}
	if s.turn >= 17:
		fixed = {"c88": Vector2i(28, 23), "c36": Vector2i(20, 14), "c87": Vector2i(21, 11), "c18a": Vector2i(18, 13)}
	var men: Array = s.side_units("CN").filter(func(u: BattleUnit) -> bool: return u.id != "ctax" and not _tired.has(u.id) and not fixed.has(u.id))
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
	if style == "guard" and s.turn >= worn_from:
		# whoever has been told to go does not turn back; enough sound units stay for Dachang
		var all := s.side_units("CN").filter(func(u: BattleUnit) -> bool: return u.id != "ctax" and not _off.has(u.id))
		all.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return a.strength < b.strength)
		for i in all.size() - stay:
			if all[i].strength <= worn:
				_off[all[i].id] = true
		if s.owners["dachang"] != "CN":
			# Dachang is gone: a commander saves what he can instead of holding the rest in place
			for u in all:
				_off[u.id] = true
		_send(s.side_units("CN").filter(func(u: BattleUnit) -> bool: return _off.has(u.id)), 0)
	if s.turn >= _leave_from():
		# by turns: those farthest from the enemy first, the others hold on; everybody in the last three turns
		var go := s.side_units("CN").filter(func(u: BattleUnit) -> bool: return u.id != "ctax")
		go.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return _foe(a) > _foe(b))
		_send(go, 0 if style != "plan" or s.turn >= 20 else 7)


## Gives the first `most` of these units a way out (0: all of them), spread over the exits.
func _send(go: Array, most: int) -> void:
	var n := go.size() if most == 0 else mini(most, go.size())
	var used := {}
	for i in n:
		var u: BattleUnit = go[i]
		var way := HexMap.NONE
		var near := 1 << 20
		for e: Dictionary in s._f["exits"]:
			for k: Array in e["cells"]:
				var c := Vector2i(int(k[0]), int(k[1]))
				var d: int = ai._far(u.cell, c) + int(used.get(e["id"], 0)) * 3
				if d < near:
					near = d
					way = c
		used[s.exit_at(way)["id"]] = int(used.get(s.exit_at(way)["id"], 0)) + 1
		_post[u.id] = way
		_tired.erase(u.id)


func _foe(u: BattleUnit) -> int:
	var d := 99
	for o in s.side_units("JP"):
		d = mini(d, s.map.distance(o.cell, u.cell))
	return d


func _prey() -> BattleUnit:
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


func _unit(u: BattleUnit, prey: BattleUnit) -> void:
	var night := s.is_night()
	var rest := _tired.has(u.id)
	var leaving := (s.turn >= _leave_from() or _off.has(u.id)) and not s.exit_at(_post.get(u.id, Vector2i(18, 13))).is_empty()
	var goal: Vector2i = Vector2i(14, 22) if rest else _post.get(u.id, Vector2i(18, 13))
	if leaving and s.may_leave(u):
		return
	var r := s.reach(u)
	var here := u.cell
	var spots: Array[Vector2i] = [here]
	for c in r:
		if s.can_stop(r, c):
			spots.append(c)
	var best := here
	var foe: BattleUnit = null
	var top := -INF
	for c in spots:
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
			if night and o == prey:
				v += 2.0 + (1.5 if s.pushing() else 0.0)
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
		s.move(u, best)
	if s.phase != BattleState.Phase.PLAY or not u.on_map():
		return
	if tactics and not leaving and TacticBot.act(s, u, foe if foe and foe.on_map() and foe in s.targets(u) else null):
		pass
	elif foe and foe.on_map() and s.can_attack(u) and foe in s.targets(u):
		s.attack(u, foe)
	elif tactics and not leaving and not rest and TacticBot.dig(s, u):
		pass
	elif s.can_build(u) and not rest and not leaving and ai._far(u.cell, goal) <= 4:
		s.build(u)
