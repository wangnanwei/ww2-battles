class_name Chronicle
extends RefCounted
## What happened to every unit in one game, turn by turn, for the review after the battle (scripts/ui/review.gd).
## Only a record: it reads the state and never changes it, draws no random numbers and asks no rules. It is kept in
## the saved game beside the position ("chronicle"); a game saved before there was a record starts one when loaded.
##
## frames: turn -> what the field looked like when that turn was over; 0 is the start, after the deployment.
##   {"t": turn, "u": {unit id: [col, row, strength]}, "o": {place id: side}}. col -1: off the field.
##   A unit is in a frame from the turn it arrives in. The last frame, when the battle has ended, is `final`.
## events: what happened in each turn, short: {"t", "k", ...}
##   fight: "a" attacker, "o" target, "h" its loss, "b" the attacker's loss, "d" target destroyed, "l" attacker destroyed,
##          "x" the special action, "" for an ordinary attack
##   shell: "by" guns / ships / air / battery, "o" target, "h" loss, "d" destroyed
##   take:  "a" unit, "p" place
##   any other kind of work (build, lay, fall, regroup, stand, blow, push ...): "a" unit
## full: unit id -> full strength at the start, the veterans of the campaign included.

const VERSION := 1
const FIGHTS := ["attack", "storm"]
const FIRE := ["guns", "ships", "air", "battery"]
const WORK := ["build", "lay", "sweep", "fall", "regroup", "stand", "blow", "push", "repair", "dig", "raid"]

var frames: Dictionary = {}      ## int -> frame
var final: Dictionary = {}       ## the field when the battle was over; {} while it goes on
var events: Array = []
var full: Dictionary = {}


func is_empty() -> bool:
	return frames.is_empty() and final.is_empty()


## The field as it is now, kept as the frame of turn `key`. `over`: the battle has ended, this is the last one.
## Units that arrive after turn `key` (at the start of the next one) are left for the next frame.
func snap(s: BattleState, key: int, over := false) -> void:
	var f := {"t": maxi(1, key) if not over else s.turn, "u": {}, "o": {}}
	for u in s.units:
		if not u.arrived or (not over and u.turn > maxi(1, key)):
			continue
		f["u"][u.id] = [u.cell.x, u.cell.y, u.strength] if u.on_map() else [-1, -1, maxi(0, u.strength)]
		if not full.has(u.id):
			full[u.id] = u.full_strength
	for id: String in s.owners:
		f["o"][id] = s.owners[id]
	if over:
		final = f
	else:
		frames[key] = f


## Keeps one thing that happened (an event as the rules return it and the screen shows it).
func note(s: BattleState, e: Dictionary) -> void:
	var k: String = e.get("k", "")
	var t := s.turn
	if k in FIGHTS and s.unit(e.get("id", "")) and s.unit(e.get("target", "")):
		events.append({"t": t, "k": "fight", "a": e["id"], "o": e["target"], "h": int(e.get("hit", 0)), "b": int(e.get("back", 0)),
				"d": int(e.get("dead", false)), "l": int(e.get("lost", false)), "x": str(e.get("tactic", ""))})
	elif k in FIRE and s.unit(e.get("target", "")):
		events.append({"t": t, "k": "shell", "by": k, "o": e["target"], "h": int(e.get("hit", 0)), "d": int(e.get("dead", false))})
	elif k == "move" and str(e.get("took", "")) != "" and s.unit(e.get("id", "")):
		events.append({"t": t, "k": "take", "a": e["id"], "p": e["took"]})
	elif k in WORK and s.unit(e.get("id", "")):
		events.append({"t": t, "k": k, "a": e["id"]})
	if e.has("took") and k != "move" and str(e["took"]) != "" and s.unit(e.get("id", "")):
		events.append({"t": t, "k": "take", "a": e["id"], "p": e["took"]})


## After an undone move: a place it took that its side no longer holds was not taken after all.
func forget_undone(s: BattleState) -> void:
	events = events.filter(func(e: Dictionary) -> bool:
		if e["t"] != s.turn or e["k"] != "take":
			return true
		var u := s.unit(e["a"])
		return u != null and s.owners.get(e["p"], "") == u.side)


## The frames in the order of the timeline: the start, every turn, and the end when there is one.
func timeline() -> Array[Dictionary]:
	var keys := frames.keys()
	keys.sort()
	var out: Array[Dictionary] = []
	for k: int in keys:
		out.append(frames[k].merged({"key": k}))
	if not final.is_empty():
		out.append(final.merged({"key": -1, "end": true}))
	return out


