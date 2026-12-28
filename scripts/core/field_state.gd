class_name FieldState
extends BattleState
## The rules that only the battle for a country town has: day and night, air raids, trenches, landings, resting behind
## the lines and a pause in the middle. Everything else is as in BattleState.

const RAID_BACK := 0.5         ## share of the return fire that Chinese infantry takes when it attacks at night
const LANDED := 1.5            ## a battalion that has just come ashore suffers this much more
const LANDING_LOSS := 2        ## lost by those who land beside Chinese troops
const TRENCH := 2
const QUIET := 2               ## an enemy this near keeps replacements away

var air_left := 0
var battery_left := 0          ## shots left for the enemy's mountain guns
var regroup_left := 0          ## units that may still be moved elsewhere after the pause
var notices: PackedStringArray = []       ## things to tell that happened while the turn changed; not saved
var _f: Dictionary:            ## the numbers of these rules
	get: return _rules["field"]


# ---- the course of events

func use_variant(id: String) -> bool:
	for d: Dictionary in _rules["units"]:
		unit(d["id"]).home = _cell(d["cell"])
		unit(d["id"]).fresh = false
	if not super(id):
		return false
	for k: String in variant.get("place", {}):
		unit(k).turn = 1
		unit(k).home = _cell(variant["place"][k])
	for c: Array in variant.get("trenches", []):
		_dig(_cell(c), PLAYER)
	air_left = 0
	battery_left = 0
	regroup_left = 0
	restore_deployment()
	return true


func restore_deployment() -> void:
	super()
	for u in units:
		u.fresh = u.on_map() and u.side == ENEMY and map.terrain_key(u.cell) == "B"


# ---- day and night

func full_move(u: BattleUnit) -> int:
	return BattleUnit.KINDS[u.kind]["move"] - (1 if is_night() and u.side == ENEMY else 0) + move_bonus(u)


## Chinese infantry attacking in the dark.
func is_raid(u: BattleUnit) -> bool:
	return is_night() and u.side == PLAYER and not u.is_vehicle()


func _attack_force(u: BattleUnit, o: BattleUnit) -> float:
	if not is_raid(u):
		return super(u, o)
	# in the dark works do not help the defender, and houses and hedges only half as much
	return _force(u.power_against(o) * skill(u), u.strength, o, float(_f["raid_cover"])) * (1.0 if fort_for(o.cell, o.side).is_empty() else 2.0)


func _answer_force(u: BattleUnit, o: BattleUnit) -> float:
	return super(u, o) * (RAID_BACK if is_raid(u) else 1.0)


func _force(base: float, strength: int, target: BattleUnit, cover_share := 1.0) -> float:
	return super(base, strength, target, cover_share) * (LANDED if target.fresh else 1.0)


# ---- the town

## Bombs and shells hurt so much more in a town.
func town_share() -> float:
	return float(_f["town"])


func is_town(c: Vector2i) -> bool:
	return map.has_cell(c) and map.terrain_key(c) == "T"


func is_ruin(c: Vector2i) -> bool:
	return shelled.get(c, 0) >= RUIN_AFTER and is_town(c)


## How often the town has changed hands.
func flips(id: String) -> int:
	return log.filter(func(e: Dictionary) -> bool: return e["k"] == "take" and e["id"] == id).size()


# ---- bombs and shells

func air_shots() -> int:
	if is_night():
		return 0
	return int(_f["air"]["sorties"][level]) + (int(_f["air"]["more"][level]) if date() >= int(_f["air"]["more_from"]) else 0)


func battery_shots() -> int:
	return int(_f["battery"]["day"]) if not is_night() and date() >= int(_f["battery"]["from"]) else 0


func _refresh(side: String) -> void:
	super(side)
	if side == ENEMY:
		air_left = air_shots()
		battery_left = battery_shots()


