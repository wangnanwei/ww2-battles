class_name BattleState
extends RefCounted
## The whole game position and the rules for changing it. No drawing here.
## Every action returns an event (a Dictionary with "k" = kind) that tells the screen what happened.

enum Phase { DEPLOY, PLAY, ENEMY, OVER }
enum Level { EASY, NORMAL, HARD }

const FIRST := "shanghai_1937"       ## battle of the saved games that do not name one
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
var marks: Dictionary[String, bool] = {}       ## what the player has achieved once and for all, from "victory" in the data
var held: Dictionary[String, int] = {}         ## mark id -> full turns its place has been held without a break
var battle := ""               ## name of the folder with the data
var texts: Dictionary = {}     ## words that belong to this battle only
var variant: Dictionary = {}   ## the chosen course of events, from "variants" in the data
var shift := 0                 ## turns by which this course starts before the historical one
var log: Array[Dictionary] = []    ## what the result page tells: {turn, k = "take" / "lost", id, side}
var veterans: Dictionary = {}      ## unit id -> points of strength more (or less) than in the data: what the battle before left
var rng := RandomNumberGenerator.new()
var choices := Choices.new()    ## battlefield choices: battles/<battle>/events.json, scripts/core/choices.gd
var _rules: Dictionary = {}
var _start_owners: Dictionary[String, String] = {}
var _first_day := 14
var _month := 8
var _year := 1937
var _zones: PackedStringArray = []
var _by_cell: Dictionary[Vector2i, BattleUnit] = {}
var _undo: Array[Dictionary] = []


static func load_battle(folder: String, p_seed := 0, course := "history") -> BattleState:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "/units.json"))
	var s: BattleState = load("res://scripts/core/%s_state.gd" % d["rules"]).new() if d is Dictionary and d.get("rules", "") in ["field", "creek", "retreat"] else BattleState.new()
	s.map = HexMap.load_file(folder + "/map.json")
	if s.map == null or not d is Dictionary:
		push_error("读不到部队数据：" + folder)
		return null
	if p_seed == 0:
		s.rng.randomize()
	else:
		s.rng.seed = p_seed
	var t: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "/texts.json"))
	if not t is Dictionary:
		push_error("读不到文字：" + folder)
		return null
	s.battle = folder.get_file()
	s.texts = t
	s._rules = d
	s._month = int(d["month"])
	s._year = int(t["year"])
	s._zones = PackedStringArray(d["zones"])
	s.objectives = PackedStringArray(d["objectives"])
	s.days.assign(d["days"])
	s.ships.assign(d["ships"])
	s.support.assign(d["support"])
	for u: Dictionary in d["units"]:
		s.units.append(BattleUnit.from_data(u))
	s._armies(folder.get_base_dir() + "/armies.json")
	s._tactics_from(folder.get_base_dir() + "/skills.json")
	s._plan_from(folder.get_base_dir() + "/plan.json")
	s.choices.read(folder)
	return s if s.use_variant(course) else null


