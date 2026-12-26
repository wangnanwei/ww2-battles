class_name Stars
extends RefCounted
## The goals of the short levels and the best result of each, kept in user://short_levels.cfg. No drawing here.
## A goal in the data: {"k": kind, "n": number, "text": what it says}. Kinds:
## "held" (held to the last turn), "turns" (held at least n turns), "men" (held to the last with at least n strength
## left), "enemy" (the enemy lost at least n points), "breaches" (held to the last, broken through at most n times).
## Each goal met is one star; the goals are meant to be met in their order, the first easy, the last hard.

static var file := "user://short_levels.cfg"      ## tests point it elsewhere


## For each goal, whether this result met it.
static func check(goals: Array, score: Dictionary) -> Array[bool]:
	var out: Array[bool] = []
	for g: Dictionary in goals:
		var n := int(g.get("n", 0))
		var met := false
		match g["k"]:
			"held":
				met = score["result"] == "held"
			"turns":
				met = int(score["turns"]) >= n
			"men":
				met = score["result"] == "held" and int(score["men"]) >= n
			"enemy":
				met = int(score["enemy"]) >= n
			"breaches":
				met = score["result"] == "held" and int(score["breaches"]) <= n
		out.append(met)
	return out


static func count(met: Array) -> int:
	return met.count(true)


## Three marks, filled for the stars won: ★★☆.
static func marks(n: int, of := 3) -> String:
	return "★".repeat(n) + "☆".repeat(maxi(0, of - n))


## The best result so far of a level: {"stars", "met", "line"}, empty when it was never played to the end.
static func best(id: String) -> Dictionary:
	var c := ConfigFile.new()
	if c.load(file) != OK or not c.has_section(id):
		return {}
	return {"stars": int(c.get_value(id, "stars", 0)), "met": c.get_value(id, "met", []), "line": str(c.get_value(id, "line", "")), "plays": int(c.get_value(id, "plays", 0))}


## Keeps this result when it is better than the best so far (more stars; with as many, the newer one).
## Returns true when it is a new best.
static func record(id: String, met: Array, line: String) -> bool:
	var c := ConfigFile.new()
	c.load(file)
	var n := count(met)
	c.set_value(id, "plays", int(c.get_value(id, "plays", 0)) + 1)
	var better := not c.has_section_key(id, "stars") or n >= int(c.get_value(id, "stars", 0))
	if better:
		c.set_value(id, "stars", n)
		c.set_value(id, "met", met)
		c.set_value(id, "line", line)
	c.save(file)
	return better