func _bomb(kind: String, c: Vector2i, g: Dictionary, share: float) -> Dictionary:
	var o := unit_at(c)
	var more := town_share() if is_town(c) else 1.0
	var e := {"k": kind, "at": c, "target": o.id, "hit": mini(_most(o), _roll(_force(g["soft"] * share * more, 10, o))), "dead": false, "fort": 0, "broke": false}
	e.merge(_hit_fort(c, o.side, g["fort"] * share), true)
	_hurt(o, e["hit"])
	e["dead"] = o.strength <= 0
	var was := is_ruin(c)
	shelled[c] = shelled.get(c, 0) + 1
	e["ruin"] = is_ruin(c) and not was
	_check_end()
	return e


func fire_ships(c: Vector2i) -> Dictionary:
	var o := unit_at(c)
	if phase != Phase.ENEMY or ships_left <= 0 or o == null or o.side != PLAYER or not in_ship_range(c):
		return {}
	ships_left -= 1
	return _bomb("ships", c, _rules["naval"], 0.5 if is_night() else 1.0)


func fire_air(c: Vector2i) -> Dictionary:
	var o := unit_at(c)
	if phase != Phase.ENEMY or air_left <= 0 or o == null or o.side != PLAYER:
		return {}
	air_left -= 1
	return _bomb("air", c, _f["air"], 1.0)


## The mountain guns fire at what the infantry in front of them can see.
func fire_battery(c: Vector2i) -> Dictionary:
	var o := unit_at(c)
	if phase != Phase.ENEMY or battery_left <= 0 or o == null or o.side != PLAYER or not infantry_beside(c, ENEMY):
		return {}
	battery_left -= 1
	return _bomb("battery", c, _f["battery"], 1.0)


# ---- digging

func can_work(u: BattleUnit) -> bool:
	return u.on_map() and not u.is_vehicle() and not u.acted and u.side == (PLAYER if phase == Phase.PLAY else ENEMY if phase == Phase.ENEMY else "")


## Not in a town, where the cellars are the only shelter, nor in the water or on the beach.
func can_dig(c: Vector2i) -> bool:
	return not map.terrain_key(c) in ["T", "C", "B", "W"]


func can_build(u: BattleUnit) -> bool:
	return can_work(u) and can_dig(u.cell) and fort_for(u.cell, u.side).is_empty()


func build(u: BattleUnit) -> Dictionary:
	if not can_build(u):
		return {}
	_dig(u.cell, u.side)
	_worked(u)
	return {"k": "build", "id": u.id, "at": u.cell}


## Before the battle the player's works here are trenches too, and only where they can be dug.
func _may_work_on(c: Vector2i) -> bool:
	return can_dig(c)


func _put_work(c: Vector2i) -> void:
	_dig(c, PLAYER)


func _dig(c: Vector2i, side: String) -> void:
	forts[c] = {"hp": TRENCH, "max": TRENCH, "side": side, "kind": "barricade", "name": "战壕"}


# ---- the way to the rear

## All cells from which this side can still reach its rear: the beach for the Japanese, the west and south edge of the map
## for the Chinese. The way is closed by enemy units and by the cells beside them, unless a friend stands there.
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
			if (map.terrain_key(c) == "B" if side == ENEMY else x == 0 or y == map.rows - 1) and not foes.has(c) and map.can_enter(c, HexMap.Mover.INFANTRY):
				out[c] = true
				open.append(c)
	while not open.is_empty():
		for n in map.neighbors(open.pop_back()):
			if not out.has(n) and not foes.has(n) and map.can_enter(n, HexMap.Mover.INFANTRY):
				out[n] = true
				open.append(n)
	return out


func cut_off(side: String) -> Array[BattleUnit]:
	var ok := rear(side)
	return side_units(side).filter(func(u: BattleUnit) -> bool: return not ok.has(u.cell))


## Is the cell part of the camps at the west and south edge, where units recover faster?
func is_camp(c: Vector2i) -> bool:
	return (c.x <= int(_f["camp"]["west"]) and c.y >= int(_f["camp"]["from_row"])) or c.y >= int(_f["camp"]["south"])


