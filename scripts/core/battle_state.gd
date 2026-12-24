class_name BattleState
extends RefCounted
## The whole game position and the rules for changing it. No drawing here.
## Every action returns an event (a Dictionary with "k" = kind) that tells the screen what happened.

enum Phase { DEPLOY, PLAY, ENEMY, OVER }
enum Level { EASY, NORMAL, HARD }

const PLAYER := "CN"
const ENEMY := "JP"
const WEAK := 3                ## below this strength a unit that was hit cannot attack until it has rested
const MINE_DAMAGE := 3
const RUIN_AFTER := 3          ## shell hits that turn a lane block into ruins
const SPREAD := 0.1            ## chance part of the damage: 0.9 to 1.1
const BARRICADE := 2
const BLIND := 0.1            ## share of the guns' effect on works when nobody observes the fire
const REST := 1                ## strength regained by a resting unit behind the lines

var map: HexMap
var units: Array[BattleUnit] = []
var owners: Dictionary[String, String] = {}    ## place id -> side, "" if nobody holds it
var objectives: PackedStringArray = []
var days: Array[Dictionary] = []
var ships: Array[Dictionary] = []
var support: Array[Dictionary] = []
var forts: Dictionary[Vector2i, Dictionary] = {}    ## cell -> {hp, max, side, kind, name}
var mines: Dictionary[Vector2i, Dictionary] = {}    ## cell -> {side, known}; known = the player can see it
var shelled: Dictionary[Vector2i, int] = {}
var mines_left := 0
var guns_left := 0             ## heavy artillery shots left this turn
var ships_left := 0
var turn := 1
var turns := 18
var phase := Phase.DEPLOY
var level := Level.NORMAL
var result := ""               ## "" while undecided, else decisive / campaign / partial / near / defeat
var reason := ""
var hold := 0                  ## full turns the wharf has been held
var cut := false               ## the wharf was held long enough
var hq_taken := false
var variant: Dictionary = {}   ## the chosen course of events, from "variants" in the data
var shift := 0                 ## turns by which this course starts before the historical one
var log: Array[Dictionary] = []    ## what the result page tells: {turn, k = "take" / "lost", id, side}
var rng := RandomNumberGenerator.new()
var _rules: Dictionary = {}
var _start_owners: Dictionary[String, String] = {}
var _first_day := 14
var _month := 8
var _zones: PackedStringArray = []
var _by_cell: Dictionary[Vector2i, BattleUnit] = {}
var _undo: Array[Dictionary] = []


static func load_battle(folder: String, p_seed := 0, course := "history") -> BattleState:
	var s := BattleState.new()
	s.map = HexMap.load_file(folder + "/map.json")
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "/units.json"))
	if s.map == null or not d is Dictionary:
		push_error("读不到部队数据：" + folder)
		return null
	if p_seed == 0:
		s.rng.randomize()
	else:
		s.rng.seed = p_seed
	s._rules = d
	s._month = int(d["month"])
	s._zones = PackedStringArray(d["zones"])
	s.objectives = PackedStringArray(d["objectives"])
	s.days.assign(d["days"])
	s.ships.assign(d["ships"])
	s.support.assign(d["support"])
	for u: Dictionary in d["units"]:
		s.units.append(BattleUnit.from_data(u))
	return s if s.use_variant(course) else null


## Sets everything up for one course of events: "history" or a "what if". The dates of the reinforcements stay the same.
func use_variant(id: String) -> bool:
	for v: Dictionary in _rules["variants"]:
		if v["id"] == id:
			variant = v
	if variant.get("id", "") != id:
		return false
	turns = int(variant["turns"])
	_first_day = int(variant["first_day"])
	shift = int(variant["shift"])
	mines_left = int(_rules["player_mines"])
	log.clear()
	for k: String in _rules["owners"]:
		owners[k] = _rules["owners"][k]
	_start_owners = owners.duplicate()
	var late: Dictionary = variant.get("late", {})
	for d: Dictionary in _rules["units"]:
		var u := unit(d["id"])
		var t := int(d["turn"])
		u.turn = int(late[u.id]) if late.has(u.id) else t + shift if t > 1 else t
	forts.clear()
	var gone: Array[Vector2i] = []
	for c: Array in variant.get("no_barricades", []):
		gone.append(_cell(c))
	for f: Dictionary in _rules["forts"]:
		var c := _cell(f["cell"])
		if not c in gone:
			var hp := int(variant.get("fort_hp", {}).get(f["name"], f["hp"]))
			forts[c] = {"hp": hp, "max": hp, "side": ENEMY, "kind": f["kind"], "name": f["name"]}
	restore_deployment()
	return true


