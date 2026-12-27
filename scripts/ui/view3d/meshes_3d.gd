class_name Meshes3D
extends RefCounted
## The small models of the 3D sample (docs/改动记录.md, "罗店3D样板"), all made here from boxes, prisms and cones:
## houses with white walls and dark tiled roofs, trees, bamboo, willows, graves, haystacks,
## boats, a temple, a stone bridge. Flat faces and colours in the vertices, like a painted sandbox model.
## Units are map pixels; y is up. The soldiers are made in men_3d.gd.

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var xf := Transform3D.IDENTITY        ## applied to what is added next


func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	a = xf * a
	b = xf * b
	c = xf * c
	var n := (c - a).cross(b - a).normalized()
	_v.append_array([a, b, c])
	_n.append_array([n, n, n])
	_c.append_array([col, col, col])


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	tri(a, b, c, col)
	tri(a, c, d, col)


## A box from `lo` to `hi`; `top` (if given) colours the top face differently.
func box(lo: Vector3, hi: Vector3, col: Color, top := Color(0, 0, 0, 0)) -> void:
	var t := col if top.a == 0.0 else top
	var p := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(lo.x, lo.y, hi.z),
			Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
	quad(p[4], p[5], p[6], p[7], t)                         # top
	quad(p[3], p[2], p[1], p[0], col.darkened(0.3))         # bottom
	quad(p[0], p[1], p[5], p[4], col.darkened(0.04))        # -z
	quad(p[2], p[3], p[7], p[6], col.darkened(0.08))        # +z
	quad(p[3], p[0], p[4], p[7], col.darkened(0.12))        # -x
	quad(p[1], p[2], p[6], p[5], col)                       # +x


## A box around a centre, turned by `basis` about that centre.
func block(center: Vector3, size: Vector3, col: Color, basis := Basis.IDENTITY) -> void:
	var keep := xf
	xf = xf * Transform3D(basis, center)
	box(-size * 0.5, size * 0.5, col)
	xf = keep


## A cylinder or cone standing on `base`, `sides` faces round.
func cylinder(base: Vector3, r0: float, r1: float, h: float, sides: int, col: Color, cap := true, top_col := Color(0, 0, 0, 0)) -> void:
	var t := col if top_col.a == 0.0 else top_col
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := base + Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var p1 := base + Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var q0 := base + Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var q1 := base + Vector3(cos(a1) * r1, h, sin(a1) * r1)
		var shade := col.darkened(0.12 * (0.5 + 0.5 * sin(a0 + 0.8)))
		if r1 > 0.001:
			quad(p1, p0, q0, q1, shade)
			if cap:
				tri(base + Vector3(0, h, 0), q1, q0, t)
		else:
			tri(p1, p0, q0, shade)
		if cap and r0 > 0.001:
			tri(base, p0, p1, col.darkened(0.3))


## A rough ball: an octahedron with each face cut in four, pushed out to the sphere, squashed by `scale`.
func blob(center: Vector3, scale: Vector3, col: Color, jitter := 0.0, seed_ := 0) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var o := [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1)]
	var faces := []
	for i in 4:
		faces.append([Vector3.UP, o[(i + 1) % 4], o[i]])
		faces.append([Vector3.DOWN, o[i], o[(i + 1) % 4]])
	var cache := {}
	for f: Array in faces:
		var a: Vector3 = f[0]
		var b: Vector3 = f[1]
		var c: Vector3 = f[2]
		var ab := (a + b) * 0.5
		var bc := (b + c) * 0.5
		var ca := (c + a) * 0.5
		for t: Array in [[a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]]:
			var p0 := _on_ball(t[0], cache, r, jitter, center, scale)
			var p1 := _on_ball(t[1], cache, r, jitter, center, scale)
			var p2 := _on_ball(t[2], cache, r, jitter, center, scale)
			var up := ((p0 + p1 + p2) / 3.0 - center).normalized().y
			tri(p0, p2, p1, col.lightened(0.12 * up) if up > 0 else col.darkened(-0.25 * up))


## A point of the ball, pushed out a little by chance; the same point always the same (`cache`), so the faces meet.
static func _on_ball(v: Vector3, cache: Dictionary, r: RandomNumberGenerator, jitter: float, center: Vector3, scale: Vector3) -> Vector3:
	var k := (v.normalized() * 1000.0).round()
	if not cache.has(k):
		cache[k] = v.normalized() * (1.0 + r.randf_range(-jitter, jitter))
	return center + cache[k] * scale