## [col, row, strength] of a unit in a frame, [] when it had not arrived yet.
static func where(f: Dictionary, id: String) -> Array:
	return f["u"].get(id, [])


## What happened in turn `t` that a unit took part in.
func events_of(t: int, id: String) -> Array:
	return events.filter(func(e: Dictionary) -> bool: return e["t"] == t and (e.get("a", "") == id or e.get("o", "") == id))


## What a unit did in the whole game: places taken and enemy units destroyed.
func deeds(id: String) -> Dictionary:
	var took: Array[String] = []
	var kills := 0
	for e: Dictionary in events:
		if e["k"] == "take" and e["a"] == id and not e["p"] in took:
			took.append(e["p"])
		elif e["k"] == "fight" and e["a"] == id and e["d"] == 1:
			kills += 1
		elif e["k"] == "fight" and e["o"] == id and e["l"] == 1:
			kills += 1
	return {"took": took, "kills": kills}


## How a unit left the field in the game: {"k": "on" (still there at the end) / "lost" / "left" / "none" (never came),
## "t": the turn of the frame in which it was first seen gone}.
func fate(id: String) -> Dictionary:
	var gone := -1
	var last: Array = []
	for f: Dictionary in timeline():
		var w := where(f, id)
		if w.is_empty():
			continue
		last = w
		if int(w[0]) < 0 and gone < 0:
			gone = int(f["t"])
		elif int(w[0]) >= 0:
			gone = -1
	if last.is_empty():
		return {"k": "none", "t": 0}
	if int(last[0]) >= 0:
		return {"k": "on", "t": 0}
	return {"k": "lost" if int(last[2]) <= 0 else "left", "t": gone}


# ---- saving

func to_dict() -> Dictionary:
	var f := {}
	for k: int in frames:
		f[str(k)] = frames[k]
	return {"version": VERSION, "frames": f, "final": final, "events": events, "full": full}


## Reads what to_dict made, also after a trip through JSON. False, and nothing kept, when it does not fit the battle.
func from_dict(d: Variant, s: BattleState) -> bool:
	frames.clear()
	final = {}
	events = []
	full = {}
	if not d is Dictionary or int(d.get("version", 0)) != VERSION or not d.get("frames") is Dictionary or not d.get("events") is Array \
			or not d.get("full") is Dictionary or not d.get("final") is Dictionary:
		return false
	var fr := {}
	for k: Variant in d["frames"]:
		if not k is String or not (k as String).is_valid_int():
			return false
		var f := _frame(d["frames"][k], s)
		if f.is_empty():
			return false
		fr[int(k)] = f
	var fin := {}
	if not (d["final"] as Dictionary).is_empty():
		fin = _frame(d["final"], s)
		if fin.is_empty():
			return false
	var ev: Array = []
	for e: Variant in d["events"]:
		if not e is Dictionary or not (e.get("t") is int or e.get("t") is float) or not e.get("k") is String:
			return false
		var c: Dictionary = (e as Dictionary).duplicate()
		c["t"] = int(c["t"])
		for n: String in ["h", "b", "d", "l"]:
			if c.has(n):
				if not (c[n] is int or c[n] is float):
					return false
				c[n] = int(c[n])
		for id: String in ["a", "o"]:
			if c.has(id) and (not c[id] is String or s.unit(c[id]) == null):
				return false
		if c.has("p") and (not c["p"] is String or not s.owners.has(c["p"])):
			return false
		ev.append(c)
	var fu := {}
	for id: Variant in d["full"]:
		var n: Variant = d["full"][id]
		if not id is String or s.unit(id) == null or not (n is int or n is float):
			return false
		fu[id] = int(n)
	frames = fr
	final = fin
	events = ev
	full = fu
	return true


func _frame(v: Variant, s: BattleState) -> Dictionary:
	if not v is Dictionary or not (v.get("t") is int or v.get("t") is float) or not v.get("u") is Dictionary or not v.get("o") is Dictionary:
		return {}
	var f := {"t": int(v["t"]), "u": {}, "o": {}}
	for id: Variant in v["u"]:
		var w: Variant = v["u"][id]
		if not id is String or s.unit(id) == null or not w is Array or (w as Array).size() != 3:
			return {}
		for n: Variant in w:
			if not (n is int or n is float):
				return {}
		f["u"][id] = [int(w[0]), int(w[1]), int(w[2])]
	for id: Variant in v["o"]:
		if not id is String or not s.owners.has(id) or not v["o"][id] in [BattleState.PLAYER, BattleState.ENEMY, ""]:
			return {}
		f["o"][id] = v["o"][id]
	return f
