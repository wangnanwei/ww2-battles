extends FriendAI
## Friends in the last battle: after the "history" player of tests/retreat_bot.gd. The columns that have their order
## march off by themselves; the covering brigades hold Songjiang three days, then Qingpu, then the Baihe line; nothing
## is blown up. Unlike the test player no column loses a turn by chance: no chance is drawn here.
## The player's own columns are left where they are; the player marches them.

const LINES := {"songjiang": [Vector2i(13, 25), Vector2i(13, 26), Vector2i(12, 24), Vector2i(15, 24), Vector2i(9, 25), Vector2i(10, 25), Vector2i(13, 24), Vector2i(14, 25), Vector2i(11, 25)],
	"qingpu": [Vector2i(9, 20), Vector2i(11, 18), Vector2i(9, 16), Vector2i(10, 18), Vector2i(8, 18), Vector2i(16, 13), Vector2i(8, 16), Vector2i(12, 18), Vector2i(13, 14), Vector2i(14, 10)],
	"baihe": [Vector2i(9, 9), Vector2i(8, 13), Vector2i(7, 10), Vector2i(10, 9), Vector2i(12, 7), Vector2i(9, 11), Vector2i(13, 6), Vector2i(9, 12), Vector2i(5, 9), Vector2i(12, 6)]}

var r_: RetreatState
var ai: RetreatAI
var _post: Dictionary = {}


func _init(state: BattleState) -> void:
	super(state)
	r_ = state as RetreatState
	ai = RetreatAI.new(r_)


func _plan() -> void:
	_steps.append(_march)
	if ai._seen != r_.version:
		ai._seen = r_.version
		ai._way.clear()
	var line := "songjiang" if s.turn < 9 else "qingpu" if s.turn < 11 else "baihe"
	var men: Array = r_.cover_units().filter(func(u: BattleUnit) -> bool: return u.on_map() and not own.has(u.id))
	_post.clear()
	for c: Vector2i in LINES[line]:
		var best: BattleUnit = null
		for u: BattleUnit in men:
			if best == null or ai._far(u.cell, c) < ai._far(best.cell, c):
				best = u
		if best:
			_post[best.id] = c
			men.erase(best)
	for u: BattleUnit in r_.cover_units():
		if u.on_map() and not own.has(u.id):
			_steps.append(_unit.bind(u))


## One friendly column marches; the player's columns wait for the player.
func _march() -> void:
	if not _do(march_one(false)).is_empty():
		_steps.push_front(_march)


func _unit(u: BattleUnit) -> void:
	if not u.on_map():
		return
	var goal: Vector2i = _post.get(u.id, Vector2i(9, 11) if s.turn < 11 else Vector2i(6, 5))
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
		if r_.withdrawing() and s.map.terrain_key(c) in ["R", "D", "Q"] and near == 0:
			x -= 2.2                 # keep the road clear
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
	elif s.can_build(u) and ai._far(u.cell, goal) <= 3:
		_do(s.build(u))
