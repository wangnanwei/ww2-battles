class_name Choices
extends RefCounted
## Battlefield choices: at certain moments of a battle an order or a report asks the player to decide, and the choice
## changes the rules for a while. The events are data, battles/<battle>/events.json; this file knows only the kinds
## of effect. No drawing here.
##
## The screen sets `ask` and shows `pending`. Without a screen (the computer, the test bots) nobody asks: the
## historical option is taken at once. The environment variable WW2_CHOICE=1 takes the first of the other options
## instead, WW2_CHOICE=2 the second (or the last there is), so that the automatic games can try the other courses too;
## WW2_CHOICE=order=now,baihe=go names options of single events.
##
## Event: {id, title, date (month * 100 + day), night (optional), until (optional last date), if (optional, a
## condition as in the victory rules: held / enemy), variants (optional), units (who is concerned, for the
## single-division mode), need (optional: at least one of these units must be on the map), text, source, options: [{id, name, text, history (true for the one taken in 1937), effects}],
## history: {text, source, tag}}.
## Effects, every one a Dictionary with one key:
##   boost:   {units: [ids] | near: {place, within} | area: {place, from, to}, side, fire, hold, stay, quiet, turns}
##            fire multiplies the damage the units deal, hold the damage they take; stay: they may not move;
##            quiet: they may not attack. For `turns` turns, this one included. near is fixed when the choice is
##            made; area counts whoever stands there at the moment.
##   arrive:  {unit, cell, delay}         a reinforcement comes elsewhere or later (delay may be negative)
##   strength:{unit, n}                   strength now, never below 1 or above full
##   guns:    {after, n}                  heavy guns: n more shots in the turn `after` turns from now
##   set:     {key: value}                changes the course of events (the "variant" of the data), e.g. when the
##                                        counter-attack may be ordered or when the order to retreat comes
##   give_up: [ids]                       these units are left to their fate: they do not count as preserved

const ENV := "WW2_CHOICE"

var events: Array[Dictionary] = []
var ask := false               ## a screen will show the card; otherwise the choice is made at once
var picked: Dictionary = {}    ## event id -> option id
var at: Dictionary = {}        ## event id -> turn in which it was decided
var who: Dictionary = {}       ## event id -> unit ids fixed when it was decided
var pending := ""              ## event waiting for the player's answer
var _gone: Dictionary = {}     ## units left to their fate
var _force := -1               ## WW2_CHOICE, or -1
var _named: Dictionary = {}    ## WW2_CHOICE as event=option pairs
var _homes: Dictionary = {}    ## unit id -> where it came on in the data, before a choice moved it


func read(folder: String) -> void:
	events.clear()
	var p := folder + "/events.json"
	if FileAccess.file_exists(p):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if d is Dictionary:
			events.assign(d["events"])
		else:
			push_error("读不到战场抉择：" + p)
	var f := OS.get_environment(ENV)
	_force = f.to_int() if f.is_valid_int() else -1
	_named.clear()
	for pair: String in f.split(",", false):         # "order=now,baihe=go": these options, the others historical
		if "=" in pair:
			_named[pair.get_slice("=", 0)] = pair.get_slice("=", 1)


## Forgets every choice; `s`: the battle, so that reinforcements come where the data says again.
func clear(s: BattleState = null) -> void:
	if s:
		for id: String in _homes:
			s.unit(id).home = _homes[id]
	_homes.clear()
	picked.clear()
	at.clear()
	who.clear()
	pending = ""
	_gone.clear()


func event(id: String) -> Dictionary:
	for e in events:
		if e["id"] == id:
			return e
	return {}


static func option(e: Dictionary, id: String) -> Dictionary:
	for o: Dictionary in e["options"]:
		if o["id"] == id:
			return o
	return {}


## The option that was taken in 1937.
static func historical(e: Dictionary) -> Dictionary:
	for o: Dictionary in e["options"]:
		if o.get("history", false):
			return o
	return e["options"][0]