## No enemy within two cells: only there do replacements come up.
func is_quiet(c: Vector2i, side: String) -> bool:
	return not units.any(func(u: BattleUnit) -> bool: return u.on_map() and u.side != side and map.distance(u.cell, c) <= QUIET)


func _rest(side: String) -> void:
	var ok := rear(side)
	var beds := int(_f["camp"]["beds"])
	for u in side_units(side):
		if u.moved or u.acted or near_enemy(u.cell, side):
			continue
		u.tired = false
		if u.strength >= u.full_strength or not ok.has(u.cell) or not is_quiet(u.cell, side):
			continue
		var n := REST
		if side == PLAYER and is_camp(u.cell) and beds > 0:
			beds -= 1
			n = int(_f["camp"]["rest"])
		u.strength = mini(u.full_strength, u.strength + n)


# ---- landing

func _entry(u: BattleUnit) -> Vector2i:
	if u.side == PLAYER:
		return _free_cell(u)
	var best := HexMap.NONE
	var far := 1 << 20
	for y in map.rows:
		for x in map.cols:
			var c := Vector2i(x, y)
			if map.terrain_key(c) != "B" or unit_at(c) != null:
				continue
			var d := map.distance(c, u.home) + (100 if near_enemy(c, ENEMY) else 0)     # the last resort: straight into the defenders
			if d < far:
				far = d
				best = c
	if best == HexMap.NONE:
		u.turn += 1                 # no room on the beach: the boats wait
		return best
	if near_enemy(u.home, ENEMY) or (unit_at(u.home) and unit_at(u.home).side == PLAYER):
		u.strength = maxi(1, u.strength - LANDING_LOSS)
		notices.append("%s上岸受阻，损失%d，改在旁边登陆" % [u.name, LANDING_LOSS])
	u.fresh = true
	return best


func end_turn() -> void:
	if phase == Phase.PLAY:
		notices.clear()
		regroup_left = 0
		for u in units:
			u.fresh = false
	super()


func finish_enemy() -> Array[BattleUnit]:
	if phase == Phase.ENEMY and turn == int(_rules["pause"]["after"]):
		_rest(ENEMY)                    # what this turn gives, then what the three days give
		_pause()
		for u in side_units(ENEMY):
			u.moved = true               # _rest is called once more
	return super()


# ---- the pause in the middle

func after_pause() -> bool:
	return turn == int(_rules["pause"]["after"]) + 1


func _pause() -> void:
	var road := rear(ENEMY)
	for id: String in _f["pause"]["leave"]:          # sent to another front; those without a way out stay
		var u := unit(id)
		if u.on_map() and road.has(u.cell):
			_by_cell.erase(u.cell)
			u.cell = HexMap.NONE
			notices.append("日军%s调往狮子林方向" % u.name)
	for side: String in [PLAYER, ENEMY]:
		var ok := rear(side)
		for u in side_units(side):
			if not ok.has(u.cell):
				continue
			var n := int(_f["pause"]["camp" if side == PLAYER and is_camp(u.cell) else "front"])
			u.strength = mini(u.full_strength, u.strength + n)
			u.tired = false
			if side == ENEMY and can_dig(u.cell) and fort_for(u.cell, side).is_empty():
				_dig(u.cell, side)
	regroup_left = int(_f["pause"]["regroup"])


## Where a unit may be sent in the first turn after the pause: to the camps or to the line behind the town.
func regroup_cells(u: BattleUnit) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if phase != Phase.PLAY or regroup_left <= 0 or u.side != PLAYER or u.moved or u.acted or pinned(u) or near_enemy(u.cell, PLAYER):
		return out
	var ok := rear(PLAYER)
	if not ok.has(u.cell):
		return out
	for c in ok:
		if can_enter(c, u) and unit_at(c) == null and not near_enemy(c, PLAYER) and \
				(is_camp(c) or (_f["line"] as Array).any(func(id: String) -> bool: return map.distance(c, map.place(id)["cell"]) <= 2)):
			out.append(c)
	return out


