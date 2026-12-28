class_name BattleAI
extends RefCounted
## The Japanese side. Works out one action at a time, so that the screen can show each of them.
## It sees the units and works on the map, as the player does. It never reads the player's mines.

const EASY_SLIP := 0.25        ## how often the easy level makes a poor choice
const WEAK_FOE := 5
const CAUTION := 2.0
const INTENT_MAX := 3          ## 【玩法】reconnaissance shows at most so many thrusts
const INTENT_ALONE := 6        ## 【玩法】a single unit on its way counts as a thrust only with at least this strength
const INTENT_ANGLE := 40.0     ## units that come at a place from directions further apart (degrees) are different thrusts
const INTENT_ORDER := ["attack", "night", "counterattack", "gather", "landing"]     ## how soon a kind of thrust strikes

var s: BattleState
var _keep: Array = []           ## places to hold, most important first
var _gates: Array = []          ## the ones that matter most: more men go there, and the ships cover them
var _retake: Array = []         ## lost places that the counter-attack goes for
var _heart := Vector2i.ZERO     ## the counter-attack stays near this cell
var _queue: Array[BattleUnit] = []
var _goal: Dictionary[String, Vector2i] = {}    ## unit id -> cell it should make for
var _guard: Dictionary[String, bool] = {}       ## units that must stay on their place
var _pushing := false
var _blow: Array[BattleUnit] = []                ## attacker and target of the attack that follows the last move
var dry := false                 ## only planning, to see where the enemy means to go: no chance may be drawn


## The computer player that fits this battle: one that defends or one that attacks.
static func for_battle(state: BattleState) -> BattleAI:
	if state is RetreatState:
		return load("res://scripts/core/retreat_ai.gd").new(state)
	if state is CreekState:
		return load("res://scripts/core/creek_ai.gd").new(state)
	return load("res://scripts/core/field_ai.gd").new(state) if state is FieldState else BattleAI.new(state)


func _init(state: BattleState) -> void:
	s = state
	var d: Dictionary = s.enemy_plan()
	_keep = d["keep"]
	_gates = d["gates"]
	_retake = d["retake"]
	_heart = Vector2i(int(d["heart"][0]), int(d["heart"][1]))


func begin() -> void:
	_pushing = s.level != BattleState.Level.EASY and s.counterattack_time()
	_goal.clear()
	_guard.clear()
	_blow.clear()
	_queue = s.side_units(BattleState.ENEMY)
	_assign()
	# units already in contact act first, then those that come up
	_queue.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return _contact(a) > _contact(b))


## What the Japanese mean to do in their next turn, as reconnaissance might make it out: up to three thrusts, the most
## urgent first. Worked out by a fresh computer player that only plans (dry) and draws no chance, so the game goes on exactly as
## without it. Each thrust is {target: cell it makes for, place: name of the place there, from: the middle one of the units'
## cells, cells: their cells, ids, n: units, men: their strength, kind: "attack" (this turn), "night" (an attack in the
## dark), "gather" (comes up and waits for the others), "counterattack" (the defender strikes back), "landing" (just ashore),
## main: the first (what strikes this turn comes first, then the strongest), held: ids of the player's units on or beside the target, held_men}.
static func intentions(state: BattleState) -> Array[Dictionary]:
	var ai := for_battle(state)
	ai.dry = true
	ai.begin()
	return ai.thrusts()


