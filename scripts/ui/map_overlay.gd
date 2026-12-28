class_name MapOverlay
extends Control
## Grid, forbidden zone and names. Drawn in screen space so that lines and text stay sharp at every zoom.

const PAPER := Color("ddd5c0")
const DARK := Color(0.1, 0.095, 0.085, 0.92)
const COLUMN := Color("4f7a6a")                         ## the troops that have to get away, beside the blue of those who fight
const KIND_COLOR := {"据点": Color("7a3328"), "军舰": Color("7a3328"), "江河": Color("a9c8cb")}

var map: HexMap
var cam: MapCamera
var font: Font
var show_grid := true
var show_names := true
var hover := HexMap.NONE
var picked := HexMap.NONE
var state: BattleState
var layer: UnitLayer
var selected := ""                                     ## unit id
var marks: Dictionary[Vector2i, String] = {}           ## cell -> "go", "stop" (must halt there), "place", "hit" (can be attacked) or "work"
var route: Array[Vector2i] = []
var ways: Array[Vector2i] = []                         ## cells of the camps, tinted while a worn unit is chosen
var intents: Array[Dictionary] = []                   ## what reconnaissance makes out of the Japanese plan: BattleAI.intentions
var intents_night := false                             ## seen in the dark: only the rough direction of the first thrust
var vets: Dictionary = {}                             ## unit id -> change of strength: divisions from an earlier battle
var own: Dictionary = {}                              ## single-division mode: the counters that are the player's own
var held: Dictionary[String, int] = {}                 ## unit id -> strength to go on showing until the shots have landed
var held_works: Dictionary[Vector2i, int] = {}        ## the same for the works on a cell
var _spots: Array[Dictionary] = []                     ## where the name plates of the far view stand, see _find_spots
var _spots_for: Array = []                             ## the zoom and counters they were worked out for
var _under := Node2D.new()                             ## forbidden zone, grid and marks: all that stays the same while the view only moves
var _under_key: Array = []
var _under_view := Rect2()                             ## the part of the map that it covers
var _grid_lines := PackedVector2Array()                ## map coordinates, worked out once
var _hatch := PackedVector2Array()
var _shut := PackedVector2Array()                      ## forbidden cells as triangles
var _border := PackedVector2Array()
var _zone_lines := PackedVector2Array()               ## edge of the zone where the player places units before the battle
var _zone_for := ""
var _flags: Dictionary[String, Texture2D] = {"CN": preload("res://assets/flag_cn.png"), "JP": preload("res://assets/flag_jp.png")}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_under.show_behind_parent = true
	_under.draw.connect(_paint_under)
	add_child(_under)


func _draw() -> void:
	if map == null:
		return
	var z := cam.zoom.x
	var view := cam.visible_rect()
	var xf := Transform2D(0, Vector2(z, z), 0, -view.position * z)
	_under.position = xf.origin
	var key := [z, show_grid, marks.hash(), state != null and state.phase == BattleState.Phase.DEPLOY]
	if key != _under_key or not _under_view.encloses(view.intersection(Rect2(Vector2.ZERO, map.size))):
		_under_key = key
		_under_view = view.grow(map.hex)      # moving the view by less than a cell only shifts it
		_under.queue_redraw()
	if show_names:      # names stay out of it: letters are sharp only on whole pixels
		_roads(xf, view, z)
		_areas(xf, view, z)
	for c in ways:
		if view.grow(200).has_point(map.center(c)) and not marks.has(c):
			draw_colored_polygon(xf * map.corners(c), Color(0.45, 0.62, 0.78, 0.24))
	if hover != HexMap.NONE:
		_outline(xf, hover, Color(0.95, 0.9, 0.75, 0.7), 2.0)
	if picked != HexMap.NONE:
		_outline(xf, picked, Color("f0d890"), 4.0)
	_route(xf, z)
	var used: Array[Rect2] = []
	if state is CreekState:
		_bridges(xf, view, z)
	if state:
		_mine_signs(xf, view, z)
	if not intents.is_empty():
		_arrows(xf, z)
	if state and not layer.models_on:
		if show_names:                     # under the counters, so that a marching one is never hidden either
			_far_places(xf, view, z)
		_units(xf, view, z, used)
		_intent_plates(xf, z, used)
		_reserve_signs(xf, view, z)
		return
	_units(xf, view, z, used)
	_intent_plates(xf, z, used)
	_reserve_signs(xf, view, z)
	if show_names:
		_places(xf, view, z, used)


# ---- the Japanese intentions: broad red arrows as drawn with a grease pencil on a staff map

const INTENT_RED := Color(0.78, 0.14, 0.1)
const INTENT_TEXT := Color("f0a898")
const HELD_TEXT := Color("a9cbe6")


## Where an arrow starts: the middle of the units of the thrust, on the map.
func _intent_from(t: Dictionary) -> Vector2:
	var at := Vector2.ZERO
	for c: Vector2i in t["cells"]:
		at += map.center(c)
	return at / maxf(1.0, (t["cells"] as Array).size())


## One arrow per thrust, the first one broader, thin dashes from each of its units to where the arrow starts, and a ring
## round each place they make for.
func _arrows(xf: Transform2D, z: float) -> void:
	var fade := 0.55 if intents_night else 1.0
	var w0 := clampf(map.hex * 0.22 * z, 22.0, 56.0)
	var rings: Dictionary = {}
	for i in intents.size():
		var t := intents[i]
		var from := _intent_from(t)
		var a := xf * from
		var b := xf * map.center(t["target"])
		rings[t["target"]] = _ring_size(z)
		if not intents_night:
			for c: Vector2i in t["cells"]:
				var p := xf * map.center(c)
				if p.distance_to(a) > map.hex * 0.5 * z:
					_dashes(p, a, Color(INTENT_RED, 0.75), maxf(2.5, w0 * 0.12))
		_pencil_arrow(a, b, rings[t["target"]], w0 if t["main"] else w0 * 0.62, fade, i, z)
	for c: Vector2i in rings:
		_pencil_ring(xf * map.center(c), rings[c], fade, z, c)


func _ring_size(z: float) -> float:
	return map.hex * 0.72 * z + 10.0


