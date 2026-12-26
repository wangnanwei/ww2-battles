class_name CreekState
extends FieldState
## The rules that only the battle between the Wenzao Creek and the Suzhou Creek has: bridges that can be blown and
## repaired, heavy guns and tanks on the Japanese side, one great counter-attack and the withdrawal at the end.

const SPAN := {"name": "浮桥", "infantry": 2, "vehicle": 0, "cover": 0, "shell": true}
const BRIDGE_ID := {"Q": "桥", "P": "浮桥"}

var saved: Dictionary[String, bool] = {}      ## units that got away
var bound := 0                 ## how many units there were to save when the withdrawal began
var push_turn := 0             ## turn in which the great counter-attack was ordered, 0 while it has not been
var version := 0               ## goes up when a bridge is blown or built, so that the computer looks for new ways
var _ground: PackedStringArray = []           ## the map as it was drawn
var _blows: Dictionary[String, int] = {}      ## enemy unit -> attacks on it in this turn; only counted during the counter-attack
var _open: Array = []          ## pontoon bridges that are still to be built


# ---- the course of events

func use_variant(id: String) -> bool:
	if _ground.is_empty():
		_ground = map._terrain.duplicate()
		map.types["P"] = SPAN
	map._terrain = _ground.duplicate()
	version += 1
	saved.clear()
	_blows.clear()
	bound = 0
	push_turn = 0
	if not super(id):
		return false
	_open = (_f["pontoons"] as Array).duplicate()
	_bridge_up(1)
	return true


func _set_key(c: Vector2i, k: String) -> void:
	var row := map._terrain[c.y]
	map._terrain[c.y] = row.substr(0, c.x) + k + row.substr(c.x + 1)
	version += 1


## The engineers' bridges of this turn. One that lies in front of Chinese troops has to wait.
func _bridge_up(now: int) -> void:
	for p: Dictionary in _open.duplicate():
		var c := _cell(p["cell"])
		if int(p["turn"]) <= now and not near_enemy(c, ENEMY):
			_open.erase(p)
			_set_key(c, "P")
			if now > 1:
				notices.append("日军工兵在蕰藻浜上又架好一座浮桥")


# ---- bridges

func is_bridge(c: Vector2i) -> bool:
	return map.has_cell(c) and map.terrain_key(c) in ["Q", "P"]


func _blown(c: Vector2i) -> bool:
	return map.has_cell(c) and _ground[c.y][c.x] == "Q" and map.terrain_key(c) == "W"


## Bridges beside the unit, or under it, that it can blow up. Nobody may stand on them.
func blow_cells(u: BattleUnit) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if can_work(u):
		for c in map.neighbors(u.cell):
			if is_bridge(c) and unit_at(c) == null:
				out.append(c)
	return out


## Event: {k = "blow", id, at}
func blow(u: BattleUnit, c: Vector2i) -> Dictionary:
	if not c in blow_cells(u):
		return {}
	_set_key(c, "W")
	_worked(u)
	return {"k": "blow", "id": u.id, "at": c}


## Japanese infantry beside a broken bridge puts it up again, which takes its whole turn.
func repair_cell(u: BattleUnit) -> Vector2i:
	if u.side == ENEMY and can_work(u):
		for c in map.neighbors(u.cell):
			if _blown(c) and c.y < 20 and not near_enemy(c, ENEMY):
				return c
	return HexMap.NONE


## Event: {k = "repair", id, at}
func repair(u: BattleUnit) -> Dictionary:
	var c := repair_cell(u)
	if c == HexMap.NONE:
		return {}
	_set_key(c, "Q")
	_worked(u)
	return {"k": "repair", "id": u.id, "at": c}


func can_dig(c: Vector2i) -> bool:
	return map.terrain_key(c) in ["V", "A", "R", "D", "L"]


## Cells that are not as the printed map shows them.
func changed_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in map.rows:
		if map._terrain[y] != _ground[y]:
			for x in map.cols:
				if map._terrain[y][x] != _ground[y][x]:
					out.append(Vector2i(x, y))
	return out


