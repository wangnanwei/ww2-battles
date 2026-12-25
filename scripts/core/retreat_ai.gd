class_name RetreatAI
extends CreekAI
## The Japanese side in the last battle: one army comes up from the coast at once, the other presses from Shanghai only when
## the front there gives way. Aeroplanes look for columns on the roads.

var r_: RetreatState


func _init(state: BattleState) -> void:
	super(state)
	r_ = state as RetreatState


func awake(g: Dictionary) -> bool:
	return s.turn >= int(s.variant["wake"].get(g["id"], 1))


func _plan() -> void:
	# divisions that are not to move yet keep still altogether
	var all := _groups
	var idle := {}
	for g: Dictionary in all:
		if not awake(g):
			for id: String in g["units"]:
				idle[id] = true
	_queue = _queue.filter(func(u: BattleUnit) -> bool: return not idle.has(u.id))
	_groups = all.filter(awake)
	super()
	_groups = all


## With everything on its list taken a division goes for the nearest column, then for anybody.
func _aim_for(g: Dictionary, fit: Array[BattleUnit]) -> Vector2i:
	for id: String in g["aims"]:
		if s.owners.has(id) and s.owners[id] == BattleState.PLAYER:
			return _at(id)
	return super(g, fit)


func _air_target(seen_only := false) -> Vector2i:
	var best := HexMap.NONE
	var top := -INF
	for u in s.side_units(BattleState.PLAYER):
		if seen_only and not c_._seen_by_foe(u.cell):
			continue
		var k := s.map.terrain_key(u.cell)
		var main := r_.is_main(u)
		if main and not r_.ordered(u):        # in its old trenches, dispersed
			continue
		var hit := s._force(2.0 * (f.town_share() if f.is_town(u.cell) else 1.0) * (float(f._f["column"]["bombed"]) if main and k in ["R", "D", "Q", "P"] else 1.0), 10, u)
		var x := minf(hit, u.strength) * 1.2 + (1.5 if hit >= u.strength else 0.0) + (1.2 if main else 0.0) + minf(2.0, _contact(u) * 0.8) + s.rng.randf() * 0.8
		if x > top:
			top = x
			best = u.cell
	return best
