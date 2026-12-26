class_name Camps
extends Node2D
## Where a unit holds its ground, its camp grows around it: first foxholes and a few sandbags, then a zigzag trench
## with a sandbag parapet toward the enemy, stacked rifles and ammunition crates, then tents behind, a cooking fire
## with a thin column of smoke, and at last a second trench and a flag pole. The Japanese have khaki tents and
## straw-coloured rice-bag sandbags. Works the rules built (trenches, forts) count as dug in from the start.
## When the unit leaves, what was dug stays: trenches, holes, a crate or two, the black ring of the fire.
##
## All of it comes from what the game keeps anyway, so saved games bring it back: the unit's place at the end of
## every turn (scripts/core/chronicle.gd) and the works of the rules (BattleState.forts). No random numbers of the
## rules: the shapes come from a hash of the unit and the place. Only a picture: the rules never read it.

const LEVELS := [1, 2, 3, 5]       ## turns held to reach each stage
const EARTH := Color(0.36, 0.3, 0.22)
const SPOIL := Color(0.58, 0.5, 0.36)
const HOLE := Color(0.12, 0.1, 0.08)

var state: BattleState
var chronicle: Callable            ## returns the battle's Chronicle (it is replaced when a game is loaded)
var _atlas: Texture2D = preload("res://assets/map_art/atlas.png")
var _glow: Texture2D = preload("res://assets/glow.png")
var _regions: Dictionary = {}
var _camps: Array[Dictionary] = []   ## {cell, side, level, dir, left, seed}
var _key := ""
var _night := false
var _smoke := Node2D.new()          ## the smoke of the fires, moving a little
var _light := Node2D.new()          ## the glow of the fires at night
var _t := 0.0


func _init() -> void:
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = add
	add_child(_smoke)
	add_child(_light)
	_smoke.draw.connect(_paint_smoke)
	_light.draw.connect(_paint_light)
	for k: String in MapArt.atlas():
		_regions[k] = MapArt.atlas()[k]
	draw.connect(_paint)


## The camps there are now: one for each unit that has held its place, and what is left where units have gone.
func camps() -> Array[Dictionary]:
	return _camps


func refresh() -> void:
	if state == null:
		return
	_night = state.phase != BattleState.Phase.DEPLOY and state.is_night()
	var now := _work_out()
	var key := JSON.stringify(now) + str(_night)
	if key == _key:
		return
	_key = key
	_camps = now
	queue_redraw()
	_smoke.queue_redraw()
	_light.queue_redraw()


## How long each unit has stood where it stands (and where it stood before), from the record of the battle.
func _work_out() -> Array[Dictionary]:
	var ch: Chronicle = chronicle.call() if chronicle.is_valid() else null
	var seq: Array[Dictionary] = []
	if ch:
		for f in ch.timeline():
			if not f.get("end", false):
				seq.append(f)
	var cur := {"u": {}}
	for u in state.units:
		if u.arrived and u.on_map() and u.strength > 0:
			cur["u"][u.id] = [u.cell.x, u.cell.y, u.strength]
	seq.append(cur)
	var out: Array[Dictionary] = []
	var taken := {}
	for u in state.units:
		if u.kind != "infantry" or not u.arrived:
			continue
		var run_cell := Vector2i(-9, -9)
		var run := 0             # ends of turns spent in the same place (the start of the battle is not one)
		var start := 0
		for i in seq.size():
			var e: Variant = seq[i]["u"].get(u.id)
			var c := Vector2i(e[0], e[1]) if e is Array and int(e[0]) >= 0 and int(e[2]) > 0 else Vector2i(-9, -9)
			var end := 1 if int(seq[i].get("key", 0)) >= 1 else 0
			if c == run_cell and c.x >= 0:
				run += end
				continue
			if run_cell.x >= 0 and run >= 2:      # a place held and then left: what was dug stays
				_add(out, taken, u, run_cell, run, seq, start, true)
			run_cell = c
			run = end
			start = i
		if run_cell.x >= 0:
			var held := run
			var f := state.fort_for(run_cell, u.side)
			if not f.is_empty():
				held = maxi(held, 2 if f["kind"] == "barricade" else 3)
			if held >= 1:
				_add(out, taken, u, run_cell, held, seq, start, false)
	return out


