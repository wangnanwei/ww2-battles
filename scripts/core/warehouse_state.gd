class_name WarehouseState
extends RefCounted
## Rules of the short fights where a few companies hold one place against attacks from several sides: the Sihang
## Warehouse (four companies, five posts, eight turns) and the county town of Baoshan. No drawing here.
## The posts, their names, the post that fires on every side ("support"), the side the guns hit ("guns_on"),
## how it ends ("end": "cross" over the bridge, or "stand" to the last) come from the data; missing ones are the
## Sihang Warehouse's, as below.

const SIDES: Array[String] = ["west", "north", "gate"]
const POSTS: Array[String] = ["west", "north", "gate", "roof", "inside"]
const NAMES := {"west": "西墙", "north": "北面", "gate": "大门", "roof": "楼顶", "inside": "楼里"}

const BREAK := 1.5              ## an attack so much stronger than the defence gets to the wall

var data: Dictionary
var sides: Array[String] = []
var posts: Array[String] = []
var names: Dictionary = {}
var support := "roof"          ## the post whose fire helps every side; "" for none
var turn := 1
var strength: Dictionary[String, int] = {}
var post: Dictionary[String, String] = {}
var wall: Dictionary[String, int] = {}
var breaches := 0
var result := ""               ## "" while it goes on, "held" or "lost"
var enemy := 0.0               ## what the attacks cost the enemy, in strength points 【玩法】
var rng := RandomNumberGenerator.new()


func _init(p_data: Dictionary, seed_ := 0) -> void:
	data = p_data
	if seed_ != 0:
		rng.seed = seed_
	else:
		rng.randomize()
	sides.assign(data.get("sides", SIDES))
	posts.assign(data.get("posts", POSTS))
	names = data.get("names", NAMES)
	support = data.get("support", "roof")
	if not support in posts:
		support = ""
	for u: Dictionary in data["units"]:
		strength[u["id"]] = int(data["strength"])
	post.assign(data.get("start", {"k1": "north", "k2": "inside", "k3": "west", "mg": "roof"}))
	for s in sides:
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
	if result != "" or not p in posts or strength.get(id, 0) <= 0:
		return false
	post[id] = p
	return true


func _men(p: String) -> int:
	return at(p).reduce(func(a: int, id: String) -> int: return a + strength[id], 0)


## Fire from the roof helps every side.
func roof_fire() -> float:
	var x := 0.0
	if support != "":
		var best: Dictionary = data.get("support_fire", {"mg": 0.6})       # the heavy weapons fire best from there
		for id in at(support):
			x += strength[id] * float(best.get(id, best.get("*", 0.3)))
	return x


func defence(side: String) -> float:
	return _men(side) * (0.5 + 0.5 * wall[side] / float(data["wall"])) + roof_fire()


func attack_on(side: String) -> float:
	return float(now()["attack"].get(side, 0))


## The side that the guns of this turn hit.
func guns_on() -> String:
	return data.get("guns_on", "west")


## How many turns were held to the end: all of them when it was held.
func held_turns() -> int:
	return (data["turns"] as Array).size() if result == "held" else turn - 1


## The numbers that the goals of a short level are judged by.
func score() -> Dictionary:
	return {"result": result, "turns": held_turns(), "men": total(), "breaches": breaches, "enemy": int(enemy)}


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


func _alive() -> Array[String]:
	var out: Array[String] = []
	for id in strength:
		if strength[id] > 0:
			out.append(id)
	return out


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


## Plays the turn. Events: {k="guns", hit}, {k="air", lost}, {k="attack", side, lost, wall, broke, cost}, {k="dig", found},
## {k="repair", side, n}, {k="cross", id, lost}.
func play() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if result != "":
		return out
	var t := now()
	var g := guns_on()
	if int(t["guns"]) > 0:
		wall[g] = maxi(0, wall[g] - _round(int(t["guns"]) * 0.8))
		out.append({"k": "guns", "lost": _hurt(at(g), _round(int(t["guns"]) * 0.22)), "side": g})
	if int(t.get("air", 0)) > 0:          # bombs fall on every post; those inside the walls are hurt as well
		var all: Array[String] = []
		for p in posts:
			all.append_array(at(p))
		out.append({"k": "air", "lost": _hurt(all, _round(int(t["air"]) * 0.5))})
	if t.get("dig", false):
		var found := not at("inside").is_empty()
		if not found:
			wall["west"] = maxi(0, wall["west"] - 5)
		out.append({"k": "dig", "found": found, "side": "west"})
	for side in sides:
		var a := attack_on(side) * rng.randf_range(0.85, 1.15)
		if a <= 0.0:
			continue
		var d := defence(side)
		var r := a / maxf(1.0, d)
		var broke := r > BREAK or (at(side).is_empty() and a >= 8.0)       # nobody at the foot of the wall
		var cost := minf(a * 0.6, d * 0.25 + (a * 0.12 if broke else 0.0))       # what the defenders' fire costs them 【玩法】
		enemy += cost
		var was := wall[side]
		wall[side] = maxi(0, wall[side] - (3 if broke else 1 if r > 0.95 or t.get("armor", false) else 0))
		var who := at(side)
		if broke:
			breaches += 1
			if who.is_empty():               # those inside have to throw them out again
				who = at("inside")
			if who.is_empty():
				who = at(support) if support != "" else _alive()
		out.append({"k": "attack", "side": side, "size": a, "lost": _hurt(who, _round(minf(4.0, r * r * 0.55 + (1.0 if broke else 0.0)))), "wall": was - wall[side], "broke": broke, "cost": cost})
		if breaches >= int(data["breaches"]) or total() <= int(data.get("lose_at", data["strength"])):
			result = "lost"
			return out
	if is_last():
		if data.get("end", "cross") == "cross":
			out.append_array(_cross())
		result = "held"
		return out
	for id in at("inside"):
		var worst: String = sides[0]
		for side in sides:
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