func is_hypothesis() -> bool:
	return variant["hypothesis"]


## Turns in which the enemy may counterattack.
func counterattack_time() -> bool:
	var w: Array = _rules["counterattack"]
	return turn >= int(w[0]) + shift and turn <= int(w[1]) + shift


## Are the heavy guns in place yet?
func guns_ready() -> bool:
	return day() >= int(variant.get("guns_from_day", 0))


static func _cell(a: Array) -> Vector2i:
	return Vector2i(int(a[0]), int(a[1]))


# ---- time

func is_night(t := turn) -> bool:
	return t % 2 == 0


func day(t := turn) -> int:
	return _first_day + (t - 1) / 2


func date_text(t := turn) -> String:
	return "%d月%d日　%s" % [_month, day(t), "夜间" if is_night(t) else "白天"]


func day_info(t := turn) -> Dictionary:
	for d in days:
		if int(d["day"]) == day(t):
			return d
	return {}


# ---- looking things up

func unit(id: String) -> BattleUnit:
	for u in units:
		if u.id == id:
			return u
	return null


func unit_at(c: Vector2i) -> BattleUnit:
	return _by_cell.get(c)


func side_units(side: String) -> Array[BattleUnit]:
	return units.filter(func(u: BattleUnit) -> bool: return u.side == side and u.on_map())


func near_enemy(c: Vector2i, side: String) -> bool:
	for n in map.neighbors(c):
		var u: BattleUnit = _by_cell.get(n)
		if u and u.side != side:
			return true
	return false


## Is there infantry of this side next to the cell?
func infantry_beside(c: Vector2i, side: String, except: BattleUnit = null) -> bool:
	for n in map.neighbors(c):
		var u: BattleUnit = _by_cell.get(n)
		if u and u != except and u.side == side and not u.is_vehicle():
			return true
	return false


func full_move(u: BattleUnit) -> int:
	return BattleUnit.KINDS[u.kind]["move"] - (1 if is_night() else 0)


func place_at(c: Vector2i) -> String:
	for id: String in owners:
		if map.place(id)["cell"] == c:
			return id
	return ""


func is_ruin(c: Vector2i) -> bool:
	return shelled.get(c, 0) >= RUIN_AFTER and map.terrain_key(c) == "L"


func terrain(c: Vector2i) -> Dictionary:
	return HexMap.TERRAIN["U"] if is_ruin(c) else map.terrain(c)


func can_enter(c: Vector2i, u: BattleUnit) -> bool:
	return map.has_cell(c) and terrain(c)["vehicle" if u.is_vehicle() else "infantry"] > 0


## Works that still protect whoever of `side` stands there.
func fort_for(c: Vector2i, side: String) -> Dictionary:
	var f: Dictionary = forts.get(c, {})
	return f if not f.is_empty() and f["hp"] > 0 and f["side"] == side else {}


## Who holds the works on a cell, broken or not; "" if there are none.
func fort_side(c: Vector2i) -> String:
	return forts[c]["side"] if forts.has(c) else ""


func enter_cost(c: Vector2i, u: BattleUnit) -> int:
	var cost: int = terrain(c)["vehicle" if u.is_vehicle() else "infantry"]
	var f: Dictionary = forts.get(c, {})
	if cost > 0 and not f.is_empty() and f["kind"] == "barricade" and f["hp"] > 0 and f["side"] != u.side:
		cost += BARRICADE
	return cost


# ---- placing before the battle

func deploy_cells(u: BattleUnit) -> Dictionary[Vector2i, bool]:
	var out: Dictionary[Vector2i, bool] = {}
	if phase != Phase.DEPLOY or u.side != PLAYER or not u.on_map():
		return out
	for y in map.rows:
		for x in map.cols:
			var c := Vector2i(x, y)
			if _zones[y][x] == "C" and can_enter(c, u) and not near_enemy(c, u.side):
				var o := unit_at(c)
				if o == null or (o != u and can_enter(u.cell, o)):
					out[c] = true
	return out


## Puts the unit on the cell; a unit already there changes places with it.
func deploy(u: BattleUnit, c: Vector2i) -> bool:
	if not deploy_cells(u).has(c):
		return false
	var o := unit_at(c)
	var from := u.cell
	_by_cell.erase(from)
	if o:
		o.cell = from
		_by_cell[from] = o
	u.cell = c
	_by_cell[c] = u
	return true


func restore_deployment() -> void:
	_by_cell.clear()
	for u in units:
		u.cell = u.home if u.turn <= 1 else HexMap.NONE
		u.arrived = u.on_map()
		if u.on_map():
			_by_cell[u.cell] = u