func _dashes(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	var d := b - a
	var n := maxi(1, int(d.length() / (w * 5.0)))
	for i in n:
		if i % 2 == 0:
			draw_line(a + d * float(i) / n, a + d * float(i + 1) / n, col, w, true)


## A small, fixed unevenness, so that the same arrow is drawn the same way in every frame.
func _wobble(k: int, i: int) -> float:
	return sin(k * 12.9898 + i * 4.1414) * 0.5 + sin(k * 3.17 + i * 1.71) * 0.5


func _pencil_arrow(a: Vector2, b: Vector2, ring: float, w: float, fade: float, k: int, z: float) -> void:
	var d := b - a
	var dist := d.length()
	if dist < 4.0:
		return
	var dir := d / dist
	var start := a + dir * minf(map.hex * 0.3 * z, dist * 0.2)
	var stop := b - dir * minf(ring + 4.0, dist * 0.45)
	var span := (stop - start).length()
	if span < w * 1.5:              # too close to draw a shaft: the ring alone says it
		return
	# bowed a little, every other arrow to the other side, so that arrows that meet stay apart
	var bow := (stop - start).orthogonal().normalized() * span * 0.1 * (1.0 if k % 2 == 0 else -1.0)
	var mid := (start + stop) * 0.5 + bow
	var head := minf(w * 2.1, span * 0.42)
	var pts: PackedVector2Array = []
	var steps := 18
	for i in steps + 1:
		var f := float(i) / steps
		pts.append(start.lerp(mid, f).lerp(mid.lerp(stop, f), f))
	# the shaft ends where the head begins
	var base := pts.size() - 1
	while base > 1 and pts[base].distance_to(stop) < head:
		base -= 1
	var tip_dir := (stop - pts[base]).normalized()
	var left: PackedVector2Array = []
	var right: PackedVector2Array = []
	for i in base + 1:
		var f := float(i) / maxf(1.0, base)
		var along := (pts[mini(i + 1, base)] - pts[maxi(i - 1, 0)]).normalized()
		var half := w * (0.32 + 0.18 * f) * (1.0 + 0.06 * _wobble(k, i))
		left.append(pts[i] + along.orthogonal() * half)
		right.append(pts[i] - along.orthogonal() * half)
	var hb := pts[base]
	var side := tip_dir.orthogonal() * w * 1.05
	var shaft := left.duplicate()
	var back := right.duplicate()
	back.reverse()
	shaft.append_array(back)
	var tri := PackedVector2Array([hb + side, stop, hb - side])
	var shadow := Vector2(2, 3)
	var dark := Color(0.08, 0.03, 0.02, 0.32 * fade)
	draw_colored_polygon(_moved(shaft, shadow), dark)
	draw_colored_polygon(_moved(tri, shadow), dark)
	var fill := Color(INTENT_RED, 0.42 * fade)
	draw_colored_polygon(shaft, fill)
	draw_colored_polygon(tri, fill)
	# streaks of wax along the shaft and over the head
	var streak := Color(INTENT_RED.lightened(0.08), 0.55 * fade)
	for s: float in [-0.22, 0.0, 0.22]:
		var line: PackedVector2Array = []
		for i in base + 1:
			var along := (pts[mini(i + 1, base)] - pts[maxi(i - 1, 0)]).normalized()
			line.append(pts[i] + along.orthogonal() * w * (s + 0.05 * _wobble(k + 7, i)))
		draw_polyline(line, streak, maxf(2.0, w * 0.2), true)
	for s: float in [0.3, 0.6]:
		draw_line(hb + side * s, stop - tip_dir * head * 0.12, streak, maxf(2.0, w * 0.16), true)
		draw_line(hb - side * s, stop - tip_dir * head * 0.12, streak, maxf(2.0, w * 0.16), true)
	var edge := Color(INTENT_RED.darkened(0.25), 0.9 * fade)
	var lw := maxf(1.6, w * 0.08)
	draw_polyline(left, edge, lw, true)
	draw_polyline(right, edge, lw, true)
	draw_polyline(PackedVector2Array([left[-1], hb + side, stop, hb - side, right[-1]]), edge, lw * 1.3, true)


func _moved(p: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	return Transform2D(0, by) * p


## Two rough strokes round the place, not quite closed, as drawn by hand.
func _pencil_ring(at: Vector2, r: float, fade: float, z: float, c: Vector2i) -> void:
	var w := clampf(6.0 * z + 3.0, 4.0, 8.0)
	var k := c.x * 31 + c.y
	draw_arc(at + Vector2(2, 3), r, 0.0, TAU, 48, Color(0.08, 0.03, 0.02, 0.3 * fade), w + 1.0, true)
	for j in 2:
		var pts: PackedVector2Array = []
		var from := -0.4 + j * 0.5 + _wobble(k, j) * 0.2
		for i in 49:
			var ang := from + TAU * (1.04 if j == 0 else 0.92) * i / 48.0
			pts.append(at + Vector2.from_angle(ang) * (r + (j * 2 - 1) * w * 0.45 + _wobble(k + j, i) * w * 0.35))
		draw_polyline(pts, Color(INTENT_RED.lightened(0.1 * j), (0.9 if j == 0 else 0.6) * fade), w * (1.0 if j == 0 else 0.7), true)


## One plate per place the Japanese make for, beside its ring on the side away from the arrows: what is coming, and below
## it who of the player's stands there now.
func _intent_plates(xf: Transform2D, z: float, used: Array[Rect2]) -> void:
	if intents.is_empty():
		return
	var by: Dictionary = {}        # target cell -> the thrusts that make for it
	for t in intents:
		if not by.has(t["target"]):
			by[t["target"]] = []
		by[t["target"]].append(t)
	var fs := 18 if z < 0.3 else 21
	var fs2 := fs - 3
	var arrows: Array[Rect2] = []      # the plates keep off the arrows too
	for t in intents:
		var a := xf * _intent_from(t)
		var b := xf * map.center(t["target"])
		for i in 9:
			arrows.append(Rect2(a.lerp(b, i / 8.0), Vector2.ZERO).grow(16))
	for c: Vector2i in by:
		var list: Array = by[c]
		var lines := [intent_text(list, intents_night), held_text(c)]
		var w := 0.0
		for i in lines.size():
			w = maxf(w, font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs if i == 0 else fs2).x)
		w += 30
		var h := fs + fs2 + 30.0
		var at := xf * map.center(c)
		var r := _ring_size(z)
		var come := Vector2.ZERO           # where the arrows come from, on the screen
		for t: Dictionary in list:
			come += (xf * _intent_from(t) - at).normalized()
		var away := -come.normalized() if come.length() > 0.2 else Vector2.DOWN
		var box := Rect2()
		var least := INF
		for turn: float in [0.0, -PI / 2.0, PI / 2.0, -PI / 4.0, PI / 4.0, PI]:
			var d := away.rotated(turn)
			# the box's centre so far out that its nearest side clears the ring
			var reach := r + 14.0 + absf(d.x) * w * 0.5 + absf(d.y) * h * 0.5
			var at_box := _on_screen(Rect2(at + d * reach - Vector2(w, h) * 0.5, Vector2(w, h)), at)
			var hit := 0.0
			for u in used + arrows:
				if u.intersects(at_box):
					hit += u.intersection(at_box).get_area()
			if hit < least - 1.0:
				least = hit
				box = at_box
			if hit == 0.0:
				break
		used.append(box.grow(2))
		var fade := 0.8 if intents_night else 1.0
		draw_rect(Rect2(box.position + Vector2(3, 4), box.size), Color(0, 0, 0, 0.35 * fade))
		draw_rect(box, Color(0.11, 0.06, 0.05, 0.93 * fade))
		draw_rect(box, Color(INTENT_RED.lightened(0.15), fade), false, 3.0 if list[0]["main"] else 1.5)
		draw_rect(Rect2(box.position, Vector2(7, box.size.y)), Color(INTENT_RED, fade))
		draw_string(font, box.position + Vector2(17, fs + 6), lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(INTENT_TEXT, fade))
		draw_string(font, box.position + Vector2(17, fs + fs2 + 16), lines[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(HELD_TEXT, fade))


## While the place itself is on the screen, its plate stays on it too, clear of the side panel.
func _on_screen(box: Rect2, at: Vector2) -> Rect2:
	var room := Rect2(Vector2(8, 8), get_viewport_rect().size - Vector2(cam.panel + 16, 16))
	if room.size.x <= 0.0 or room.size.y <= 0.0:
		return box
	if not room.has_point(at) or box.size.x > room.size.x or box.size.y > room.size.y:
		return box
	box.position = box.position.clamp(room.position, room.end - box.size)
	return box


## The first line of a plate: what the thrusts that make for one place are going to do.
static func intent_text(list: Array, night: bool) -> String:
	var t: Dictionary = list[0]
	if night:
		return "夜里看不清：日军大概往%s去" % t["place"]
	var n := 0
	for x: Dictionary in list:
		n += int(x["n"])
	var p: String = t["place"]
	var w: String = {"attack": "日军主攻：" + p if t["main"] else "日军进攻：" + p, "night": "日军夜袭：" + p, "counterattack": "日军反扑：" + p,
			"gather": "日军集结，准备攻" + p, "landing": "日军刚上岸，往%s去" % p}.get(t["kind"], "日军往%s去" % p)
	return w + "（约%d股）" % n


## A thrust in a few words, for the panel and the message: "主攻罗店镇".
static func intent_words(t: Dictionary) -> String:
	var p: String = t["place"]
	return {"attack": ("主攻" if t["main"] else "进攻") + p, "night": "夜袭" + p, "counterattack": "反扑" + p,
			"gather": "在%s外集结" % p, "landing": "刚上岸，往%s去" % p}.get(t["kind"], "往%s去" % p)


## The second line: the player's units on the place or beside it, as they stand now.
func held_text(c: Vector2i) -> String:
	var mine: Array[BattleUnit] = []
	var men := 0
	if state:
		for u in state.side_units(BattleState.PLAYER):
			if map.distance(u.cell, c) <= 1:
				mine.append(u)
				men += u.strength
	if mine.is_empty():
		return "你在这里：没有部队"
	if mine.size() <= 2:
		return "你在这里：%s（兵力%d）" % ["、".join(mine.map(func(u: BattleUnit) -> String: return u.short)), men]
	return "你在这里：%d个部队（兵力共%d）" % [mine.size(), men]


## Bridges that differ from the printed map, and the ways out once the withdrawal has begun.
func _bridges(xf: Transform2D, view: Rect2, z: float) -> void:
	var k := state as CreekState
	for c in k.changed_cells():
		if not view.grow(200).has_point(map.center(c)):
			continue
		var h := map.hex * z
		draw_set_transform(xf * map.center(c))
		if map.terrain_key(c) == "P":           # boats side by side, a roadway of planks over them
			for i in range(-3, 4):
				draw_rect(Rect2(Vector2(-h * 0.16, i * h * 0.13 - h * 0.035), Vector2(h * 0.32, h * 0.07)), Color("3d3a32"))
			draw_rect(Rect2(-h * 0.075, -h * 0.47, h * 0.15, h * 0.94), Color("8a7550"))
			for i in range(-8, 9):
				draw_line(Vector2(-h * 0.075, i * h * 0.055), Vector2(h * 0.075, i * h * 0.055), Color("5b4b30"), maxf(1.0, h * 0.008), true)
		elif map.terrain_key(c) == "W":          # broken: water in the middle, a red cross
			draw_circle(Vector2.ZERO, h * 0.2, Color("4a5f61"), true, -1, true)
			for s: float in [-1.0, 1.0]:
				draw_line(Vector2(-h, -h * s) * 0.17, Vector2(h, h * s) * 0.17, DARK, maxf(5.0, h * 0.075), true)
				draw_line(Vector2(-h, -h * s) * 0.16, Vector2(h, h * s) * 0.16, Color("c8553d"), maxf(3.0, h * 0.045), true)
	draw_set_transform(Vector2.ZERO)
	if not k.withdrawing() or k.phase == BattleState.Phase.OVER:
		return
	var fs := 20 if z > 0.3 else 17
	for e: Dictionary in k._f["exits"]:
		var mid := Vector2.ZERO
		for a: Array in e["cells"]:
			var c := Vector2i(int(a[0]), int(a[1]))
			mid += map.center(c) / (e["cells"] as Array).size()
			if view.grow(200).has_point(map.center(c)):
				draw_colored_polygon(xf * map.corners(c), Color(0.45, 0.62, 0.78, 0.34))
				_outline(xf, c, Color("8fb7d6"), 3.0)
		if z < 0.2:                 # the hatched cells are enough, words would cover one another
			continue
		var t := "撤退口（每回合%d个）" % int(e["limit"])
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := xf * mid
		var side := 1.0 if mid.x < map.size.x * 0.5 else -1.0
		_halo(at + Vector2(map.hex * z * 1.1 if side > 0 else -map.hex * z * 1.1 - w, fs * 0.36), t, fs, Color("dcecf6"), Color(0.08, 0.1, 0.11, 0.8), 7)


func _outline(xf: Transform2D, c: Vector2i, col: Color, w: float) -> void:
	var p := xf * map.corners(c)
	p.append(p[0])
	draw_polyline(p, Color(0, 0, 0, col.a * 0.5), w + 3.0, true)
	draw_polyline(p, col, w, true)


## Painted at the present zoom, but without the shift of the view.
func _paint_under() -> void:
	if map == null:
		return
	if _grid_lines.is_empty():
		_trace()
	var z := cam.zoom.x
	var xf := Transform2D(0, Vector2(z, z), 0, Vector2.ZERO)
	_forbidden(xf, z)
	if state and state.phase == BattleState.Phase.DEPLOY and not state.units.is_empty():
		_zone(xf, z)
	if show_grid:
		_under.draw_multiline(xf * _grid_lines, Color(0.16, 0.13, 0.07, 0.42 if z > 0.3 else 0.3), 1.6 if z > 0.3 else 1.0)
	_marks(xf, _under_view, z)


## Works out the lines of the grid and of the forbidden zone.
func _trace() -> void:
	for y in map.rows:
		for x in map.cols:
			var c := Vector2i(x, y)
			var k := map.corners(c)
			# three sides per cell are enough; the neighbours draw the others
			for i in 3:
				_grid_lines.append(k[i])
				_grid_lines.append(k[i + 1])
			if y == 0 or x == 0 or x == map.cols - 1:
				for i in range(3, 6):
					_grid_lines.append(k[i])
					_grid_lines.append(k[(i + 1) % 6])
			if map.terrain_key(c) != "X":
				continue
			for i in range(1, 5):
				_shut.append_array([k[0], k[i], k[i + 1]])
			var o := map.center(c)
			var h := map.hex * 0.5
			for i in range(-2, 3):
				var u := i * h * 0.4
				var half := (h - absf(u) * 0.62) * 0.98
				var mid := o + Vector2(u, u) * 0.7071
				_hatch.append(mid + Vector2(half, -half) * 0.7071)
				_hatch.append(mid - Vector2(half, -half) * 0.7071)
			var dirs: Array[Vector2i] = [Vector2i((y & 1), 1), Vector2i((y & 1) - 1, 1), Vector2i(-1, 0), Vector2i((y & 1) - 1, -1), Vector2i((y & 1), -1), Vector2i(1, 0)]
			for i in 6:
				var n := c + dirs[i]
				if map.has_cell(n) and map.terrain_key(n) != "X":
					_border.append(k[i])
					_border.append(k[(i + 1) % 6])


## Hatched, so that it does not depend on colour alone.
func _forbidden(xf: Transform2D, z: float) -> void:
	if _shut.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(_under.get_canvas_item(), PackedInt32Array(range(_shut.size())), xf * _shut, PackedColorArray([Color(0.09, 0.09, 0.1, 0.42)]))
	var box := _under_view.grow(map.radius)
	for i in range(0, _border.size(), 2):
		if box.has_point(_border[i]):
			_under.draw_line(xf * _border[i], xf * _border[i + 1], Color("c9a24a"), 3.5 if z > 0.3 else 2.5, true)
	_under.draw_multiline(xf * _hatch, Color(0.85, 0.8, 0.65, 0.13), 2.0)


func _halo(at: Vector2, text: String, fs: int, col: Color, halo := Color(0.93, 0.89, 0.78, 0.85), hs := 6) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, hs, halo)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _roads(xf: Transform2D, view: Rect2, z: float) -> void:
	if z < 0.3:
		return
	var fs := 17 if z < 0.5 else 21
	for r in map.roads:
		var tw := font.get_string_size(r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		for a: Array in r["at"]:
			var p := Vector2(a[0], a[1])
			if view.grow(200).has_point(p):
				draw_set_transform(xf * p, a[2])
				if r.get("water", false):
					_halo(Vector2(-tw * 0.5, fs * 0.36), r["name"], fs, Color("d5e4e4"), Color(0.08, 0.1, 0.11, 0.6), 5)
				else:
					_halo(Vector2(-tw * 0.5, fs * 0.36), r["name"], fs, Color("2b2418"))
	draw_set_transform(Vector2.ZERO)


## Big names of rivers and districts, under the counters.
func _areas(xf: Transform2D, view: Rect2, z: float) -> void:
	var fs := 30 if z < 0.3 else 38
	for p in map.places:
		if p["level"] == 0 and view.grow(300).has_point(p["pos"]):
			var tw := font.get_string_size(p["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var at: Vector2 = xf * (p["pos"] as Vector2) + Vector2(-tw * 0.5, fs * 0.36)
			_halo(at, p["name"], fs, Color("d5e4e4") if p["kind"] == "江河" else Color("efe6cd"), Color(0.08, 0.1, 0.11, 0.6), 8)


func _places(xf: Transform2D, view: Rect2, z: float, used: Array[Rect2]) -> void:
	for level: int in [1, 2]:
		if level == 2 and z < 0.27:
			continue
		for p in map.places:
			if p["level"] != level or not view.grow(300).has_point(p["pos"]):
				continue
			var at: Vector2 = xf * (p["pos"] as Vector2)
			var taken := state != null and state.unit_at(p["cell"]) != null
			if taken:
				at = xf * (map.center(p["cell"]) + Vector2(0, -map.radius * (0.80 if z > 0.3 else 0.62)))
			_plate(p, at, z, used, taken)


func _plate(p: Dictionary, at: Vector2, z: float, used: Array[Rect2], taken := false) -> void:
	var size := _plate_size(p, z)
	var hgt := size.y
	var box := Rect2()
	# try below, above, right, left, so that plates do not cover one another
	var gap := 14.0
	var ext := _flag_room(p, hgt)
	var wid := size.x - ext
	var tries: Array[Vector2] = [Vector2(-wid * 0.5, gap), Vector2(-wid * 0.5, -gap - hgt), Vector2(gap, -hgt * 0.5), Vector2(-gap - wid, -hgt * 0.5), Vector2(-wid * 0.5, gap + hgt + 4), Vector2(-wid * 0.5, -gap - hgt * 2 - 4)]
	if taken:
		tries = [Vector2(-wid * 0.5, -hgt), Vector2(-wid * 0.5, -hgt * 2 - 4), Vector2(-wid - 8, -hgt), Vector2(8, -hgt), Vector2(-wid - 8, -hgt * 2 - 4), Vector2(8, -hgt * 2 - 4)]
	for o in tries:
		box = Rect2(at + o - Vector2(ext * 0.5, 0), size)
		if not used.any(func(u: Rect2) -> bool: return u.intersects(box)):
			break
	used.append(box.grow(2))
	if not taken:
		_dot(at)
	_draw_plate(p, box, z)


func _plate_font(p: Dictionary, z: float) -> int:
	return (20 if z > 0.3 else 17) if p["level"] == 1 else 16


func _plate_text(p: Dictionary) -> String:
	return p["name"] + ("【待核实】" if p["tag"] == "待核实" else "")


## Room for the holder's flag, at the right end of the plate of an objective.
func _flag_room(p: Dictionary, hgt: float) -> float:
	return hgt * 1.25 + 1.0 if state != null and state.owners.has(p["id"]) else 0.0


func _plate_size(p: Dictionary, z: float) -> Vector2:
	var fs := _plate_font(p, z)
	var hgt := fs + 11.0
	return Vector2(font.get_string_size(_plate_text(p), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + hgt + 12.0 + _flag_room(p, hgt), hgt)


func _dot(at: Vector2) -> void:
	draw_circle(at, 6.5, DARK, true, -1, true)
	draw_circle(at, 4.0, Color("e8dcb8"), true, -1, true)


## `full` includes the flag.
func _draw_plate(p: Dictionary, full: Rect2, z: float) -> void:
	var big: bool = p["level"] == 1
	var fs := _plate_font(p, z)
	var hgt := full.size.y
	var ext := _flag_room(p, hgt)
	var box := full.grow_side(SIDE_RIGHT, -ext)
	var edge: Color = KIND_COLOR.get(p["kind"], Color("8f7b45"))
	draw_rect(box, DARK if big else Color(0.1, 0.095, 0.085, 0.75))
	draw_rect(box, edge.lightened(0.15), false, 2.0 if big else 1.0)
	draw_rect(Rect2(box.position, Vector2(hgt, hgt)), Color(edge, 0.9))
	if ext > 0.0:   # who holds this objective
		var o := box.position + Vector2(box.size.x + 1, 0)
		var ow := state.owners[p["id"]]
		draw_rect(Rect2(o, Vector2(hgt * 1.25, hgt)), DARK)
		if ow == "":
			draw_string(font, o + Vector2(0, fs * 0.36 + hgt * 0.5), "争", HORIZONTAL_ALIGNMENT_CENTER, hgt * 1.25, fs - 2, Color("c9a24a"))
		else:
			draw_texture_rect(_flags[ow], Rect2(o + Vector2(3, hgt * 0.16), Vector2(hgt * 1.25 - 6, hgt * 0.68)), false)
	_icon(p["kind"], box.position + Vector2(hgt, hgt) * 0.5, hgt * 0.30)
	draw_string(font, box.position + Vector2(hgt + 6, fs * 0.36 + hgt * 0.5), _plate_text(p), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, PAPER)


## Names among the small counters. The places are worked out for the whole map at once and kept until
## the zoom or a counter changes, so dragging the map costs nothing and the plates do not jump about.
func _far_places(xf: Transform2D, view: Rect2, z: float) -> void:
	var now: Array = [z]
	for u in state.units:
		if u.on_map():
			now.append(u.cell)
			now.append(_works(u) > 0)
	if now != _spots_for:
		_spots_for = now
		_find_spots(z)
	var screen := Rect2(view.position * z, view.size * z)
	for s in _spots:
		var at: Vector2 = s["at"]
		var box: Rect2 = s["box"]
		if s["far"]:
			var to := at.clamp(box.position, box.end)
			draw_line(xf.origin + at, xf.origin + to, DARK, 4.0, true)
			draw_line(xf.origin + at, xf.origin + to, Color("e8dcb8"), 1.6, true)
	for s in _spots:
		var box: Rect2 = s["box"]
		if not s["taken"]:
			_dot(xf.origin + s["at"])
		if screen.intersects(box):
			_draw_plate(s["place"], Rect2(xf.origin + box.position, box.size), z)


## Finds room for the plates, objectives first. Positions count from the map's corner, in screen units.
func _find_spots(z: float) -> void:
	_spots.clear()
	var full: Array[Rect2] = []                        # what no plate may cover
	for u in state.units:
		if u.on_map():
			var r := _symbol_box(map.center(u.cell) * z, z)
			full.append(r.grow(3))                     # with its shadow and the frame of a chosen one
			if _works(u) > 0:
				full.append(_works_box(r).grow(2))
	for d in state.ships:
		full.append(_symbol_box(d["at"] * z, z).grow(3))
	var order: Array[Dictionary] = []
	for rank in 3:
		for p in map.places:
			var own := 0 if p["id"] in state.objectives else int(p["level"])
			if own == rank and p["level"] > 0 and (rank < 2 or z >= 0.27):
				order.append(p)
				if rank < 2 and state.unit_at(p["cell"]) == null:
					full.append(Rect2(p["pos"] * z, Vector2.ZERO).grow(7))
	var lines: Array[PackedVector2Array] = []
	for p in order:
		var s := _find_spot(p, z, full, lines)
		if s.is_empty():
			continue
		_spots.append(s)
		var box: Rect2 = s["box"]
		var at: Vector2 = s["at"]
		full.append(box.grow(2))
		if s["far"]:
			lines.append(PackedVector2Array([at, at.clamp(box.position, box.end)]))


## The nearest free position around a place, empty if a lesser place finds none close by.
func _find_spot(p: Dictionary, z: float, full: Array[Rect2], lines: Array[PackedVector2Array]) -> Dictionary:
	var taken := state.unit_at(p["cell"]) != null
	var at: Vector2 = (map.center(p["cell"]) if taken else p["pos"]) * z
	var core := _symbol_box(at, z).grow(4) if taken else Rect2(at, Vector2.ZERO).grow(8)
	var size := _plate_size(p, z)
	var limit := Rect2(Vector2.ZERO, map.size * z)
	var rings: int = 60 if p["id"] in state.objectives else 12 if p["level"] == 1 else 3
	var best := {}
	var cost := INF
	for i in rings:
		var away := i * 12.0
		if away >= cost:
			break
		var g := core.grow(away)
		var mid := g.get_center() - size * 0.5
		var up := g.position.y - size.y
		var left := g.position.x - size.x
		# below, above, right, left, then the corners
		for o: Vector2 in [Vector2(mid.x, g.end.y), Vector2(mid.x, up), Vector2(g.end.x, mid.y), Vector2(left, mid.y),
				Vector2(g.position.x, g.end.y), Vector2(g.end.x - size.x, g.end.y), Vector2(g.position.x, up), Vector2(g.end.x - size.x, up),
				Vector2(g.end.x, g.position.y), Vector2(g.end.x, g.end.y - size.y), Vector2(left, g.position.y), Vector2(left, g.end.y - size.y),
				Vector2(g.end.x, g.end.y), Vector2(left, g.end.y), Vector2(g.end.x, up), Vector2(left, up)]:
			var box := Rect2(o, size)
			if away >= cost:                               # nothing better left in this ring
				break
			if not limit.encloses(box) or _hits(box, full):
				continue
			var c := away + _crossings(at, box, core, full, lines) * 40.0
			if c < cost:
				cost = c
				best = {"place": p, "at": at, "box": box, "taken": taken, "far": i > 0}
	return best


func _hits(box: Rect2, full: Array[Rect2]) -> bool:
	for r in full:
		if r.intersects(box):
			return true
	return false


## How many counters, plates and other lines the line from a place to its plate would run across.
func _crossings(at: Vector2, box: Rect2, core: Rect2, full: Array[Rect2], lines: Array[PackedVector2Array]) -> int:
	var to := at.clamp(box.position, box.end)
	var n := 0
	for r in full:
		if not r.intersects(core) and _cuts(at, to, r):
			n += 1
	for l in lines:
		if _cuts(l[0], l[1], box) or Geometry2D.segment_intersects_segment(at, to, l[0], l[1]) != null:
			n += 1
	return n


## Whether a line passes through a box; it then always crosses one of the diagonals.
func _cuts(a: Vector2, b: Vector2, r: Rect2) -> bool:
	return Geometry2D.segment_intersects_segment(a, b, r.position, r.end) != null \
			or Geometry2D.segment_intersects_segment(a, b, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)) != null


func _icon(kind: String, o: Vector2, r: float) -> void:
	var c := PAPER
	match kind:
		"据点":
			draw_rect(Rect2(o + Vector2(-r, -r * 0.3), Vector2(r * 2, r * 1.3)), c)
			for i in 3:
				draw_rect(Rect2(o + Vector2(-r + i * r * 0.76, -r), Vector2(r * 0.48, r * 0.8)), c)
		"码头", "军舰":
			draw_colored_polygon(PackedVector2Array([o + Vector2(-r * 1.2, 0), o + Vector2(r * 1.2, 0), o + Vector2(r * 0.7, r * 0.8), o + Vector2(-r * 0.8, r * 0.8)]), c)
			draw_line(o + Vector2(0, 0), o + Vector2(0, -r), c, 2.0)
			draw_rect(Rect2(o + Vector2(-r * 0.6, -r * 0.45), Vector2(r * 1.0, r * 0.45)), c)
		"桥":
			draw_arc(o + Vector2(0, r * 0.7), r * 1.05, PI, TAU, 14, c, 2.4, true)
			draw_line(o + Vector2(-r * 1.2, -r * 0.35), o + Vector2(r * 1.2, -r * 0.35), c, 2.4)
		"学校":
			draw_colored_polygon(PackedVector2Array([o + Vector2(0, -r), o + Vector2(r * 1.15, -r * 0.1), o + Vector2(-r * 1.15, -r * 0.1)]), c)
			draw_rect(Rect2(o + Vector2(-r * 0.8, 0), Vector2(r * 1.6, r * 0.9)), c)
		"工厂":
			draw_colored_polygon(PackedVector2Array([o + Vector2(-r, r * 0.9), o + Vector2(-r, -r), o + Vector2(-r * 0.5, -r), o + Vector2(-r * 0.5, 0), o + Vector2(r * 0.2, -r * 0.5), o + Vector2(r * 0.2, 0), o + Vector2(r, -r * 0.5), o + Vector2(r, r * 0.9)]), c)
		"车站":
			for s: float in [-0.45, 0.45]:
				draw_line(o + Vector2(s * r, -r), o + Vector2(s * r, r), c, 2.0)
			for i in 4:
				draw_line(o + Vector2(-r * 0.95, -r * 0.8 + i * r * 0.53), o + Vector2(r * 0.95, -r * 0.8 + i * r * 0.53), c, 1.8)
		"集镇":
			for d: Vector2 in [Vector2(-0.62, 0.25), Vector2(0.62, 0.25), Vector2(0, -0.35)]:
				_hut(o + d * r, r * 0.62, c)
		"村庄":
			_hut(o, r * 0.95, c)
		"庙":
			draw_colored_polygon(PackedVector2Array([o + Vector2(-r * 1.2, -r * 0.1), o + Vector2(-r * 0.5, -r * 0.45), o + Vector2(0, -r), o + Vector2(r * 0.5, -r * 0.45), o + Vector2(r * 1.2, -r * 0.1)]), c)
			for x: float in [-0.7, 0.0, 0.7]:
				draw_line(o + Vector2(x * r, 0), o + Vector2(x * r, r * 0.9), c, 2.0)
		"江口":
			for i in 3:
				var y := (i - 1) * r * 0.62
				draw_polyline(PackedVector2Array([o + Vector2(-r, y), o + Vector2(-r * 0.5, y - r * 0.28), o + Vector2(0, y), o + Vector2(r * 0.5, y + r * 0.28), o + Vector2(r, y)]), c, 2.0, true)
		"路口":
			draw_line(o + Vector2(-r, 0), o + Vector2(r * 0.4, 0), c, 2.6)
			draw_colored_polygon(PackedVector2Array([o + Vector2(r * 0.2, -r * 0.7), o + Vector2(r * 1.1, 0), o + Vector2(r * 0.2, r * 0.7)]), c)
		"公园", "场地":
			draw_circle(o + Vector2(0, -r * 0.3), r * 0.7, c, true, -1, true)
			draw_line(o, o + Vector2(0, r), c, 2.4)
		_:
			draw_rect(Rect2(o - Vector2(r, r) * 0.7, Vector2(r, r) * 1.4), c)


func _hut(o: Vector2, r: float, c: Color) -> void:
	draw_colored_polygon(PackedVector2Array([o + Vector2(0, -r), o + Vector2(r, -r * 0.05), o + Vector2(-r, -r * 0.05)]), c)
	draw_rect(Rect2(o + Vector2(-r * 0.7, r * 0.05), Vector2(r * 1.4, r * 0.8)), c)


## Where the chosen unit may go. Dots and bars repeat what the colour says.
func _marks(xf: Transform2D, view: Rect2, z: float) -> void:
	var box := view.grow(map.radius)
	for c in marks:
		var o := map.center(c)
		if not box.has_point(o):
			continue
		if marks[c] == "hit" or marks[c] == "work":
			_aim(xf, c, z, marks[c] == "hit")
			continue
		if marks[c] == "unwork":
			_unwork(xf, c, z)
			continue
		var stop := marks[c] == "stop"
		var col := Color("d9a441") if stop else Color("8fb7d6")
		var k := xf * map.corners(c)
		var m := xf * o
		var inner := PackedVector2Array()
		for q in k:
			inner.append(m + (q - m) * 0.94)
		_under.draw_colored_polygon(inner, Color(col, 0.2 if marks[c] == "place" else 0.24))
		inner.append(inner[0])
		_under.draw_polyline(inner, Color(col, 0.55 if marks[c] == "place" else 0.8), 1.5, true)
		if marks[c] != "place" or z > 0.3:
			var r := clampf(z * 14.0, 2.5, 6.0)
			if stop:
				_under.draw_rect(Rect2(m - Vector2(r, r), Vector2(r, r) * 2.0), DARK)
				_under.draw_rect(Rect2(m - Vector2(r, r) * 0.7, Vector2(r, r) * 1.4), col)
			else:
				_under.draw_circle(m, r, DARK, true, -1, true)
				_under.draw_circle(m, r * 0.7, col, true, -1, true)


## Crosshair on a target, or a dashed frame where work can be done.
func _aim(xf: Transform2D, c: Vector2i, z: float, hit: bool) -> void:
	var col := Color("e0604a") if hit else Color("d8c890")
	var m := xf * map.center(c)
	var k := xf * map.corners(c)
	for i in 6:
		var a := m + (k[i] - m) * 0.93
		var b := m + (k[(i + 1) % 6] - m) * 0.93
		if hit:
			_under.draw_line(a, b, col, 3.0, true)
		else:
			_under.draw_dashed_line(a, b, col, 2.5, 8.0, true, true)
	if hit:
		var r := maxf(map.hex * z * 0.40, 12.0)
		_under.draw_arc(m, r, 0, TAU, 40, Color(col, 0.9), 2.0, true)
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_under.draw_line(m + d * r * 0.72, m + d * r * 1.22, col, 2.5, true)
	else:
		_under.draw_circle(m, 4.0, col, true, -1, true)


func _mine_signs(xf: Transform2D, view: Rect2, z: float) -> void:
	for c in state.mines:
		if not state.mines[c]["known"] or not view.grow(200).has_point(map.center(c)):
			continue
		var own: bool = state.mines[c]["side"] == BattleState.PLAYER
		var o := xf * (map.center(c) + Vector2(map.hex * 0.24, map.radius * 0.38))
		var r := clampf(z * 26.0, 7.0, 15.0)
		var col := Color("8fb7d6") if own else Color("e0604a")
		for i in 8:
			draw_line(o, o + Vector2.from_angle(i * PI / 4) * r * 1.4, Color("1a1815"), 3.0, true)
		draw_circle(o, r, Color("1a1815"), true, -1, true)
		draw_circle(o, r, col, false, 2.0, true)
		draw_string(font, o + Vector2(-r, r * 0.42), "雷", HORIZONTAL_ALIGNMENT_CENTER, r * 2, int(r * 1.15), col)


func _route(xf: Transform2D, z: float) -> void:
	if route.size() < 2:
		return
	var p := PackedVector2Array()
	for c in route:
		p.append(xf * map.center(c))
	var d := (p[-1] - p[-2]).normalized()
	var w := clampf(z * 14.0, 3.0, 8.0)
	var tip := p[-1]
	p[-1] -= d * w * 1.8
	draw_polyline(p, Color(0, 0, 0, 0.55), w + 4.0, true)
	draw_polyline(p, Color("cfe0ec"), w, true)
	var n := d.orthogonal() * w * 1.5
	draw_colored_polygon(PackedVector2Array([tip, p[-1] + n, p[-1] - n]), Color("cfe0ec"))


func _units(xf: Transform2D, view: Rect2, z: float, used: Array[Rect2]) -> void:
	if state == null:
		return
	var small := not layer.models_on
	for u in state.units:
		# a unit that has just been wiped out keeps its label until the shots have landed
		if not (u.on_map() or held.has(u.id)) or not view.grow(200).has_point(layer.piece(u.id).position):
			continue
		var foot := layer.piece(u.id).position
		var idle: bool = u.side == BattleState.PLAYER and state.phase == BattleState.Phase.PLAY and (u.acted or (u.left == 0 and state.targets(u).is_empty()))
		if small and u.kind in ["infantry", "column"]:      # a crowd stands there: only its strength under it
			_mass_tag(u, xf * (foot + Vector2(0, 40)), z, idle)
		elif small:
			_counter(u, xf * (foot - Vector2(0, 42)), z, idle)
		else:
			_tag(u, xf * (foot + Vector2(0, 62)), z, idle, used)
			var body := Rect2(xf * (foot + Vector2(-120, -130)), Vector2(240, 190) * z)
			used.append(body)
	for s in state.ships:
		var at: Vector2 = s["at"]
		if view.grow(300).has_point(at):
			if small:
				_symbol(xf * at, z, "JP", "ship", "")
			else:
				used.append(Rect2(xf * (at + Vector2(-260, -120)), Vector2(520, 140) * z))


## The army of a counter in two characters, on a strip of its uniform's colour under the label (docs/改动记录.md,
## "一眼认出各军"). The colours are those of tools/make_units.py.
const BADGES := {"german": ["德械", "7e8279"], "tax": ["税警", "7e8279"], "central": ["中央", "88854f"],
		"northeast": ["东北", "6b6641"], "hunan": ["湘", "6c7482"], "guangdong": ["粤", "958f62"], "guangxi": ["桂", "9a8449"],
		"sichuan": ["川", "55607a"], "local": ["保安", "3f4552"], "japan_army": ["陆军", "8b7f55"], "japan_navy": ["海军", "5d6a49"]}


func _badge(u: BattleUnit, at: Vector2, fs: int) -> Rect2:
	var a: String = layer.army(u) if layer else u.army
	if not BADGES.has(a) or u.kind in ["tank", "car"]:
		return Rect2()
	var b: Array = BADGES[a]
	var w := font.get_string_size(b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + fs * 0.7
	var r := Rect2(at, Vector2(w, fs + 4.0))
	draw_rect(r, Color(b[1]).darkened(0.15))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 2.0)), Color(b[1]).lightened(0.3))
	draw_string(font, r.position + Vector2(0, r.size.y * 0.5 + fs * 0.36), b[0], HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color("f1ebdc"))
	return r


## Flag, name and strength under a counter, as in the sample.
func _tag(u: BattleUnit, at: Vector2, z: float, idle: bool, used: Array[Rect2]) -> void:
	var fs := 15 if z < 0.5 else 18
	var side := Piece.CN if u.side == "CN" else Piece.JP
	var tw := font.get_string_size(u.short, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var h := fs + 9.0
	var fw := h * 0.95
	if u.kind == "column":
		side = COLUMN
	var works := _works(u)
	var wf := h * 1.5 if works > 0 else 0.0       # works still standing
	var pad := 18.0
	var tight := works > 0 and tw + fw + h + wf + pad > map.hex * z      # would cover the neighbour's label: leave out the sign
	if tight:
		wf = h * 0.8
		pad = 14.0
	var full := tw + fw + h + wf + pad
	var o := at - Vector2(full * 0.5, 0)
	var box := Rect2(o, Vector2(full, h))
	draw_rect(box, Color(0.1, 0.095, 0.085, 0.94))
	draw_texture_rect(_flags[u.side], Rect2(o + Vector2(5, h * 0.18), Vector2(fw, h * 0.64)), false)
	draw_string(font, o + Vector2(fw + 10, h * 0.5 + fs * 0.36), u.short, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("8f866f") if idle else PAPER)
	draw_rect(Rect2(o + Vector2(full - h - 2, 0), Vector2(h + 2, h)), side)
	draw_string(font, o + Vector2(full - h - 2, h * 0.5 + fs * 0.36), str(held.get(u.id, u.strength)), HORIZONTAL_ALIGNMENT_CENTER, h + 2, fs, Color("f1ebdc"))
	if wf > 0.0:
		var q := Rect2(o + Vector2(full - h - 2 - wf, 0), Vector2(wf, h))
		draw_rect(q, Color("5b574e"))
		if not tight:
			_wall_icon(q.position + Vector2(h * 0.42, h * 0.5), h * 0.26)
		var left := 0.0 if tight else h * 0.7
		draw_string(font, q.position + Vector2(left, h * 0.5 + fs * 0.36), str(works), HORIZONTAL_ALIGNMENT_CENTER, wf - left, fs, Color("f1ebdc"))
	if u.fresh:
		draw_string(font, o + Vector2(fw + 10, -3), "刚上岸", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("9cc4e4"))
	elif u.tired:
		draw_string(font, o + Vector2(fw + 10 + tw - fs, -3), "疲", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("d9a441"))
	var badge := _badge(u, o + Vector2(fw * 0.3, h), maxi(13, int(fs * 0.8)))
	var on := u.id == selected
	draw_rect(box, Color("f0d890") if on else side.lightened(0.12), false, 3.0 if on else 2.0)
	if vets.has(u.id):
		_chevrons(o + Vector2(-h * 0.62, h * 0.5), h * 0.5, int(vets[u.id]))
	if own.has(u.id):
		_own_mark(Vector2(box.get_center().x, box.position.y - 4), h * 0.62)
	used.append(box)
	if badge.has_area():
		used.append(badge)


## Marks of a division that comes from an earlier battle: one chevron, two when it comes stronger, a dull one when weaker.
func _chevrons(at: Vector2, s: float, change: int) -> void:
	var col := Color("d9b75a") if change >= 0 else Color("a0705e")
	draw_rect(Rect2(at - Vector2(s * 0.62, s * 0.95), Vector2(s * 1.24, s * 1.9)), Color(0.1, 0.095, 0.085, 0.94))
	for i in (2 if change > 0 else 1):
		var y := at.y - s * 0.35 + i * s * 0.55 - (s * 0.27 if change > 0 else 0.0)
		draw_polyline([Vector2(at.x - s * 0.45, y), Vector2(at.x, y + s * 0.4), Vector2(at.x + s * 0.45, y)], col, maxf(2.0, s * 0.2), true)


## Above a counter of the player's own division in the single-division mode: a gold triangle pointing down at it.
func _own_mark(tip: Vector2, s: float) -> void:
	var pts := PackedVector2Array([tip, tip + Vector2(-s * 0.6, -s), tip + Vector2(s * 0.6, -s)])
	draw_colored_polygon(pts, Color("e2c15c"))
	pts.append(tip)
	draw_polyline(pts, Color(0.1, 0.095, 0.085), 2.0, true)


func _works(u: BattleUnit) -> int:
	var f := state.fort_for(u.cell, u.side)
	return held_works.get(u.cell, 0 if f.is_empty() else f["hp"])


func _counter(u: BattleUnit, at: Vector2, z: float, idle: bool) -> void:
	var r := _symbol(at, z, u.side, u.kind, str(held.get(u.id, u.strength)), idle)
	var works := _works(u)
	if works > 0:
		var q := _works_box(r)
		draw_rect(q, Color("5b574e"))
		draw_string(font, q.position + Vector2(0, q.size.y * 0.5 + r.size.x * 0.1), str(works), HORIZONTAL_ALIGNMENT_CENTER, q.size.x, int(r.size.x * 0.28), Color("f1ebdc"))
	if u.id == selected:
		draw_rect(r.grow(2), Color("f0d890"), false, 3.0)
	if vets.has(u.id):
		_chevrons(r.position + Vector2(-r.size.x * 0.3, r.size.y * 0.5), r.size.x * 0.3, int(vets[u.id]))
	if own.has(u.id):
		_own_mark(Vector2(r.get_center().x, r.position.y - 4), r.size.x * 0.34)


## Under a crowd seen from far away: a small plate with the strength, the works and the marks of a veteran division.
func _mass_tag(u: BattleUnit, at: Vector2, z: float, idle: bool) -> void:
	var w := clampf(map.hex * z * 0.42, 22.0, 34.0)
	var r := Rect2(at - Vector2(w * 0.5, 0), Vector2(w, w * 0.72))
	var col := Piece.CN if u.side == "CN" else Piece.JP
	if u.kind == "column":
		col = COLUMN
	draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.45))
	draw_rect(r, col.darkened(0.35) if idle else col)
	draw_string(font, r.position + Vector2(0, r.size.y * 0.5 + w * 0.2), str(held.get(u.id, u.strength)), HORIZONTAL_ALIGNMENT_CENTER, w, int(w * 0.56), Color("f1ebdc"))
	draw_rect(r, col.lightened(0.45), false, 1.5)
	if BADGES.has(layer.army(u) if layer else u.army):          # far away: only the first character of the army
		var a: String = layer.army(u) if layer else u.army
		var t: String = (BADGES[a][0] as String).substr(0, 1)
		var fs := int(w * 0.42)
		var q := Rect2(r.position + Vector2(r.size.x * 0.5 - fs * 0.6, r.size.y), Vector2(fs * 1.2, fs + 3.0))
		draw_rect(q, Color(BADGES[a][1]).darkened(0.15))
		draw_string(font, q.position + Vector2(0, q.size.y * 0.5 + fs * 0.36), t, HORIZONTAL_ALIGNMENT_CENTER, q.size.x, fs, Color("f1ebdc"))
	var works := _works(u)
	if works > 0:
		var q := _works_box(r)
		draw_rect(q, Color("5b574e"))
		draw_string(font, q.position + Vector2(0, q.size.y * 0.5 + r.size.x * 0.1), str(works), HORIZONTAL_ALIGNMENT_CENTER, q.size.x, int(r.size.x * 0.28), Color("f1ebdc"))
	if u.id == selected:
		draw_rect(r.grow(3), Color("f0d890"), false, 3.0)
	if vets.has(u.id):
		_chevrons(r.position + Vector2(-r.size.x * 0.3, r.size.y * 0.5), r.size.x * 0.3, int(vets[u.id]))
	if own.has(u.id):
		_own_mark(Vector2(r.get_center().x, r.position.y - 4), r.size.x * 0.5)


func _symbol_box(at: Vector2, z: float) -> Rect2:
	var w := clampf(map.hex * z * 0.86, 34.0, 62.0)
	return Rect2(at - Vector2(w, w * 0.66) * 0.5, Vector2(w, w * 0.66))


## The number of works, on the upper right corner of a small counter.
func _works_box(r: Rect2) -> Rect2:
	return Rect2(r.position + Vector2(r.size.x * 0.56, -r.size.y * 0.42), Vector2(r.size.x * 0.5, r.size.y * 0.5))


## Small sign used when the view is too far away for the models.
func _symbol(at: Vector2, z: float, side: String, kind: String, num: String, idle := false) -> Rect2:
	var r := _symbol_box(at, z)
	var w := r.size.x
	var h := r.size.y
	var col := Piece.CN if side == "CN" else Piece.JP
	if kind == "column":
		col = COLUMN
	draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.45))
	draw_rect(r, col.darkened(0.35) if idle else col)
	draw_texture_rect(_flags[side], Rect2(r.position + Vector2(2, 2), Vector2(w * 0.38, w * 0.26)), false)
	_arm(kind, r.position + Vector2(w * 0.24, h * 0.72), w * 0.13)
	if num != "":
		draw_string(font, r.position + Vector2(w * 0.42, h * 0.5 + w * 0.15), num, HORIZONTAL_ALIGNMENT_CENTER, w * 0.56, int(w * 0.40), Color("f1ebdc"))
	draw_rect(r, col.lightened(0.45), false, 1.5)
	return r


