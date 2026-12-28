class_name HistoryTrack
extends RefCounted
## Where every unit stood in 1937, turn by turn, worked out from the history film's script (replay.json): the same
## steps the film shows, done on a fresh field without pictures. For the review after a battle, to put the player's
## game beside what really happened on the same map (scripts/ui/review.gd). It asks no rules and draws no random numbers.
##
## The frames have the form of the game's own record (scripts/core/chronicle.gd), so the two can be shown the same way:
##   {"t": turn of the history, "u": {unit id: [col, row, strength]}, "o": {place id: side}}, col -1 = off the field.
## Frame 0 is the start; frame t is the field when the film's steps of turn t are done.
## Where the film moves a unit only "near" a place, the exact square is the film's own choice, not a fact: the
## places and the losses are from the sources, the squares are 【推定】.

var frames: Dictionary = {}     ## history turn -> frame
var last := 0                   ## the last turn the film tells
var told: Dictionary = {}       ## unit id -> the history turns in which the film names it
var places: Dictionary = {}     ## place id -> true: the places whose taking the film tells. Only these are compared;
								## who held any other place on a later day the film does not say.


## The 1937 course of the battle in `folder`, or an empty track if the battle has no film.
static func of(folder: String) -> HistoryTrack:
	var h := HistoryTrack.new()
	var path := folder + "/replay.json"
	if not FileAccess.file_exists(path):
		return h
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var s := BattleState.load_battle(folder, 1)
	if not d is Dictionary or s == null:
		return h
	h.run(s, d.get("steps", []))
	return h


func is_empty() -> bool:
	return frames.is_empty()


## Does the steps on `s` (a field as loaded, before anybody moved) and keeps the field after each turn.
func run(s: BattleState, steps: Array) -> void:
	start(s)
	frames[0] = _snap(s, 0)
	var t := 1
	for st: Dictionary in steps:
		var nt := int(st["turn"])
		while t < nt:            # the turns the film passes over: nothing moved
			frames[t] = _snap(s, t)
			t += 1
		play(s, st)
		for a: Dictionary in st.get("do", []):
			if a["k"] == "take" or (a["k"] == "go" and a.has("take")):
				places[a.get("place", a.get("take"))] = true
			for k: String in ["id", "target"]:
				var id: Variant = a.get(k)
				if id is String and s.unit(id):
					if not told.has(id):
						told[id] = []
					if not nt in told[id]:
						told[id].append(nt)
		frames[nt] = _snap(s, nt)
		t = nt + 1
		last = nt


## The field as the film starts it: the units that come later are not there yet.
static func start(s: BattleState) -> void:
	s.phase = BattleState.Phase.PLAY
	for u in s.units:
		if u.turn > 1:
			s.put(u, HexMap.NONE)
			u.arrived = false


## The frame of history turn t, or the nearest one before it; the last one after the film ends.
func at(t: int) -> Dictionary:
	if frames.is_empty():
		return {}
	for k in range(mini(t, last), -1, -1):
		if frames.has(k):
			return frames[k]
	return frames[0]


## One step of the film on the field, without showing it.
static func play(s: BattleState, st: Dictionary) -> void:
	s.turn = int(st["turn"])
	for a: Dictionary in st.get("do", []):
		act(s, a)


## One thing a unit did in the film. The film (scripts/ui/replay.gd) does the same and shows it.
static func act(s: BattleState, a: Dictionary) -> void:
	match a["k"]:
		"enter":
			var u := s.unit(a["id"])
			u.arrived = true
			s.put(u, open_cell(s, cell(s, a["at"]) if a.has("at") else u.home, u))
			if a.has("strength"):
				u.strength = int(a["strength"])
		"go":
			var u := s.unit(a["id"])
			var p := path(s, u, cell(s, a["to"]), int(a.get("near", 0)))
			s.put(u, p[-1])
			if a.has("take"):
				s.owners[a["take"]] = u.side
		"hit":
			var u := s.unit(a["id"])
			var o := s.unit(a["target"])
			if s.map.distance(u.cell, o.cell) > 1:
				s.put(u, path(s, u, o.cell, 1)[-1])
			var hit := mini(int(a.get("hit", 0)), o.strength)
			var back := mini(int(a.get("back", 0)), u.strength)
			hurt(s, o, hit)
			hurt(s, u, back)
		"fire":
			var o := s.unit_at(cell(s, a["at"]))
			if o:
				hurt(s, o, mini(int(a.get("hit", 0)), o.strength))
		"take":
			s.owners[a["place"]] = a["side"]
		"lose":
			var u := s.unit(a["id"])
			hurt(s, u, mini(int(a["hit"]), u.strength))
		"leave":
			var u := s.unit(a["id"])
			if a.has("to"):
				s.put(u, path(s, u, cell(s, a["to"]), 0, true)[-1])
			s.put(u, HexMap.NONE)
		"fall":
			var u := s.unit(a["id"])
			u.strength = 0
			s.put(u, HexMap.NONE)


static func hurt(s: BattleState, u: BattleUnit, n: int) -> void:
	u.strength = maxi(0, u.strength - n)
	if u.strength == 0:
		s.put(u, HexMap.NONE)


## A unit id, a place id or [col, row].
static func cell(s: BattleState, v: Variant) -> Vector2i:
	if v is String:
		var u := s.unit(v)
		return u.cell if u else s.map.place(v)["cell"]
	return Vector2i(int(v[0]), int(v[1]))


## The nearest cell to `c` that the unit may stand on and nobody else holds.
static func open_cell(s: BattleState, c: Vector2i, u: BattleUnit) -> Vector2i:
	var seen := {c: true}
	var todo: Array[Vector2i] = [c]
	while not todo.is_empty():
		var x: Vector2i = todo.pop_front()
		var o := s.unit_at(x)
		if s.can_enter(x, u) and (o == null or o == u):
			return x
		for n in s.map.neighbors(x):
			if not seen.has(n):
				seen[n] = true
				todo.append(n)
	return c


## The shortest way over ground the unit can cross. It stops `near` cells short of the goal and on a cell nobody
## else holds; others are passed through, as columns did. `edge`: the goal may be held, the unit leaves from there.
static func path(s: BattleState, u: BattleUnit, to: Vector2i, near := 0, edge := false) -> Array[Vector2i]:
	var from := {u.cell: u.cell}
	var todo: Array[Vector2i] = [u.cell]
	var best := u.cell
	while not todo.is_empty():
		var x: Vector2i = todo.pop_front()
		if s.map.distance(x, to) < s.map.distance(best, to):
			best = x
		if x == to:
			break
		for n in s.map.neighbors(x):
			if not from.has(n) and s.can_enter(n, u):
				from[n] = x
				todo.append(n)
	var goal := to if from.has(to) else best
	var p: Array[Vector2i] = [goal]
	while p[0] != u.cell:
		p.push_front(from[p[0]])
	while p.size() > 1 and (s.map.distance(p[-1], to) < near or (not edge and s.unit_at(p[-1]) != null and s.unit_at(p[-1]) != u)):
		p.pop_back()
	return p


func _snap(s: BattleState, t: int) -> Dictionary:
	var f := {"t": t, "u": {}, "o": s.owners.duplicate()}
	for u in s.units:
		if u.arrived:
			f["u"][u.id] = [u.cell.x, u.cell.y, u.strength] if u.on_map() else [-1, -1, maxi(0, u.strength)]
	return f
