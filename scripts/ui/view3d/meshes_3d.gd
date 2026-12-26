class_name Meshes3D
extends RefCounted
## The small models of the 3D sample (docs/改动记录.md, "罗店3D样板"), all made here from boxes, prisms and cones:
## soldiers of each army, houses with white walls and dark tiled roofs, trees, bamboo, willows, graves, haystacks,
## boats, a temple, a stone bridge. Flat faces and colours in the vertices, like a painted sandbox model.
## Units are map pixels; y is up; a model faces -z (the soldiers look and aim that way).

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
	_men.clear()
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


# ---- the soldiers

## army kit (as UnitLayer.KITS names them) -> the colours and gear of its men; the same as tools/make_units.py draws.
const KITS := {
	"de": {"uni": "7e8279", "uni2": "70705e", "helm": "4d554e", "wrap": "6c7064", "head": "m35", "vest": true},
	"cn": {"uni": "88854f", "uni2": "757046", "helm": "545b49", "wrap": "77745a", "head": "m35"},
	"cnc": {"uni": "88854f", "uni2": "757046", "helm": "807d4b", "wrap": "77745a", "head": "cap"},
	"db": {"uni": "6b6641", "uni2": "5f5a3d", "helm": "67623f", "wrap": "5e5a44", "head": "peaked"},
	"xiang": {"uni": "6c7482", "uni2": "626a72", "helm": "646c7a", "wrap": "727680", "head": "cap", "straw": true},
	"yue": {"uni": "958f62", "uni2": "857f58", "helm": "5c6047", "wrap": "8a8565", "head": "brodie"},
	"gx": {"uni": "9a8449", "uni2": "86744a", "helm": "8b7746", "wrap": "8a7b56", "head": "cap", "straw": true},
	"sc": {"uni": "55607a", "uni2": "545a66", "helm": "c8ad6a", "wrap": "666a72", "head": "douli", "sandals": true},
	"scd": {"uni": "55607a", "uni2": "545a66", "helm": "c8ad6a", "wrap": "666a72", "head": "douli", "sandals": true, "dadao": true},
	"bao": {"uni": "3f4552", "uni2": "3c404a", "helm": "3a3f4c", "wrap": "4a4e58", "head": "cap", "nopack": true},
	"jp": {"uni": "8b7f55", "uni2": "77704e", "helm": "605a3b", "wrap": "958b6e", "head": "jp"},
	"jpn": {"uni": "5d6a49", "uni2": "56603f", "helm": "525a3c", "wrap": "6b7458", "head": "jp", "collar": true},
}
const SKIN := Color("b08562")
const WOOD := Color("6b4a2c")
const STEEL := Color("3a3c3a")
const POSES := ["stand", "kneel", "prone", "mg", "hmg", "mortar", "walk", "dead"]
const HEIGHT := 14.0            ## a standing man, in map pixels: larger than life, like a sandbox figure

## Where the muzzle of each pose is, for the flash and the tracer (the man stands at the origin and looks along -z).
const MUZZLE := {"stand": Vector3(1.0, 9.6, -8.6), "walk": Vector3(1.0, 9.0, -7.0), "kneel": Vector3(1.0, 7.0, -8.4),
		"prone": Vector3(0.6, 1.7, -14.5), "mg": Vector3(0.0, 2.0, -16.5), "hmg": Vector3(0.0, 3.2, -16.0),
		"mortar": Vector3(0.0, 5.5, -3.5), "dead": Vector3(0, 1, 0)}
const CHEST := {"stand": 8.5, "walk": 8.5, "kneel": 6.0, "prone": 1.6, "mg": 1.6, "hmg": 1.8, "mortar": 5.0, "dead": 1.0}

static var _men: Dictionary = {}


## The model of one man of `kit` in `pose`, made once.
static func man(kit: String, pose: String) -> ArrayMesh:
	var key := kit + "/" + pose
	if not _men.has(key):
		var b := Meshes3D.new()
		b._soldier(KITS.get(kit, KITS["cn"]), pose)
		_men[key] = b.commit(key)
	return _men[key]


