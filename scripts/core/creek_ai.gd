class_name CreekAI
extends FieldAI
## The Japanese side between the two creeks: four divisions, each with its own places to take, one after the other.
## The third battalion of rules is the same as in FieldAI: bombs and shells first, then several regiments together.

var c_: CreekState
var _groups: Array = []
var _of: Dictionary[String, Dictionary] = {}      ## unit id -> the plan of its division in this turn
var _seen := -1


func _init(state: BattleState) -> void:
	super(state)
	c_ = state as CreekState
	_groups = s.enemy_plan()["groups"]


func begin() -> void:
	if _seen != c_.version:          # a bridge has gone up or down
		_seen = c_.version
		_way.clear()
		_homeward = _paths(_beach if s.map.can_enter(_beach, HexMap.Mover.INFANTRY) else Vector2i(_beach.x, _beach.y - 1))
	super()


func _plan() -> void:
	_of.clear()
	var night := s.is_night()
	var best := -INF
	for g: Dictionary in _groups:
		var fit: Array[BattleUnit] = []
		for u in _queue:
			if u.id in g["units"]:
				_goal[u.id] = u.cell
				if u.strength > SPENT or u.is_vehicle():
					fit.append(u)
		var aim := _aim_for(g, fit)
		var plan := {"aim": aim, "pool": fit, "attack": false, "push": false}
		for id: String in g["units"]:
			_of[id] = plan
		if aim == HexMap.NONE:
			plan["aim"] = _town
			continue
		var up := 0
		var men := 0
		for u in fit:
			_goal[u.id] = aim
			if _far(u.cell, aim) <= NEAR:
				up += 1
				men += u.strength
		var foe := 0
		for u in s.side_units(BattleState.PLAYER):
			if s.map.distance(u.cell, aim) <= 1:
				foe += u.strength
		plan["attack"] = not night and ((up >= 2 and men >= 12) or men >= foe * 2 or (up > 0 and up == fit.size() and men >= foe))
		plan["push"] = plan["attack"] or (night and s.level == BattleState.Level.HARD and up >= 2)
		if _slip():
			plan["attack"] = false
		var x := men - foe * 0.5 + (4.0 if plan["attack"] else 0.0) - s.map.distance(aim, _town) * 0.2
		if x > best:
			best = x
			_use(plan)
	_rescue = false


## The next place on the division's list that is still Chinese; after the last one, whoever is nearest.
func _aim_for(g: Dictionary, fit: Array[BattleUnit]) -> Vector2i:
	if s.date() >= int(s.enemy_plan()["assault_from"]) and g.get("assault", false) and s.owners[s.place_at(_town)] == BattleState.PLAYER:
		return _town                 # the general assault: everything else can wait
	for id: String in g["aims"]:
		var c := _at(id)
		if s.owners.has(id):
			if s.owners[id] == BattleState.PLAYER:
				return c
		elif s.side_units(BattleState.PLAYER).any(func(u: BattleUnit) -> bool: return s.map.distance(u.cell, c) <= 1):
			return c             # a place that nobody counts, but somebody holds
	var from := fit[0].cell if not fit.is_empty() else _town
	var best := HexMap.NONE
	var near := 1 << 20
	for u in s.side_units(BattleState.PLAYER):
		var d := _far(u.cell, from)
		if d < near:
			near = d
			best = u.cell
	return best


func _use(plan: Dictionary) -> void:
	_aim = plan["aim"]
	_attack = plan["attack"]
	_pushing = plan["push"]
	_pool = plan["pool"]


func next() -> Array[Dictionary]:
	if s.phase == BattleState.Phase.ENEMY:
		for u in _queue:
			if u.on_map() and c_.repair_cell(u) != HexMap.NONE:
				var e := c_.repair(u)
				_seen = -1
				return [e]
	return super()


## Each division has its own aim and its own moment to attack.
func _intent(u: BattleUnit) -> String:
	if not _of.has(u.id):
		return ""
	_use(_of[u.id])
	return super(u)


func _act(u: BattleUnit) -> Array[Dictionary]:
	_use(_of[u.id])
	return super(u)


## The guns see three cells beyond their own infantry.
func _air_target(seen_only := false) -> Vector2i:
	if not seen_only:
		return super()
	var top := -INF
	var best := HexMap.NONE
	for u in s.side_units(BattleState.PLAYER):
		if not c_._seen_by_foe(u.cell):
			continue
		var hit := s._force(2.0 * (f.town_share() if f.is_town(u.cell) else 1.0), 10, u)
		var x := minf(hit, u.strength) * 1.2 + maxf(0.0, 3.0 - s.map.distance(u.cell, _aim)) + minf(2.0, _contact(u) * 0.8)
		if x > top:
			top = x
			best = u.cell
	return best


## Only its own aim draws a regiment on. A weak one that slips through a gap into a town behind the front would be lost.
func _place_value(u: BattleUnit, c: Vector2i) -> float:
	var x := super(u, c)
	var id := s.place_at(c)
	if id != "" and s.owners[id] == BattleState.PLAYER and c != _aim:
		x -= 6.0 if c == _town else 3.0
	elif c == _town and c != _aim and (s.unit_at(c) == null or s.unit_at(c) == u):
		x -= 2.5
	if c == _aim and u.strength <= 5 and not s.infantry_beside(c, BattleState.ENEMY, u):
		x -= 4.0
	return x