## Event: {k = "regroup", id, from, at}
func regroup(u: BattleUnit, c: Vector2i) -> Dictionary:
	if not c in regroup_cells(u):
		return {}
	regroup_left -= 1
	_undo.clear()
	var from := u.cell
	_by_cell.erase(from)
	u.cell = c
	_by_cell[c] = u
	u.moved = true
	u.left = 0
	_take(u)
	return {"k": "regroup", "id": u.id, "from": from, "at": c}


# ---- winning and losing

## hold: turns in a row; count: turns in all; cut: at least so many Japanese battalions without a way back, in a row;
## enemy_hold: at least "n" of these places in Japanese hands, in a row.
func _count_marks() -> void:
	for m: Dictionary in _rules["victory"]["marks"]:
		var id: String = m["id"]
		if m.has("count"):
			held[id] += 1 if owners[m["count"]] == PLAYER else 0
		elif m.has("cut"):
			held[id] = held[id] + 1 if cut_off(ENEMY).size() >= int(m["cut"]) else 0
		elif m.has("enemy_hold"):
			held[id] = held[id] + 1 if (m["enemy_hold"] as Array).filter(func(p: String) -> bool: return owners[p] == ENEMY).size() >= int(m["n"]) else 0
		if held[id] >= int(m["turns"]):
			marks[id] = true
	_check_end()


func held_turns() -> int:
	return held["held12"]


func line_left() -> int:
	return _held_of(_f["line"]).size()


func progress() -> PackedStringArray:
	var out: PackedStringArray = []
	out.append("已坚守罗店 %d 回合　易手 %d 次" % [held_turns(), flips("luodian")])
	var t := "镇外防线还剩 %d 处" % line_left()
	if held["line_lost"] > 0:
		t += "，再丢一回合就被突破"
	out.append(t)
	var n := cut_off(ENEMY).size()
	if n > 0:
		out.append("日军有 %d 个大队被切断后路" % n + ("，已连续 %d 回合" % held["cut"] if held["cut"] > 0 else ""))
	return out


## Very heavy losses take one step off a victory; a force almost wiped out gets no more than "near". They never turn
## it into a defeat.
func _end(r: String, why: String) -> void:
	why = why.replace("{held}", str(held_turns())).replace("{line}", str(line_left()))
	var steps := ["decisive", "campaign", "partial", "near"]
	var i := steps.find(r)
	if i >= 0 and i < 3 and losses(PLAYER) > total(PLAYER) * float(_f.get("wiped_loss", 2.0)):
		r = "near"
		why += "损失超过总兵力的%d%%，部队几乎打光，结果最多算接近历史。" % roundi(100.0 * float(_f["wiped_loss"]))
	elif i >= 0 and i < 3 and losses(PLAYER) > total(PLAYER) * float(_f["heavy_loss"]):
		r = steps[i + 1]
		why += "损失超过总兵力的四分之三，结果降一级。"
	super(r, why)


# ---- saving

func to_dict() -> Dictionary:
	var d := super()
	var wet := []
	for u in units:
		if u.fresh:
			wet.append(u.id)
	var late := {}
	for u in units:
		late[u.id] = u.turn
	d["field"] = {"regroup": regroup_left, "fresh": wet, "turns": late}
	return d


func _fits(d: Dictionary) -> bool:
	if not super(d) or not d.get("field") is Dictionary:
		return false
	var f: Dictionary = d["field"]
	if not _row([f.get("regroup")], "n") or not f.get("fresh") is Array or not f.get("turns") is Dictionary:
		return false
	return (f["fresh"] as Array).all(func(id: Variant) -> bool: return id is String and unit(id) != null) and \
		units.all(func(u: BattleUnit) -> bool: return _row([f["turns"].get(u.id)], "n"))


func from_dict(d: Dictionary) -> bool:
	if not super(d):
		return false
	regroup_left = int(d["field"]["regroup"])
	for u in units:
		u.fresh = u.id in d["field"]["fresh"]
		u.turn = int(d["field"]["turns"][u.id])
	notices.clear()
	return true
