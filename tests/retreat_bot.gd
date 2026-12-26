class_name RetreatBot
extends RefCounted
## Plays the Chinese side of the last battle, for tests and for balancing. Styles:
## plan     blows the crossings, holds Songjiang and Qingpu in turn, keeps the roads clear, sends the columns off at once
## history  holds Songjiang three days, does not blow anything, every third column loses a turn in the confusion
## hold     stands at Songjiang to the last, columns march
## march    only the columns march, nobody covers them
## idle     does nothing at all

var s: RetreatState
var style := ""
var ai: RetreatAI
var tactics := false          ## use the special actions (tests/tactic_bot.gd)
const LINES := {"songjiang": [Vector2i(13, 25), Vector2i(13, 26), Vector2i(12, 24), Vector2i(15, 24), Vector2i(9, 25), Vector2i(10, 25), Vector2i(13, 24), Vector2i(14, 25), Vector2i(11, 25)],
	"qingpu": [Vector2i(9, 20), Vector2i(11, 18), Vector2i(9, 16), Vector2i(10, 18), Vector2i(8, 18), Vector2i(16, 13), Vector2i(8, 16), Vector2i(12, 18), Vector2i(13, 14), Vector2i(14, 10)],
	"baihe": [Vector2i(9, 9), Vector2i(8, 13), Vector2i(7, 10), Vector2i(10, 9), Vector2i(12, 7), Vector2i(9, 11), Vector2i(13, 6), Vector2i(9, 12), Vector2i(5, 9), Vector2i(12, 6)],
	"north": [Vector2i(9, 6), Vector2i(10, 6), Vector2i(5, 6), Vector2i(8, 5), Vector2i(12, 7), Vector2i(6, 5), Vector2i(4, 4), Vector2i(3, 3)]}


func _init(state: RetreatState, p_style: String) -> void:
	s = state
	style = p_style
	ai = RetreatAI.new(state)


func play() -> void:
	if style == "idle":
		return
	if style != "history":
		while not s.march_next().is_empty():
			pass
	else:
		for u in s.main_units():
			if u.on_map() and s.rng.randf() < 0.33:
				u.moved = true
		while not s.march_next().is_empty():
			pass
	if style == "march":
		return
	if ai._seen != s.version:
		ai._seen = s.version
		ai._way.clear()
	var line := "songjiang"
	if style != "hold":
		var south := s.main_units().filter(func(u: BattleUnit) -> bool: return u.on_map() and u.cell.y > 8).size()
		if style == "plan":
			line = "songjiang" if s.turn < 8 else "qingpu" if s.turn < 11 or south > 4 else "baihe" if south > 0 else "north"
		else:
			line = "songjiang" if s.turn < 9 else "qingpu" if s.turn < 11 else "baihe"
	var spots: Array = LINES[line].duplicate()
	var men: Array = s.cover_units().filter(func(u: BattleUnit) -> bool: return u.on_map())
	var post := {}
	for c: Vector2i in spots:
		var best: BattleUnit = null
		for u: BattleUnit in men:
			if best == null or ai._far(u.cell, c) < ai._far(best.cell, c):
				best = u
		if best:
			post[best.id] = c
			men.erase(best)
	for u: BattleUnit in s.cover_units():
		if u.on_map() and s.phase == BattleState.Phase.PLAY:
			_unit(u, post.get(u.id, Vector2i(9, 11) if s.turn < 11 else Vector2i(6, 5)))


func _unit(u: BattleUnit, goal: Vector2i) -> void:
	if style == "plan":
		for c in s.blow_cells(u):
			var south := s.main_units().any(func(m: BattleUnit) -> bool: return m.on_map() and m.cell.y > 7)
			if (c.y > 20 or not south) and s.side_units("JP").any(func(o: BattleUnit) -> bool: return s.map.distance(o.cell, c) <= 6):
				s.blow(u, c)
				return
	if style == "plan" and s.near_enemy(u.cell, "CN") and u.strength <= 6:
		var best := HexMap.NONE
		for c in s.fall_cells(u):
			if not s.near_enemy(c, "CN") and (best == HexMap.NONE or ai._far(c, Vector2i(6, 5)) < ai._far(best, Vector2i(6, 5))):
				best = c
		if best != HexMap.NONE:
			s.fall_back(u, best)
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
			if u.tired or u.acted:
				continue
			u.cell = c
			var hit := s._attack_force(u, o)
			var back := s._answer_force(u, o)
			u.cell = here
			var v := hit - back * 0.8 + (3.0 if hit >= o.strength - 0.4 else 0.0) - (0.0 if s.is_night() else 1.4)
			if v > gain:
				gain = v
				target = o
		var x: float = gain + s.terrain(c)["cover"] * 0.02 - ai._far(c, goal) * 0.6 + (1.2 if not s.fort_for(c, "CN").is_empty() else 0.0) - maxi(0, near - 1) * 0.8
		if s.withdrawing() and s.map.terrain_key(c) in ["R", "D", "Q"] and near == 0:
			x -= 2.2                 # keep the road clear
		if x > top + 0.001:
			top = x
			best = c
			foe = target
	if best != here:
		s.move(u, best)
	if s.phase != BattleState.Phase.PLAY or not u.on_map():
		return
	if tactics and TacticBot.act(s, u, foe if foe and foe.on_map() and foe in s.targets(u) else null):
		pass
	elif foe and foe.on_map() and s.can_attack(u) and foe in s.targets(u):
		s.attack(u, foe)
	elif tactics and TacticBot.dig(s, u):
		pass
	elif s.can_build(u) and ai._far(u.cell, goal) <= 3:
		s.build(u)
