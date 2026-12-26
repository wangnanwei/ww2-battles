class_name FieldBot
extends RefCounted
## Plays the Chinese side in the battle for Luodian, for tests and for balancing. Styles:
## history  every regiment goes for the town as it arrives, fights by day and by night and holds the town from inside
## town     sits in the town and around it and never leaves the front
## village  digs in outside the town, strikes at night with several regiments, sends the weak back to rest
## cut      as village, but at night goes for the road north of the town
## line     holds only the line behind the town

var s: FieldState
var style := ""
var ai: FieldAI                ## only for its map of distances
## Places from which the town can be shut off, the most important first, and those to fall back on when it is lost.
const FRONT: Array[Vector2i] = [Vector2i(14, 19), Vector2i(13, 18), Vector2i(15, 20), Vector2i(12, 19), Vector2i(15, 19), Vector2i(13, 20), Vector2i(11, 19), Vector2i(14, 21)]
const BACK: Array[Vector2i] = [Vector2i(14, 23), Vector2i(11, 23), Vector2i(15, 22), Vector2i(12, 23), Vector2i(17, 21), Vector2i(9, 22), Vector2i(16, 23), Vector2i(10, 22)]
const NORTH: Array[Vector2i] = [Vector2i(14, 16), Vector2i(13, 17), Vector2i(15, 17), Vector2i(12, 17), Vector2i(16, 18), Vector2i(11, 18), Vector2i(14, 21), Vector2i(12, 21)]
var _tired: Dictionary[String, bool] = {}
var _slot: Dictionary[String, Vector2i] = {}
var _town := Vector2i.ZERO
var tactics := false          ## use the special actions (tests/tactic_bot.gd)


func _init(state: FieldState, p_style: String) -> void:
	s = state
	style = p_style
	ai = FieldAI.new(state)
	_town = s.map.place("luodian")["cell"]


func play() -> void:
	if s.regroup_left > 0 and style in ["village", "cut"]:
		for u in s.side_units("CN"):
			if u.strength <= 4:
				for c in s.regroup_cells(u):
					if s.is_camp(c):
						s.regroup(u, c)
						break
	var list := s.side_units("CN")
	list.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return _far(a.cell) < _far(b.cell))
	# at night the whole weight goes against one battalion
	var prey := _prey()
	_slot.clear()
	if style in ["village", "cut"]:
		var want: Array[Vector2i] = (FRONT if s.owners["luodian"] == "CN" else NORTH if style == "cut" and s.turn >= 13 else BACK).duplicate()
		var men: Array = list.filter(func(u: BattleUnit) -> bool: return not _tired.has(u.id))
		for c in want:
			var best: BattleUnit = null
			for u: BattleUnit in men:
				if best == null or ai._far(u.cell, c) < ai._far(best.cell, c):
					best = u
			if best:
				_slot[best.id] = c
				men.erase(best)
	for u in list:
		if s.phase != BattleState.Phase.PLAY:
			return
		if u.on_map():
			if prey and not prey.on_map():      # wiped out: the others go for the next one
				prey = _prey()
			_unit(u, prey)


func _far(c: Vector2i) -> int:
	return ai._far(c, _town)


func _prey() -> BattleUnit:
	var best: BattleUnit = null
	var top := -INF
	for o in s.side_units("JP"):
		var d := s.map.distance(o.cell, _town)
		if d > (6 if style == "cut" else 3):
			continue
		var near := 0
		var men := 0.0
		for u in s.side_units("CN"):
			if s.map.distance(u.cell, o.cell) <= 4 and u.strength >= 3 and not u.acted and not u.tired:
				near += 1
				men += u.strength
		var room := 0                   # cells from which it can be attacked
		for c in s.map.neighbors(o.cell):
			if s.unit_at(c) == null and s.map.can_enter(c, HexMap.Mover.INFANTRY) or s.unit_at(c) and s.unit_at(c).side == "CN":
				room += 1
		if room == 0:
			continue
		var dead := minf(men / maxi(1, near) * mini(near, room) * 0.3 * (1.0 - s.terrain(o.cell)["cover"] / 100.0), o.strength)
		var x := dead * 0.8 + (3.0 if dead >= o.strength else 0.0) - d * 0.7 + (3.0 if o.cell == _town else 0.0)
		if style == "cut":
			x += (_town.y - o.cell.y) * 0.5
		if (near >= (3 if o.strength > 7 else 2) or men > 0 and s.turn == s.turns) and x > top:
			top = x
			best = o
	return best


func _unit(u: BattleUnit, prey: BattleUnit) -> void:
	var smart := style in ["village", "cut"]
	var night := s.is_night()
	if smart:
		if u.strength <= 3:
			_tired[u.id] = true
		elif u.strength >= 7:
			_tired.erase(u.id)
	var rest := _tired.has(u.id)
	if rest and s.is_camp(u.cell) and not s.near_enemy(u.cell, "CN"):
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
		var cover: float = s.terrain(c)["cover"] / 100.0
		var x := 0.0
		var near := 0
		var gain := 0.0
		var target: BattleUnit = null
		for n in s.map.neighbors(c):
			var o := s.unit_at(n)
			if o == null or o.side == "CN":
				continue
			near += 1
			if u.tired or rest or u.acted:
				continue
			u.cell = c
			var hit := s._attack_force(u, o)
			var back := s._answer_force(u, o)
			u.cell = here
			var v := hit - back * (0.8 if smart else 0.3) + (3.0 if hit >= o.strength - 0.4 else 0.0) + (10 - o.strength) * 0.15
			if smart and night and o == prey:
				v += 2.5
			elif smart and not night and hit < o.strength - 0.4:
				v -= (1.6 if s.fort_for(c, "CN").is_empty() and s.can_dig(c) else 0.0) + (1.5 if u.strength <= 5 else 0.0)
			elif smart and not night:
				v -= 0.6
			if n == _town:
				v += 1.0
			if v > gain:
				gain = v
				target = o
		x += gain
		if rest:
			x = -near * 4.0 - (c.x if c.y < 24 else mini(c.x, 29 - c.y)) * 0.9
		elif style == "line":
			var d := 99
			for id: String in ["shixianggong", "nanzhuzhai", "xiqianzhai"]:
				d = mini(d, ai._far(c, s.map.place(id)["cell"]))
			x += -0.8 * d + cover * 3.0
		elif smart:
			if night and prey:
				x += -0.8 * ai._far(c, prey.cell)
			else:
				x += -1.0 * ai._far(c, _slot.get(u.id, Vector2i(14, 25))) + cover * 1.5
				x += 1.0 if s.fort_for(c, "CN") else 0.0
				x -= maxi(0, near - 1) * 0.6
		else:
			x += -0.8 * _far(c) + cover * 2.0
			if style == "town":            # crowds into the houses and lets the enemy come
				x += (4.0 if s.is_town(c) else 0.0) - gain * 0.6
			if c == _town and s.unit_at(c) == u:
				x += 2.0
		if s.place_at(c) != "" and s.owners[s.place_at(c)] == "JP" and not rest:
			x += 5.0
		if x > top:
			top = x
			best = c
			foe = target
	if best != here:
		s.move(u, best)
	if not u.on_map() or s.phase != BattleState.Phase.PLAY or rest:
		return
	if tactics and TacticBot.act(s, u, foe if foe and foe in s.targets(u) else null):
		pass
	elif foe and foe in s.targets(u):
		s.attack(u, foe)
	elif tactics and TacticBot.dig(s, u):
		pass
	elif (smart or style == "line") and s.can_build(u) and _far(u.cell) <= 9 and not (night and prey):
		s.build(u)
