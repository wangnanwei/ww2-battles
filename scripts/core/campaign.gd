class_name Campaign
extends RefCounted
## The four battles played one after another. A division that fought in one battle carries what is left of it into
## the next one it fights in: kept well, a little stronger; badly mauled, weaker. The course of history stays the same.
## Which counters belong to which division is data (battles/campaign.json); what each battle left is kept in a file.

const DATA := "res://battles/campaign.json"
const FILE := "user://campaign.json"

var order: PackedStringArray = []
var short: Dictionary = {}
var formations: Array = []
var steps: Array = []
var par: Dictionary = {}       ## battle -> share of a division's strength that is left when it fares as in history
var column_most := 1
var least := 2
var done: Dictionary = {}       ## battle -> {"result", "level", "kept": {division -> record}}
var file := FILE


static func open(p_file := FILE) -> Campaign:
	var c := Campaign.new()
	c.file = p_file
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	c.order = PackedStringArray(d["order"])
	c.short = d["short"]
	c.formations = d["formations"]
	c.steps = d["steps"]
	c.par = d["par"]
	c.column_most = int(d["column_most"])
	c.least = int(d["least"])
	if FileAccess.file_exists(p_file):
		var s: Variant = JSON.parse_string(FileAccess.get_file_as_string(p_file))
		if s is Dictionary and s.get("done") is Dictionary:
			for b: String in s["done"]:
				if b in c.order and s["done"][b] is Dictionary and s["done"][b].get("kept") is Dictionary:
					c.done[b] = s["done"][b]
	return c


func save() -> void:
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"version": 1, "done": done}, " "))


## Starts again from the first battle.
func clear() -> void:
	done.clear()
	DirAccess.remove_absolute(file)


func started() -> bool:
	return not done.is_empty()


## The battle to play next, "" when all four are done.
func next_battle() -> String:
	for b in order:
		if not done.has(b):
			return b
	return ""


func number(battle: String) -> int:
	return order.find(battle) + 1


## The divisions that have counters in this battle.
func in_battle(battle: String) -> Array:
	return formations.filter(func(f: Dictionary) -> bool: return f["units"].has(battle))


## The last battle before this one in which the division fought, with what it left: {} if none.
func before(f: Dictionary, battle: String) -> Dictionary:
	var best := {}
	for i in range(order.find(battle) - 1, -1, -1):
		var b := order[i]
		if done.has(b) and done[b]["kept"].has(f["key"]):
			best = done[b]["kept"][f["key"]].merged({"battle": b})
			break
	return best


## How much stronger (or weaker) each counter of this battle starts: unit id -> points. Retreating columns change
## less; nobody drops below `least`.
func changes(state: BattleState) -> Dictionary:
	var out := {}
	for f: Dictionary in in_battle(state.battle):
		var b := before(f, state.battle)
		if b.is_empty():
			continue
		for id: String in f["units"][state.battle]:
			var u := state.unit(id)
			if u == null:
				continue
			var n := int(step(float(b["kept"]), b["battle"])["change"])
			if n > 1 and (b["took"] as Array).is_empty() and int(b["kills"]) == 0:      # kept whole because it hardly fought
				n = 1
			if u.kind == "column":
				n = clampi(n, -column_most, column_most)
			var base := u.full_strength - int(state.veterans.get(id, 0))
			out[id] = maxi(n, mini(0, least - base))
	return out


## The line of the data for a share of strength kept in a battle, measured against what was left in history.
func step(kept: float, battle: String) -> Dictionary:
	var d := kept - float(par.get(battle, 0.5))
	for s: Dictionary in steps:
		if d >= float(s["from"]) - 0.0001:
			return s
	return steps[-1]


## Notes what the battle that has just ended left of each division. `deeds` is what its counters did:
## unit id -> {"took": [place names], "kills": n}.
func record(state: BattleState, deeds: Dictionary) -> void:
	var kept := {}
	for f: Dictionary in in_battle(state.battle):
		var start := 0
		var end := 0
		var lost := 0
		var took: Array = []
		var kills := 0
		for id: String in f["units"][state.battle]:
			var u := state.unit(id)
			if u == null or not u.arrived:
				continue
			start += u.full_strength
			end += maxi(0, u.strength)
			lost += 1 if u.strength <= 0 else 0
			var d: Dictionary = deeds.get(id, {})
			for p: String in d.get("took", []):
				if not p in took:
					took.append(p)
			kills += int(d.get("kills", 0))
		if start == 0:
			continue
		kept[f["key"]] = {"kept": snappedf(float(end) / start, 0.01), "start": start, "end": end, "lost": lost, "took": took, "kills": kills}
	done[state.battle] = {"result": state.result, "level": int(state.level), "kept": kept}


func formation(key: String) -> Dictionary:
	for f: Dictionary in formations:
		if f["key"] == key:
			return f
	return {}


## One line on what a division did in a battle, for the pages that tell its story.
func deeds_line(r: Dictionary) -> String:
	var t := "保住%d%%" % roundi(float(r["kept"]) * 100)
	if not (r["took"] as Array).is_empty():
		t += "，攻占" + "、".join(r["took"])
	if int(r["kills"]) > 0:
		t += "，消灭日军%d个部队" % int(r["kills"])
	if int(r["lost"]) > 0:
		t += "，%d个部队被打光" % int(r["lost"])
	return t


## One line per division of this battle that fought before: where, what it did, and what that changes now.
## `change` is the result of changes() for the same battle.
func roster(battle: String, change: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for f: Dictionary in in_battle(battle):
		var b := before(f, battle)
		if b.is_empty():
			continue
		var n := int(change.get(f["units"][battle][0], 0))
		out.append("%s　%s：%s。%s" % [f["name"], short[b["battle"]], deeds_line(b), "兵力不变" if n == 0 else "[color=%s]兵力%+d[/color]" % ["#8fb7d6" if n > 0 else "#e8a090", n]])
	return out