## Which army each unit belonged to, and what it was good at. Only the Chinese side's ratings change the fighting:
## the Japanese strength is already in the rules of each battle.
func _armies(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		return
	var mine: Dictionary = d["units"].get(battle, {})
	for u in units:
		if not mine.has(u.id):
			continue
		var m: Dictionary = mine[u.id]
		var a: Dictionary = d["armies"][m["army"]]
		u.army = m["army"]
		u.army_name = a["name"]
		u.good = m.get("good", a.get("good", ""))
		u.weak = m.get("weak", a.get("weak", ""))
		u.why = m.get("why", "")
		if u.side == PLAYER:
			u.fire = int(a["fire"])
			u.hold = int(a["hold"])
			u.speed = int(a["move"])
			u.night = int(a["night"])
	# the ratings tell the Chinese units apart within one battle; the battle as a whole stays as it was tuned
	var mine_side := units.filter(func(u: BattleUnit) -> bool: return u.side == PLAYER)
	for k: String in ["fire", "hold", "night"]:
		_mean[k] = mine_side.reduce(func(t: float, u: BattleUnit) -> float: return t + u.get(k), 0.0) / maxi(1, mine_side.size())


## Every unit fights as an ordinary one: for tests of the other rules.
func plain_armies() -> void:
	for u in units:
		u.fire = 2
		u.hold = 2
		u.night = 2
	_mean = {"fire": 2.0, "hold": 2.0, "night": 2.0}


const SKILL := 0.08            ## one step of a rating, up or down
var _mean := {"fire": 2.0, "hold": 2.0, "night": 2.0}    ## the Chinese average in this battle


## The unit's own weight in a fight: firepower, and by night its skill in the dark.
func skill(u: BattleUnit) -> float:
	if u.side != PLAYER:
		return choices.fire(self, u)
	var m: float = (1.0 + SKILL * (u.fire - float(_mean["fire"]))) * choices.fire(self, u)
	return m * (1.0 + SKILL * (u.night - float(_mean["night"]))) if is_night() else m


## Share of the damage that a unit takes.
func toughness(u: BattleUnit) -> float:
	return (1.0 if u.side != PLAYER else 1.0 - SKILL * (u.hold - float(_mean["hold"]))) * choices.hold(self, u)


func move_bonus(u: BattleUnit) -> int:
	return 0          # tried +1 for the fast armies: it upset the third battle, so speed is only told, not counted


## Sets everything up for one course of events: "history" or a "what if". The dates of the reinforcements stay the same.
func use_variant(id: String) -> bool:
	for v: Dictionary in _rules["variants"]:
		if v["id"] == id:
			variant = v.duplicate(true)     # a choice in the battle may change it
	if variant.get("id", "") != id:
		return false
	turns = int(variant["turns"])
	choices.clear(self)
	_first_day = int(variant["first_day"])
	shift = int(variant["shift"])
	mines_left = int(_rules["player_mines"])
	_reset_tactics()
	_reset_plan()
	log.clear()
	marks.clear()
	held.clear()
	for m: Dictionary in _rules["victory"]["marks"]:
		marks[m["id"]] = false
		if m.has("turns"):
			held[m["id"]] = 0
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
			forts[c] = {"hp": hp, "max": hp, "side": f.get("side", ENEMY), "kind": f["kind"], "name": f["name"]}
	restore_deployment()
	return true


func is_hypothesis() -> bool:
	return variant["hypothesis"]


## Turns in which the enemy may counterattack.
func counterattack_time() -> bool:
	var w: Array = _rules["counterattack"]
	return turn >= int(w[0]) + shift and turn <= int(w[1]) + shift


## What the computer player is to do in this battle.
func enemy_plan() -> Dictionary:
	return _rules["ai"]


## Are the heavy guns in place yet?
func guns_ready() -> bool:
	return date() >= _month * 100 + int(variant.get("guns_from_day", 0))


static func _cell(a: Array) -> Vector2i:
	return Vector2i(int(a[0]), int(a[1]))


# ---- time

func is_night(t := turn) -> bool:
	return t % 2 == 0


## Month and day in one number, 814 for the 14th of August, so that dates can be compared.
func date(t := turn) -> int:
	return _date_from(_first_day, t)


## The date of turn `t` in the historical course, whatever course this game takes: for comparing a game with 1937.
func history_date(t: int) -> int:
	for v: Dictionary in _rules["variants"]:
		if v["id"] == "history":
			return _date_from(int(v["first_day"]), t)
	return date(t)


func _date_from(first: int, t: int) -> int:
	var d := first + (t - 1) / 2 + (int(_rules["pause"]["days"]) if _rules.has("pause") and t > int(_rules["pause"]["after"]) else 0)
	var m := _month
	while d > _days_in(m):
		d -= _days_in(m)
		m += 1
	return m * 100 + d


func _days_in(month: int) -> int:
	return 30 if month in [4, 6, 9, 11] else 31 if month != 2 else 29 if _year % 4 == 0 else 28


func day(t := turn) -> int:
	return date(t) % 100


func date_text(t := turn) -> String:
	return "%d月%d日　%s" % [date(t) / 100, day(t), "夜间" if is_night(t) else "白天"]


## How a day is called in tables: without the month while the battle stays in one.
func day_text(t := turn) -> String:
	return "%d日" % day(t) if date(1) / 100 == date(turns) / 100 else "%d月%d日" % [date(t) / 100, day(t)]


## Name of a day in the data: "14" in the first month, later "9-2".
func day_key(t := turn) -> String:
	return str(day(t)) if date(t) / 100 == _month else "%d-%d" % [date(t) / 100, day(t)]


func day_info(t := turn) -> Dictionary:
	for d in days:
		if int(d.get("month", _month)) * 100 + int(d["day"]) == date(t):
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
	return BattleUnit.KINDS[u.kind]["move"] - (1 if is_night() else 0) + move_bonus(u)


func place_at(c: Vector2i) -> String:
	for id: String in owners:
		if map.place(id)["cell"] == c:
			return id
	return ""


func is_ruin(c: Vector2i) -> bool:
	return shelled.get(c, 0) >= RUIN_AFTER and map.terrain_key(c) == "L"


func terrain(c: Vector2i) -> Dictionary:
	return map.types["U"] if is_ruin(c) else map.terrain(c)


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
			if _zones[y][x] == u.zone and can_enter(c, u) and not near_enemy(c, u.side):
				var o := unit_at(c)
				if o == null or (o != u and o.zone == u.zone and can_enter(u.cell, o)):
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


## Sets a unit down anywhere, or takes it off the map with NONE, outside the rules: for the history film only.
func put(u: BattleUnit, c: Vector2i) -> void:
	if _by_cell.get(u.cell) == u:
		_by_cell.erase(u.cell)
	u.cell = c
	if c != HexMap.NONE:
		_by_cell[c] = u


func restore_deployment() -> void:
	_by_cell.clear()
	for u in units:
		u.cell = u.home if u.turn <= 1 else HexMap.NONE
		u.arrived = u.on_map()
		if u.on_map():
			_by_cell[u.cell] = u


func start() -> void:
	_hold_reserve()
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
	choices.begin_turn(self)


# ---- moving

## Cells the unit can reach now: cell -> {cost, from, stop}. The unit's own cell is not included.
## Mines that the player has found are avoided. The computer is told nothing about the player's mines.
func reach(u: BattleUnit) -> Dictionary[Vector2i, Dictionary]:
	var out: Dictionary[Vector2i, Dictionary] = {}
	if phase == Phase.DEPLOY or phase == Phase.OVER or not u.on_map() or u.left <= 0 or u.acted or choices.stays(self, u):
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
	var before := {"unit": u.id, "cell": u.cell, "left": u.left, "moved": u.moved, "owners": owners.duplicate(), "marks": marks.duplicate(), "log": log.size(),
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


## How many moves of this turn can still be taken back, the last first.
func undo_steps() -> int:
	return _undo.size() if can_undo() else 0


func undo() -> BattleUnit:
	if not can_undo():
		return null
	var d: Dictionary = _undo.pop_back()
	var u := unit(d["unit"])
	_by_cell.erase(u.cell)
	u.cell = d["cell"]
	u.left = d["left"]
	u.moved = d["moved"]
	marks.assign(d["marks"])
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
	for m: Dictionary in _rules["victory"]["marks"]:
		if m.get("take", "") == id and u.side == PLAYER:
			marks[m["id"]] = true
	return id


# ---- fighting

## Damage before chance. The defender's works halve it; a vehicle without infantry beside it takes half as much again.
func _force(base: float, strength: int, target: BattleUnit, cover_share := 1.0) -> float:
	var x: float = base * strength / 10.0 * (1.0 - terrain(target.cell)["cover"] / 100.0 * cover_share) * toughness(target)
	if not fort_for(target.cell, target.side).is_empty():
		x *= 0.5
	if target.is_vehicle() and not infantry_beside(target.cell, target.side, target):
		x *= 1.5
	if standing.get(target.id, -9) == turn:
		x *= float(tactics["stand"]["share"])
	return x


func _roll(x: float) -> int:
	return maxi(1, roundi(x * rng.randf_range(1.0 - SPREAD, 1.0 + SPREAD)))


func _range(x: float, cap: int) -> Array[int]:
	return [mini(cap, maxi(1, roundi(x * (1.0 - SPREAD)))), mini(cap, maxi(1, roundi(x * (1.0 + SPREAD))))]


## The attacker has left its cover, so its own ground helps it only half as much.
func _attack_force(u: BattleUnit, o: BattleUnit) -> float:
	return _force(u.power_against(o) * skill(u), u.strength, o)


func _answer_force(u: BattleUnit, o: BattleUnit) -> float:
	return _force(o.power_against(u) * skill(o), o.strength, u, 0.5)


func can_attack(u: BattleUnit) -> bool:
	return u.on_map() and not u.acted and not u.tired and not choices.quiet(self, u) and u.side == (PLAYER if phase == Phase.PLAY else ENEMY if phase == Phase.ENEMY else "")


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
	return {"hit": _range(_attack_force(u, o) * _raid_share(u, "force"), _most(o)), "back": _range(_answer_force(u, o) * _raid_share(u, "back"), _most(u)),
		"fort": _fort_range(o.cell, f, BattleUnit.KINDS[u.kind]["fort"] * u.strength / 10.0)}


## Event: {k = "attack", id, target, at, hit, back, fort, broke, dead, lost}
func attack(u: BattleUnit, o: BattleUnit) -> Dictionary:
	if not o in targets(u):
		return {}
	var hit := mini(_most(o), _roll(_attack_force(u, o) * _raid_share(u, "force")))
	var back := mini(_most(u), _roll(_answer_force(u, o) * _raid_share(u, "back")))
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
		_tactics_turn()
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
	choices.settle(self)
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
	_count_marks()
	if phase == Phase.OVER:
		return come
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
		var c := _entry(u)
		if c != HexMap.NONE:
			u.cell = c
			u.arrived = true
			_by_cell[c] = u
			_take(u)
			come.append(u)
	phase = Phase.PLAY
	_refresh(PLAYER)
	come.append_array(_reserve_due())
	choices.begin_turn(self)
	return come


## Achievements that take several turns, counted when both sides have moved.
func _count_marks() -> void:
	for m: Dictionary in _rules["victory"]["marks"]:
		if m.has("hold"):
			held[m["id"]] = held[m["id"]] + 1 if owners[m["hold"]] == PLAYER else 0
			if held[m["id"]] >= int(m["turns"]):
				marks[m["id"]] = true


## Where a unit that arrives now is put.
func _entry(u: BattleUnit) -> Vector2i:
	return _free_cell(u)


## Nearest cell to its entry where the unit may stand.
func _free_cell(u: BattleUnit) -> Vector2i:
	return _free_near(u, u.home)


## Nearest cell to `from` where the unit may stand: free, not beside the enemy, no enemy mine.
func _free_near(u: BattleUnit, from: Vector2i) -> Vector2i:
	var seen: Dictionary[Vector2i, bool] = {from: true}
	var queue: Array[Vector2i] = [from]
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


## Divisions that come from an earlier battle start stronger or weaker: unit id -> points. Before the battle starts the
## counters are filled up to the new strength; later only what they can recover to changes.
func apply_veterans(d: Dictionary) -> void:
	for u in units:
		var was := u.full_strength - int(veterans.get(u.id, 0))
		u.full_strength = maxi(1, was + int(d.get(u.id, 0)))
		if phase == Phase.DEPLOY or not u.arrived:
			u.strength = u.full_strength
	veterans = d.duplicate()


## Everything the side has or will get in this chapter.
func total(side: String) -> int:
	var n := 0
	for u in units:
		if u.side == side:
			n += u.full_strength
	return n


## Is everything in this condition of the data true?
## held / enemy: places in the hands of the player / the enemy; mark: something achieved earlier; loss_over: share of the
## player's strength; some: at least "n" of these places held, "from_enemy" of them Japanese at the start.
func _true(c: Dictionary) -> bool:
	for id: String in c.get("held", []):
		if owners[id] != PLAYER:
			return false
	for id: String in c.get("enemy", []):
		if owners[id] != ENEMY:
			return false
	if c.has("mark") and not marks[c["mark"]]:
		return false
	if c.has("loss_over") and losses(PLAYER) <= total(PLAYER) * float(c["loss_over"]):
		return false
	if c.has("some"):
		var mine: Array = _held_of(c["some"]["of"])
		if mine.size() < int(c["some"]["n"]):
			return false
		if mine.filter(func(id: String) -> bool: return _start_owners[id] == ENEMY).size() < int(c["some"].get("from_enemy", 0)):
			return false
	return true


func _held_of(ids: Array) -> Array:
	return ids.filter(func(id: String) -> bool: return owners[id] == PLAYER)


func _end_by(list: Array) -> void:
	for r: Dictionary in list:
		if _true(r["if"]):
			_end(r["result"], (r["text"] as String).replace("{n}", str(_held_of(r["if"].get("some", {}).get("of", [])).size())))
			return


func _check_end() -> void:
	if phase == Phase.OVER or phase == Phase.DEPLOY:
		return
	_end_by(_rules["victory"]["at_once"])
	var sure := _enough()
	if phase == Phase.OVER and result in ["defeat", "near"] and not sure.is_empty():      # a victory already won is kept
		_end(_rules["victory"]["enough_result"], "%s后来%s" % [sure["kept"], reason])


## The first achievement that is enough for a victory, empty if there is none yet.
func _enough() -> Dictionary:
	for m: Dictionary in _rules["victory"]["marks"]:
		if marks[m["id"]] and m["id"] in _rules["victory"]["enough"]:
			return m
	return {}


## With enough achieved the player may stop here instead of fighting on.
func can_stop_here() -> bool:
	return phase == Phase.PLAY and not _enough().is_empty()


func stop_here() -> void:
	if can_stop_here():
		_finish()


## The last turn is over, or the player chooses to stop.
func _finish() -> void:
	_check_end()
	if phase != Phase.OVER:
		_end_by(_rules["victory"]["at_end"])


## What the player still has to do for the achievements that take time, for the panel.
func progress() -> PackedStringArray:
	var out: PackedStringArray = []
	for m: Dictionary in _rules["victory"]["marks"]:
		if m.has("hold") and not marks[m["id"]] and owners[m["hold"]] == PLAYER:
			out.append((m["progress"] as String).replace("{n}", str(held[m["id"]])).replace("{left}", str(int(m["turns"]) - held[m["id"]])))
	return out


## The message for achievements that are in `now` but were not in `before`.
func mark_news(before: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	for m: Dictionary in _rules["victory"]["marks"]:
		if marks[m["id"]] and not before.get(m["id"], false):
			out.append(m["news"])
	return out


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
	# the last three numbers and the missing "battle" are how games were saved while there was only one battle
	var n: Array[int] = [0, 0, 0]
	if not held.is_empty():
		n[0] = held.values()[0]
	for i in mini(2, marks.size()):
		n[i + 1] = int(marks.values()[i])
	return {"version": 2, "battle": battle, "marks": marks.duplicate(), "held": held.duplicate(), "variant": variant["id"], "log": log.duplicate(true), "turn": turn, "phase": phase, "level": level, "owners": owners.duplicate(), "units": list, "forts": f, "mines": m, "shelled": h,
		"numbers": [mines_left, guns_left, ships_left] + n, "result": result, "reason": reason, "seed": str(rng.seed), "rng": str(rng.state),
		"tactics": {"left": tactic_left.duplicate(), "standing": standing.duplicate()},
		"choices": choices.to_dict(), "plan": _plan_dict()}


## Can this be a position of this battle? Files may be damaged or changed by hand, and a bad one must leave everything as it is.
func _fits(d: Dictionary) -> bool:
	for k: String in ["version", "turn", "phase", "level"]:
		if not _row([d.get(k)], "n"):
			return false
	for k: String in ["result", "reason", "seed", "rng"]:
		if not d.get(k) is String:
			return false
	var which: Variant = d.get("battle", FIRST)
	if not which is String or which != battle:
		return false
	for k: Array in [["marks", marks], ["held", held]]:
		if not d.get(k[0], {}) is Dictionary:
			return false
		for id: String in k[1]:
			if d.has(k[0]) and not (d[k[0]].get(id) is bool if k[0] == "marks" else _row([d[k[0]].get(id)], "n")):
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
	if not d.get("log", []) is Array or d.has("tactics") and not _tactics_fit(d["tactics"]) or (d.has("choices") and not choices.fits(self, d["choices"])):
		return false
	if d.has("plan") and not _plan_fits(d["plan"]):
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
	var i := 0
	for id: String in marks:
		marks[id] = d["marks"][id] if d.has("marks") else i < 2 and int(n[4 + i]) == 1
		if held.has(id):
			held[id] = int(d["held"][id]) if d.has("held") else int(n[3])
		i += 1
	rng.seed = (d["seed"] as String).to_int()
	rng.state = (d["rng"] as String).to_int()
	_tactics_load(d)
	_plan_load(d.get("plan", {}))
	choices.restore(self, d.get("choices"))
	return true


# ---- the player's special actions: battles/skills.json
# Bundled grenades against a tank, a night raid, holding to the death; each with few uses and a price. The computer
# and the test bots use none of them unless asked, and while none is used every number comes out as before.

var tactics: Dictionary = {}          ## kind -> this battle's numbers; a kind that is missing is not offered here
var tactic_left: Dictionary = {}      ## kind -> uses left: in the battle, for "raid" in this night
var standing: Dictionary = {}         ## unit id -> turn in which it was ordered to hold to the death
var _raider: BattleUnit = null        ## the unit whose night raid is being reckoned


func _tactics_from(path: String) -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	tactics = d["battles"].get(battle, {}) if d is Dictionary else {}
	_reset_tactics()


func _reset_tactics() -> void:
	tactic_left.clear()
	standing.clear()
	for k: String in tactics:
		tactic_left[k] = int(tactics[k].get("uses", 0))


## At the start of each of the player's turns: the night's raids, and those who held last turn stay where they are.
func _tactics_turn() -> void:
	if tactics.has("raid"):
		tactic_left["raid"] = int(tactics["raid"]["per_night"]) if is_night() else 0
	for id: String in standing.keys():
		if int(standing[id]) < turn - 1:
			standing.erase(id)
		elif unit(id) and unit(id).on_map():
			unit(id).left = 0


func _raid_share(u: BattleUnit, k: String) -> float:
	return float(tactics["raid"][k]) if _raider == u and u != null else 1.0


## Why the unit cannot do it now, as a key of "why_not" in the data; "" when it can.
func tactic_why(u: BattleUnit, k: String) -> String:
	if not tactics.has(k):
		return "absent"
	if phase != Phase.PLAY or u == null or u.side != PLAYER or not u.on_map():
		return "not_now"
	if u.kind != "infantry":
		return "infantry_only"
	if k == "raid" and not is_night():
		return "night_only"
	if int(tactic_left.get(k, 0)) <= 0:
		return "night_used" if k == "raid" else "used_up"
	if k == "stand" and standing.get(u.id, -9) == turn:
		return "standing"
	if u.acted:
		return "acted"
	if k == "stand":
		return ""
	if u.tired:
		return "tired"
	if not can_attack(u):
		return "acted"
	if k == "storm" and u.strength <= int(tactics["storm"]["cost"]) + 1:
		return "weak"
	if (storm_targets(u) if k == "storm" else targets(u)).is_empty():
		return "no_vehicle" if k == "storm" else "no_enemy"
	return ""


## Enemy tanks and armoured cars beside the unit.
func storm_targets(u: BattleUnit) -> Array[BattleUnit]:
	return targets(u).filter(func(o: BattleUnit) -> bool: return o.is_vehicle())


## Does not depend on the unit's strength: a few men with grenades, who get close, so the ground helps the vehicle only
## half as much. Works and an escort of infantry still count.
func _storm_force(o: BattleUnit) -> float:
	return _force(float(tactics["storm"]["power"]), 10, o, 0.5)


## {hit = [least, most] the vehicle loses, back = [cost, cost] the unit loses}
func storm_forecast(u: BattleUnit, o: BattleUnit) -> Dictionary:
	var cost := int(tactics["storm"]["cost"])
	return {"hit": _range(_storm_force(o), _most(o)), "back": [cost, cost], "fort": [0, 0]}


## Event: {k = "storm", tactic, id, target, from, at, hit, back, fort, broke, dead, lost}
func storm(u: BattleUnit, o: BattleUnit) -> Dictionary:
	if tactic_why(u, "storm") != "" or not o in storm_targets(u):
		return {}
	tactic_left["storm"] -= 1
	var hit := mini(_most(o), _roll(_storm_force(o)))
	var cost := int(tactics["storm"]["cost"])
	var e := {"k": "storm", "tactic": "storm", "id": u.id, "target": o.id, "from": u.cell, "at": o.cell, "hit": hit, "back": cost, "fort": 0, "broke": false}
	_worked(u)
	_hurt(o, hit)
	_hurt(u, cost)
	e["dead"] = o.strength <= 0
	e["lost"] = u.strength <= 0
	_check_end()
	return e


func raid_forecast(u: BattleUnit, o: BattleUnit) -> Dictionary:
	_raider = u
	var f := forecast(u, o)
	_raider = null
	return f


## An attack with more force and less return fire; the unit is worn out after it. Event: as attack, with tactic = "raid".
func raid(u: BattleUnit, o: BattleUnit) -> Dictionary:
	if tactic_why(u, "raid") != "" or not o in targets(u):
		return {}
	_raider = u
	var e := attack(u, o)
	_raider = null
	if e.is_empty():
		return e
	tactic_left["raid"] -= 1
	u.tired = true
	e["tactic"] = "raid"
	return e


## Event: {k = "stand", tactic, id, at}
func stand(u: BattleUnit) -> Dictionary:
	if tactic_why(u, "stand") != "":
		return {}
	tactic_left["stand"] -= 1
	standing[u.id] = turn
	_worked(u)
	return {"k": "stand", "tactic": "stand", "id": u.id, "at": u.cell}


## Holding to the death now: until the end of the enemy's turn it takes less.
func is_standing(u: BattleUnit) -> bool:
	return standing.get(u.id, -9) == turn


## Held to the death in the turn before: it may not move in this one.
func pinned(u: BattleUnit) -> bool:
	return standing.get(u.id, -9) == turn - 1


func _tactics_fit(k: Variant) -> bool:
	if not k is Dictionary or not k.get("left") is Dictionary or not k.get("standing") is Dictionary:
		return false
	for id: String in k["left"]:
		if not tactics.has(id) or not _row([k["left"][id]], "n"):
			return false
	for id: String in k["standing"]:
		if unit(id) == null or not _row([k["standing"][id]], "n"):
			return false
	return true


## Games saved before there were special actions start with all of them.
func _tactics_load(d: Dictionary) -> void:
	_reset_tactics()
	if tactics.has("raid"):
		tactic_left["raid"] = int(tactics["raid"]["per_night"]) if is_night() and phase == Phase.PLAY else 0
	var k: Dictionary = d.get("tactics", {})
	for id: String in k.get("left", {}):
		tactic_left[id] = int(k["left"][id])
	for id: String in k.get("standing", {}):
		standing[id] = int(k["standing"][id])


# ---- the plan before the battle: battles/plan.json
# Before the start the player may put a few works of the battle's own kind (barricades in the city, trenches in the
# country) in the zone where the units are placed, and keep one or two units back as the reserve. A reserve unit is
# off the map when the battle starts, out of the first blows; once per battle, from a given turn on, it is brought up
# to where it stood at the start (the nearest free cell there) with more movement in that turn; at the start of the
# last turn given it comes up by itself. When the player keeps nobody back and builds nothing, every number comes out
# as before. The computer and the test bots use none of it.

var plan: Dictionary = {}             ## this battle's numbers: works, reserve, dash, from, by; empty when it offers none
var planned: Array[Vector2i] = []     ## works the player put down before the start, in the order they were put
var reserve: Dictionary[String, Vector2i] = {}     ## unit id -> where it waits (its cell at the start); NONE before the start
var reserve_turn := 0                 ## turn in which the reserve was brought up, 0 while it has not been


func _plan_from(path: String) -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	plan = d["battles"].get(battle, {}) if d is Dictionary and d.get("battles") is Dictionary else {}
	_reset_plan()


func _reset_plan() -> void:
	planned.clear()
	reserve.clear()
	reserve_turn = 0


func works_budget() -> int:
	return int(plan.get("works", 0))


func works_left() -> int:
	return works_budget() - planned.size()


func reserve_most() -> int:
	return int(plan.get("reserve", 0))


## May the player place this unit before the battle? Units of a fixed historical post and those that arrive later
## may not.
func plannable(u: BattleUnit) -> bool:
	return u != null and u.side == PLAYER and u.turn <= 1 and u.on_map() and u.zone != "." and "".join(_zones).contains(u.zone) \
		and not deploy_cells(u).is_empty()


## All cells of the zones where the player places units, for drawing the zone's edge and for the works.
func plan_zone() -> Dictionary[Vector2i, bool]:
	var out: Dictionary[Vector2i, bool] = {}
	var ok: Dictionary[String, bool] = {}
	for u in units:
		if plannable(u):
			ok[u.zone] = true
	for y in mini(map.rows, _zones.size()):
		for x in map.cols:
			if ok.has(_zones[y][x]):
				out[Vector2i(x, y)] = true
	return out


## Ground on which this battle's works can be made.
func _may_work_on(_c: Vector2i) -> bool:
	return true


## Where a work can still be put before the start: in the zone, on ground that takes one, not beside the enemy, none
## there yet.
func work_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if phase != Phase.DEPLOY or works_left() <= 0:
		return out
	var probe := BattleUnit.new()        # an ordinary battalion on foot, to ask whether it could stand there
	for c in plan_zone():
		var o := unit_at(c)
		if not forts.has(c) and can_enter(c, probe) and _may_work_on(c) and not near_enemy(c, PLAYER) and (o == null or o.side == PLAYER):
			out.append(c)
	return out


## The works of this battle: a barricade of sandbags in the streets.
func _put_work(c: Vector2i) -> void:
	forts[c] = {"hp": BARRICADE, "max": BARRICADE, "side": PLAYER, "kind": "barricade", "name": "街垒"}


func place_work(c: Vector2i) -> bool:
	if not c in work_cells():
		return false
	_put_work(c)
	planned.append(c)
	return true


## Takes back a work put down before the start.
func remove_work(c: Vector2i) -> bool:
	if phase != Phase.DEPLOY or not c in planned:
		return false
	planned.erase(c)
	forts.erase(c)
	return true


## Why the unit cannot be kept back now, as a key of "why_not" in battles/plan.json; "" when it can.
func reserve_pick_why(u: BattleUnit) -> String:
	if reserve_most() <= 0:
		return "absent"
	if phase != Phase.DEPLOY:
		return "not_now"
	if not plannable(u) or u.kind != "infantry":
		return "fixed"
	if not reserve.has(u.id) and reserve.size() >= reserve_most():
		return "full"
	return ""


## Marks the unit as the reserve, or takes the mark away again.
func toggle_reserve(u: BattleUnit) -> bool:
	if reserve_pick_why(u) != "":
		return false
	if reserve.has(u.id):
		reserve.erase(u.id)
	else:
		reserve[u.id] = HexMap.NONE
	return true


func is_reserve(u: BattleUnit) -> bool:
	return u != null and reserve.has(u.id)


## Kept back and not yet brought up.
func in_reserve(u: BattleUnit) -> bool:
	return is_reserve(u) and phase != Phase.DEPLOY and reserve_turn == 0 and not u.on_map() and not u.arrived


func held_reserve() -> Array[BattleUnit]:
	return units.filter(func(u: BattleUnit) -> bool: return in_reserve(u))


## Puts everything back as it was in 1937: the units' places, no works of the player's own, nobody kept back.
func reset_plan() -> void:
	if phase != Phase.DEPLOY:
		return
	for c in planned:
		forts.erase(c)
	_reset_plan()
	restore_deployment()


## At the start: the reserve leaves the map and waits where it stood.
func _hold_reserve() -> void:
	for id: String in reserve.keys():
		var u := unit(id)
		if not plannable(u):
			reserve.erase(id)
			continue
		reserve[id] = u.cell
		_by_cell.erase(u.cell)
		u.cell = HexMap.NONE
		u.arrived = false


## Why the reserve cannot be brought up now, as a key of "why_not"; "" when it can.
func reserve_why() -> String:
	if reserve_most() <= 0:
		return "absent"
	if held_reserve().is_empty():
		return "used" if reserve_turn > 0 else "none"
	if phase != Phase.PLAY:
		return "not_now"
	if turn < reserve_from():
		return "early"
	return ""


## The first turn in which the reserve may be brought up.
func reserve_from() -> int:
	return int(plan.get("from", 2))


## The turn at whose start a reserve that still waits comes up by itself.
func reserve_by() -> int:
	return int(plan.get("by", turns))


## Brings the whole reserve up to where it waits, with more movement in this turn.
## Event: {k = "reserve", ids, cells, at}. Empty if not allowed.
func commit_reserve() -> Dictionary:
	if reserve_why() != "":
		return {}
	_undo.clear()
	var came := _bring_reserve()
	var e := {"k": "reserve", "ids": [] as Array[String], "cells": [] as Array[Vector2i], "at": HexMap.NONE}
	for u in came:
		(e["ids"] as Array[String]).append(u.id)
		(e["cells"] as Array[Vector2i]).append(u.cell)
	if not came.is_empty():
		e["at"] = came[0].cell
	_check_end()
	return e


func _bring_reserve() -> Array[BattleUnit]:
	var came: Array[BattleUnit] = []
	for u in held_reserve():
		var c := _free_near(u, reserve[u.id])
		if c == HexMap.NONE:
			continue
		u.cell = c
		u.arrived = true
		_by_cell[c] = u
		u.acted = false
		u.moved = false
		u.tired = false
		u.left = full_move(u) + int(plan.get("dash", 0))
		_take(u)
		came.append(u)
	reserve_turn = turn
	return came


## At the start of the player's turn: a reserve that has waited until the last turn given comes up by itself.
func _reserve_due() -> Array[BattleUnit]:
	if held_reserve().is_empty() or turn < reserve_by():
		return []
	return _bring_reserve()


func _plan_dict() -> Dictionary:
	var w := []
	for c in planned:
		w.append([c.x, c.y])
	var r := {}
	for id: String in reserve:
		r[id] = [reserve[id].x, reserve[id].y]
	return {"works": w, "reserve": r, "turn": reserve_turn}


func _plan_fits(p: Variant) -> bool:
	if not p is Dictionary or not p.get("works") is Array or not p.get("reserve") is Dictionary or not _row([p.get("turn")], "n"):
		return false
	for r: Variant in p["works"]:
		if not _row(r, "nn") or not map.has_cell(_cell(r)):
			return false
	for id: Variant in p["reserve"]:
		var u := unit(str(id))
		if u == null or u.side != PLAYER or not _row(p["reserve"][id], "nn"):
			return false
	return true


## Games saved before there was a plan have none.
func _plan_load(p: Variant) -> void:
	_reset_plan()
	if not p is Dictionary or p.is_empty():
		return
	for r: Array in p["works"]:
		var c := _cell(r)
		if not c in planned:
			planned.append(c)
	for id: String in p["reserve"]:
		reserve[id] = _cell(p["reserve"][id])
	reserve_turn = int(p["turn"])