## A gabled roof over a house of `length` (along x) and `depth` (along z), its eaves at `eave`, ridge `rise` higher.
func gable(length: float, depth: float, eave: float, rise: float, over: float, col: Color, end_col: Color) -> void:
	var hl := length * 0.5 + over
	var hd := depth * 0.5 + over
	var ridge := eave + rise
	var a := Vector3(-hl, eave, -hd)
	var b := Vector3(hl, eave, -hd)
	var c := Vector3(hl, eave, hd)
	var d := Vector3(-hl, eave, hd)
	var r0 := Vector3(-hl, ridge, 0)
	var r1 := Vector3(hl, ridge, 0)
	quad(a, r0, r1, b, col.darkened(0.15))     # north slope
	quad(c, r1, r0, d, col)                    # south slope
	# the gable ends: white wall up to the ridge, set back under the eaves
	var gl := length * 0.5
	tri(Vector3(-gl, eave, -depth * 0.5), Vector3(-gl, eave, depth * 0.5), Vector3(-gl, ridge - 0.4, 0), end_col.darkened(0.1))
	tri(Vector3(gl, eave, depth * 0.5), Vector3(gl, eave, -depth * 0.5), Vector3(gl, ridge - 0.4, 0), end_col)
	# underside of the eaves, so that the roof does not look hollow from below
	quad(b, c, d, a, col.darkened(0.45))
	# a darker ridge line
	block(Vector3(0, ridge + rise * 0.06, 0), Vector3(length + over * 2.0, rise * 0.16, depth * 0.08), col.darkened(0.3))


func commit(name_ := "") -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	var m := ArrayMesh.new()
	if not _v.is_empty():
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.resource_name = name_
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_c = PackedColorArray()
	xf = Transform3D.IDENTITY
	return m


# ---- materials

static var _mats: Dictionary = {}


## Lets go of the models and materials made so far (when the battle screen closes); they are made again when needed.
static func forget() -> void:
	_mats.clear()
	_things.clear()


