class_name WarehouseState
extends RefCounted
## Rules of the short fight at the Sihang Warehouse: four companies, five posts, eight turns. No drawing here.

const SIDES: Array[String] = ["west", "north", "gate"]
const POSTS: Array[String] = ["west", "north", "gate", "roof", "inside"]
const NAMES := {"west": "西墙", "north": "北面", "gate": "大门", "roof": "楼顶", "inside": "楼里"}

const BREAK := 1.5              ## an attack so much stronger than the defence gets to the wall

var data: Dictionary
var turn := 1
var strength: Dictionary[String, int] = {}
var post: Dictionary[String, String] = {}
var wall: Dictionary[String, int] = {}
var breaches := 0
var result := ""               ## "" while it goes on, "held" or "lost"
var rng := RandomNumberGenerator.new()


func _init(p_data: Dictionary, seed_ := 0) -> void:
	data = p_data
	if seed_ != 0:
		rng.seed = seed_
	else:
		rng.randomize()
	for u: Dictionary in data["units"]:
		strength[u["id"]] = int(data["strength"])
	post.assign({"k1": "north", "k2": "inside", "k3": "west", "mg": "roof"})
	for s in SIDES:
		wall[s] = int(data["wall"])


func now() -> Dictionary:
	return data["turns"][turn - 1]


func is_last() -> bool:
	return turn == (data["turns"] as Array).size()


func total() -> int:
	return strength.values().reduce(func(a: int, b: int) -> int: return a + b, 0)


func at(p: String) -> Array[String]:
	var out: Array[String] = []
	for id in strength:
		if post[id] == p and strength[id] > 0:
			out.append(id)
	return out


func place(id: String, p: String) -> bool:
	if result != "" or not p in POSTS or strength.get(id, 0) <= 0:
		return false
	post[id] = p
	return true


func _men(p: String) -> int:
	return at(p).reduce(func(a: int, id: String) -> int: return a + strength[id], 0)


## Fire from the roof helps every side.
func roof_fire() -> float:
	var x := 0.0
	for id in at("roof"):
		x += strength[id] * (0.6 if id == "mg" else 0.3)
	return x


func defence(side: String) -> float:
	return _men(side) * (0.5 + 0.5 * wall[side] / float(data["wall"])) + roof_fire()


func attack_on(side: String) -> float:
	return float(now()["attack"][side])


## How it looks for a side as things stand: "" (nobody comes), "ok", "tight" or "bad".
func outlook(side: String) -> String:
	var a := attack_on(side)
	if a <= 0.0:
		return ""
	var r := a / maxf(1.0, defence(side))
	return "bad" if r >= BREAK - 0.15 or (at(side).is_empty() and a >= 7.0) else "ok" if r < 0.95 else "tight"


## What can be seen of the enemy, in words.
func seen(side: String) -> String:
	var a := attack_on(side)
	return "没有动静" if a <= 0.0 else "零星射击" if a < 8 else "小股进攻" if a < 13 else "大批进攻"


func _hurt(ids: Array[String], n: int) -> Dictionary:
	var out := {}
	for i in n:
		var live := ids.filter(func(id: String) -> bool: return strength[id] > 0)
		if live.is_empty():
			break
		var id: String = live[rng.randi() % live.size()]
		strength[id] -= 1
		out[id] = out.get(id, 0) + 1
	return out


func _round(x: float) -> int:
	return int(x) + (1 if rng.randf() < x - int(x) else 0)


## Plays the turn. Events: {k="guns", hit}, {k="attack", side, lost, wall, broke}, {k="dig", found}, {k="repair", side, n}, {k="cross", id, lost}.
func play() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if result != "":
		return out
	var t := now()
	if int(t["guns"]) > 0:
		wall["west"] = maxi(0, wall["west"] - _round(int(t["guns"]) * 0.8))
		out.append({"k": "guns", "lost": _hurt(at("west"), _round(int(t["guns"]) * 0.22)), "side": "west"})
	if t["dig"]:
		var found := not at("inside").is_empty()
		if not found:
			wall["west"] = maxi(0, wall["west"] - 5)
		out.append({"k": "dig", "found": found, "side": "west"})
	for side in SIDES:
		var a := attack_on(side) * rng.randf_range(0.85, 1.15)
		if a <= 0.0:
			continue
		var r := a / maxf(1.0, defence(side))
		var broke := r > BREAK or (at(side).is_empty() and a >= 8.0)       # nobody at the foot of the wall
		var was := wall[side]
		wall[side] = maxi(0, wall[side] - (3 if broke else 1 if r > 0.95 or t["armor"] else 0))
		var who := at(side)
		if broke:
			breaches += 1
			if who.is_empty():               # those inside have to throw them out again
				who = at("inside")
			if who.is_empty():
				who = at("roof")
		out.append({"k": "attack", "side": side, "size": a, "lost": _hurt(who, _round(minf(4.0, r * r * 0.55 + (1.0 if broke else 0.0)))), "wall": was - wall[side], "broke": broke})
		if breaches >= int(data["breaches"]) or total() <= int(data["strength"]):
			result = "lost"
			return out
	if is_last():
		out.append_array(_cross())
		result = "held"
		return out
	for id in at("inside"):
		var worst := "west"
		for side in SIDES:
			if wall[side] < wall[worst]:
				worst = side
		var n := mini(2, int(data["wall"]) - wall[worst])
		if n > 0:
			wall[worst] += n
			out.append({"k": "repair", "side": worst, "n": n, "id": id})
	turn += 1
	return out


## Over the bridge: those inside go first while the others cover them, then the rest.
func _cross() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cover := roof_fire() + _men("west") * 0.5
	for p: String in ["inside", "gate", "north", "west", "roof"]:
		for id in at(p):
			out.append({"k": "cross", "id": id, "lost": _hurt([id], _round(maxf(0.25, 2.0 - cover * 0.13)))})
	return out
