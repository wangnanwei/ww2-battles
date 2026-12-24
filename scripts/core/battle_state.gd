class_name BattleState
extends RefCounted
## The whole game position and the rules for changing it. No drawing here.

enum Phase { DEPLOY, PLAY, OVER }

const PLAYER := "CN"
const ENEMY := "JP"

var map: HexMap
var units: Array[BattleUnit] = []
var owners: Dictionary[String, String] = {}    ## place id -> side, "" if nobody holds it
var objectives: PackedStringArray = []
var days: Array[Dictionary] = []
var ships: Array[Dictionary] = []
var support: Array[Dictionary] = []
var turn := 1
var turns := 18
var phase := Phase.DEPLOY
var _first_day := 14
var _month := 8
var _zones: PackedStringArray = []
var _by_cell: Dictionary[Vector2i, BattleUnit] = {}
var _undo: Array[Dictionary] = []


static func load_battle(folder: String) -> BattleState:
	var s := BattleState.new()
	s.map = HexMap.load_file(folder + "/map.json")
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "/units.json"))
	if s.map == null or not d is Dictionary:
		push_error("读不到部队数据：" + folder)
		return null
	s.turns = int(d["turns"])
	s._first_day = int(d["first_day"])
	s._month = int(d["month"])
	s._zones = PackedStringArray(d["zones"])
	s.objectives = PackedStringArray(d["objectives"])
	s.days.assign(d["days"])
	s.ships.assign(d["ships"])
	s.support.assign(d["support"])
	for k: String in d["owners"]:
		s.owners[k] = d["owners"][k]
	for u: Dictionary in d["units"]:
		s.units.append(BattleUnit.from_data(u))
	s.restore_deployment()
	return s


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


func full_move(u: BattleUnit) -> int:
	return BattleUnit.KINDS[u.kind]["move"] - (1 if is_night() else 0)


func place_at(c: Vector2i) -> String:
	for id: String in owners:
		if map.place(id)["cell"] == c:
			return id
	return ""


# ---- placing before the battle

func deploy_cells(u: BattleUnit) -> Dictionary[Vector2i, bool]:
	var out: Dictionary[Vector2i, bool] = {}
	if phase != Phase.DEPLOY or u.side != PLAYER or not u.on_map():
		return out
	for y in map.rows:
		for x in map.cols:
			var c := Vector2i(x, y)
			if _zones[y][x] == "C" and map.can_enter(c, u.mover()) and not near_enemy(c, u.side):
				var o := unit_at(c)
				if o == null or (o != u and map.can_enter(u.cell, o.mover())):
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
		if u.on_map():
			_by_cell[u.cell] = u


func start() -> void:
	phase = Phase.PLAY
	_undo.clear()
	for u in units:
		if u.on_map():
			_take(u)
	_refresh(PLAYER)


# ---- moving

## Cells the unit can reach now: cell -> {cost, from, stop}. The unit's own cell is not included.
func reach(u: BattleUnit) -> Dictionary[Vector2i, Dictionary]:
	var out: Dictionary[Vector2i, Dictionary] = {}
	if phase != Phase.PLAY or not u.on_map() or u.left <= 0:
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
			var step := map.move_cost(n, u.mover())
			if step == 0:
				continue
			var o := unit_at(n)
			if o and o.side != u.side:
				continue
			var cost: int = best[c]["cost"] + step
			if cost > u.left or (best.has(n) and best[n]["cost"] <= cost):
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


## Returns the path walked, empty if the move is not allowed.
func move(u: BattleUnit, to: Vector2i) -> Array[Vector2i]:
	var r := reach(u)
	if u.side != PLAYER and u.side != ENEMY or not can_stop(r, to):
		return []
	var p := path(u, r, to)
	_undo.append({"unit": u.id, "cell": u.cell, "left": u.left, "owners": owners.duplicate()})
	_by_cell.erase(u.cell)
	u.cell = to
	_by_cell[to] = u
	u.left = 0 if r[to]["stop"] else u.left - int(r[to]["cost"])
	_take(u)
	return p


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
	_by_cell[u.cell] = u
	owners.assign(d["owners"])
	return u


func _take(u: BattleUnit) -> void:
	var id := place_at(u.cell)
	if id != "":
		owners[id] = u.side


## Player units that could still move somewhere.
func waiting() -> Array[BattleUnit]:
	return side_units(PLAYER).filter(func(u: BattleUnit) -> bool:
		return u.left == full_move(u) and not reach(u).is_empty())


# ---- turns

func _refresh(side: String) -> void:
	for u in units:
		if u.side == side and u.on_map():
			u.left = full_move(u)


## Ends the player's turn. Returns the units that arrive at the start of the next one.
func end_turn() -> Array[BattleUnit]:
	var come: Array[BattleUnit] = []
	if phase != Phase.PLAY:
		return come
	_undo.clear()
	if turn >= turns:
		phase = Phase.OVER
		return come
	turn += 1
	for u in units:
		if u.turn != turn or u.on_map() or u.cancelled:
			continue
		if u.need != "" and owners[u.need] != u.side:
			u.cancelled = true
			continue
		var c := _free_cell(u)
		if c != HexMap.NONE:
			u.cell = c
			_by_cell[c] = u
			_take(u)
			come.append(u)
	_refresh(PLAYER)
	return come


## Nearest cell to its entry where the unit may stand.
func _free_cell(u: BattleUnit) -> Vector2i:
	var seen: Dictionary[Vector2i, bool] = {u.home: true}
	var queue: Array[Vector2i] = [u.home]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if map.can_enter(c, u.mover()) and unit_at(c) == null and not near_enemy(c, u.side):
			return c
		for n in map.neighbors(c):
			if not seen.has(n) and map.can_enter(n, HexMap.Mover.INFANTRY):
				seen[n] = true
				queue.append(n)
	return HexMap.NONE


# ---- saving

func to_dict() -> Dictionary:
	var list := {}
	for u in units:
		list[u.id] = [u.cell.x, u.cell.y, u.strength, u.left, u.cancelled]
	return {"version": 1, "turn": turn, "phase": phase, "owners": owners.duplicate(), "units": list}


## Reads a position made by to_dict (also after a trip through JSON). False if it does not fit this battle.
func from_dict(d: Dictionary) -> bool:
	if int(d.get("version", 0)) != 1 or not d.get("units") is Dictionary:
		return false
	for u in units:
		if not d["units"].has(u.id):
			return false
	turn = int(d["turn"])
	phase = int(d["phase"]) as Phase
	for k: String in owners:
		owners[k] = d["owners"][k]
	_by_cell.clear()
	_undo.clear()
	for u in units:
		var v: Array = d["units"][u.id]
		u.cell = Vector2i(int(v[0]), int(v[1]))
		u.strength = int(v[2])
		u.left = int(v[3])
		u.cancelled = v[4]
		if u.on_map():
			_by_cell[u.cell] = u
	return true