# ---- marching

## Out of reach of the enemy a unit marches in column and gets twice as far.
func full_move(u: BattleUnit) -> int:
	var free := int(_f["march_free"])
	var alone := not units.any(func(o: BattleUnit) -> bool: return o.on_map() and o.side != u.side and map.distance(o.cell, u.cell) <= free)
	return super(u) + (int(_f["march"]) if alone and u.on_map() else 0)


# ---- the way to the rear

## The Japanese come from the north; the Chinese go west to Nanxiang or over the bridges to the south.
func rear(side: String) -> Dictionary[Vector2i, bool]:
	var foes: Dictionary[Vector2i, bool] = {}
	for u in units:
		if u.on_map() and u.side != side:
			foes[u.cell] = true
			for n in map.neighbors(u.cell):
				var o: BattleUnit = _by_cell.get(n)
				if o == null or o.side != side:
					foes[n] = true
	var out: Dictionary[Vector2i, bool] = {}
	var open: Array[Vector2i] = []
	for y in map.rows:
		for x in map.cols:
			var c := Vector2i(x, y)
			if (y == 0 if side == ENEMY else y == map.rows - 1 or x == 0 and y >= 8) and not foes.has(c) and map.can_enter(c, HexMap.Mover.INFANTRY):
				out[c] = true
				open.append(c)
	while not open.is_empty():
		for n in map.neighbors(open.pop_back()):
			if not out.has(n) and not foes.has(n) and map.can_enter(n, HexMap.Mover.INFANTRY):
				out[n] = true
				open.append(n)
	return out


## Behind the railway, where units recover faster.
func is_camp(c: Vector2i) -> bool:
	return c.y >= int(_f["camp"]["south"]) and c.x <= 20


# ---- Japanese guns and tanks

func battery_shots() -> int:
	if is_night():
		return 0
	return int(_f["battery"]["late" if date() >= int(_f["battery"]["late_from"]) else "day"])


func _seen_by_foe(c: Vector2i) -> bool:
	return units.any(func(u: BattleUnit) -> bool: return u.on_map() and u.side == ENEMY and map.distance(u.cell, c) <= int(_f["battery"]["reach"]))


func fire_battery(c: Vector2i) -> Dictionary:
	var o := unit_at(c)
	if phase != Phase.ENEMY or battery_left <= 0 or o == null or o.side != PLAYER or not _seen_by_foe(c):
		return {}
	battery_left -= 1
	return _bomb("battery", c, _f["battery"], 1.0)


## Bundled grenades: Chinese infantry has nothing else against tanks.
func _attack_force(u: BattleUnit, o: BattleUnit) -> float:
	var x := super(u, o) * float(_f["pace"])       # a brigade is not used up in half a day
	if u.side == PLAYER:
		if o.is_vehicle():
			x *= float(_f["grenades"])
		if pushing():
			x *= 1.0 + push_share() * mini(int(_f["offensive"]["most"]), _blows.get(o.id, 0))
	return x


func _answer_force(u: BattleUnit, o: BattleUnit) -> float:
	var x := super(u, o) * float(_f["pace"])
	if u.side == ENEMY and u.is_vehicle():
		x *= float(_f["grenades"])
	if u.side == PLAYER and pushing() and not is_night() and terrain(u.cell)["cover"] < 20:
		x *= float(_f["offensive"]["back_open"])
	return x


# ---- the great counter-attack

func pushing() -> bool:
	return push_turn > 0 and push_turn == turn and phase == Phase.PLAY


## What every earlier attack on the same enemy adds to the next one.
func push_share() -> float:
	return float(_f["offensive"]["share"]) + float(variant["offensive"]["more"])


func can_push() -> bool:
	return phase == Phase.PLAY and push_turn == 0 and turn >= int(variant["offensive"]["from"]) and turn <= push_last()


## The last turn in which the counter-attack may be ordered; a battlefield choice may bring it forward.
func push_last() -> int:
	return int(variant["offensive"].get("to", _f["offensive"]["to"]))