func _arm(kind: String, o: Vector2, r: float) -> void:
	var c := Color("f1ebdc")
	match kind:
		"infantry":
			draw_circle(o + Vector2(0, -r * 0.75), r * 0.42, c, true, -1, true)
			draw_colored_polygon(PackedVector2Array([o + Vector2(-r * 0.6, r), o + Vector2(-r * 0.35, -r * 0.2), o + Vector2(r * 0.35, -r * 0.2), o + Vector2(r * 0.6, r)]), c)
			draw_line(o + Vector2(-r * 1.1, r * 0.55), o + Vector2(r * 1.2, -r * 0.7), c, 1.6, true)
		"column":           # three abreast on the march, and an arrow: they are leaving
			for i in 3:
				draw_circle(o + Vector2(-r * 1.1 + i * r * 0.62, r * 0.35), r * 0.27, c, true, -1, true)
			draw_line(o + Vector2(-r * 1.3, -r * 0.45), o + Vector2(r * 0.75, -r * 0.45), c, 2.0, true)
			draw_colored_polygon(PackedVector2Array([o + Vector2(r * 0.6, -r * 1.0), o + Vector2(r * 1.4, -r * 0.45), o + Vector2(r * 0.6, r * 0.1)]), c)
		"tank":
			draw_rect(Rect2(o + Vector2(-r * 1.3, 0), Vector2(r * 2.6, r * 0.8)), c)
			draw_rect(Rect2(o + Vector2(-r * 0.6, -r * 0.65), Vector2(r * 1.1, r * 0.65)), c)
			draw_line(o + Vector2(r * 0.4, -r * 0.35), o + Vector2(r * 1.6, -r * 0.35), c, 2.0)
		"car":
			draw_rect(Rect2(o + Vector2(-r * 1.2, -r * 0.4), Vector2(r * 2.4, r * 0.8)), c)
			for s: float in [-0.7, 0.7]:
				draw_circle(o + Vector2(r * s, r * 0.6), r * 0.38, c, true, -1, true)
		"ship":
			_icon("军舰", o, r * 1.1)