func _add(out: Array[Dictionary], taken: Dictionary, u: BattleUnit, c: Vector2i, held: int, seq: Array[Dictionary], start: int, left: bool) -> void:
	var level := 0
	for i in LEVELS.size():
		if held >= LEVELS[i]:
			level = i + 1
	if level == 0:
		return
	if left:
		level = mini(level, 3)
	var k := "%d,%d" % [c.x, c.y]
	if taken.has(k) and (taken[k]["left"] == false or taken[k]["level"] >= level):
		return          # one camp to a cell: the one standing now, else the largest
	var camp := {"cell": [c.x, c.y], "side": u.side, "level": level, "left": left, "dir": _facing(u, c, seq[start]), "seed": hash(u.id + k)}
	if taken.has(k):
		out.erase(taken[k])
	taken[k] = camp
	out.append(camp)


## Which way the camp faces: toward the nearest enemy when it was pitched, else toward the other side's edge.
func _facing(u: BattleUnit, c: Vector2i, frame: Dictionary) -> float:
	var me := state.map.center(c)
	var best := INF
	var dir := Vector2(1, 0) if u.side == "CN" else Vector2(-1, 0)
	for v in state.units:
		if v.side == u.side:
			continue
		var e: Variant = frame["u"].get(v.id)
		if not e is Array or int(e[0]) < 0:
			continue
		var d := state.map.center(Vector2i(e[0], e[1])) - me
		if d.length_squared() < best and d.length_squared() > 1.0:
			best = d.length_squared()
			dir = d.normalized()
	return snappedf(dir.angle(), 0.01)


func _process(dt: float) -> void:
	_t += dt
	if not _camps.is_empty() and visible:
		_smoke.queue_redraw()
		if _night:
			_light.queue_redraw()


# ---- drawing

func _sprite(name: String, at: Vector2, size: float, rot := 0.0, tint := Color.WHITE) -> void:
	var m: Dictionary = _regions.get(name, {})
	if m.is_empty():
		return
	var r: Array = m["r"]
	var s: Array = m["s"]
	var k := size / float(m["f"][0])
	var w := Vector2(s[0], s[1]) * k
	var c := Vector2(m["c"][0], m["c"][1]) * k
	draw_set_transform(at, rot)
	draw_texture_rect_region(_atlas, Rect2(-c, w), Rect2(r[0], r[1], r[2], r[3]), tint)
	draw_set_transform(Vector2.ZERO)


## Where the parts of a camp stand: the trench toward the enemy at that edge of the cell; the tents, the fire, the
## crates, the rifles and the flag on the far side, at the rim of the cell, where the men of the unit do not hide them.
func _layout(camp: Dictionary) -> Dictionary:
	var R := state.map.radius
	var o := state.map.center(Vector2i(camp["cell"][0], camp["cell"][1])) + Vector2(0, R * 0.1)
	var dir := Vector2.from_angle(camp["dir"])
	var side := Vector2(-dir.y, dir.x)
	if side.y < 0:
		side = -side          # "side" points down the picture: the nearer end of the row of things
	var rear := o - dir * R * 0.86
	return {"o": o, "dir": dir, "side": side, "R": R,
		"tents": rear - side * R * 0.42, "fire": rear + side * R * 0.02, "crates": rear + side * R * 0.36,
		"flag": rear - side * R * 0.05 - dir * R * 0.05}