func start() -> void:
	phase = Phase.PLAY
	_undo.clear()
	var spots: Array = (_rules["mine_spots"] as Array).duplicate()
	for i in int(_rules["enemy_mines"]):
		var c := _cell(spots.pop_at(rng.randi() % spots.size()))
		mines[c] = {"side": ENEMY, "known": false}
	for u in units:
		if u.on_map():
			_take(u)
	log.clear()
	_refresh(PLAYER)


# ---- moving

## Cells the unit can reach now: cell -> {cost, from, stop}. The unit's own cell is not included.
## Mines that the player has found are avoided. The computer is told nothing about the player's mines.
func reach(u: BattleUnit) -> Dictionary[Vector2i, Dictionary]:
	var out: Dictionary[Vector2i, Dictionary] = {}
	if phase == Phase.DEPLOY or phase == Phase.OVER or not u.on_map() or u.left <= 0 or u.acted:
		return out
	var best: Dictionary[Vector2i, Dictionary] = {u.cell: {"cost": 0, "from": HexMap.NONE, "stop": false}}
	var open: Array[Vector2i] = [u.cell]
	while not open.is_empty():
		var i := 0
		for k in range(1, open.size()):
			if best[open[k]]["cost"] < best[open[i]]["cost"]:
				i = k
		var c: Vector2i = open.pop_at(i)
		if best[c]["stop"]:
			continue
		for n in map.neighbors(c):
			var step := enter_cost(n, u)
			if step == 0:
				continue
			var cost: int = best[c]["cost"] + step
			if cost > u.left or (best.has(n) and best[n]["cost"] <= cost):
				continue
			var o := unit_at(n)
			if o and o.side != u.side:
				continue
			if u.side == PLAYER and mines.has(n) and mines[n]["side"] == ENEMY and mines[n]["known"]:
				continue
			best[n] = {"cost": cost, "from": c, "stop": near_enemy(n, u.side)}
			if not open.has(n):
				open.append(n)
	for c in best:
		if unit_at(c) == null:      # friends may be passed, not joined
			out[c] = best[c]
		elif c != u.cell:
			out[c] = best[c].merged({"through": true})
	return out


func can_stop(r: Dictionary[Vector2i, Dictionary], c: Vector2i) -> bool:
	return r.has(c) and not r[c].has("through")