## Colours from the vertices (times the colour of each instance), lit by the sun, no shine.
static func painted() -> StandardMaterial3D:
	if not _mats.has("painted"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.92
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED      # each face lit from the side it is seen from, whichever way it was made
		_mats["painted"] = m
	return _mats["painted"]


# ---- buildings and growing things

static var _things: Dictionary = {}


static func thing(name_: String) -> ArrayMesh:
	if not _things.has(name_):
		var b := Meshes3D.new()
		b.call("_" + name_)
		_things[name_] = b.commit(name_)
	return _things[name_]


## A house of length 1 along x and depth 1 along z (the instance scales it): white walls, roof added by kind.
func _house_tile() -> void:
	_house(Color("3d3f42"), 0.62, 0.42)


func _house_red() -> void:
	_house(Color("7a4a36"), 0.62, 0.42)


func _house_hall() -> void:
	_house(Color("3a3b3d"), 0.75, 0.38)


func _house_shop() -> void:
	_house(Color("38393b"), 0.95, 0.40)
	block(Vector3(0, 0.38, -0.56), Vector3(0.9, 0.06, 0.16), Color("5a4630"))     # the shop's awning over the street
	block(Vector3(0, 0.18, -0.505), Vector3(0.7, 0.34, 0.02), Color("4a3a2a"))    # wooden shop front


func _house_temple() -> void:
	# walls the yellow of a temple, a double roof with eaves turned up a little
	block(Vector3(0, 0.36, 0), Vector3(1.0, 0.72, 1.0), Color("c6a15a"))
	block(Vector3(0, 0.05, 0), Vector3(1.12, 0.1, 1.12), Color("8a8478"))
	gable(1.0, 1.0, 0.72, 0.36, 0.14, Color("33363a"), Color("c6a15a"))
	block(Vector3(0, 1.22, 0), Vector3(0.5, 0.16, 0.5), Color("33363a"))


func _house(roof: Color, eave: float, rise: float) -> void:
	var wall := Color("ebe6da")
	box(Vector3(-0.5, -0.3, -0.5), Vector3(0.5, eave, 0.5), wall)
	block(Vector3(0, 0.06, 0), Vector3(1.02, 0.12, 1.02), Color("8d8a82"))           # grey plinth
	block(Vector3(0.18, eave * 0.36, -0.505), Vector3(0.12, eave * 0.52, 0.02), Color("3b3128"))    # doors on both long sides
	block(Vector3(0.18, eave * 0.36, 0.505), Vector3(0.12, eave * 0.52, 0.02), Color("3b3128"))
	block(Vector3(-0.22, eave * 0.62, 0.505), Vector3(0.1, 0.12, 0.02), Color("2e2a26"))
	gable(1.0, 1.0, eave, rise, 0.07, roof, wall)


# ---- the same, with far fewer faces: seen from far away, and for drawing the shadows

func _house_simple(roof: Color, eave: float, rise: float, wall := Color("ebe6da")) -> void:
	box(Vector3(-0.5, -0.3, -0.5), Vector3(0.5, eave, 0.5), wall)
	var hd := 0.57
	var hl := 0.57
	var ridge := eave + rise
	quad(Vector3(-hl, eave, -hd), Vector3(-hl, ridge, 0), Vector3(hl, ridge, 0), Vector3(hl, eave, -hd), roof.darkened(0.15))
	quad(Vector3(hl, eave, hd), Vector3(hl, ridge, 0), Vector3(-hl, ridge, 0), Vector3(-hl, eave, hd), roof)
	tri(Vector3(-0.5, eave, -0.5), Vector3(-0.5, eave, 0.5), Vector3(-0.5, ridge, 0), wall.darkened(0.1))
	tri(Vector3(0.5, eave, 0.5), Vector3(0.5, eave, -0.5), Vector3(0.5, ridge, 0), wall)


func _house_tile_low() -> void:
	_house_simple(Color("3d3f42"), 0.62, 0.42)


func _house_red_low() -> void:
	_house_simple(Color("7a4a36"), 0.62, 0.42)


func _house_hall_low() -> void:
	_house_simple(Color("3a3b3d"), 0.75, 0.38)


func _house_shop_low() -> void:
	_house_simple(Color("38393b"), 0.95, 0.40)


func _house_temple_low() -> void:
	_house_simple(Color("33363a"), 0.72, 0.36, Color("c6a15a"))


## A pyramid of `sides` faces: the cheapest tree.
func _spire(base: Vector3, r: float, h: float, sides: int, col: Color) -> void:
	cylinder(base, r, 0.0, h, sides, col, false)


func _tree_low() -> void:
	var c := Color("54703a")
	_spire(Vector3(0, 0.25, 0), 0.45, 0.4, 5, c)
	var keep := xf
	xf = xf * Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0, 0.66, 0))
	_spire(Vector3.ZERO, 0.45, 0.4, 5, c.lightened(0.1))
	xf = keep


func _willow_low() -> void:
	_spire(Vector3(0, 0.1, 0), 0.5, 0.85, 5, Color("7e9a4e"))


func _cypress_low() -> void:
	_spire(Vector3(0, 0.05, 0), 0.24, 1.0, 4, Color("2f4a2a"))


func _bamboo_low() -> void:
	_spire(Vector3(0, 0.0, 0), 0.4, 1.0, 5, Color("66883c"))


func _mulberry_low() -> void:
	_spire(Vector3(0, 0.1, 0), 0.5, 0.7, 4, Color("5d7a36"))


## The rubble of a wrecked house, 1 by 1 (the house's own size): a heap of broken tiles, brick and plaster, the stubs
## of the white walls broken off at different heights (the gable ends standing highest, as on the 2D map), charred
## beams fallen across, slabs of the roof lying on the heap, a burnt patch round it. Two shapes, so that a row of wrecked
## houses does not look the same, and a hall whose black iron frame still stands.
func _rubble() -> void:
	_wreck(77, false)


func _rubble_b() -> void:
	_wreck(91, false)


func _rubble_hall() -> void:
	_wreck(53, true)


const PLASTER := Color(0.86, 0.84, 0.78)
const SOOT := Color(0.12, 0.1, 0.085)