## Event: {k = "push"}
func order_push() -> Dictionary:
	if not can_push():
		return {}
	push_turn = turn
	guns_left = int(variant["offensive"]["guns"])
	_blows.clear()
	_undo.clear()
	return {"k": "push"}


func guns_ready() -> bool:
	return true


func attack(u: BattleUnit, o: BattleUnit) -> Dictionary:
	var e := super(u, o)
	if not e.is_empty() and u.side == PLAYER and push_turn == turn:
		_blows[o.id] = _blows.get(o.id, 0) + 1
	return e


# ---- the withdrawal

func withdrawing() -> bool:
	return turn >= int(_f["withdraw_from"])


## The way out that this cell belongs to; empty if it is none.
func exit_at(c: Vector2i) -> Dictionary:
	for e: Dictionary in _f["exits"]:
		if (e["cells"] as Array).any(func(k: Array) -> bool: return _cell(k) == c):
			return e
	return {}


func may_leave(u: BattleUnit) -> bool:
	return u.side == PLAYER and u.on_map() and u.id != "ctax" and not exit_at(u.cell).is_empty()


## Those who leave the battle now, at each way out only as many as it can take. The weakest go first.
func _leave() -> void:
	for e: Dictionary in _f["exits"]:
		var list := side_units(PLAYER).filter(func(u: BattleUnit) -> bool: return may_leave(u) and exit_at(u.cell) == e)
		list.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return a.strength < b.strength)
		var gone: PackedStringArray = []
		for i in mini(int(e["limit"]), list.size()):
			var u: BattleUnit = list[i]
			_by_cell.erase(u.cell)
			u.cell = HexMap.NONE
			saved[u.id] = true
			gone.append(u.name)
		if not gone.is_empty():
			notices.append("从%s撤走：%s" % [e["name"], "、".join(gone)])


func _to_save() -> int:
	return side_units(PLAYER).filter(func(u: BattleUnit) -> bool: return u.id != "ctax").size() + saved.size()


func saved_share() -> float:
	return float(saved.size()) / maxi(1, bound)


## Units still on the map whose way back is open.
func staying() -> int:
	var lost := cut_off(PLAYER)
	return side_units(PLAYER).filter(func(u: BattleUnit) -> bool: return u.id != "ctax" and not u in lost and not choices.gave_up(u.id)).size()


## Units that have been preserved: those who got away, and of those still here only as many as a garrison needs.
func kept() -> int:
	return saved.size() + mini(int(_f["garrison"]), staying())


## So many must be preserved for a victory at Dachang.
func keep_goal() -> int:
	return ceili(bound * float(_f["keep"]))


# ---- turns

func end_turn() -> void:
	super()                    # clears the messages of the turn before
	if phase == Phase.ENEMY and withdrawing():
		_leave()


func finish_enemy() -> Array[BattleUnit]:
	var come := super()
	if phase == Phase.PLAY:
		_blows.clear()
		_bridge_up(turn)
		if turn == int(_f["withdraw_from"]):
			_refill(int(_f["assault_fill"][level]))
			bound = _to_save()
			notices.append("可以撤退了：把部队开到北新泾桥、中山路桥，或者往南翔的公路口")
	return come


## The Japanese fill their ranks before the general assault.
func _pause() -> void:
	super()
	_refill(int(_f["pause"]["enemy"]))


func _refill(n: int) -> void:
	var ok := rear(ENEMY)
	for u in side_units(ENEMY):
		if ok.has(u.cell):
			u.strength = mini(u.full_strength, u.strength + n)


func _entry(u: BattleUnit) -> Vector2i:
	return _free_cell(u)


# ---- winning and losing

func _count_marks() -> void:
	for m: Dictionary in _rules["victory"]["marks"]:
		if not m.has("before") or turn < int(m["before"]):
			var id: String = m["id"]
			held[id] = held[id] + 1 if (m["enemy_hold"] as Array).filter(func(p: String) -> bool: return owners[p] == ENEMY).size() >= int(m["n"]) else 0
			if held[id] >= int(m["turns"]):
				marks[id] = true
	_check_end()