func _soldier(k: Dictionary, pose: String) -> void:
	var uni := Color(k["uni"])
	var uni2 := Color(k["uni2"])
	var helm := Color(k["helm"])
	var wrap := Color(k["wrap"])
	var shoe := Color("2a2521") if not k.get("sandals", false) else Color("a08a5a")
	match pose:
		"prone", "mg", "hmg", "dead":
			# lying on the belly, head forward (-z); the dead lie on the back, turned (the instance turns them)
			var keep := xf
			xf = xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 1.6, 2.0))
			_body(k, uni, uni2, helm, wrap, shoe, 0.0, false)
			xf = keep
			if pose == "mg":
				block(Vector3(0, 2.0, -12.0), Vector3(1.1, 1.1, 9.0), STEEL)       # light machine gun on its bipod
				block(Vector3(0, 3.0, -10.5), Vector3(0.9, 2.2, 1.2), STEEL)       # the magazine on top
				block(Vector3(0, 1.0, -15.0), Vector3(2.6, 1.6, 0.4), STEEL)
			elif pose == "hmg":
				cylinder(Vector3(0, 0, -11.0), 2.2, 0.3, 2.6, 3, STEEL, false)     # tripod
				var jacket := Basis(Vector3.RIGHT, -PI * 0.5)
				var keep2 := xf
				xf = xf * Transform3D(jacket, Vector3(0, 3.2, -10.0))
				cylinder(Vector3.ZERO, 1.2, 1.2, 7.0, 6, STEEL.lightened(0.15))   # water jacket
				xf = keep2
				block(Vector3(0, 3.2, -7.5), Vector3(2.2, 2.2, 3.0), STEEL)
				block(Vector3(1.8, 1.0, -6.0), Vector3(1.6, 1.4, 2.4), Color("4b4a3a"))   # ammunition box
			elif pose != "dead":
				_rifle(Vector3(0.6, 1.6, -4.0), Vector3(0, 0, -1), 10.5)
		"mortar":
			_body(k, uni, uni2, helm, wrap, shoe, 3.5, true)
			cylinder(Vector3(0.0, 0.0, -3.2), 0.7, 0.6, 6.0, 6, STEEL)                  # grenade discharger, upright
		_:
			var low := 3.5 if pose == "kneel" else 0.0
			_body(k, uni, uni2, helm, wrap, shoe, low, pose == "kneel", pose == "walk")
			if pose == "walk":       # rifle on the shoulder, slung
				_rifle(Vector3(1.6, 7.0, 1.2), Vector3(0, 1, 0.35).normalized(), 10.5)
			else:                    # rifle held forward at the ready
				_rifle(Vector3(1.0, 8.4 - low, -2.0), Vector3(0, 0.1, -1).normalized(), 10.5)


## A man standing (or kneeling, `low` lower) at the origin, looking along -z.
func _body(k: Dictionary, uni: Color, uni2: Color, helm: Color, wrap: Color, shoe: Color, low: float, kneel: bool, stride := false) -> void:
	if kneel:
		block(Vector3(-0.9, 0.6, 1.4), Vector3(1.5, 1.2, 4.2), wrap)          # left shin on the ground
		block(Vector3(-0.9, 1.9, -0.2), Vector3(1.6, 1.6, 2.6), uni2)
		block(Vector3(0.9, 1.4, -1.6), Vector3(1.5, 2.8, 1.5), wrap)          # right shin upright
		block(Vector3(0.9, 3.0, -0.6), Vector3(1.6, 1.4, 3.0), uni2)          # right thigh forward
		block(Vector3(0.9, 0.3, -2.0), Vector3(1.6, 0.6, 2.2), shoe)
	else:
		var s := 1.0 if stride else 0.0
		for side in [-1.0, 1.0]:
			var fw: float = side * s * 1.2
			block(Vector3(side * 0.9, 1.6, fw), Vector3(1.5, 3.2, 1.5), wrap)          # puttees
			block(Vector3(side * 0.9, 4.6, fw * 0.5), Vector3(1.6, 3.0, 1.7), uni2)
			block(Vector3(side * 0.9, 0.3, fw - 0.4), Vector3(1.6, 0.6, 2.3), shoe)
	var y0 := 6.0 - low
	block(Vector3(0, y0 + 2.3, 0), Vector3(4.0, 4.6, 2.4), uni)                        # coat
	block(Vector3(0, y0 + 0.5, 0), Vector3(4.2, 0.6, 2.6), Color("4a3a28"))           # belt
	if k.get("vest", false):          # German-armed divisions: pouches on the chest, stick grenades in the belt
		block(Vector3(0, y0 + 2.2, -1.35), Vector3(3.4, 1.6, 0.5), Color("8a8466"))
		block(Vector3(1.6, y0 + 0.6, -1.4), Vector3(0.5, 2.6, 0.5), WOOD)
		block(Vector3(-1.4, y0 + 0.6, -1.4), Vector3(0.5, 2.6, 0.5), WOOD)
	if k.get("collar", false):        # naval landing forces: the white collar of the sailor's shirt
		block(Vector3(0, y0 + 4.5, -0.6), Vector3(2.4, 0.6, 1.4), Color("e8e4d8"))
	if not k.get("nopack", false):
		block(Vector3(0, y0 + 2.6, 1.8), Vector3(3.0, 3.0, 1.4), uni2.darkened(0.1))      # pack
	if k.get("straw", false):         # a straw hat carried on the back
		cylinder(Vector3(0, y0 + 3.0, 2.7), 2.6, 2.4, 0.5, 8, Color("c2a466"))
	if k.get("dadao", false):         # broadsword across the back
		var keep := xf
		xf = xf * Transform3D(Basis(Vector3.FORWARD, 0.6), Vector3(0, y0 + 3.5, 2.7))
		block(Vector3(0, 0, 0), Vector3(0.5, 7.0, 0.4), Color("9aa0a4"))
		block(Vector3(0, -3.8, 0), Vector3(0.6, 1.6, 0.6), Color("7a2a20"))
		xf = keep
	# arms reaching forward to the rifle
	block(Vector3(1.9, y0 + 3.0, -1.0), Vector3(1.3, 1.3, 3.2), uni)
	block(Vector3(-1.9, y0 + 2.8, -1.6), Vector3(1.3, 1.3, 3.6), uni)
	block(Vector3(0.6, y0 + 2.4, -3.2), Vector3(1.0, 1.0, 1.0), SKIN)
	# head and headgear
	var hy := y0 + 4.6
	block(Vector3(0, hy + 0.5, 0), Vector3(0.9, 1.0, 0.9), SKIN)                      # neck
	block(Vector3(0, hy + 2.0, 0), Vector3(2.4, 2.4, 2.4), SKIN)
	_headgear(str(k["head"]), Color(k["helm"]), hy + 2.0)