func _wreck(seed_: int, hall: bool) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	# the burnt ground the house stood on, a little larger than the house
	var ring := 14
	var off := r.randf() * TAU
	for i in ring:
		var a0 := off + TAU * i / ring
		var a1 := off + TAU * (i + 1) / ring
		var k0 := r.randf_range(0.62, 0.78)
		var k1 := k0 if i < ring - 1 else 0.7
		tri(Vector3(0, 0.05, 0), Vector3(cos(a1) * k1, 0.05, sin(a1) * k1), Vector3(cos(a0) * k0, 0.05, sin(a0) * k0), Color(0.2, 0.17, 0.14))
	# the heap
	blob(Vector3(r.randf_range(-0.1, 0.1), -0.1, 0), Vector3(0.58, 0.36, 0.52), Color(0.42, 0.39, 0.36), 0.38, seed_)
	blob(Vector3(r.randf_range(0.05, 0.25), -0.04, r.randf_range(-0.2, 0.2)), Vector3(0.32, 0.26, 0.3), Color(0.62, 0.6, 0.55), 0.35, seed_ + 1)
	blob(Vector3(r.randf_range(-0.35, -0.15), -0.06, r.randf_range(-0.15, 0.2)), Vector3(0.26, 0.2, 0.28), Color(0.36, 0.3, 0.27), 0.35, seed_ + 2)
	if hall:
		# the iron frame of a hall stands black: posts and a few bent trusses
		for u in 5:
			var x := -0.42 + u * 0.21
			for z: float in [-0.48, 0.48]:
				var h := r.randf_range(0.35, 0.95)
				block(Vector3(x, h * 0.5, z), Vector3(0.035, h, 0.035), SOOT)
			if r.randf() < 0.6:
				block(Vector3(x, r.randf_range(0.7, 0.9), 0), Vector3(0.03, 0.03, 0.95), SOOT, Basis(Vector3.RIGHT, r.randf_range(-0.25, 0.25)))
	else:
		# the white walls: each wall broken into pieces of different heights, the gables highest
		for e: float in [-0.5, 0.5]:
			var top := r.randf_range(0.5, 0.78) if e < 0.0 else r.randf_range(0.25, 0.5)
			var z := -0.5
			while z < 0.5:
				var w := minf(r.randf_range(0.14, 0.34), 0.5 - z)
				var h := top * r.randf_range(0.25, 1.0) if r.randf() > 0.2 else 0.0
				if h > 0.04:
					var col := PLASTER.darkened(r.randf_range(0.0, 0.12))
					block(Vector3(e, h * 0.5 - 0.05, z + w * 0.5), Vector3(0.07, h + 0.1, w), col)
					block(Vector3(e, h + 0.012, z + w * 0.5), Vector3(0.075, 0.03, w * 0.9), col.lerp(SOOT, 0.55))      # the broken edge, sooty
				z += w
		for e: float in [-0.5, 0.5]:
			var x := -0.5
			while x < 0.5:
				var w := minf(r.randf_range(0.12, 0.3), 0.5 - x)
				if r.randf() < 0.55:
					var h := r.randf_range(0.08, 0.36)
					block(Vector3(x + w * 0.5, h * 0.5 - 0.05, e), Vector3(w, h + 0.1, 0.06), PLASTER.darkened(r.randf_range(0.02, 0.15)))
				x += w
	# charred beams fallen across the heap, leaning on it and on the walls
	for i in r.randi_range(3, 5):
		var at := Vector3(r.randf_range(-0.3, 0.3), r.randf_range(0.18, 0.34), r.randf_range(-0.25, 0.25))
		var b := Basis(Vector3.UP, r.randf_range(-0.9, 0.9)) * Basis(Vector3.BACK, r.randf_range(-0.55, 0.55))
		block(at, Vector3(r.randf_range(0.55, 1.0), 0.045, 0.05), SOOT.lerp(Color(0.3, 0.22, 0.15), r.randf() * 0.4), b)
	# slabs of the fallen roof, still with their dark tiles
	for i in r.randi_range(4, 7):
		var at := Vector3(r.randf_range(-0.42, 0.42), r.randf_range(0.1, 0.26), r.randf_range(-0.4, 0.4))
		var b := Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3.RIGHT, r.randf_range(-0.6, 0.6))
		block(at, Vector3(r.randf_range(0.14, 0.3), 0.03, r.randf_range(0.1, 0.22)), Color(0.24, 0.25, 0.27).darkened(r.randf() * 0.3), b)
	# bricks and bits of plaster spilling over the edges
	for i in 16:
		var a := r.randf() * TAU
		var d := r.randf_range(0.25, 0.72)
		var col: Color = [PLASTER, Color(0.5, 0.36, 0.28), Color(0.3, 0.3, 0.32), Color(0.56, 0.53, 0.48)][r.randi() % 4]
		block(Vector3(cos(a) * d, 0.06, sin(a) * d), Vector3(r.randf_range(0.04, 0.09), 0.05, r.randf_range(0.03, 0.07)), col, Basis(Vector3.UP, r.randf() * TAU))