func _paint() -> void:
	for camp in _camps:
		var L := _layout(camp)
		var o: Vector2 = L["o"]
		var dir: Vector2 = L["dir"]
		var side: Vector2 = L["side"]
		var R: float = L["R"]
		var r := RandomNumberGenerator.new()
		r.seed = camp["seed"]
		var jp: bool = camp["side"] != "CN"
		var lv: int = camp["level"]
		var left: bool = camp["left"]
		var fade := 0.8 if left else 1.0
		var bag := "bag_jp_" if jp else "bag_cn_"
		# foxholes along the front
		for i in (3 if lv == 1 else 4):
			var t := (i - (1.0 if lv == 1 else 1.5)) * R * 0.3 + r.randf_range(-8, 8)
			var at := o + dir * R * (0.84 if lv == 1 else 0.62) + side * t
			_hole(at, r.randf_range(13, 17), fade)
			if lv == 1 and not left:
				for b in 3:
					_sprite(bag + str(r.randi() % 3), at + dir * 17 + side * (b * 20 - 20), 28, side.angle() + r.randf_range(-0.2, 0.2))
		if lv >= 2:
			_trench(o + dir * R * 0.86, dir, side, R * 0.62, r, jp, fade, not left)
			_ditch([o + dir * R * 0.84 - side * R * 0.15, o + dir * R * 0.2 - side * R * 0.75, L["tents"] + side * R * 0.05], fade)
		if lv >= 4:
			_trench(o + dir * R * 0.5 + side * R * 0.55, dir, side, R * 0.35, r, jp, fade * 0.95, not left)
		if lv >= 2:
			var cr: Vector2 = L["crates"]
			for i in (1 if left else r.randi_range(2, 4)):
				_sprite("crate_%d" % (r.randi() % 2), cr + side * (i * 22) + Vector2(r.randf_range(-5, 5), r.randf_range(-4, 4)), 30, (r.randf_range(-0.9, 0.9) if left else r.randf_range(-0.1, 0.1)), Color(1, 1, 1, fade))
			if not left:
				for i in r.randi_range(1, 2):
					_sprite("rifles", cr - side * (26 + i * 30) + dir * 10, 38)
		if lv >= 3:
			var fire: Vector2 = L["fire"]
			draw_set_transform(fire + Vector2(1, 2), 0, Vector2(1, 0.65))
			draw_circle(Vector2.ZERO, 17, Color(0.1, 0.08, 0.06, 0.65))      # the blackened ground
			draw_set_transform(Vector2.ZERO)
			if left:
				draw_circle(fire, 7, Color(0.25, 0.22, 0.2, 0.6))
			else:
				var tents: Vector2 = L["tents"]
				for i in (1 if lv == 3 else 2):
					_sprite("tent_%s_%d" % ["jp" if jp else "cn", r.randi() % 2], tents - side * (i * R * 0.42) + Vector2(r.randf_range(-6, 6), r.randf_range(-6, 6)), 70, r.randf_range(-0.06, 0.06))
				for a in [0.3, 2.4, 4.3]:          # logs pushed in from three sides
					var e := Vector2.from_angle(a)
					draw_line(fire + e * 6, fire + e * 18, Color(0.24, 0.16, 0.1), 4.0)
					draw_line(fire + e * 6, fire + e * 9, Color(0.1, 0.07, 0.05), 4.0)
				for f in [[Vector2(-4, 1), 7.0, Color(0.95, 0.45, 0.1)], [Vector2(3, 0), 9.0, Color(1.0, 0.6, 0.15)], [Vector2(0, 2), 5.0, Color(1.0, 0.85, 0.4)]]:
					var b: Vector2 = fire + f[0]
					var h: float = f[1]
					draw_colored_polygon(PackedVector2Array([b + Vector2(-3.5, 0), b + Vector2(3.5, 0), b + Vector2(0.5, -h)]), f[2])
				_sprite("pot", fire + Vector2(16, -6), 24)
		if lv >= 4 and not left:
			var pole: Vector2 = L["flag"]
			draw_line(pole + Vector2(4, 3), pole + Vector2(40, 18), Color(0.1, 0.08, 0.06, 0.35), 3.0)       # its shadow
			draw_line(pole, pole + Vector2(0, -70), Color(0.32, 0.24, 0.16), 3.0)
			var fl := pole + Vector2(1.5, -70)
			if jp:
				draw_rect(Rect2(fl, Vector2(30, 20)), Color(0.94, 0.93, 0.9))
				draw_circle(fl + Vector2(15, 10), 5.8, Color(0.72, 0.1, 0.1))
			else:
				draw_rect(Rect2(fl, Vector2(30, 20)), Color(0.72, 0.12, 0.1))
				draw_rect(Rect2(fl, Vector2(15, 10)), Color(0.12, 0.18, 0.5))
				draw_circle(fl + Vector2(7.5, 5), 3.0, Color(0.95, 0.95, 0.95))