## What a player without a screen takes.
func default_of(e: Dictionary) -> String:
	var real := historical(e)
	if not option(e, _named.get(e["id"], "")).is_empty():
		return _named[e["id"]]
	if _force <= 0:
		return real["id"]
	var other: Array = (e["options"] as Array).filter(func(o: Dictionary) -> bool: return o != real)
	return other[mini(_force, other.size()) - 1]["id"]


# ---- when

## Called when a turn of the player begins. Finds the event that is due; without a screen decides it at once.
func begin_turn(s: BattleState) -> void:
	if pending != "" or s.phase != BattleState.Phase.PLAY:
		return
	for e in events:
		if not picked.has(e["id"]) and _due(s, e):
			pending = e["id"]
			if not ask:
				choose(s, default_of(e))
			if pending != "":
				return
	for e in events:          # the turn's extra heavy guns
		var o := option(e, picked.get(e["id"], ""))
		for x: Dictionary in o.get("effects", []):
			if x.has("guns") and s.turn == int(at[e["id"]]) + int(x["guns"]["after"]):
				s.guns_left += int(x["guns"]["n"])


func _due(s: BattleState, e: Dictionary) -> bool:
	if e.has("variants") and not s.variant["id"] in e["variants"]:
		return false
	var now := s.date()
	if now < int(e["date"]) or now > int(e.get("until", e["date"])):
		return false
	if e.has("night") and bool(e["night"]) != s.is_night():
		return false
	if e.has("need") and not (e["need"] as Array).any(func(id: String) -> bool: return s.unit(id) != null and s.unit(id).on_map()):
		return false
	return not e.has("if") or s._true(e["if"])


## The player has to answer before the turn can end; a turn ended without an answer takes the default.
func settle(s: BattleState) -> void:
	if pending != "":
		choose(s, default_of(event(pending)))


# ---- deciding

## Takes an option of the pending event. Returns false if there is no such event or option.
func choose(s: BattleState, option_id: String) -> bool:
	var e := event(pending)
	var o := option(e, option_id) if not e.is_empty() else {}
	if o.is_empty():
		return false
	picked[e["id"]] = option_id
	at[e["id"]] = s.turn
	pending = ""
	var ids: Array = []
	for x: Dictionary in o.get("effects", []):
		if x.has("boost") and x["boost"].has("near"):
			var n: Dictionary = x["boost"]["near"]
			var c: Vector2i = s.map.place(n["place"])["cell"]
			for u in s.units:
				if u.on_map() and u.side == x["boost"].get("side", BattleState.PLAYER) and s.map.distance(u.cell, c) <= int(n["within"]):
					ids.append(u.id)
	who[e["id"]] = ids
	_apply(s, e, o, true)
	return true


## `now`: also what happens once (strength); otherwise only what lasts, as after loading a game.
func _apply(s: BattleState, e: Dictionary, o: Dictionary, now: bool) -> void:
	for x: Dictionary in o.get("effects", []):
		if x.has("arrive"):
			var a: Dictionary = x["arrive"]
			var u := s.unit(a["unit"])
			if u and not u.arrived:
				if a.has("cell"):
					if not _homes.has(u.id):
						_homes[u.id] = u.home
					u.home = BattleState._cell(a["cell"])
				# after loading, the turn of the data again; where the rules save the turn, they put it back afterwards
				if int(a.get("delay", 0)) != 0:
					u.turn = maxi(s.turn + 1, u.turn + int(a["delay"]))
		elif x.has("strength") and now:
			var u := s.unit(x["strength"]["unit"])
			if u and u.on_map():
				u.strength = clampi(u.strength + int(x["strength"]["n"]), 1, maxi(u.strength, u.full_strength))
		elif x.has("set"):
			_merge(s.variant, x["set"])
		elif x.has("give_up"):
			for id: String in x["give_up"]:
				_gone[id] = true