## A bomb, nose along -z, 1 long.
func _bomb() -> void:
	var keep := xf
	xf = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0, 4.5))
	cylinder(Vector3.ZERO, 0.9, 1.6, 2.2, 8, Color(0.2, 0.21, 0.19))
	cylinder(Vector3(0, 2.2, 0), 1.6, 1.6, 4.0, 8, Color(0.26, 0.27, 0.24), false)
	cylinder(Vector3(0, 6.2, 0), 1.6, 0.0, 2.8, 8, Color(0.22, 0.23, 0.21))
	for i in 4:
		block(Vector3(0, 0.6, 0), Vector3(3.6 if i % 2 == 0 else 0.25, 1.4, 3.6 if i % 2 == 1 else 0.25), Color(0.18, 0.19, 0.17))
	xf = keep


## A twin-engined bomber seen from below and from the side, nose along -z: the size of the sandbox, not of life.
func _plane() -> void:
	var body := Color(0.34, 0.36, 0.31)
	var under := Color(0.5, 0.52, 0.48)
	block(Vector3(0, 0, 0), Vector3(5.6, 5.4, 44.0), body)                  # fuselage
	block(Vector3(0, 0.6, -24.0), Vector3(4.2, 4.0, 5.0), body.darkened(0.1))   # nose
	block(Vector3(0, 2.6, -15.0), Vector3(3.4, 2.0, 7.0), Color(0.45, 0.55, 0.6))      # the glazed cockpit
	block(Vector3(0, 0.4, -4.0), Vector3(82.0, 1.4, 11.0), body, Basis(Vector3.FORWARD, 0.0))     # wings
	block(Vector3(0, -0.4, -4.0), Vector3(80.0, 0.3, 10.4), under)
	for x: float in [-15.0, 15.0]:                                          # engines
		block(Vector3(x, 0.2, -9.5), Vector3(5.0, 5.0, 12.0), body.darkened(0.15))
		block(Vector3(x, 0.2, -15.8), Vector3(7.5, 7.5, 0.6), Color(0.15, 0.15, 0.15, 1.0))     # the propeller's blur
	block(Vector3(0, 1.0, 21.0), Vector3(26.0, 1.0, 6.0), body)             # tail plane
	block(Vector3(0, 5.0, 21.0), Vector3(1.0, 9.0, 6.0), body)              # fin
	for x: float in [-30.0, 30.0]:                                          # red discs on the wings
		cylinder(Vector3(x, 1.15, -4.0), 3.6, 3.6, 0.15, 10, Color(0.62, 0.12, 0.1))
		cylinder(Vector3(x, -0.62, -4.0), 3.6, 3.6, 0.15, 10, Color(0.62, 0.12, 0.1))


## A broadleaf tree, 1 high; trunk and two clumps of leaves.
func _tree() -> void:
	cylinder(Vector3.ZERO, 0.06, 0.04, 0.45, 5, Color("5a4632"))
	blob(Vector3(0, 0.62, 0), Vector3(0.42, 0.32, 0.42), Color("4f6b34"), 0.18, 1)
	blob(Vector3(0.14, 0.82, 0.08), Vector3(0.28, 0.22, 0.28), Color("5c7a3c"), 0.2, 2)


func _willow() -> void:
	cylinder(Vector3.ZERO, 0.07, 0.05, 0.55, 5, Color("5c4a36"))
	cylinder(Vector3(0, 0.12, 0), 0.5, 0.18, 0.62, 9, Color("7e9a4e"))              # the hanging branches
	blob(Vector3(0, 0.78, 0), Vector3(0.28, 0.14, 0.28), Color("86a253"), 0.15, 3)


func _cypress() -> void:
	cylinder(Vector3.ZERO, 0.05, 0.04, 0.12, 5, Color("4e3e2c"))
	cylinder(Vector3(0, 0.08, 0), 0.24, 0.0, 1.0, 7, Color("2f4a2a"))