## The plan of this turn as thrusts, see intentions(). Units that hold where they are, go back to their posts or reinforce a
## place of their own are no thrust: only what goes against the player.
func thrusts() -> Array[Dictionary]:
	var by: Dictionary = {}        # place name -> [units with their goal and kind]
	for u in _queue:
		if not u.on_map():
			continue
		var kind := _intent(u)
		if kind == "":
			continue
		var g: Vector2i = _goal[u.id]
		var p := _where(g)
		if not by.has(p["name"]):
			by[p["name"]] = []
		by[p["name"]].append({"u": u, "goal": g, "kind": kind, "place": p})
	var out: Array[Dictionary] = []
	for k: String in by:
		var list: Array = by[k]
		var men := 0
		for e: Dictionary in list:
			men += e["u"].strength
		if list.size() < 2 and men < INTENT_ALONE:
			continue                 # one weak battalion on its way is no thrust
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["u"].strength > b["u"].strength or (a["u"].strength == b["u"].strength and a["u"].id < b["u"].id))
		var groups: Array = []       # units that come from the same side, each group one direction of attack
		for e: Dictionary in list:
			var into: Array = []
			for gr: Array in groups:
				if absf(angle_difference(_bearing(gr[0]), _bearing(e))) <= deg_to_rad(INTENT_ANGLE):
					into = gr
					break
			if into.is_empty():
				groups.append([e])
			else:
				into.append(e)
		for gr: Array in groups:
			var t := _thrust(gr)
			if t["n"] >= 2 or t["men"] >= INTENT_ALONE:
				out.append(t)
	# what strikes in this very turn comes first, then what gathers, then what has only just landed; the stronger first
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: int = INTENT_ORDER.find(a["kind"])
		var rb: int = INTENT_ORDER.find(b["kind"])
		if ra != rb:
			return ra < rb
		return a["men"] > b["men"] or (a["men"] == b["men"] and a["ids"][0] < b["ids"][0]))
	out.resize(mini(out.size(), INTENT_MAX))
	for i in out.size():
		out[i]["main"] = i == 0
	return out


## From which side a unit comes at its goal, as an angle on the map.
func _bearing(e: Dictionary) -> float:
	return (s.map.center(e["u"].cell) - s.map.center(e["goal"])).angle()


func _thrust(gr: Array) -> Dictionary:
	var cells: Array[Vector2i] = []
	var ids: PackedStringArray = []
	var men := 0
	var kinds: Dictionary = {}
	var goals: Dictionary = {}
	for e: Dictionary in gr:
		var u: BattleUnit = e["u"]
		cells.append(u.cell)
		ids.append(u.id)
		men += u.strength
		kinds[e["kind"]] = kinds.get(e["kind"], 0) + u.strength
		goals[e["goal"]] = goals.get(e["goal"], 0) + u.strength
	var kind: String = gr[0]["kind"]
	for k: String in kinds:
		if kinds[k] > kinds[kind]:
			kind = k
	var target: Vector2i = gr[0]["goal"]
	for g: Vector2i in goals:
		if goals[g] > goals[target]:
			target = g
	# the unit that has the others nearest about it stands for where they come from
	var from := cells[0]
	var top := 1 << 20
	for a in cells:
		var d := 0
		for b in cells:
			d += s.map.distance(a, b)
		if d < top:
			top = d
			from = a
	var held: PackedStringArray = []
	var held_men := 0
	for o in s.side_units(BattleState.PLAYER):
		if s.map.distance(o.cell, target) <= 1:
			held.append(o.id)
			held_men += o.strength
	return {"target": target, "place": gr[0]["place"]["name"], "place_cell": gr[0]["place"]["cell"], "from": from, "cells": cells, "ids": ids,
			"n": cells.size(), "men": men, "kind": kind, "main": false, "held": held, "held_men": held_men}


## What a unit is going to do against the player, "" when it is not going against the player at all.
## The defender of the city only ever strikes back: at places it lost, or at weak units during the counter-attack.
func _intent(u: BattleUnit) -> String:
	var g: Vector2i = _goal.get(u.id, u.cell)
	if g == HexMap.NONE or g == u.cell or _guard.has(u.id) or not _threat(g):
		return ""
	return "counterattack"


## Does a unit that makes for this cell go against the player? A place the player holds, a cell with the player's unit on
## it, or a place nobody has made sure of with the player's units beside it.
func _threat(g: Vector2i) -> bool:
	var o := s.unit_at(g)
	if o and o.side == BattleState.PLAYER:
		return true
	var id := s.place_at(g)
	if id != "" and s.owners[id] == BattleState.PLAYER:
		return true
	if id != "" and s.owners[id] == BattleState.ENEMY:
		return false
	return s.side_units(BattleState.PLAYER).any(func(p: BattleUnit) -> bool: return s.map.distance(p.cell, g) <= 1)


## The named place a goal belongs to: the nearest within 3 cells, else the nearest within 7 with "一带" added, else the goal
## itself as "你的阵地".
func _where(g: Vector2i) -> Dictionary:
	var p := _named(g)
	if not p.is_empty():
		return {"name": p["name"], "cell": p["cell"]}
	var near := 8
	for q: Dictionary in s.map.places:
		if q["level"] > 0 and s.map.has_cell(q["cell"]):
			var d := s.map.distance(g, q["cell"])
			if d < near:
				near = d
				p = q
	if not p.is_empty():
		return {"name": p["name"] + "一带", "cell": g}
	return {"name": "你的阵地", "cell": g}