## A narrow ditch: a communication trench, its spoil beside it.
func _ditch(pts: Array, fade: float) -> void:
	var p := PackedVector2Array(pts)
	var sp := PackedVector2Array()
	for q in p:
		sp.append(q + Vector2(4, 3))
	draw_polyline(sp, Color(SPOIL.lightened(0.1), 0.6 * fade), 10.0, true)
	draw_polyline(p, Color(EARTH.darkened(0.3), 0.75 * fade), 4.5, true)


## A foxhole: a dark pit with the thrown-up earth around it, lit on its upper left.
func _hole(at: Vector2, size: float, fade: float) -> void:
	draw_set_transform(at, 0, Vector2(1, 0.6))
	draw_circle(Vector2(1.5, 2), size * 1.3, Color(SPOIL.darkened(0.3), 0.65 * fade))
	draw_circle(Vector2(-1, -1.5), size * 1.2, Color(SPOIL.lightened(0.12), 0.9 * fade))
	draw_circle(Vector2.ZERO, size * 0.72, Color(HOLE, 0.9 * fade))
	draw_set_transform(Vector2.ZERO)


## A trench across the front, in fire bays and traverses as they were dug: the spoil heaped on the enemy's side,
## lit on top; the dark ditch; sandbags along the parapet.
func _trench(mid: Vector2, dir: Vector2, side: Vector2, half: float, r: RandomNumberGenerator, jp: bool, fade: float, bags: bool) -> void:
	var pts := PackedVector2Array()
	var bay := 34.0 if jp else 28.0
	var n := maxi(2, int(half * 2 / bay))
	var step := 2 * half / n
	var off := 9.0 if jp else 12.0
	for i in n:
		var t := -half + step * i
		var z := off if i % 2 == 0 else -off
		pts.append(mid + side * t + dir * z)
		pts.append(mid + side * (t + step) + dir * z)
	var spoil := PackedVector2Array()
	for p in pts:
		spoil.append(p + dir * 14)
	draw_polyline(spoil, Color(SPOIL.darkened(0.35), 0.55 * fade), 26.0, true)
	draw_polyline(spoil, Color(SPOIL.lightened(0.12), 0.95 * fade), 20.0, true)
	draw_polyline(pts, Color(EARTH, 0.95 * fade), 13.0, true)
	draw_polyline(pts, Color(HOLE, 0.95 * fade), 8.0, true)
	if not bags:
		return
	var bag := "bag_jp_" if jp else "bag_cn_"
	for i in pts.size() - 1:
		var a := pts[i] + dir * 13
		var b := pts[i + 1] + dir * 13
		var k_ := int(a.distance_to(b) / 20.0)
		for k in k_:
			if r.randf() < 0.15:
				continue
			var p := a.lerp(b, (k + 0.5) / k_)
			_sprite(bag + str(r.randi() % 3), p, 24, (b - a).angle() + r.randf_range(-0.15, 0.15))


func _fires() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for camp in _camps:
		if camp["level"] >= 3 and not camp["left"]:
			out.append(_layout(camp)["fire"])
	return out


## A thin column of smoke from each cooking fire, leaning with the wind and drifting.
func _paint_smoke() -> void:
	for f in _fires():
		var ph := fposmod(f.x * 0.013 + f.y * 0.007, 1.0)
		for i in 7:
			var k := fposmod(i / 7.0 + _t * 0.08 + ph, 1.0)
			var at := f + Vector2(k * 26.0 + sin(_t * 0.7 + i + ph * 6.0) * 3.0, -k * 70.0)
			_smoke.draw_circle(at, 3.0 + k * 9.0, Color(0.82, 0.8, 0.76, 0.22 * (1.0 - k)))


## At night the fires glow.
func _paint_light() -> void:
	if not _night:
		return
	for f in _fires():
		var flick := 0.85 + 0.15 * sin(_t * 9.0 + f.x)
		_light.draw_texture_rect(_glow, Rect2(f - Vector2(40, 40), Vector2(80, 80)), false, Color(1.0, 0.55, 0.2, 0.55 * flick))