func _bamboo() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 11
	for i in 9:
		var a := r.randf() * TAU
		var d := r.randf_range(0.0, 0.32)
		var at := Vector3(cos(a) * d, 0, sin(a) * d)
		var h := r.randf_range(0.7, 1.0)
		cylinder(at, 0.025, 0.015, h, 4, Color("6f8a3e"), false)
		blob(at + Vector3(0, h * 0.85, 0), Vector3(0.18, 0.22, 0.18), Color("6e9440").lerp(Color("4f7432"), r.randf()), 0.3, i)


func _mulberry() -> void:
	cylinder(Vector3.ZERO, 0.08, 0.06, 0.3, 4, Color("5e4a36"))
	blob(Vector3(0, 0.5, 0), Vector3(0.5, 0.36, 0.5), Color("5d7a36"), 0.25, 9)


func _grave() -> void:
	blob(Vector3(0, -0.1, 0), Vector3(0.5, 0.42, 0.5), Color("8a7a5a"), 0.1, 4)
	block(Vector3(0, 0.2, -0.5), Vector3(0.24, 0.4, 0.06), Color("a8a49a"))


func _hay() -> void:
	cylinder(Vector3.ZERO, 0.45, 0.42, 0.45, 8, Color("bfa262"), false)
	cylinder(Vector3(0, 0.45, 0), 0.47, 0.0, 0.5, 8, Color("c8ab6a"))


func _boat() -> void:
	var hull := Color("5a4632")
	quad(Vector3(-0.5, 0.15, -0.18), Vector3(0.5, 0.15, -0.12), Vector3(0.45, 0.0, 0.0), Vector3(-0.42, 0.0, 0.0), hull)
	quad(Vector3(-0.42, 0.0, 0.0), Vector3(0.45, 0.0, 0.0), Vector3(0.5, 0.15, 0.12), Vector3(-0.5, 0.15, 0.18), hull.darkened(0.2))
	block(Vector3(0, 0.12, 0), Vector3(0.9, 0.04, 0.28), Color("6a5640"))
	block(Vector3(0.05, 0.22, 0), Vector3(0.3, 0.16, 0.26), Color("8a7652"))       # a mat awning


## The low wall round a yard, 1 by 1.
func _yard() -> void:
	var w := Color("d9d3c4")
	block(Vector3(0, 0.15, -0.5), Vector3(1.0, 0.3, 0.05), w)
	block(Vector3(0, 0.15, 0.5), Vector3(1.0, 0.3, 0.05), w)
	block(Vector3(-0.5, 0.15, 0), Vector3(0.05, 0.3, 1.0), w)
	block(Vector3(0.5, 0.15, 0.15), Vector3(0.05, 0.3, 0.7), w)


## A stone arch bridge of length 1 along x and width 1.
func _bridge() -> void:
	var s := Color("a39d90")
	var n := 6
	for i in n:
		var x0 := -0.5 + float(i) / n
		var x1 := -0.5 + float(i + 1) / n
		var y0 := 0.35 + sin(PI * float(i) / n) * 0.35
		var y1 := 0.35 + sin(PI * float(i + 1) / n) * 0.35
		quad(Vector3(x0, y0, -0.5), Vector3(x0, y0, 0.5), Vector3(x1, y1, 0.5), Vector3(x1, y1, -0.5), s)     # deck
		quad(Vector3(x0, y0, -0.5), Vector3(x1, y1, -0.5), Vector3(x1, -0.4, -0.5), Vector3(x0, -0.4, -0.5), s.darkened(0.1))
		quad(Vector3(x1, y1, 0.5), Vector3(x0, y0, 0.5), Vector3(x0, -0.4, 0.5), Vector3(x1, -0.4, 0.5), s.darkened(0.2))
		for z in [-0.5, 0.5]:
			block(Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5 + 0.09, z), Vector3(1.0 / n + 0.01, 0.18, 0.08), s.lightened(0.1),
					Basis(Vector3.BACK, atan2(y1 - y0, x1 - x0)))


## Sandbags in a short wall, 1 long along x.
func _sandbags() -> void:
	var c := Color("9a8a62")
	for row in 2:
		for i in 5:
			var x := -0.42 + i * 0.21 + (0.1 if row == 1 else 0.0)
			if row == 1 and i == 4:
				continue
			blob(Vector3(x, 0.1 + row * 0.17, 0), Vector3(0.11, 0.09, 0.12), c.darkened(0.06 * ((i + row) % 3)), 0.15, i + row * 7)