## The named place nearest to a cell, at most 3 cells away.
func _named(c: Vector2i) -> Dictionary:
	var best := {}
	var near := 4
	for p: Dictionary in s.map.places:
		if p["level"] > 0 and s.map.has_cell(p["cell"]):
			var d := s.map.distance(c, p["cell"])
			if d < near:
				near = d
				best = p
	return best


## The next action as a list of events; empty when the turn is over.
## A unit that moves and then attacks gives two actions: the screen must show the walk while nobody has been hit yet.
func next() -> Array[Dictionary]:
	if s.phase != BattleState.Phase.ENEMY:
		return []
	if s.ships_left > 0:
		var c := _ship_target()
		if c != HexMap.NONE:
			return [s.fire_ships(c)]
		s.ships_left = 0
	if not _blow.is_empty():
		var e := s.attack(_blow[0], _blow[1])
		_blow.clear()
		if not e.is_empty():
			return [e]
	while not _queue.is_empty() and s.phase == BattleState.Phase.ENEMY:
		var u: BattleUnit = _queue.pop_front()
		if u.on_map():
			var e := _act(u)
			if not e.is_empty():
				return e
	return []


func _slip() -> bool:
	return not dry and s.level == BattleState.Level.EASY and s.rng.randf() < EASY_SLIP


func _contact(u: BattleUnit) -> int:
	var n := 0
	for c in s.map.neighbors(u.cell):
		var o := s.unit_at(c)
		if o and o.side != u.side:
			n += 1
	return n


# ---- ships: exposed units near the river, crowds, and whoever threatens the two main places

func _ship_target() -> Vector2i:
	var list := s.ship_targets()
	if list.is_empty():
		return HexMap.NONE
	if _slip():
		return list[s.rng.randi() % list.size()].cell
	var best := HexMap.NONE
	var top := -INF
	for u in list:
		# near the river, in the open, close together
		var x: float = (1.0 - s.terrain(u.cell)["cover"] / 100.0) * 3.0 + _friends(u.cell, u.side) * 0.5 - s.map.water_distance(u.cell) * 0.25
		if s.fort_for(u.cell, u.side).is_empty():
			x += 1.0
		if u.is_vehicle() and not s.infantry_beside(u.cell, u.side, u):
			x += 0.8
		if s.near_enemy(u.cell, u.side):      # too close to their own men
			x -= 2.0
		for id: String in _gates:
			var d := s.map.distance(u.cell, _at(id))
			if d <= 2:
				x += 2.0 - d * 0.5
		if x > top:
			top = x
			best = u.cell
	return best


func _friends(c: Vector2i, side: String) -> int:
	var n := 0
	for k in s.map.neighbors(c):
		var o := s.unit_at(k)
		if o and o.side == side:
			n += 1
	return n


func _at(id: String) -> Vector2i:
	return s.map.place(id)["cell"]


# ---- who does what this turn

func _assign() -> void:
	var free: Array[BattleUnit] = []
	for u in _queue:
		free.append(u)
		_goal[u.id] = u.post
	for id: String in _keep:
		var c := _at(id)
		var there := s.unit_at(c)
		if there and there.side == BattleState.ENEMY and not there.is_vehicle():
			_guard[there.id] = true
			free.erase(there)
			continue
		# lost or empty: send whoever is near; the headquarters and the wharf get two
		var want := 2 if id in _gates else 1
		var far := 7 if id in _gates else 3 + (3 if _pushing else 0)
		free.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return s.map.distance(a.cell, c) < s.map.distance(b.cell, c))
		for u: BattleUnit in free.duplicate():
			if want > 0 and s.map.distance(u.cell, c) <= far and (not u.is_vehicle() or s.owners[id] == BattleState.PLAYER):
				_goal[u.id] = c
				free.erase(u)
				want -= 1
	if _pushing:      # one limited counter-attack after the reinforcements of the 18th: first for places that were lost
		_win_back(free)
		var weak := _weakest()
		if weak != HexMap.NONE:
			for u in free:
				if s.map.distance(u.cell, weak) <= 6:
					_goal[u.id] = weak


