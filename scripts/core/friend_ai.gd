class_name FriendAI
extends RefCounted
## The other Chinese units, when the player commands only one division (Solo). They act at the end of the player's
## turn, before the Japanese, roughly as their divisions did in 1937; the player's own counters are left alone.
## Like BattleAI it works out one step at a time (a unit, a salvo, a column), so that the screen can show each of them.
## The ways of acting follow the "history" players of the tests (tests/bot.gd and the others); those stay as they are.

var s: BattleState
var own: Dictionary = {}                 ## ids of the player's counters: never touched
var _steps: Array[Callable] = []
var _out: Array[Dictionary] = []
var done := 0                            ## everything the friends have done in this game


## The friendly player that fits this battle. `mine`: the ids of the player's own counters.
static func for_battle(state: BattleState, mine: Array) -> FriendAI:
	var path := "res://scripts/core/friend_city.gd"
	if state is RetreatState:
		path = "res://scripts/core/friend_retreat.gd"
	elif state is CreekState:
		path = "res://scripts/core/friend_creek.gd"
	elif state is FieldState:
		path = "res://scripts/core/friend_field.gd"
	var f: FriendAI = load(path).new(state)
	for id: String in mine:
		f.own[id] = true
	return f


func _init(state: BattleState) -> void:
	s = state


## Whether the player gives this unit its orders: the player's own counters, and anything not on the Chinese side.
func commands(u: BattleUnit) -> bool:
	return u == null or u.side != BattleState.PLAYER or own.has(u.id)


## The Chinese units on the map that the computer moves.
func friends() -> Array[BattleUnit]:
	return s.side_units(BattleState.PLAYER).filter(func(u: BattleUnit) -> bool: return not own.has(u.id))


## Plans this turn. Call it once the player is done, while it is still the player's turn.
func begin() -> void:
	_steps.clear()
	_plan()


## What the next step did, already done to the state; empty when the friends are done.
func next() -> Array[Dictionary]:
	while not _steps.is_empty():
		if s.phase != BattleState.Phase.PLAY:
			_steps.clear()
			break
		var f: Callable = _steps.pop_front()
		_out = []
		f.call()
		if not _out.is_empty():
			return _out
	return []


## Plays the whole turn of the friends at once, for tests and automatic games.
func play() -> int:
	begin()
	var n := 0
	while true:
		var l := next()
		if l.is_empty():
			return n
		n += l.size()
	return n


## Fills _steps; each step is a Callable that acts through _do().
func _plan() -> void:
	pass


## Keeps what an action did, for the screen.
func _do(e: Dictionary) -> Dictionary:
	if not e.is_empty():
		_out.append(e)
		done += 1
	return e


## In the last battle: the next column marches, of the player's own (true) or of the friends (false). The others are
## held back meanwhile, so that march_next() passes them by. Empty when none of them can go on.
func march_one(player: bool) -> Dictionary:
	var r := s as RetreatState
	var held: Array[BattleUnit] = []
	for u in r.side_units(BattleState.PLAYER):
		if r.is_main(u) and not u.moved and own.has(u.id) != player:
			u.moved = true
			held.append(u)
	var e := r.march_next()
	for u in held:
		u.moved = false
	return e


## Cells where the unit may end its move, its own cell first.
func _spots(u: BattleUnit) -> Array[Vector2i]:
	var r := s.reach(u)
	var spots: Array[Vector2i] = [u.cell]
	for c in r:
		if s.can_stop(r, c):
			spots.append(c)
	return spots
