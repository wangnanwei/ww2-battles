class_name Solo
extends Campaign
## One division through the four battles. The player commands only its counters; the other Chinese units are moved by
## the computer (FriendAI). A battle without the division is shown as the history film instead. What each battle leaves
## of the division is carried into the next one as in the campaign; only this division carries anything.
## The divisions on offer are data (battles/solo.json); the record is kept in its own file.

const LIST := "res://battles/solo.json"
const SAVE := "user://solo.json"
const ELSEWHERE := "elsewhere"     ## the result noted for a battle that the division was not in

var key := ""
var info: Dictionary = {}          ## the division's entry in solo.json


## Every division on offer, in the order of the menu.
static func all() -> Array:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST))
	return d["formations"] if d is Dictionary else []


static func find(k: String) -> Dictionary:
	for f: Dictionary in all():
		if f["key"] == k:
			return f
	return {}


## The division of the game kept in the file, "" when there is none.
static func saved_key(p_file := SAVE) -> String:
	if not FileAccess.file_exists(p_file):
		return ""
	var s: Variant = JSON.parse_string(FileAccess.get_file_as_string(p_file))
	return str(s.get("key", "")) if s is Dictionary else ""


## The game of this division as far as it has been played; the one in the file when `p_key` is "".
## null when there is no such division.
static func read(p_key := "", p_file := SAVE) -> Solo:
	var k := p_key if p_key != "" else saved_key(p_file)
	var f := find(k)
	if f.is_empty():
		return null
	var c := Solo.new()
	c.file = p_file
	c.key = k
	c.info = f
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	c.order = PackedStringArray(d["order"])
	c.short = d["short"]
	c.steps = d["steps"]
	c.par = d["par"]
	c.column_most = int(d["column_most"])
	c.least = int(d["least"])
	c.formations = [{"key": k, "name": f["name"], "units": f["units"]}]
	if saved_key(p_file) == k:
		var s: Variant = JSON.parse_string(FileAccess.get_file_as_string(p_file))
		if s is Dictionary and s.get("done") is Dictionary:
			for b: String in s["done"]:
				if b in c.order and s["done"][b] is Dictionary and s["done"][b].get("kept") is Dictionary:
					c.done[b] = s["done"][b]
	return c


## A new game with this division, from the first battle; it replaces the one in the file.
static func begin(k: String, p_file := SAVE) -> Solo:
	var c := read(k, p_file)
	if c:
		c.done.clear()
		c.save()
	return c


func save() -> void:
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"version": 1, "key": key, "done": done}, " "))


## Whether the division has counters in this battle.
func present(battle: String) -> bool:
	return (info["units"] as Dictionary).has(battle)


## The ids of the division's counters in this battle.
func own(battle: String) -> Array:
	return info["units"].get(battle, [])


## Where the division was while this battle was fought without it: {text, src, tag}.
func elsewhere(battle: String) -> Dictionary:
	return info.get("elsewhere", {}).get(battle, {"text": "%s不在这一场。" % info["name"], "src": "", "tag": "待核实"})


## Notes that the battle went by without the division, after its film or when it was skipped.
func pass_by(battle: String) -> void:
	done[battle] = {"result": ELSEWHERE, "level": 0, "kept": {}}


## The record of the division in a battle it fought, {} if none.
func kept(battle: String) -> Dictionary:
	return done.get(battle, {}).get("kept", {}).get(key, {})


## All the battles it fought: kept share over all of them, places taken, units lost.
func totals() -> Dictionary:
	var start := 0
	var end := 0
	var took: Array = []
	var lost := 0
	var kills := 0
	var fought := 0
	for b in order:
		var r := kept(b)
		if r.is_empty():
			continue
		fought += 1
		start += int(r["start"])
		end += int(r["end"])
		lost += int(r["lost"])
		kills += int(r["kills"])
		for p: String in r["took"]:
			if not p in took:
				took.append(p)
	return {"fought": fought, "start": start, "end": end, "took": took, "lost": lost, "kills": kills}