## Sends up to two units each against the lost places that are nearest to them.
func _win_back(free: Array[BattleUnit]) -> void:
	for id: String in _retake:
		var c := _at(id)
		if s.owners[id] != BattleState.PLAYER:
			continue
		free.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return s.map.distance(a.cell, c) < s.map.distance(b.cell, c))
		var sent := 0
		for u: BattleUnit in free.duplicate():
			if sent < 2 and u.strength > WEAK_FOE and s.map.distance(u.cell, c) <= 8:
				_goal[u.id] = c
				free.erase(u)
				sent += 1


func _weakest() -> Vector2i:
	var best := HexMap.NONE
	var top := -INF
	for u in s.side_units(BattleState.PLAYER):
		var d := s.map.distance(u.cell, _heart)
		var x: float = (10 - u.strength) * 1.0 - d * 1.5 - s.terrain(u.cell)["cover"] * 0.05
		if d <= 7 and x > top:
			top = x
			best = u.cell
	return best


# ---- one unit

func _act(u: BattleUnit) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var slip := _slip()
	var r := s.reach(u)
	var spots: Array[Vector2i] = [u.cell]
	if not _guard.has(u.id) and not slip:
		for c in r:
			if s.can_stop(r, c):
				spots.append(c)
	var from_cell := u.cell
	var best := from_cell
	var foe: BattleUnit = null
	var top := -INF
	for c in spots:
		var place := _place_value(u, c)
		var hit := _best_attack(u, c)
		var x := place + maxf(0.0, hit[1])
		if x > top + 0.001:
			top = x
			best = c
			foe = hit[0] if hit[1] > 0.0 else null
	if best != u.cell:
		var e := s.move(u, best)
		if not e.is_empty():
			out.append(e)
		if u.cell != best:
			return out              # stopped by a mine or destroyed
		if foe and not out.is_empty():
			_blow = [u, foe]
			return out
	if foe and foe.on_map() and s.can_attack(u):
		var e := s.attack(u, foe)
		if not e.is_empty():
			out.append(e)
	return out


## Best opponent from a cell and how good the attack is; at or below zero it is better not to attack.
func _best_attack(u: BattleUnit, c: Vector2i) -> Array:
	var best: BattleUnit = null
	var top := 0.0
	if not s.can_attack(u):
		return [best, top]
	var was := u.cell
	for n in s.map.neighbors(c):
		var o := s.unit_at(n)
		if o == null or o.side == u.side:
			continue
		u.cell = c                  # reckon as if it stood there
		var hit := s._attack_force(u, o)
		var back := s._answer_force(u, o)
		u.cell = was
		var x := hit - back * 0.75 + (3.0 if hit >= o.strength - 0.4 else 0.0) + (10 - o.strength) * 0.12
		if back >= u.strength:
			x -= 4.0
		if o.is_vehicle() and u.is_vehicle():
			x += 0.5
		if _pushing:
			x += 0.5
		# it is the defender: apart from the counter-attack it strikes weak units and those at its gates
		var gate := s.place_at(o.cell) in _keep or _gates.any(func(id: String) -> bool: return s.map.distance(o.cell, _at(id)) <= 1)
		if gate:
			x += 0.8
		elif not _pushing and o.strength > WEAK_FOE:
			x -= CAUTION
		if x > top:
			top = x
			best = o
	return [best, top]


func _place_value(u: BattleUnit, c: Vector2i) -> float:
	var goal := _goal[u.id]
	var x := -0.9 * s.map.distance(c, goal)
	var strayed := s.map.distance(c, u.post) - (3 if not u.is_vehicle() else 5) - (3 if _pushing else 0)
	if goal == u.post and strayed > 0:
		x -= strayed * 2.0          # do not run after the enemy
	x += s.terrain(c)["cover"] * 0.02
	if not s.fort_for(c, u.side).is_empty():
		x += 0.8
	var foes := 0
	for n in s.map.neighbors(c):
		var o := s.unit_at(n)
		if o and o.side != u.side:
			foes += 1
	x -= maxi(0, foes - 1) * 0.7
	if u.strength <= 3 and foes > 0:
		x -= 3.0
	if u.is_vehicle() and not s.infantry_beside(c, u.side, u):
		x -= 1.2
	var id := s.place_at(c)
	if id != "" and s.owners[id] == BattleState.PLAYER:
		x += 4.0
	elif id in _keep and s.unit_at(c) == null and not u.is_vehicle():
		x += 1.0
	return x
