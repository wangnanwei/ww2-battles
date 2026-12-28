class_name Marks3D
extends Node3D
## What the 2D overlay (MapOverlay) marks on the cells, laid on the 3D ground: where the chosen unit can go (a dot),
## where it must stop (a square), what it can attack (a red ring with a cross), where it can be placed, the route under
## the pointer, the chosen unit's cell, the cell under the pointer, the grid, and the Japanese gathering that the day's
## reconnaissance saw. Shapes as well as colours, as the 2D map has them. Drawn again only when something changes.

const LIFT := 3.0
const COLORS := {"go": Color("8fb7d6"), "stop": Color("d9a441"), "hit": Color("e0604a"), "place": Color("8fb7d6"), "work": Color("d8c890")}
const DARK := Color(0.1, 0.09, 0.07, 0.85)

var map: HexMap
var over: MapOverlay
var ground: Ground3D
var troops: Troops3D
var _im := ImmediateMesh.new()
var _grid := MeshInstance3D.new()
var _key: Array = []
var _names: Array[Label3D] = []        ## place names, level 1 (towns, key villages) always, level 2 when near
var font: Font


func setup(p_map: HexMap, p_over: MapOverlay, p_ground: Ground3D) -> void:
	map = p_map
	over = p_over
	ground = p_ground
	var mi := MeshInstance3D.new()
	mi.mesh = _im
	mi.material_override = _material(false)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	for p: Dictionary in map.places:
		var l := Label3D.new()
		l.text = p["name"]
		l.font = font
		l.font_size = 34 if p["level"] <= 1 else 28
		l.outline_size = 10
		l.pixel_size = 0.00038
		l.fixed_size = true
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.render_priority = 4
		l.outline_render_priority = 3
		l.modulate = Color(0.97, 0.94, 0.84, 0.92) if p["level"] <= 1 else Color(0.9, 0.87, 0.78, 0.8)
		l.outline_modulate = Color(0.12, 0.1, 0.07, 0.8)
		l.position = ground.point(p["pos"], 20.0)
		l.set_meta("level", int(p["level"]))
		add_child(l)
		_names.append(l)
	_grid.mesh = _grid_mesh()
	_grid.material_override = _material(false)
	_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_grid)