## The steps to a reachable cell, first the cell the unit stands on.
func path(u: BattleUnit, r: Dictionary[Vector2i, Dictionary], to: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [to]
	while out[0] != u.cell:
		out.push_front(r[out[0]]["from"])
	return out


## Walks to the cell. Event: {k = "move", id, path, mine, hit, dead, found, took}. Empty if not allowed.
func move(u: BattleUnit, to: Vector2i) -> Dictionary:
	var r := reach(u)
	if not can_stop(r, to):
		return {}
	var want := path(u, r, to)
	var before := {"unit": u.id, "cell": u.cell, "left": u.left, "moved": u.moved, "owners": owners.duplicate(), "hq": hq_taken, "log": log.size(),
		"at": to, "works": fort_side(to)}
	var e := {"k": "move", "id": u.id, "path": [u.cell] as Array[Vector2i], "mine": false, "hit": 0, "dead": false, "found": [] as Array[Vector2i], "took": ""}
	var walked: Array[Vector2i] = e["path"]
	_by_cell.erase(u.cell)
	var last_free := 0
	for i in range(1, want.size()):
		var c := want[i]
		var m: Dictionary = mines.get(c, {})
		if u.side == PLAYER and not m.is_empty() and m["side"] == ENEMY and m["known"]:
			break                                   # found while walking: stop in front of it
		walked.append(c)
		if unit_at(c) == null:
			last_free = i
		if not m.is_empty() and m["side"] != u.side:
			mines.erase(c)
			e["mine"] = true
			e["hit"] = mini(MINE_DAMAGE, u.strength)
			break
		if u.side == PLAYER and not u.is_vehicle():
			for n in map.neighbors(c):
				if mines.has(n) and mines[n]["side"] == ENEMY and not mines[n]["known"]:
					mines[n]["known"] = true
					(e["found"] as Array[Vector2i]).append(n)
	walked.resize(last_free + 1)                    # never ends on a friend's cell
	u.cell = walked[-1]
	_by_cell[u.cell] = u
	u.moved = true
	if e["mine"]:
		_hurt(u, e["hit"])
		e["dead"] = u.strength <= 0
	u.left = 0 if u.cell != to or r[to]["stop"] or e["mine"] else u.left - int(r[to]["cost"])
	if u.side == PLAYER:
		if e["mine"] or not (e["found"] as Array).is_empty():
			_undo.clear()
		else:
			_undo.append(before)
	if u.strength > 0:
		e["took"] = _take(u)
	_check_end()
	return e


func can_undo() -> bool:
	return phase == Phase.PLAY and not _undo.is_empty()


func undo() -> BattleUnit:
	if not can_undo():
		return null
	var d: Dictionary = _undo.pop_back()
	var u := unit(d["unit"])
	_by_cell.erase(u.cell)
	u.cell = d["cell"]
	u.left = d["left"]
	u.moved = d["moved"]
	hq_taken = d["hq"]
	log.resize(d["log"])
	if d["works"] != "":            # works on the cell go back to whoever held them
		forts[d["at"]]["side"] = d["works"]
	_by_cell[u.cell] = u
	owners.assign(d["owners"])
	return u


func _take(u: BattleUnit) -> String:
	var f: Dictionary = forts.get(u.cell, {})
	if not f.is_empty():
		f["side"] = u.side
	var id := place_at(u.cell)
	if id == "" or owners[id] == u.side:
		return ""
	owners[id] = u.side
	log.append({"turn": turn, "k": "take", "id": id, "side": u.side})
	if id == _rules["victory"]["hq"] and u.side == PLAYER:
		hq_taken = true
	return id


# ---- fighting

## Damage before chance. The defender's works halve it; a vehicle without infantry beside it takes half as much again.
func _force(base: float, strength: int, target: BattleUnit, cover_share := 1.0) -> float:
	var x: float = base * strength / 10.0 * (1.0 - terrain(target.cell)["cover"] / 100.0 * cover_share)
	if not fort_for(target.cell, target.side).is_empty():
		x *= 0.5
	if target.is_vehicle() and not infantry_beside(target.cell, target.side, target):
		x *= 1.5
	return x


func _roll(x: float) -> int:
	return maxi(1, roundi(x * rng.randf_range(1.0 - SPREAD, 1.0 + SPREAD)))


func _range(x: float, cap: int) -> Array[int]:
	return [mini(cap, maxi(1, roundi(x * (1.0 - SPREAD)))), mini(cap, maxi(1, roundi(x * (1.0 + SPREAD))))]


## The attacker has left its cover, so its own ground helps it only half as much.
func _attack_force(u: BattleUnit, o: BattleUnit) -> float:
	return _force(u.power_against(o), u.strength, o)


func _answer_force(u: BattleUnit, o: BattleUnit) -> float:
	return _force(o.power_against(u), o.strength, u, 0.5)


func can_attack(u: BattleUnit) -> bool:
	return u.on_map() and not u.acted and not u.tired and u.side == (PLAYER if phase == Phase.PLAY else ENEMY if phase == Phase.ENEMY else "")


func targets(u: BattleUnit) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	if can_attack(u):
		for n in map.neighbors(u.cell):
			var o := unit_at(n)
			if o and o.side != u.side:
				out.append(o)
	return out


## What an attack would do: {hit = [least, most], back = [least, most], fort = [least, most] works lost}.
func forecast(u: BattleUnit, o: BattleUnit) -> Dictionary:
	var f := fort_for(o.cell, o.side)
	return {"hit": _range(_attack_force(u, o), _most(o)), "back": _range(_answer_force(u, o), _most(u)),
		"fort": _fort_range(o.cell, f, BattleUnit.KINDS[u.kind]["fort"] * u.strength / 10.0)}


## Event: {k = "attack", id, target, at, hit, back, fort, broke, dead, lost}
func attack(u: BattleUnit, o: BattleUnit) -> Dictionary:
	if not o in targets(u):
		return {}
	var hit := mini(_most(o), _roll(_attack_force(u, o)))
	var back := mini(_most(u), _roll(_answer_force(u, o)))
	var e := {"k": "attack", "id": u.id, "target": o.id, "from": u.cell, "at": o.cell, "hit": hit, "back": back}
	e.merge(_hit_fort(o.cell, o.side, BattleUnit.KINDS[u.kind]["fort"] * u.strength / 10.0))
	u.acted = true
	u.left = 0
	_undo.clear()
	_hurt(o, hit)
	_hurt(u, back)
	e["dead"] = o.strength <= 0
	e["lost"] = u.strength <= 0
	_check_end()
	return e


func _hurt(u: BattleUnit, n: int) -> void:
	u.strength = maxi(0, u.strength - n)
	if u.strength < WEAK:
		u.tired = true
	if u.strength <= 0:
		log.append({"turn": turn, "k": "lost", "id": u.id, "side": u.side})
		_by_cell.erase(u.cell)
		u.cell = HexMap.NONE


## Concrete is hard to break: the ground's cover protects the works too, and a hit may do nothing.
func _fort_force(c: Vector2i, force: float) -> float:
	return force * (1.0 - terrain(c)["cover"] / 100.0)


func _fort_range(c: Vector2i, f: Dictionary, force: float) -> Array[int]:
	if f.is_empty():
		return [0, 0]
	var x := _fort_force(c, force)
	return [mini(f["hp"], floori(x * (1.0 - SPREAD))), mini(f["hp"], ceili(x * (1.0 + SPREAD)))]


## While a strongpoint stands, its garrison can be worn down but not wiped out.
func _sheltered(o: BattleUnit) -> bool:
	var f := fort_for(o.cell, o.side)
	return not f.is_empty() and f["kind"] == "fort"


## The most the unit can lose at once.
func _most(o: BattleUnit) -> int:
	return o.strength - 1 if _sheltered(o) else o.strength


func _hit_fort(c: Vector2i, side: String, force: float) -> Dictionary:
	var f := fort_for(c, side)
	if f.is_empty():
		return {"fort": 0, "broke": false}
	var n := mini(f["hp"], floori(_fort_force(c, force) * rng.randf_range(1.0 - SPREAD, 1.0 + SPREAD) + rng.randf()))
	f["hp"] -= n
	return {"fort": n, "broke": f["hp"] <= 0}


# ---- guns that are not on the map

## Cells the heavy artillery may fire at: enemy units and enemy works.
func gun_targets() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if phase != Phase.PLAY or guns_left <= 0:
		return out
	for u in side_units(ENEMY):
		if map.can_shell(u.cell):
			out.append(u.cell)
	for c in forts:
		if not c in out and unit_at(c) == null and not fort_for(c, ENEMY).is_empty():
			out.append(c)
	return out


func observed(c: Vector2i) -> bool:
	return infantry_beside(c, PLAYER)


func gun_forecast(c: Vector2i) -> Dictionary:
	var share := 1.0 if observed(c) else 0.5
	var o := unit_at(c)
	var g: Dictionary = _rules["artillery"]
	var f := fort_for(c, ENEMY)
	return {"hit": _range(_force(g["armor" if o.is_vehicle() else "soft"] * share, 10, o), _most(o)) if o else [0, 0],
		"fort": _fort_range(c, f, g["fort"] * (1.0 if share == 1.0 else BLIND)), "observed": share == 1.0}


## Event: {k = "guns", at, target, hit, fort, broke, ruin, observed, dead}
func fire_guns(c: Vector2i) -> Dictionary:
	if not c in gun_targets():
		return {}
	guns_left -= 1
	_undo.clear()
	var share := 1.0 if observed(c) else 0.5
	var e := _shell("guns", c, _rules["artillery"], share, _rules["artillery"]["fort"] * (1.0 if share == 1.0 else BLIND))
	e["observed"] = share == 1.0
	_check_end()
	return e


func _shell(kind: String, c: Vector2i, g: Dictionary, share: float, fort_force: float) -> Dictionary:
	var o := unit_at(c)
	var e := {"k": kind, "at": c, "target": o.id if o else "", "hit": 0, "dead": false, "fort": 0, "broke": false}
	if o:
		e["hit"] = mini(_most(o), _roll(_force(g["armor" if o.is_vehicle() else "soft"] * share, 10, o)))
	if fort_force > 0:
		e.merge(_hit_fort(c, ENEMY, fort_force), true)
	if o:
		_hurt(o, e["hit"])
		e["dead"] = o.strength <= 0
	var was := is_ruin(c)
	shelled[c] = shelled.get(c, 0) + 1
	e["ruin"] = is_ruin(c) and not was
	return e


## Player units the ships can reach: at most 8 cells from the river.
func ship_targets() -> Array[BattleUnit]:
	return side_units(PLAYER).filter(func(u: BattleUnit) -> bool: return in_ship_range(u.cell))


func in_ship_range(c: Vector2i) -> bool:
	return map.water_distance(c) <= int(_rules["naval"]["range"]) and map.can_shell(c)


func fire_ships(c: Vector2i) -> Dictionary:
	var o := unit_at(c)
	if phase != Phase.ENEMY or ships_left <= 0 or o == null or o.side != PLAYER or not in_ship_range(c):
		return {}
	ships_left -= 1
	var e := _shell("ships", c, _rules["naval"], 0.5 if is_night() else 1.0, 0.0)
	_check_end()
	return e


func ship_shots() -> int:
	return int(_rules["naval"]["night" if is_night() else "day"]) + (1 if level == Level.HARD and not is_night() else 0)


# ---- engineers' work, done by infantry instead of an attack

func can_work(u: BattleUnit) -> bool:
	return u.on_map() and not u.is_vehicle() and not u.acted and phase == Phase.PLAY and u.side == PLAYER


func can_build(u: BattleUnit) -> bool:
	return can_work(u) and fort_for(u.cell, u.side).is_empty()


func build(u: BattleUnit) -> Dictionary:
	if not can_build(u):
		return {}
	forts[u.cell] = {"hp": BARRICADE, "max": BARRICADE, "side": u.side, "kind": "barricade", "name": "街垒"}
	_worked(u)
	return {"k": "build", "id": u.id, "at": u.cell}


func mine_cells(u: BattleUnit) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if can_work(u) and mines_left > 0:
		for n in map.neighbors(u.cell):
			# a hidden enemy mine must not show itself by the cell being refused
			if unit_at(n) == null and not (mines.has(n) and mines[n]["known"]) and map.can_enter(n, HexMap.Mover.INFANTRY):
				out.append(n)
	return out


## A hidden enemy mine on the cell is found by the party that comes to lay one.
func lay_mine(u: BattleUnit, c: Vector2i) -> Dictionary:
	if not c in mine_cells(u):
		return {}
	_worked(u)
	if mines.has(c):
		mines[c]["known"] = true
		return {"k": "lay", "id": u.id, "at": c, "met": true}
	mines[c] = {"side": PLAYER, "known": true}
	mines_left -= 1
	return {"k": "lay", "id": u.id, "at": c, "met": false}


func sweep_cells(u: BattleUnit) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if can_work(u):
		for n in map.neighbors(u.cell):
			if mines.has(n) and mines[n]["side"] == ENEMY and mines[n]["known"]:
				out.append(n)
	return out


func sweep(u: BattleUnit, c: Vector2i) -> Dictionary:
	if not c in sweep_cells(u):
		return {}
	mines.erase(c)
	_worked(u)
	return {"k": "sweep", "id": u.id, "at": c}


func _worked(u: BattleUnit) -> void:
	u.acted = true
	u.left = 0
	_undo.clear()


# ---- turns

## Player units that have done nothing yet and still could.
func waiting() -> Array[BattleUnit]:
	return side_units(PLAYER).filter(func(u: BattleUnit) -> bool:
		return phase == Phase.PLAY and not u.acted and not u.moved)


func _refresh(side: String) -> void:
	for u in units:
		if u.side == side and u.on_map():
			u.left = full_move(u)
			u.acted = false
			u.moved = false
	if side == PLAYER:
		guns_left = int(_rules["artillery"]["night" if is_night() else "day"]) if guns_ready() else 0
	else:
		ships_left = ship_shots()


## A unit that kept still, away from the enemy, recovers and may attack again.
func _rest(side: String) -> void:
	for u in side_units(side):
		if not u.moved and not u.acted and not near_enemy(u.cell, side):
			# replacements reach units behind the front, and on the Japanese side the garrisons of the strongpoints
			if u.strength < u.full_strength and (side == PLAYER or _sheltered(u)):
				u.strength = mini(u.full_strength, u.strength + REST)
			u.tired = false


## The player is done; the computer moves next.
func end_turn() -> void:
	if phase != Phase.PLAY:
		return
	_undo.clear()
	_rest(PLAYER)
	phase = Phase.ENEMY
	_refresh(ENEMY)


## The computer is done. Starts the next turn and returns the units that arrive.
func finish_enemy() -> Array[BattleUnit]:
	var come: Array[BattleUnit] = []
	if phase != Phase.ENEMY:
		return come
	_rest(ENEMY)
	var v: Dictionary = _rules["victory"]
	hold = hold + 1 if owners[v["wharf"]] == PLAYER else 0
	if hold >= int(v["hold"]):
		cut = true
	if turn >= turns:
		_finish()
		return come
	turn += 1
	for u in units:
		if u.turn != turn or u.arrived or u.cancelled:
			continue
		if u.need != "" and owners[u.need] != u.side:
			u.cancelled = true
			continue
		var c := _free_cell(u)
		if c != HexMap.NONE:
			u.cell = c
			u.arrived = true
			_by_cell[c] = u
			_take(u)
			come.append(u)
	phase = Phase.PLAY
	_refresh(PLAYER)
	return come


## Nearest cell to its entry where the unit may stand.
func _free_cell(u: BattleUnit) -> Vector2i:
	var seen: Dictionary[Vector2i, bool] = {u.home: true}
	var queue: Array[Vector2i] = [u.home]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		var m: Dictionary = mines.get(c, {})
		if can_enter(c, u) and unit_at(c) == null and not near_enemy(c, u.side) and (m.is_empty() or m["side"] == u.side):
			return c
		for n in map.neighbors(c):
			if not seen.has(n) and map.can_enter(n, HexMap.Mover.INFANTRY):
				seen[n] = true
				queue.append(n)
	return HexMap.NONE


# ---- winning and losing

func losses(side: String) -> int:
	var n := 0
	for u in units:
		if u.side == side and u.arrived:
			n += u.full_strength - u.strength
	return n


## Everything the side has or will get in this chapter.
func total(side: String) -> int:
	var n := 0
	for u in units:
		if u.side == side:
			n += u.full_strength
	return n


## The lesser strongpoints the player holds: [all, those that were Japanese at the start]
func minor_held() -> Array[int]:
	var n := 0
	var j := 0
	for id: String in _rules["victory"]["minor"]:
		if owners[id] == PLAYER:
			n += 1
			if _start_owners[id] == ENEMY:
				j += 1
	return [n, j]


func _check_end() -> void:
	if phase == Phase.OVER or phase == Phase.DEPLOY:
		return
	var v: Dictionary = _rules["victory"]
	if owners[v["hq"]] == PLAYER and owners[v["wharf"]] == PLAYER:
		_end("decisive", "攻下陆战队司令部，并占领汇山码头。")
	elif owners[v["lose"]] == ENEMY:
		_lose("上海北站被日军占领。")
	elif losses(PLAYER) > total(PLAYER) * float(v["loss_limit"]):
		_lose("损失超过总兵力的60%。")


## The battle ends here. A campaign victory already won is kept.
func _lose(why: String) -> void:
	if cut or hq_taken:
		_end("campaign", "%s后来%s" % ["守住过汇山码头，切断了虹口和杨树浦。" if cut else "攻下过陆战队司令部。", why])
	else:
		_end("defeat", why)


## After a campaign victory the player may stop here instead of fighting on.
func can_stop_here() -> bool:
	return phase == Phase.PLAY and (cut or hq_taken)


func stop_here() -> void:
	if can_stop_here():
		_finish()


## The last turn is over, or the player chooses to stop.
func _finish() -> void:
	_check_end()
	if phase == Phase.OVER:
		return
	var v: Dictionary = _rules["victory"]
	var m := minor_held()
	var wharf := owners[v["wharf"]] == PLAYER      # taken, but not long enough to count as cut off
	var but := "汇山码头也在手里，但没有守满%d个回合。" % int(v["hold"]) if wharf else "但没有拿下司令部和码头。"
	if cut:
		_end("campaign", "占领并守住汇山码头，切断了虹口和杨树浦。")
	elif hq_taken:
		_end("campaign", "攻下了陆战队司令部。")
	elif m[0] >= int(v["minor_need"]) and m[1] >= int(v["minor_enemy_need"]):
		_end("partial", "占领了%d处要点，%s" % [m[0], but])
	elif m[0] > 0:
		_end("near", "占领了%d处要点，%s" % [m[0], but])
	elif wharf:
		_end("near", "占领了汇山码头，但没有守满%d个回合。" % int(v["hold"]))
	else:
		_end("defeat", "没有占领任何一处要点。")


func _end(r: String, why: String) -> void:
	result = r
	reason = why
	phase = Phase.OVER
	_undo.clear()


# ---- saving

func to_dict() -> Dictionary:
	var list := {}
	for u in units:
		list[u.id] = [u.cell.x, u.cell.y, u.strength, u.left, int(u.acted), int(u.moved), int(u.tired), int(u.arrived), int(u.cancelled)]
	var f := []
	for c in forts:
		f.append([c.x, c.y, forts[c]["hp"], forts[c]["max"], forts[c]["side"], forts[c]["kind"], forts[c]["name"]])
	var m := []
	for c in mines:
		m.append([c.x, c.y, mines[c]["side"], int(mines[c]["known"])])
	var h := []
	for c in shelled:
		h.append([c.x, c.y, shelled[c]])
	return {"version": 2, "variant": variant["id"], "log": log.duplicate(true), "turn": turn, "phase": phase, "level": level, "owners": owners.duplicate(), "units": list, "forts": f, "mines": m, "shelled": h,
		"numbers": [mines_left, guns_left, ships_left, hold, int(cut), int(hq_taken)], "result": result, "reason": reason, "seed": str(rng.seed), "rng": str(rng.state)}


## Can this be a position of this battle? Files may be damaged or changed by hand, and a bad one must leave everything as it is.
func _fits(d: Dictionary) -> bool:
	for k: String in ["version", "turn", "phase", "level"]:
		if not _row([d.get(k)], "n"):
			return false
	for k: String in ["result", "reason", "seed", "rng"]:
		if not d.get(k) is String:
			return false
	var course: Variant = d.get("variant", "history")
	var plan: Array = (_rules["variants"] as Array).filter(func(v: Dictionary) -> bool: return course is String and v["id"] == course)
	if int(d["version"]) != 2 or plan.is_empty() or int(d["turn"]) < 1 or int(d["turn"]) > int(plan[0]["turns"]):
		return false
	if not int(d["phase"]) in [Phase.DEPLOY, Phase.PLAY, Phase.OVER] or not int(d["level"]) in Level.values():
		return false
	if int(d["phase"]) == Phase.OVER and not d["result"] in ["decisive", "campaign", "partial", "near", "defeat"]:
		return false
	if not d.get("units") is Dictionary or not d.get("owners") is Dictionary or not _row(d.get("numbers"), "nnnnnn"):
		return false
	var seen: Array[Vector2i] = []
	for u in units:
		var v: Variant = d["units"].get(u.id)
		if not _row(v, "nnnnnnnnn"):
			return false
		var c := _cell(v)
		if c != HexMap.NONE and (c in seen or not map.can_enter(c, HexMap.Mover.INFANTRY) or int(v[2]) < 1):
			return false
		seen.append(c)
	for id: String in owners:
		if not d["owners"].get(id) in [PLAYER, ENEMY, ""]:
			return false
	for k: Array in [["forts", "nnnnsss"], ["mines", "nnsn"], ["shelled", "nnn"]]:
		if not d.get(k[0]) is Array:
			return false
		for r: Variant in d[k[0]]:
			if not _row(r, k[1]) or not map.has_cell(_cell(r)):
				return false
	if not d.get("log", []) is Array:
		return false
	for e: Variant in d.get("log", []):
		if not e is Dictionary or not _row([e.get("turn"), e.get("k"), e.get("id"), e.get("side")], "nsss"):
			return false
		if not e["side"] in [PLAYER, ENEMY] or not (owners.has(e["id"]) if e["k"] == "take" else unit(e["id"]) != null):
			return false
	return true


## Is this a list with a number for every "n" and a text for every "s"?
static func _row(a: Variant, kinds: String) -> bool:
	if not a is Array or a.size() != kinds.length():
		return false
	for i in kinds.length():
		if not (a[i] is String if kinds[i] == "s" else a[i] is int or a[i] is float):
			return false
	return true


## Reads a position made by to_dict (also after a trip through JSON). False if it does not fit this battle.
func from_dict(d: Dictionary) -> bool:
	if not _fits(d) or not use_variant(d.get("variant", "history")):     # games saved before there was a choice are historical
		return false
	for e: Dictionary in d.get("log", []):
		log.append({"turn": int(e["turn"]), "k": e["k"], "id": e["id"], "side": e["side"]})
	turn = int(d["turn"])
	phase = int(d["phase"]) as Phase
	level = int(d["level"]) as Level
	result = d["result"]
	reason = d["reason"]
	for k: String in owners:
		owners[k] = d["owners"][k]
	_by_cell.clear()
	_undo.clear()
	forts.clear()
	mines.clear()
	shelled.clear()
	for u in units:
		var v: Array = d["units"][u.id]
		u.cell = _cell(v)
		u.strength = int(v[2])
		u.left = int(v[3])
		u.acted = int(v[4]) == 1
		u.moved = int(v[5]) == 1
		u.tired = int(v[6]) == 1
		u.arrived = int(v[7]) == 1
		u.cancelled = int(v[8]) == 1
		if u.on_map():
			_by_cell[u.cell] = u
	for f: Array in d["forts"]:
		forts[_cell(f)] = {"hp": int(f[2]), "max": int(f[3]), "side": f[4], "kind": f[5], "name": f[6]}
	for m: Array in d["mines"]:
		mines[_cell(m)] = {"side": m[2], "known": int(m[3]) == 1}
	for h: Array in d["shelled"]:
		shelled[_cell(h)] = int(h[2])
	var n: Array = d["numbers"]
	mines_left = int(n[0])
	guns_left = int(n[1])
	ships_left = int(n[2])
	hold = int(n[3])
	cut = int(n[4]) == 1
	hq_taken = int(n[5]) == 1
	rng.seed = (d["seed"] as String).to_int()
	rng.state = (d["rng"] as String).to_int()
	return true
