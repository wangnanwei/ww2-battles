class_name Ruins
extends Node2D
## Houses that the fighting has wrecked. Every house on the map is listed in map/houses.json (tools/map_land/land.py);
## where shells fell and men fought, more and more of a cell's houses show burnt roofs, and then only broken white walls,
## charred beams and rubble. It comes from what the battle keeps anyway, so saved games bring it back:
## the shell hits in BattleState.shelled, the fights in Traces.fought, and the ruined towns and lane blocks of the rules.
## Only a picture: the rules never read it.

var state: BattleState
var traces: Traces
var art: MapArt                                              ## the houses as drawn (scripts/ui/map_art.gd): wrecked ones are taken away there
var _houses: Dictionary[Vector2i, PackedInt32Array] = {}   ## cell -> seven numbers a house: x, y, length, depth, angle (1/1000 rad), kind, its place in houses.json
var _drawn: Dictionary[Vector2i, Array] = {}               ## cell -> [node, damage painted]


## Reads the houses of the battle's map; false when the map has no list of them.
func setup(folder: String) -> bool:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "/houses.json")) if FileAccess.file_exists(folder + "/houses.json") else null
	if not raw is Dictionary or not raw.get("houses") is Array:
		return false
	var index := -1
	for h: Variant in raw["houses"]:
		index += 1
		if not h is Array or h.size() < 6:
			continue
		var c := state.map.cell_at(Vector2(h[0], h[1]))
		if c == HexMap.NONE:
			continue
		if not _houses.has(c):
			_houses[c] = PackedInt32Array()
		for k in 6:
			_houses[c].append(int(h[k]))
		_houses[c].append(index)
	return true


const N := 7          ## numbers a house in _houses


## How hard a cell has been hit: two for each shell, one for each fight, and the most when the rules call it a ruin.
func damage(c: Vector2i) -> int:
	if state.is_ruin(c):
		return 30
	return state.shelled.get(c, 0) * 2 + (traces.fought.get(c, 0) if traces else 0)


## Shares of a cell's houses that are burnt (first) and wrecked (second) at this damage.
static func shares(d: int) -> Vector2:
	if d >= 30:
		return Vector2(1.0, 0.85)
	return Vector2(clampf((d - 1) / 8.0, 0.0, 1.0), clampf((d - 3) / 10.0, 0.0, 0.8))


## How many houses are shown hit, burnt or wrecked: for the tests.
func count() -> Vector2i:
	var n := Vector2i.ZERO
	for c in _drawn:
		var s := shares(_drawn[c][1])
		var hs := _houses[c]
		for i in range(0, hs.size(), N):
			var t := _stage(hs, i, s)
			n.x += 1 if t >= 1 else 0
			n.y += 1 if t == 2 else 0
	return n


func refresh() -> void:
	var now: Dictionary[Vector2i, int] = {}
	for c in _houses:
		var d := damage(c)
		if shares(d).x > 0.0:
			now[c] = d
	for c: Vector2i in _drawn.keys():
		if not now.has(c):
			_drawn[c][0].queue_free()
			_drawn.erase(c)
			_show(c, Vector2.ZERO)
	for c in now:
		if _drawn.has(c) and _drawn[c][1] == now[c]:
			continue
		if _drawn.has(c):
			_drawn[c][0].queue_free()
		var n := Node2D.new()
		n.draw.connect(_paint.bind(n, c, now[c]))
		add_child(n)
		_drawn[c] = [n, now[c]]
		_show(c, shares(now[c]))


## Tells the drawn houses of a cell what became of them.
func _show(c: Vector2i, s: Vector2) -> void:
	if art == null:
		return
	var hs := _houses[c]
	for i in range(0, hs.size(), N):
		art.house_stage(hs[i + 6], _stage(hs, i, s))


static func _luck(x: int, y: int, k: float) -> float:
	return fposmod(sin(x * 12.9898 + y * 78.233 + k) * 43758.5453, 1.0)


func _stage(hs: PackedInt32Array, i: int, s: Vector2) -> int:
	var h := _luck(hs[i], hs[i + 1], 0.0)
	return 2 if h < s.y else 1 if h < s.x else 0


const RUBBLE := Color(0.39, 0.36, 0.32)
const HEAP := Color(0.47, 0.45, 0.41)
const CHAR := Color(0.1, 0.09, 0.08)
const WALL := Color(0.74, 0.72, 0.66)
const BITS: Array[Color] = [Color(0.5, 0.48, 0.44), Color(0.68, 0.66, 0.6), Color(0.46, 0.35, 0.29), Color(0.2, 0.19, 0.18), Color(0.32, 0.31, 0.3)]


func _paint(n: Node2D, c: Vector2i, d: int) -> void:
	var s := shares(d)
	var hs := _houses[c]
	for i in range(0, hs.size(), N):
		var stage := _stage(hs, i, s)
		if stage == 0:
			continue
		var r := RandomNumberGenerator.new()
		r.seed = hs[i] * 7919 + hs[i + 1]
		var l := float(hs[i + 2])
		var dp := float(hs[i + 3])
		n.draw_set_transform(Vector2(hs[i], hs[i + 1]), hs[i + 4] / 1000.0)
		if stage == 1:
			_burnt_roof(n, r, l, dp)
		else:
			_wreck(n, r, l, dp, hs[i + 5] == 2)
	n.draw_set_transform(Vector2.ZERO)