static func _material(add: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = 2
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


func _p(at: Vector2, lift := LIFT) -> Vector3:
	return ground.point(at, lift)


## A strip along the ground from a to b, `w` wide, following the rise and fall of the ground.
func _strip(im: Variant, a: Vector2, b: Vector2, w: float, col: Color, lift := LIFT) -> void:
	var n := maxi(1, int(a.distance_to(b) / 24.0))
	var side := (b - a).orthogonal().normalized() * w * 0.5
	for i in n:
		var p0 := a.lerp(b, float(i) / n)
		var p1 := a.lerp(b, float(i + 1) / n)
		_quad(im, _p(p0 - side, lift), _p(p1 - side, lift), _p(p1 + side, lift), _p(p0 + side, lift), col)


func _quad(im: Variant, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	for v in [a, b, c, a, c, d]:
		if im is ImmediateMesh:
			im.surface_set_color(col)
			im.surface_add_vertex(v)
		else:
			(im as SurfaceTool).set_color(col)
			(im as SurfaceTool).add_vertex(v)


## A hexagon filled, in small triangles so that it lies on the ground.
func _fill(c: Vector2i, col: Color, shrink := 0.94) -> void:
	var o := map.center(c)
	var k := map.corners(c)
	for i in 6:
		var a := o.lerp(k[i], shrink)
		var b := o.lerp(k[(i + 1) % 6], shrink)
		var m := (a + b) * 0.5
		var oa := (o + a) * 0.5
		var ob := (o + b) * 0.5
		for t: Array in [[o, oa, ob], [oa, a, m], [oa, m, ob], [ob, m, b]]:
			for v: Vector2 in t:
				_im.surface_set_color(col)
				_im.surface_add_vertex(_p(v))


func _outline(c: Vector2i, col: Color, w: float, shrink := 0.97) -> void:
	var o := map.center(c)
	var k := map.corners(c)
	for i in 6:
		_strip(_im, o.lerp(k[i], shrink), o.lerp(k[(i + 1) % 6], shrink), w, col, LIFT + 0.3)


func _disc(at: Vector2, r: float, col: Color, sides := 12, up := 0.5) -> void:
	for i in sides:
		var a := at + Vector2.from_angle(TAU * i / sides) * r
		var b := at + Vector2.from_angle(TAU * (i + 1) / sides) * r
		for v: Vector2 in [at, a, b]:
			_im.surface_set_color(col)
			_im.surface_add_vertex(_p(v, LIFT + up))


func _ring(at: Vector2, r: float, w: float, col: Color, sides := 20) -> void:
	for i in sides:
		_strip(_im, at + Vector2.from_angle(TAU * i / sides) * r, at + Vector2.from_angle(TAU * (i + 1) / sides) * r, w, col, LIFT + 0.6)


func _grid_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.08, 0.07, 0.05, 0.22)
	var done := {}
	for y in map.rows:
		for x in map.cols:
			var c := Vector2i(x, y)
			if map.terrain_key(c) == "W":
				continue
			var k := map.corners(c)
			for i in 6:
				var a := k[i]
				var b := k[(i + 1) % 6]
				var key := [a.snapped(Vector2.ONE), b.snapped(Vector2.ONE)]
				key.sort()
				if done.has(key):
					continue
				done[key] = true
				_strip(st, a, b, 2.2, col, 1.6)
	return st.commit()


func _process(_dt: float) -> void:
	var sel := over.selected
	var where := troops.cells() if troops else {}
	var key := [over.marks.hash(), over.route.hash(), sel, over.picked, over.hover, over.show_grid, over.intents.hash(), over.intents_night,
			where.hash(), troops.far if troops else 1.0]
	_grid.visible = over.show_grid
	var near := troops.far < 1.6 if troops else true
	for l in _names:
		l.visible = over.show_names and (int(l.get_meta("level")) <= 1 or near)
	if key == _key:
		return
	_key = key
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_im.surface_set_color(Color(0, 0, 0, 0))
	_im.surface_add_vertex(Vector3.ZERO)
	_im.surface_add_vertex(Vector3.ZERO)
	_im.surface_add_vertex(Vector3.ZERO)
	# each unit's cell ringed in its side's colour, so that the units stand out from far away like counters
	var w := 3.0 * (troops.far if troops else 1.0)
	for c: Vector2i in where:
		_outline(c, Color(0.5, 0.68, 0.92, 0.7) if where[c] == "CN" else Color(0.88, 0.3, 0.24, 0.7), w, 0.9)
	var big := clampf(troops.far if troops else 1.0, 1.0, 3.0)
	for c: Vector2i in over.marks:
		var kind: String = over.marks[c]
		var col: Color = COLORS.get(kind, COLORS["go"])
		var o := map.center(c)
		match kind:
			"go", "stop", "place":
				_fill(c, Color(col, 0.16 if kind == "place" else 0.34))
				_outline(c, Color(col, 0.45 if kind == "place" else 0.9), 3.5 * big, 0.94)
				var r := 15.0 * big
				if kind == "stop":
					_strip(_im, o - Vector2(r, 0), o + Vector2(r, 0), r * 2.0, DARK, LIFT + 0.5)
					_strip(_im, o - Vector2(r * 0.7, 0), o + Vector2(r * 0.7, 0), r * 1.4, col, LIFT + 0.8)
				elif kind == "go":
					_disc(o, r, DARK)
					_disc(o, r * 0.7, col, 12, 0.8)
			"hit":
				_fill(c, Color(col, 0.22))
				_outline(c, Color(col, 0.95), 5.0 * big, 0.93)
				var r := map.hex * 0.36
				_ring(o, r, 5.0 * big, col)
				for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
					_strip(_im, o + d * r * 0.72, o + d * r * 1.22, 5.0 * big, col, LIFT + 0.9)
			_:              # where work can be done: a frame and a dot
				_outline(c, Color(col, 0.9), 3.5 * big, 0.93)
				_disc(o, 8.0 * big, col)
	for i in over.route.size() - 1:
		_strip(_im, map.center(over.route[i]), map.center(over.route[i + 1]), 8.0 * big, Color(0.98, 0.86, 0.5, 0.9), LIFT + 1.0)
	if over.route.size() > 1:
		_disc(map.center(over.route[-1]), 18.0 * big, Color(0.98, 0.86, 0.5, 0.95), 12, 1.2)
	if over.picked != HexMap.NONE:
		_outline(over.picked, Color(1.0, 0.84, 0.4, 0.95), 6.0 * big)
	if over.hover != HexMap.NONE and over.hover != over.picked:
		_outline(over.hover, Color(1, 1, 1, 0.6), 3.0 * big)
	_intents()
	_im.surface_end()


## The Japanese intentions on the ground: a red arrow from the units of each thrust toward the place they make for, and a
## ring round that place (the words are in the panel; see MapOverlay._arrows for the flat map).
func _intents() -> void:
	var fade := 0.55 if over.intents_night else 1.0
	var col := Color(0.8, 0.16, 0.12, 0.8 * fade)
	var rings: Dictionary = {}
	for t: Dictionary in over.intents:
		var a := Vector2.ZERO
		for c: Vector2i in t["cells"]:
			a += map.center(c)
		a /= maxf(1.0, (t["cells"] as Array).size())
		var b := map.center(t["target"])
		rings[t["target"]] = true
		var w := map.hex * (0.26 if t["main"] else 0.16)
		var dist := a.distance_to(b)
		var dir := (b - a) / maxf(1.0, dist)
		var start := a + dir * minf(map.hex * 0.35, dist * 0.2)
		var stop := b - dir * minf(map.hex * 0.7, dist * 0.45)
		var head := minf(w * 2.0, start.distance_to(stop) * 0.45)
		if start.distance_to(stop) < w * 1.5:
			continue
		var hb := stop - dir * head
		_strip(_im, start, hb, w, col, LIFT + 1.2)
		var side := dir.orthogonal() * w * 1.05
		for i in 6:                  # the head as strips that narrow toward the point
			var f := float(i) / 6.0
			var g := float(i + 1) / 6.0
			_strip(_im, hb.lerp(stop, f), hb.lerp(stop, g), side.length() * 2.0 * (1.0 - (f + g) * 0.5), col, LIFT + 1.2)
	for c: Vector2i in rings:
		_ring(map.center(c), map.hex * 0.62, 12.0, col, 32)