static func _merge(to: Dictionary, what: Dictionary) -> void:
	for k: String in what:
		if what[k] is Dictionary and to.get(k) is Dictionary:
			_merge(to[k], what[k])
		else:
			to[k] = what[k]


# ---- what the rules ask

## The boosts that hold for this unit now.
func _boosts(s: BattleState, u: BattleUnit) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in picked:
		var e := event(id)
		for x: Dictionary in option(e, picked[id]).get("effects", []):
			if not x.has("boost"):
				continue
			var b: Dictionary = x["boost"]
			if u.side != b.get("side", BattleState.PLAYER) or s.turn >= int(at[id]) + int(b.get("turns", 1)):
				continue
			if b.has("units") and not u.id in b["units"]:
				continue
			if b.has("near") and not u.id in who.get(id, []):
				continue
			if b.has("area"):
				var c: Vector2i = s.map.place(b["area"]["place"])["cell"]
				var d := s.map.distance(u.cell, c) if u.on_map() else 1 << 20
				if d < int(b["area"].get("from", 0)) or d > int(b["area"]["to"]):
					continue
			out.append(b)
	return out


func fire(s: BattleState, u: BattleUnit) -> float:
	var m := 1.0
	for b in _boosts(s, u):
		m *= float(b.get("fire", 1.0))
	return m


func hold(s: BattleState, u: BattleUnit) -> float:
	var m := 1.0
	for b in _boosts(s, u):
		m *= float(b.get("hold", 1.0))
	return m


func stays(s: BattleState, u: BattleUnit) -> bool:
	return _boosts(s, u).any(func(b: Dictionary) -> bool: return b.get("stay", false))


func quiet(s: BattleState, u: BattleUnit) -> bool:
	return _boosts(s, u).any(func(b: Dictionary) -> bool: return b.get("quiet", false))


func gave_up(id: String) -> bool:
	return _gone.has(id)


## For the panel: what the choices still do to this unit, in words; empty if nothing.
func unit_note(s: BattleState, u: BattleUnit) -> String:
	var out: PackedStringArray = []
	for id: String in picked:
		var e := event(id)
		var o := option(e, picked[id])
		for x: Dictionary in o.get("effects", []):
			if x.has("boost") and x["boost"] in _boosts(s, u):
				var left := int(at[id]) + int(x["boost"].get("turns", 1)) - s.turn
				out.append("%s：%s（还有%d回合）" % [e["title"], o["name"], left] if left < 50 else "%s：%s" % [e["title"], o["name"]])
				break
	if gave_up(u.id):
		out.append("奉命留守，不算保住")
	return "；".join(out)


# ---- saving

func to_dict() -> Dictionary:
	return {"picked": picked.duplicate(), "at": at.duplicate(), "who": who.duplicate(true), "pending": pending}


## Games saved before there were choices have none, and the caller does not ask then.
func fits(s: BattleState, d: Variant) -> bool:
	if not d is Dictionary or not d.get("picked") is Dictionary or not d.get("at") is Dictionary or not d.get("who") is Dictionary or not d.get("pending") is String:
		return false
	for id: Variant in d["picked"]:
		var e := event(str(id))
		if e.is_empty() or not d["picked"][id] is String or option(e, d["picked"][id]).is_empty() or not BattleState._row([d["at"].get(id)], "n"):
			return false
		var w: Variant = d["who"].get(id, [])
		if not w is Array or not (w as Array).all(func(x: Variant) -> bool: return x is String and s.unit(x) != null):
			return false
	return d["pending"] == "" or not event(d["pending"]).is_empty()


## After the position itself has been read: what the choices still do.
func restore(s: BattleState, d: Variant) -> void:
	clear(s)
	if not d is Dictionary:
		return
	for id: String in d["picked"]:
		picked[id] = d["picked"][id]
		at[id] = int(d["at"][id])
		who[id] = (d["who"].get(id, []) as Array).duplicate()
		_apply(s, event(id), option(event(id), picked[id]), false)
	pending = d["pending"]