func _headgear(kind: String, col: Color, hy: float) -> void:
	match kind:
		"m35":            # German helmet: a deep dome with a flared skirt
			cylinder(Vector3(0, hy + 0.1, 0), 2.1, 1.9, 0.9, 8, col.darkened(0.1), false)
			cylinder(Vector3(0, hy + 1.0, 0), 1.9, 1.2, 1.2, 8, col)
			cylinder(Vector3(0, hy + 0.2, 0), 2.0, 2.0, 0.25, 8, col.darkened(0.2))
		"jp":             # Japanese helmet: a rounder dome, a small star in front
			cylinder(Vector3(0, hy + 0.4, 0), 1.75, 1.7, 0.8, 8, col, false)
			cylinder(Vector3(0, hy + 1.2, 0), 1.7, 0.9, 1.0, 8, col)
			block(Vector3(0, hy + 0.9, -1.75), Vector3(0.5, 0.5, 0.2), Color("c9a54a"))
		"brodie":         # British "soup bowl" helmet: a wide flat brim and a shallow bowl
			cylinder(Vector3(0, hy + 0.9, 0), 2.7, 2.7, 0.25, 10, col.darkened(0.1))
			cylinder(Vector3(0, hy + 1.1, 0), 1.6, 1.0, 1.0, 8, col)
		"douli":          # Sichuan conical straw hat
			cylinder(Vector3(0, hy + 0.9, 0), 3.4, 0.0, 1.7, 10, col)
		"peaked":         # Northeastern Army: peaked cap with a black visor
			cylinder(Vector3(0, hy + 0.8, 0), 1.4, 1.8, 1.0, 8, col)
			block(Vector3(0, hy + 0.8, -1.6), Vector3(2.2, 0.25, 1.2), Color("1d1c1a"))
		_:                # soft field cap with a short visor
			cylinder(Vector3(0, hy + 0.9, 0), 1.35, 1.4, 0.9, 8, col)
			block(Vector3(0, hy + 0.9, -1.5), Vector3(1.8, 0.25, 0.9), col.darkened(0.25))


func _rifle(grip: Vector3, dir: Vector3, length: float) -> void:
	var basis := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.9 else Vector3.BACK)
	var keep := xf
	xf = xf * Transform3D(basis, grip)
	block(Vector3(0, 0, -length * 0.25), Vector3(0.55, 0.75, length * 0.7), WOOD)
	block(Vector3(0, 0.15, -length * 0.62), Vector3(0.35, 0.35, length * 0.4), STEEL)
	xf = keep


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


## The rubble of a wrecked house: broken wall stubs, a heap of tiles and bricks, a charred beam.
func _rubble() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	blob(Vector3(0, -0.05, 0), Vector3(0.55, 0.22, 0.5), Color("6e655a"), 0.35, 5)
	block(Vector3(-0.45, 0.18, 0.1), Vector3(0.08, 0.36, 0.8), Color("bdb6a8"))
	block(Vector3(0.2, 0.12, 0.47), Vector3(0.6, 0.24, 0.08), Color("b3ac9f"))
	block(Vector3(0.38, 0.32, -0.42), Vector3(0.08, 0.6, 0.22), Color("a9a296"))
	block(Vector3(0.0, 0.22, 0.0), Vector3(0.9, 0.06, 0.06), Color("2b2420"), Basis(Vector3.UP, 0.6) * Basis(Vector3.FORWARD, 0.3))
	for i in 6:
		block(Vector3(r.randf_range(-0.4, 0.4), 0.12, r.randf_range(-0.35, 0.35)), Vector3(0.14, 0.08, 0.1), Color("4a4644"), Basis(Vector3.UP, r.randf() * 3.0))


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