func _wall_icon(o: Vector2, r: float) -> void:
	var c := Color("d8cfb8")
	for i in 3:
		var y := o.y - r + i * r * 0.72
		for j in 2:
			var x := o.x - r + j * r * 1.05 + (r * 0.3 if i == 1 else 0.0)
			draw_rect(Rect2(Vector2(x, y), Vector2(r * 0.9, r * 0.56)), c)


# ---- the plan before the battle: scripts/ui/plan_ui.gd

## The edge of the zone where the player's units may be placed: a dashed line in the colour of the Chinese side.
func _zone(xf: Transform2D, z: float) -> void:
	if _zone_for != state.battle:
		_zone_for = state.battle
		_zone_lines.clear()
		var zone := state.plan_zone()
		for c in zone:
			var k := map.corners(c)
			var y := c.y
			var dirs: Array[Vector2i] = [Vector2i((y & 1), 1), Vector2i((y & 1) - 1, 1), Vector2i(-1, 0), Vector2i((y & 1) - 1, -1), Vector2i((y & 1), -1), Vector2i(1, 0)]
			for i in 6:
				if not zone.has(c + dirs[i]):
					_zone_lines.append(k[i])
					_zone_lines.append(k[(i + 1) % 6])
	var box := _under_view.grow(map.radius)
	var w := 4.0 if z > 0.3 else 3.0
	for i in range(0, _zone_lines.size(), 2):
		if box.has_point(_zone_lines[i]):
			var a := xf * _zone_lines[i]
			var b := xf * _zone_lines[i + 1]
			_under.draw_line(a, b, Color(0.06, 0.08, 0.1, 0.55), w + 3.0, true)
			_under.draw_dashed_line(a, b, Color("9cc4e4"), w, 12.0, true, true)