## A tent: a ridge tent 1 long.
func _tent() -> void:
	var c := Color("7d7a5c")
	quad(Vector3(-0.5, 0, -0.4), Vector3(-0.5, 0.55, 0), Vector3(0.5, 0.55, 0), Vector3(0.5, 0, -0.4), c.darkened(0.15))
	quad(Vector3(0.5, 0, 0.4), Vector3(0.5, 0.55, 0), Vector3(-0.5, 0.55, 0), Vector3(-0.5, 0, 0.4), c)
	tri(Vector3(-0.5, 0, 0.4), Vector3(-0.5, 0.55, 0), Vector3(-0.5, 0, -0.4), c.darkened(0.25))
	tri(Vector3(0.5, 0, -0.4), Vector3(0.5, 0.55, 0), Vector3(0.5, 0, 0.4), c.darkened(0.05))


## A flag pole 1 high.
func _pole() -> void:
	cylinder(Vector3.ZERO, 0.012, 0.01, 1.0, 5, Color("4a3a2a"))
	blob(Vector3(0, 1.0, 0), Vector3(0.02, 0.02, 0.02), Color("c9a24a"), 0.0, 0)


# ---- the camps (scripts/ui/view3d/camps_3d.gd): each 1 across (the instance scales it), at the size of the men

## Japanese straw rice-bag sandbags: fatter, rounder, straw yellow, tied with rope, in a short wall 1 long.
func _ricebags() -> void:
	var c := Color("c2a866")
	for row in 2:
		for i in 4:
			var x := -0.38 + i * 0.25 + (0.12 if row == 1 else 0.0)
			if row == 1 and i == 3:
				continue
			blob(Vector3(x, 0.11 + row * 0.19, 0), Vector3(0.13, 0.1, 0.13), c.darkened(0.07 * ((i + row) % 3)), 0.12, 40 + i + row * 7)
			for e in [-0.07, 0.07]:
				block(Vector3(x + e, 0.11 + row * 0.19, 0), Vector3(0.018, 0.19, 0.25), Color("6e5a32"))


## One loose sandbag.
func _bag() -> void:
	blob(Vector3(0, 0.3, 0), Vector3(0.5, 0.3, 0.32), Color("9a8a62"), 0.15, 3)


## A ridge tent: two sloping sheets, closed ends with a dark door flap, the poles' tips, guy lines pegged out.
func _tent_of(c: Color) -> void:
	quad(Vector3(-0.5, 0, -0.42), Vector3(-0.52, 0.56, 0), Vector3(0.52, 0.56, 0), Vector3(0.5, 0, -0.42), c.darkened(0.18))
	quad(Vector3(0.5, 0, 0.42), Vector3(0.52, 0.56, 0), Vector3(-0.52, 0.56, 0), Vector3(-0.5, 0, 0.42), c)
	tri(Vector3(-0.5, 0, 0.42), Vector3(-0.5, 0.56, 0), Vector3(-0.5, 0, -0.42), c.darkened(0.28))
	tri(Vector3(0.5, 0, -0.42), Vector3(0.5, 0.56, 0), Vector3(0.5, 0, 0.42), c.darkened(0.06))
	tri(Vector3(0.505, 0, -0.16), Vector3(0.505, 0.4, 0), Vector3(0.505, 0, 0.16), Color("2a2418"))        # the door, open
	block(Vector3(0, 0.565, 0), Vector3(1.06, 0.03, 0.04), c.darkened(0.35))           # the ridge seam
	for x in [-0.53, 0.53]:
		cylinder(Vector3(x, 0.5, 0), 0.012, 0.006, 0.12, 4, Color("4a3a2a"))           # pole tips
		for z in [-1.0, 1.0]:
			var a := Vector3(x, 0.55, 0)
			var b := Vector3(x * 1.45, 0.0, z * 0.25)
			block((a + b) * 0.5, Vector3(0.006, 0.006, a.distance_to(b)), Color("cfc6a8"), Basis.looking_at(b - a))
			block(b, Vector3(0.02, 0.05, 0.02), Color("5a4630"))


func _tent_cn() -> void:
	_tent_of(Color("6f6e4e"))


func _tent_jp() -> void:
	_tent_of(Color("b49f6a"))


