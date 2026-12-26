extends FriendAI
## Friends in the battle for Luodian: the "history" player of tests/field_bot.gd. Every regiment goes for the town as
## it arrives, fights by day and by night, and holds the town from inside.

var ai: FieldAI                ## only for its map of distances
var _town := Vector2i.ZERO


func _init(state: BattleState) -> void:
	super(state)
	ai = FieldAI.new(state)
	_town = s.map.place("luodian")["cell"]


func _plan() -> void:
	var list := friends()
	list.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return _far(a.cell) < _far(b.cell))
	for u in list:
		_steps.append(_unit.bind(u))


func _far(c: Vector2i) -> int:
	return ai._far(c, _town)


func _unit(u: BattleUnit) -> void:
	if not u.on_map():
		return
	var here := u.cell
	var best := here
	var foe: BattleUnit = null
	var top := -INF
	for c in _spots(u):
		var cover: float = s.terrain(c)["cover"] / 100.0
		var gain := 0.0
		var target: BattleUnit = null
		for n in s.map.neighbors(c):
			var o := s.unit_at(n)
			if o == null or o.side == "CN":
				continue
			if u.tired or u.acted:
				continue
			u.cell = c
			var hit := s._attack_force(u, o)
			var back := s._answer_force(u, o)
			u.cell = here
			var v := hit - back * 0.3 + (3.0 if hit >= o.strength - 0.4 else 0.0) + (10 - o.strength) * 0.15
			if n == _town:
				v += 1.0
			if v > gain:
				gain = v
				target = o
		var x := gain - 0.8 * _far(c) + cover * 2.0
		if s.place_at(c) != "" and s.owners[s.place_at(c)] == "JP":
			x += 5.0
		if x > top:
			top = x
			best = c
			foe = target
	if best != here:
		_do(s.move(u, best))
	if not u.on_map() or s.phase != BattleState.Phase.PLAY:
		return
	if foe and foe in s.targets(u):
		_do(s.attack(u, foe))