## A work put down before the battle that can be taken away again: a dashed frame and a cross.
func _unwork(xf: Transform2D, c: Vector2i, z: float) -> void:
	var col := Color("9cc4e4")
	var m := xf * map.center(c)
	var k := xf * map.corners(c)
	for i in 6:
		_under.draw_dashed_line(m + (k[i] - m) * 0.93, m + (k[(i + 1) % 6] - m) * 0.93, col, 3.0, 8.0, true, true)
	var r := maxf(map.hex * z * 0.16, 7.0)
	for d: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
		_under.draw_line(m - d * r, m + d * r, DARK, 6.0, true)
		_under.draw_line(m - d * r, m + d * r, col, 3.0, true)


## Before the battle a plate over each unit kept back and a sign on each work put down (the sandbags show only close
## up); while the reserve waits, its place of assembly on the map.
func _reserve_signs(xf: Transform2D, view: Rect2, z: float) -> void:
	if state == null:
		return
	var fs := 15 if z < 0.5 else 18
	if state.phase == BattleState.Phase.DEPLOY:
		for c in state.planned:
			if view.grow(200).has_point(map.center(c)):
				_work_sign(xf * (map.center(c) + Vector2(0, map.radius * 0.55)), fs, PlanUI.work_name(state))
	if state.reserve.is_empty():
		return
	for id: String in state.reserve:
		var u := state.unit(id)
		var at := HexMap.NONE
		var t := "预备队"
		if state.phase == BattleState.Phase.DEPLOY and u.on_map():
			at = u.cell
		elif state.in_reserve(u):
			at = state.reserve[id]
			t = "预备队集结地　%s" % u.short
			var m := xf * map.center(at)
			var k := xf * map.corners(at)
			for i in 6:
				draw_dashed_line(m + (k[i] - m) * 0.9, m + (k[(i + 1) % 6] - m) * 0.9, Color("9cc4e4"), 3.0, 10.0, true, true)
		if at == HexMap.NONE or not view.grow(200).has_point(map.center(at)):
			continue
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 18
		var top := xf * (map.center(at) - Vector2(0, map.radius * 0.92))
		var box := Rect2(top - Vector2(w * 0.5, fs + 10), Vector2(w, fs + 10))
		draw_rect(box, Color(0.1, 0.095, 0.085, 0.94))
		draw_rect(box, Color("9cc4e4"), false, 2.0)
		draw_string(font, box.position + Vector2(9, fs * 0.5 + 5 + fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("cfe0ec"))


func _work_sign(at: Vector2, fs: int, t: String) -> void:
	var h := fs + 8.0
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + h + 12
	var box := Rect2(at - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
	draw_rect(box, Color("5b574e"))
	draw_rect(box, Color("9cc4e4"), false, 2.0)
	_wall_icon(box.position + Vector2(h * 0.55, h * 0.5), h * 0.26)
	draw_string(font, box.position + Vector2(h + 4, h * 0.5 + fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("f1ebdc"))