func _finish() -> void:
	_leave()                   # those who stand on the bridges in the last night still get over
	super()


func _true(c: Dictionary) -> bool:
	return (not c.has("saved") or saved_share() >= float(c["saved"])) and (not c.has("kept") or kept() >= keep_goal()) \
		and (not c.has("kept_least") or kept() >= ceili(bound * float(c["kept_least"]))) and super(c)


func held_turns() -> int:
	return 0


func progress() -> PackedStringArray:
	var out: PackedStringArray = []
	if withdrawing():
		out.append("现在保住 %d 个部队，需要 %d 个（撤走 %d 个，留守 %d 个，留守最多算 %d 个）" % [kept(), keep_goal(), saved.size(), staying(), int(_f["garrison"])])
		out.append("保住不到 %d 个：守住大场也只算接近历史" % ceili(bound * 0.45))
		out.append("大场万一丢了：要撤走 %d 个才是局部胜利" % ceili(bound * 0.7))
	elif push_turn == turn and phase == Phase.PLAY:
		out.append("总反攻进行中：打同一个目标的部队越多，后面的越狠")
	elif can_push():
		out.append("可以下令总反攻，只有一次，最晚到%d月%d日%s" % [date(push_last()) / 100, day(push_last()), "夜间" if is_night(push_last()) else "白天"])
	if held["early_loss"] > 0 and not withdrawing():
		out.append("大场在日军手里：%d回合内夺不回来，就输了" % (int(_rules["victory"]["marks"][0]["turns"]) - held["early_loss"]))
	var n := cut_off(PLAYER).size()
	if n > 0:
		out.append("我军有 %d 个部队后路被切断" % n)
	return out


func _end(r: String, why: String) -> void:
	super(r, why.replace("{saved}", str(bound)).replace("{gone}", str(saved.size())).replace("{kept}", str(kept())).replace("{goal}", str(keep_goal())))


func line_left() -> int:
	return 0


# ---- saving

func to_dict() -> Dictionary:
	var d := super()
	var g := []
	for c in changed_cells():
		g.append([c.x, c.y, map.terrain_key(c)])
	d["creek"] = {"ground": g, "saved": saved.keys(), "bound": bound, "push": push_turn, "open": _open.duplicate(true), "blows": _blows.duplicate()}
	return d


func _fits(d: Dictionary) -> bool:
	var k: Variant = d.get("creek")
	if not k is Dictionary or not _row([k.get("bound"), k.get("push")], "nn") or not k.get("ground") is Array or not k.get("saved") is Array \
			or not k.get("open") is Array or not k.get("blows") is Dictionary:
		return false
	for g: Variant in k["ground"]:
		if not _row(g, "nns") or not map.has_cell(_cell(g)) or not g[2] in ["W", "Q", "P"]:
			return false
	if not (k["saved"] as Array).all(func(id: Variant) -> bool: return id is String and unit(id) != null) or \
			not (k["open"] as Array).all(func(p: Variant) -> bool: return p is Dictionary and _row(p.get("cell"), "nn") and _row([p.get("turn")], "n")):
		return false
	var was := map._terrain
	map._terrain = _ground.duplicate()       # units may stand on bridges that are not on the map as it is now
	for g: Array in k["ground"]:
		_set_key(_cell(g), g[2])
	var ok := super(d)
	map._terrain = was
	return ok


func from_dict(d: Dictionary) -> bool:
	if not super(d):
		return false
	var k: Dictionary = d["creek"]
	map._terrain = _ground.duplicate()
	for g: Array in k["ground"]:
		_set_key(_cell(g), g[2])
	version += 1
	saved.clear()
	for id: String in k["saved"]:
		saved[id] = true
	bound = int(k["bound"])
	push_turn = int(k["push"])
	_open = (k["open"] as Array).duplicate(true)
	_blows.clear()
	for id: String in k["blows"]:
		_blows[id] = int(k["blows"][id])
	return true