## A wooden ammunition box with rope handles and a stencilled band.
func _crate() -> void:
	box(Vector3(-0.5, 0, -0.32), Vector3(0.5, 0.42, 0.32), Color("6d5434"), Color("7d6440"))
	block(Vector3(0, 0.425, 0), Vector3(1.0, 0.012, 0.08), Color("4a3a24"))
	block(Vector3(-0.3, 0.2, 0), Vector3(0.05, 0.43, 0.66), Color("4a3a24"))
	block(Vector3(0.3, 0.2, 0), Vector3(0.05, 0.43, 0.66), Color("4a3a24"))
	block(Vector3(0, 0.22, -0.325), Vector3(0.32, 0.1, 0.01), Color("c8c0a0"))
	for x in [-0.52, 0.52]:
		block(Vector3(x, 0.28, 0), Vector3(0.02, 0.05, 0.22), Color("a8946a"))


## Rifles stacked in a tripod, muzzles together, 1 high.
func _rifles() -> void:
	for i in 3:
		var a := TAU * i / 3.0 + 0.3
		var foot := Vector3(cos(a) * 0.28, 0, sin(a) * 0.28)
		var top := Vector3(0, 0.95, 0)
		var d := top - foot
		var b := Basis.looking_at(d.normalized(), Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.BACK)
		block(foot + d * 0.18, Vector3(0.07, 0.11, 0.36), WOOD, b)          # the stock
		block(foot + d * 0.55, Vector3(0.04, 0.05, 0.5), WOOD.darkened(0.15), b)
		block(foot + d * 0.82, Vector3(0.025, 0.025, 0.32), STEEL, b)       # the barrel


const WOOD := Color("6e4a2a")
const STEEL := Color("33363a")


## A blackened pot hung from a tripod of sticks.
func _pot() -> void:
	for i in 3:
		var a := TAU * i / 3.0
		var foot := Vector3(cos(a) * 0.45, 0, sin(a) * 0.45)
		var top := Vector3(0, 1.0, 0)
		block((foot + top) * 0.5, Vector3(0.035, 0.035, foot.distance_to(top)), Color("4a3524"), Basis.looking_at(top - foot, Vector3.BACK))
	block(Vector3(0, 0.75, 0), Vector3(0.01, 0.5, 0.01), Color("222222"))
	cylinder(Vector3(0, 0.28, 0), 0.2, 0.26, 0.24, 8, Color("2a2826"), true, Color("4a4a44"))


## Logs pushed into the fire from three sides, their ends charred.
func _logs() -> void:
	for a in [0.3, 2.4, 4.3]:
		var e := Vector3(cos(a), 0, sin(a))
		block(e * 0.55 + Vector3(0, 0.08, 0), Vector3(0.6, 0.14, 0.14), Color("5a3c24"), Basis.looking_at(e, Vector3.UP).rotated(Vector3.UP, PI * 0.5))
		block(e * 0.22 + Vector3(0, 0.08, 0), Vector3(0.18, 0.15, 0.15), Color("1c1410"), Basis.looking_at(e, Vector3.UP).rotated(Vector3.UP, PI * 0.5))
	blob(Vector3(0, 0.04, 0), Vector3(0.32, 0.08, 0.32), Color("3a3430"), 0.2, 9)          # embers and ash


## A foxhole: a ring of thrown-up earth, lit on top, around a dark pit; 1 across the pit.
func _foxhole() -> void:
	var spoil := Color("94805c")
	for i in 9:
		var a := TAU * i / 9.0
		blob(Vector3(cos(a) * 0.62, 0.05, sin(a) * 0.62), Vector3(0.3, 0.2, 0.26), spoil.darkened(0.08 * (i % 3)), 0.25, 60 + i)
	cylinder(Vector3(0, -0.05, 0), 0.52, 0.5, 0.12, 12, Color("2a2117"), true, Color("1f1912"))
	cylinder(Vector3(0, 0.04, 0), 0.5, 0.36, 0.06, 12, Color("1a1510"), true, Color("120e0a"))


## The flames of a cooking fire: three thin cones, drawn bright (an unshaded material in Camps3D).
func _flame() -> void:
	cylinder(Vector3(-0.15, 0, 0.05), 0.2, 0.0, 0.8, 6, Color(1.0, 0.45, 0.1))
	cylinder(Vector3(0.12, 0, -0.06), 0.24, 0.0, 1.0, 6, Color(1.0, 0.62, 0.16))
	cylinder(Vector3(0.0, 0, 0.08), 0.13, 0.0, 0.6, 6, Color(1.0, 0.88, 0.45))