## A roof that has burnt through in places: black holes with a brown scorched edge, soot blown downwind.
func _burnt_roof(n: Node2D, r: RandomNumberGenerator, l: float, d: float) -> void:
	n.draw_colored_polygon(_blob(r, Vector2(r.randf_range(-l * 0.2, l * 0.4), r.randf_range(-d * 0.6, -d * 0.2)), Vector2(l * 0.45, d * 0.35), 9), Color(0.1, 0.09, 0.08, 0.22))
	for k in r.randi_range(1, 3):
		var at := Vector2(r.randf_range(-l * 0.35, l * 0.35), r.randf_range(-d * 0.3, d * 0.3))
		var size := Vector2(r.randf_range(0.12, 0.28) * l, r.randf_range(0.2, 0.4) * d)
		n.draw_colored_polygon(_blob(r, at, size * 1.35, 8), Color(0.3, 0.22, 0.16, 0.55))
		n.draw_colored_polygon(_blob(r, at, size, 8), Color(0.07, 0.06, 0.05, 0.85))
		n.draw_line(at - Vector2(size.x * 0.7, 0), at + Vector2(size.x * 0.7, 0), Color(0.16, 0.13, 0.1), 1.0)


## Only the walls stand, broken: a heap of grey rubble and fallen tiles, a burnt patch and charred beams,
## and stubs of the white walls, the gable ends standing highest.
func _wreck(n: Node2D, r: RandomNumberGenerator, l: float, d: float, hall: bool) -> void:
	n.draw_colored_polygon(_blob(r, Vector2(1.5, 2.0), Vector2(l * 0.6, d * 0.66), 12), Color(0.16, 0.14, 0.12, 0.35))
	n.draw_colored_polygon(_blob(r, Vector2.ZERO, Vector2(l * 0.56, d * 0.6), 12), RUBBLE)
	for k in r.randi_range(2, 4):          # heaps
		var at := Vector2(r.randf_range(-l * 0.3, l * 0.3), r.randf_range(-d * 0.25, d * 0.25))
		n.draw_colored_polygon(_blob(r, at, Vector2(l * r.randf_range(0.12, 0.22), d * r.randf_range(0.18, 0.3)), 8), HEAP)
	n.draw_colored_polygon(_blob(r, Vector2(r.randf_range(-l * 0.2, l * 0.2), r.randf_range(-d * 0.15, d * 0.15)), Vector2(l * 0.2, d * 0.24), 9), Color(CHAR, 0.6))
	for k in r.randi_range(2, 3):           # beams that fell across
		var y := r.randf_range(-d * 0.35, d * 0.35)
		var x := r.randf_range(-l * 0.25, l * 0.25)
		n.draw_line(Vector2(x - l * 0.18, y + r.randf_range(-3, 3)), Vector2(x + l * 0.18, y + r.randf_range(-3, 3)), CHAR, 1.5)
	for k in int(l * d / 30.0):             # tiles, brick, lime plaster, spilling over the edges
		var at := Vector2(r.randf_range(-l * 0.6, l * 0.6), r.randf_range(-d * 0.64, d * 0.64))
		var sz := Vector2(r.randf_range(1.2, 3.2), r.randf_range(1.0, 2.4))
		n.draw_rect(Rect2(at - sz * 0.5, sz), BITS[r.randi() % BITS.size()])
	if hall:              # the iron frame of a hall stands black
		for u in range(int(-l / 2 + 6), int(l / 2), 9):
			n.draw_line(Vector2(u, -d / 2), Vector2(u, -d / 2 + d * r.randf_range(0.3, 1.0)), CHAR, 1.3)
		return
	for e in [-1.0, 1.0]:      # the white gable walls: one or two broken pieces each
		var u: float = e * l / 2
		var cut := r.randf_range(-d * 0.3, d * 0.3)
		var gap := r.randf_range(1.5, d * 0.4) if r.randf() < 0.7 else 0.0
		for seg: Vector2 in [Vector2(-d / 2 - 0.5, cut - gap / 2), Vector2(cut + gap / 2, d / 2 + 0.5)]:
			if seg.y - seg.x < 1.5 or r.randf() < 0.15:
				continue
			n.draw_line(Vector2(u + 0.9, seg.x + 0.9), Vector2(u + 0.9, seg.y + 0.9), Color(0.12, 0.11, 0.1, 0.6), 2.6)
			n.draw_line(Vector2(u, seg.x), Vector2(u, seg.y), WALL, 2.4)
	for e in [-1.0, 1.0]:      # the long walls: a stretch here and there
		var v: float = e * d / 2
		if r.randf() < 0.45:
			var a := r.randf_range(-l / 2, 0)
			var b := r.randf_range(a + 3, l / 2)
			n.draw_line(Vector2(a, v), Vector2(b, v), Color(WALL, 0.9), 1.6)


func _blob(r: RandomNumberGenerator, at: Vector2, size: Vector2, k: int) -> PackedVector2Array:
	var p := PackedVector2Array()
	var off := r.randf() * TAU
	for i in k:
		var a := off + TAU * i / k
		p.append(at + Vector2(cos(a) * size.x, sin(a) * size.y) * r.randf_range(0.65, 1.1))
	return p
