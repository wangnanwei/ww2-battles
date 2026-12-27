class_name Men3D
extends RefCounted
## The soldiers of the 3D sample (docs/改动记录.md, "3D的兵重做"): men of about seven heads, with rounded bodies, a face
## (skin, brows, eyes, nose, mouth, ears), each army's headgear, uniform, puttees or straw sandals, belt, pouches, pack and
## weapon (rifles, some with bayonets; light and heavy machine guns; the Japanese grenade discharger; the broadsword on
## some Sichuan backs). All made here in code, nothing downloaded.
##
## Each man is 15 rigid parts on joints (pelvis, chest, head, upper and lower arms, thighs, shins, feet, the weapon and
## the gun's tripod). How every part is turned and placed in every frame of every move (standing at the ready, aiming,
## firing with recoil, kneeling, lying, walking, the machine guns, the discharger, falling two ways) is worked out here
## once, with the arms and legs reaching their targets (two-joint reach, like an elbow or a knee), and kept in a small
## picture of numbers, one row per frame. The shader men3d.gdshader moves the parts of every man by that picture. So a
## whole company is one batch (MultiMesh), every man with his own pose and moment, and the game only tells each man
## which row he is at (Troops3D).

const PELVIS := 0
const CHEST := 1
const HEAD := 2
const UARM_R := 3
const FARM_R := 4
const UARM_L := 5
const FARM_L := 6
const THIGH_R := 7
const SHIN_R := 8
const THIGH_L := 9
const SHIN_L := 10
const FOOT_R := 11
const FOOT_L := 12
const GUN := 13
const GUN2 := 14
const BONES := 15

## The joints as the man stands at rest at the origin, looking along -z (his right is +x); he is 14 high.
const P0 := Vector3(0, 7.4, 0)          ## pelvis
const C0 := Vector3(0, 8.7, 0)          ## waist: the chest turns about it
const N0 := Vector3(0, 11.95, 0)        ## neck
const SH := Vector3(1.58, 11.28, 0.05)  ## right shoulder (the left ones are the same with -x)
const EL := Vector3(1.76, 8.55, 0.12)   ## elbow
const FI := Vector3(1.84, 5.72, 0.0)    ## the middle of the fist
const HI := Vector3(0.8, 7.2, 0.0)      ## hip
const KN := Vector3(0.84, 3.95, -0.05)  ## knee
const AN := Vector3(0.86, 0.78, 0.18)   ## ankle
const HEIGHT := 14.0

## The rows of the picture: each pose has a block of LOOP frames (breathing, or the walk), FIRE frames (raise, the shot
## and its recoil, lower) and two falls of FALL frames.
const LOOP := 12
const FIRE := 16
const FALL := 16
const BLOCK := LOOP + FIRE + 2 * FALL
const AIMED := LOOP + 5          ## the fire clip: 12..17 raise, 17 aimed, 18 the kick, 21 aimed again, 21..27 lower
const KICK := LOOP + 9
const LOWERED := LOOP + 15
const FALL_A := LOOP + FIRE      ## falling backwards, arms flung out, knees giving way, on his back
const FALL_B := LOOP + FIRE + FALL       ## doubling up, to the knees, on his face
const BLOCKS := ["stand", "aim", "kneel", "crouch", "prone", "walk", "mg", "hmg", "mortar"]
## seconds of one loop: the walk is one double step
const PERIOD := {"stand": 3.4, "aim": 2.8, "kneel": 3.0, "crouch": 3.2, "prone": 3.6, "walk": 0.56, "mg": 3.0, "hmg": 3.0, "mortar": 3.4}
const GUN_OF := {"mg": "lmg", "hmg": "hmg", "mortar": "mortar"}       ## the weapon a pose is made for (the rest: rifles)

## army kit (as UnitLayer.KITS names them) -> the colours and gear of its men; the same as tools/make_units.py draws.
const KITS := {
	"de": {"uni": "7e8279", "uni2": "70705e", "helm": "4d554e", "wrap": "6c7064", "head": "m35", "vest": true},
	"cn": {"uni": "88854f", "uni2": "757046", "helm": "545b49", "wrap": "77745a", "head": "m35", "band": true},
	"cnc": {"uni": "88854f", "uni2": "757046", "helm": "807d4b", "wrap": "77745a", "head": "cap", "band": true},
	"db": {"uni": "6b6641", "uni2": "5f5a3d", "helm": "67623f", "wrap": "5e5a44", "head": "peaked", "band": true},
	"xiang": {"uni": "6c7482", "uni2": "626a72", "helm": "646c7a", "wrap": "727680", "head": "cap", "straw": true, "band": true},
	"yue": {"uni": "958f62", "uni2": "857f58", "helm": "5c6047", "wrap": "8a8565", "head": "brodie", "band": true},
	"gx": {"uni": "9a8449", "uni2": "86744a", "helm": "8b7746", "wrap": "8a7b56", "head": "cap", "straw": true, "band": true},
	"sc": {"uni": "55607a", "uni2": "545a66", "helm": "c8ad6a", "wrap": "666a72", "head": "douli", "sandals": true, "band": true},
	"scd": {"uni": "55607a", "uni2": "545a66", "helm": "c8ad6a", "wrap": "666a72", "head": "douli", "sandals": true, "band": true, "dadao": true},
	"bao": {"uni": "3f4552", "uni2": "3c404a", "helm": "3a3f4c", "wrap": "4a4e58", "head": "cap", "nopack": true, "band": true},
	"jp": {"uni": "8b7f55", "uni2": "77704e", "helm": "605a3b", "wrap": "958b6e", "head": "jp", "jp": true},
	"jpn": {"uni": "5d6a49", "uni2": "56603f", "helm": "525a3c", "wrap": "6b7458", "head": "jpn", "jp": true, "collar": true},
}
const SKIN := Color("c69a74")
const SKIN_JP := Color("c89c76")
const HAIR := Color("1e1916")
const WOOD := Color("6e4a2a")
const STEEL := Color("33363a")
const LEATHER := Color("4f3a26")
const CANVAS := Color("8a7f5c")

static var _meshes: Dictionary = {}
static var _material: ShaderMaterial
static var _muzzles: Dictionary = {}
static var _chests: Dictionary = {}


## The row where a pose's block begins.
static func base(pose: String) -> int:
	return maxi(0, BLOCKS.find(pose)) * BLOCK


## Where the muzzle of a man in this pose is when he fires (model space of the man; the discharger: its mouth).
static func muzzle(pose: String) -> Vector3:
	_bake_once()
	return _muzzles.get(pose, Vector3(0, 9, -8))


## How high his chest is in this pose, for shots to land on.
static func chest(pose: String) -> float:
	_bake_once()
	return _chests.get(pose, 8.0)


## Lets go of the models and the material (when the battle screen closes); they are made again when needed.
static func forget() -> void:
	_meshes.clear()
	_material = null


## The one material all men share: the shader and the picture of the moves. `now` is set every frame (Troops3D).
static func material() -> ShaderMaterial:
	_bake_once()
	return _material


## The model of one man of `kit` with `gun` ("rifle", "bayonet", "lmg", "hmg", "mortar"); `lod` 0 near, 1 far.
static func mesh(kit: String, gun: String, lod: int) -> ArrayMesh:
	var key := "%s/%s/%d" % [kit, gun, lod]
	if not _meshes.has(key):
		var b := Men3D.new()
		b.lod = lod
		b._man(KITS.get(kit, KITS["cn"]), gun)
		_meshes[key] = b._commit(key)
	return _meshes[key]


# ---- making the model: every part is tied to one of the bones (kept in UV2.x)

var lod := 0
var bone := 0
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _b := PackedVector2Array()
var _i := PackedInt32Array()       ## triangles as indices: a point shared by several triangles is moved only once


func _commit(name_: String) -> ArrayMesh:
	# a little light baked in: what faces down is darker (under the arms, the chin, the brim), as in a soft sky light
	for i in _c.size():
		var f := 0.84 + 0.16 * (_n[i].y * 0.5 + 0.5)
		_c[i] = Color(_c[i].r * f, _c[i].g * f, _c[i].b * f, _c[i].a)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV2] = _b
	a[Mesh.ARRAY_INDEX] = _i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.resource_name = name_
	m.custom_aabb = AABB(Vector3(-17, -3, -20), Vector3(34, 22, 40))      # the moves reach well outside the man at rest
	return m


func _tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var k := _point(a, na, ca)
	_point(b, nb, cb)
	_point(c, nc, cc)
	_face(k, k + 1, k + 2)


## Adds one point (with its normal and colour, on the current bone); returns its number.
func _point(p: Vector3, n: Vector3, c: Color) -> int:
	_v.append(p)
	_n.append(n)
	_c.append(c)
	_b.append(Vector2(bone, 0))
	return _v.size() - 1


## A triangle of three points already added, wound so that its front is the side their normals face.
func _face(ia: int, ib: int, ic: int) -> void:
	var a := _v[ia]
	var g := (_v[ic] - a).cross(_v[ib] - a)
	if g.length_squared() < 1e-12:
		return
	if g.dot(_n[ia] + _n[ib] + _n[ic]) < 0.0:
		_i.append_array([ia, ic, ib])
	else:
		_i.append_array([ia, ib, ic])


## A surface from rows of points (each row closed round if `ring`), smooth, its outside away from `inside`.
func _grid(rows: Array, cols: Array, ring: bool, inside: Vector3, flip := false) -> void:
	var nr := rows.size()
	var nc: int = (rows[0] as PackedVector3Array).size()
	# which way round the surface goes: decided once, from a point in the middle
	var mi := nr / 2
	var mrow: PackedVector3Array = rows[mi]
	var sgn := 1.0
	var mdu: Vector3 = mrow[1 % nc] - mrow[0]
	var mdv: Vector3 = (rows[mini(mi + 1, nr - 1)] as PackedVector3Array)[0] - (rows[maxi(mi - 1, 0)] as PackedVector3Array)[0]
	if mdu.cross(mdv).dot(mrow[0] - inside) < 0.0:
		sgn = -1.0
	if flip:
		sgn = -sgn
	var norms := []
	for i in nr:
		var row: PackedVector3Array = rows[i]
		var up_: PackedVector3Array = rows[mini(i + 1, nr - 1)]
		var dn: PackedVector3Array = rows[maxi(i - 1, 0)]
		var nrow := PackedVector3Array()
		nrow.resize(nc)
		for j in nc:
			var jp := (j + 1) % nc if ring else mini(j + 1, nc - 1)
			var jm := (j - 1 + nc) % nc if ring else maxi(j - 1, 0)
			var n := (row[jp] - row[jm]).cross(up_[j] - dn[j]) * sgn
			if n.length_squared() < 1e-12:
				# a pole: away from the middle of the next ring
				var other: PackedVector3Array = rows[1 if i == 0 else nr - 2]
				var mid := Vector3.ZERO
				for q in other:
					mid += q
				mid /= other.size()
				n = (row[j] - mid) * (-1.0 if flip else 1.0)
			nrow[j] = n.normalized()
		norms.append(nrow)
	var last := nc if ring else nc - 1
	var first := _v.size()
	for i in nr:
		var row: PackedVector3Array = rows[i]
		var nrow: PackedVector3Array = norms[i]
		var crow: PackedColorArray = cols[i]
		for j in nc:
			_point(row[j], nrow[j], crow[j])
	for i in nr - 1:
		for j in last:
			var k := (j + 1) % nc
			var p00 := first + i * nc + j
			var p01 := first + i * nc + k
			var p10 := first + (i + 1) * nc + j
			var p11 := first + (i + 1) * nc + k
			_face(p00, p01, p11)
			_face(p00, p11, p10)


## An ellipsoid; `shade` (optional) colours each point by its direction from the middle (unit, -z the front).
func ell(c: Vector3, r: Vector3, col: Color, seg := -1, rings := -1, basis := Basis(), shade := Callable()) -> void:
	if seg < 0:
		seg = 10 if lod == 0 else 6
	if rings < 0:
		rings = 7 if lod == 0 else 4
	if lod > 0:
		seg = mini(seg, 8)
		rings = mini(rings, 5)
	var rows := []
	var cols := []
	for i in rings + 1:
		var th := PI * i / rings
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		for j in seg:
			var ph := TAU * j / seg
			var u := Vector3(sin(th) * sin(ph), cos(th), -sin(th) * cos(ph))
			row.append(c + basis * (u * r))
			crow.append(shade.call(u) if shade.is_valid() else col)
		rows.append(row)
		cols.append(crow)
	_grid(rows, cols, true, c)


## A rounded box (a superellipsoid): `e` 1 is a ball, small is a box with rounded edges.
func sbox(c: Vector3, half: Vector3, col: Color, basis := Basis(), e := 0.35, seg := -1, rings := -1) -> void:
	if seg < 0:
		seg = 8 if lod == 0 else 4
	if rings < 0:
		rings = 6 if lod == 0 else 3
	var rows := []
	var cols := []
	for i in rings + 1:
		var th := PI * i / rings
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		for j in seg:
			var ph := TAU * (j + 0.5) / seg
			var u := Vector3(_pw(sin(th) * sin(ph), e), _pw(cos(th), e), _pw(-sin(th) * cos(ph), e))
			row.append(c + basis * (u * half))
			crow.append(col.darkened(0.08) if u.y < -0.5 else col)
		rows.append(row)
		cols.append(crow)
	_grid(rows, cols, true, c)


static func _pw(x: float, e: float) -> float:
	return signf(x) * pow(absf(x), e)


## A limb or a rod from `a` to `b`, `r0` thick at a and `r1` at b, rounded ends unless `ends` is false.
## `shade` (optional) colours each ring by where it is along the rod (0 at a, 1 at b).
func tube(a: Vector3, b: Vector3, r0: float, r1: float, col: Color, sides := 8, ends := true, shade := Callable(), squash := 1.0) -> void:
	var ax := b - a
	var L := ax.length()
	if L < 1e-5:
		return
	var y := ax / L
	var x := y.cross(Vector3.BACK) if absf(y.z) < 0.9 else y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y)
	var prof: Array = []           # [along, radius]
	if ends and lod > 0:
		prof.append([-r0 * 0.6, 0.0])
	elif ends:
		prof.append([-r0 * 0.75, 0.0])
		prof.append([-r0 * 0.5, r0 * 0.85])
	prof.append([0.0, r0])
	var mids := 2 if L > 2.0 * (r0 + r1) and lod == 0 else 1
	for i in range(1, mids):
		prof.append([L * i / mids, lerpf(r0, r1, float(i) / mids)])
	prof.append([L, r1])
	if ends and lod > 0:
		prof.append([L + r1 * 0.6, 0.0])
	elif ends:
		prof.append([L + r1 * 0.5, r1 * 0.85])
		prof.append([L + r1 * 0.75, 0.0])
	var rows := []
	var cols := []
	for p: Array in prof:
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var t: float = clampf(p[0] / L, 0.0, 1.0)
		var cc: Color = shade.call(t) if shade.is_valid() else col
		for j in sides:
			var ph := TAU * j / sides
			row.append(a + y * p[0] + (x * cos(ph) * squash + z * sin(ph)) * p[1])
			crow.append(cc)
		rows.append(row)
		cols.append(crow)
	_grid(rows, cols, true, a + ax * 0.5)


## Rings stacked along local y (each [y, half width, half depth, forward shift]) in the frame `xf`, closed at both ends.
func loft(rings: Array, cols: Array, sides: int, xf := Transform3D(), caps := true) -> void:
	var rows := []
	var crows := []
	var mid := Vector3.ZERO
	for r: Array in rings:
		mid += Vector3(0, r[0], r[3])
	mid /= rings.size()
	if caps:
		var r: Array = rings[0]
		rows.append(_ring(xf, r[0], 0.0, 0.0, r[3], sides))
		crows.append(_cols(cols[0], sides))
	for i in rings.size():
		var r: Array = rings[i]
		rows.append(_ring(xf, r[0], r[1], r[2], r[3], sides))
		crows.append(_cols(cols[i], sides))
	if caps:
		var r: Array = rings[-1]
		rows.append(_ring(xf, r[0], 0.0, 0.0, r[3], sides))
		crows.append(_cols(cols[-1], sides))
	_grid(rows, crows, true, xf * mid)


static func _ring(xf: Transform3D, y: float, hx: float, hz: float, dz: float, sides: int) -> PackedVector3Array:
	var row := PackedVector3Array()
	for j in sides:
		var ph := TAU * (j + 0.5) / sides
		row.append(xf * Vector3(sin(ph) * hx, y, -cos(ph) * hz + dz))
	return row


static func _cols(c: Color, n: int) -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(n)
	out.fill(c)
	return out


static func _m(v: Vector3, s: float) -> Vector3:
	return Vector3(v.x * s, v.y, v.z)


# ---- the man

func _man(k: Dictionary, gun: String) -> void:
	var near := lod == 0
	var uni := Color(k["uni"])
	var uni2 := Color(k["uni2"])
	var wrap := Color(k["wrap"])
	var jp: bool = k.get("jp", false)
	var skin := SKIN_JP if jp else SKIN
	var shoe := Color("2f2720") if jp else Color("2a2521")
	var S := 12 if near else 6
	var L := 7 if near else 4
	# ---- pelvis: trousers and the skirt of the tunic, the belt and what hangs on it
	bone = PELVIS
	loft([[6.7, 0.92, 0.64, 0.05], [7.15, 1.26, 0.8, 0.0], [7.85, 1.3, 0.8, 0.0], [8.6, 1.22, 0.78, 0.0]],
			[uni2, uni.darkened(0.04), uni, uni], S)
	var belt := Color("5a4128") if jp else LEATHER
	loft([[8.22, 1.3, 0.86, 0.0], [8.72, 1.28, 0.85, 0.0]], [belt, belt], S, Transform3D(), false)
	if near:
		sbox(Vector3(0, 8.47, -0.87), Vector3(0.2, 0.17, 0.05), Color("6a6248"))       # buckle
	if jp:          # two big cartridge boxes in front, one behind
		for s: float in [-1.0, 1.0]:
			sbox(Vector3(0.62 * s, 8.42, -0.86), Vector3(0.32, 0.27, 0.17), Color("6a4c2c"), Basis(Vector3.UP, -0.35 * s))
		sbox(Vector3(0, 8.42, 0.9), Vector3(0.38, 0.27, 0.16), Color("6a4c2c"))
	elif not k.get("vest", false) and near:
		for s: float in [-1.0, 1.0]:
			sbox(Vector3(0.68 * s, 8.4, -0.84), Vector3(0.24, 0.2, 0.13), Color("6b6650"), Basis(Vector3.UP, -0.4 * s))
	if k.get("vest", false):         # stick grenades pushed into the belt
		for s: float in [-1.0, 1.0]:
			tube(Vector3(-0.35 + 0.22 * s, 7.85, -0.95), Vector3(-0.4 + 0.25 * s, 8.95, -0.97), 0.08, 0.08, WOOD, 5)
			ell(Vector3(-0.4 + 0.25 * s, 9.15, -0.97), Vector3(0.15, 0.22, 0.15), Color("50544e"), 6, 4)
	# haversack on the left hip, canteen on the right
	if near:
		sbox(Vector3(-1.12, 7.55, 0.45), Vector3(0.3, 0.42, 0.24), CANVAS.darkened(0.1) if not jp else Color("7c6c4a"), Basis(Vector3.UP, 0.25))
		ell(Vector3(1.15, 7.7, 0.4), Vector3(0.24, 0.34, 0.2), Color("4a4b3c") if not jp else Color("5e4d34"), 7 if near else 5, 5 if near else 3)
	# ---- chest: the tunic, collar, pockets; the pack; what each army carries
	bone = CHEST
	loft([[8.35, 1.2, 0.78, 0.0], [9.2, 1.32, 0.84, -0.04], [10.1, 1.48, 0.9, -0.08], [10.85, 1.58, 0.86, -0.04],
			[11.4, 1.44, 0.74, 0.02], [11.8, 0.9, 0.55, 0.05], [12.0, 0.42, 0.4, 0.05]],
			[uni, uni, uni, uni, uni, uni, uni], S)
	var collar := Color("dcd8c8") if k.get("collar", false) else uni.darkened(0.06)
	loft([[11.75, 0.6, 0.52, 0.02], [12.12, 0.54, 0.47, 0.0]], [collar, collar], S, Transform3D(), false)
	if near:
		sbox(Vector3(0, 10.0, -0.93), Vector3(0.05, 1.3, 0.04), uni.darkened(0.2))      # the buttoned front
		for s: float in [-1.0, 1.0]:
			sbox(Vector3(0.66 * s, 10.55, -0.93), Vector3(0.33, 0.3, 0.06), uni.darkened(0.07))     # breast pockets
		if jp and not k.get("collar", false):
			for s: float in [-1.0, 1.0]:
				sbox(Vector3(0.36 * s, 11.92, -0.47), Vector3(0.12, 0.1, 0.04), Color("a8302a"))     # red collar patches
	if k.get("vest", false):         # German-armed divisions: rows of ammunition pouches on the chest, straps over the shoulders
		for s: float in [-1.0, 1.0]:
			for i in 3:
				sbox(Vector3((0.32 + 0.4 * i) * s, 9.75, -0.95 + 0.1 * i), Vector3(0.19, 0.3, 0.13), Color("8a8466"), Basis(Vector3.UP, -0.25 * i * s))
			tube(Vector3(0.62 * s, 10.05, -0.98), Vector3(0.75 * s, 11.6, -0.4), 0.09, 0.09, Color("7a7458"), 4, false)
	elif k.get("band", false):       # the cloth bandolier across the chest, from the left shoulder to the right hip
		var path := [Vector3(-1.05, 11.55, -0.45), Vector3(-0.5, 10.95, -0.96), Vector3(0.2, 10.05, -1.02),
				Vector3(0.85, 9.15, -0.93), Vector3(1.28, 8.7, -0.55), Vector3(1.35, 8.7, 0.4), Vector3(0.6, 9.7, 0.98),
				Vector3(-0.35, 10.8, 0.92), Vector3(-1.0, 11.6, 0.45), Vector3(-1.05, 11.55, -0.45)]
		var bc := Color("9c9270")
		for i in path.size() - 1:
			tube(path[i], path[i + 1], 0.16, 0.16, bc if i % 2 == 0 else bc.darkened(0.1), 5 if near else 3, near)
	if not k.get("nopack", false):
		var pc := Color("6f6448") if jp else uni2.darkened(0.12)
		sbox(Vector3(0, 10.0, 1.12), Vector3(1.0, 1.0, 0.42), pc, Basis(), 0.3)
		if jp:       # the blanket rolled round the pack
			var roll := Color("6a5236")
			var pts := [Vector3(-1.08, 9.2, 1.18), Vector3(-1.05, 11.0, 1.18), Vector3(1.05, 11.0, 1.18), Vector3(1.08, 9.2, 1.18)]
			for i in 3:
				tube(pts[i], pts[i + 1], 0.27, 0.27, roll, L)
		else:        # the blanket roll on top
			tube(Vector3(-1.1, 11.2, 1.1), Vector3(1.1, 11.2, 1.1), 0.3, 0.3, Color("6c6852"), L)
	if k.get("straw", false):        # a straw hat carried on the back
		var hb := Basis(Vector3.RIGHT, PI * 0.5)
		loft([[0.0, 1.45, 1.45, 0.0], [0.12, 1.5, 1.5, 0.0], [0.2, 0.75, 0.75, 0.0], [0.55, 0.65, 0.65, 0.0]],
				[Color("b89a5c"), Color("c8aa6a"), Color("c8aa6a"), Color("bea060")], S, Transform3D(hb, Vector3(0, 10.0, 1.58)))
	if k.get("dadao", false):        # the broadsword across the back, handle over the right shoulder
		var a := Vector3(-0.95, 8.4, 1.62)
		var b := Vector3(1.2, 12.2, 1.62)
		var d := (b - a).normalized()
		var sb := Basis(d.cross(Vector3.BACK).normalized(), d, Vector3.BACK)
		sbox(a.lerp(b, 0.4), Vector3(0.32, 1.8, 0.04), Color("a9afb2"), sb, 0.25)
		tube(b - d * 0.4, b + d * 0.75, 0.09, 0.09, Color("3a2a20"), 5)
		ell(b + d * 0.9, Vector3(0.18, 0.28, 0.12), Color("b02a22"), 6, 4, sb)       # the red cloth on the handle
	# ---- head and neck
	bone = HEAD
	tube(Vector3(0, 11.7, 0.08), Vector3(0, 12.55, 0.0), 0.37, 0.35, skin, L, false)
	var face := func(u: Vector3) -> Color:
		if u.y > 0.42 or (u.z > 0.2 and u.y > -0.2):
			return HAIR
		var c := skin
		if u.z < -0.5 and u.y > -0.05 and u.y < 0.3:
			c = c.darkened(0.16)           # under the brows
		elif u.z < -0.3 and u.y < -0.05 and absf(u.x) > 0.35:
			c = c.lerp(Color("c47c62"), 0.22)       # cheeks
		if u.y < -0.55:
			c = c.darkened(0.15)
		return c
	ell(Vector3(0, 13.15, -0.02), Vector3(0.74, 0.98, 0.86), skin, 12 if near else 7, 9 if near else 5, Basis(), face)
	ell(Vector3(0, 12.62, -0.2), Vector3(0.6, 0.46, 0.6), skin, 10 if near else 6, 5 if near else 3)       # jaw and chin
	if near:
		ell(Vector3(0, 12.98, -0.82), Vector3(0.1, 0.22, 0.14), skin, 6, 4)                 # nose
		ell(Vector3(0, 12.66, -0.76), Vector3(0.19, 0.04, 0.06), Color("6b3a30"), 6, 3)                     # mouth
		for s: float in [-1.0, 1.0]:
			ell(Vector3(0.29 * s, 13.18, -0.76), Vector3(0.13, 0.075, 0.06), Color("1a1512"), 6, 3)       # eyes
			ell(Vector3(0.3 * s, 13.38, -0.75), Vector3(0.21, 0.055, 0.08), HAIR, 6, 3, Basis(Vector3.FORWARD, 0.12 * s))   # brows
			ell(Vector3(0.74 * s, 13.08, 0.06), Vector3(0.09, 0.23, 0.15), skin.darkened(0.08), 6, 4)        # ears
	else:
		for s: float in [-1.0, 1.0]:
			ell(Vector3(0.29 * s, 13.2, -0.76), Vector3(0.14, 0.09, 0.07), Color("1a1512"), 4, 2)
	_headgear(str(k["head"]), Color(k["helm"]))
	# ---- arms
	for s: float in [1.0, -1.0]:
		bone = UARM_R if s > 0 else UARM_L
		ell(_m(SH, s) + Vector3(-0.08 * s, -0.08, 0), Vector3(0.5, 0.52, 0.5), uni, L, 5 if near else 3)
		tube(_m(SH, s) + Vector3(0, -0.2, 0), _m(EL, s), 0.46, 0.37, uni, L)
		bone = FARM_R if s > 0 else FARM_L
		var wrist := _m(EL, s).lerp(_m(FI, s), 0.75)
		tube(_m(EL, s), wrist, 0.37, 0.29, uni, L)
		if near:
			tube(wrist + (wrist - _m(EL, s)).normalized() * -0.25, wrist + (wrist - _m(EL, s)).normalized() * 0.05, 0.33, 0.33, uni.darkened(0.12), L, false)
		ell(_m(FI, s), Vector3(0.29, 0.36, 0.32), skin, 7 if near else 5, 5 if near else 3)
	# ---- legs
	for s: float in [1.0, -1.0]:
		bone = THIGH_R if s > 0 else THIGH_L
		tube(_m(HI, s), _m(KN, s), 0.68, 0.48, uni2, L)
		if near:
			ell(_m(HI, s) + Vector3(0.18 * s, -1.25, 0.02), Vector3(0.5, 1.25, 0.56), uni2, 8, 5)      # the cut of the breeches
		bone = SHIN_R if s > 0 else SHIN_L
		ell(_m(KN, s), Vector3(0.47, 0.5, 0.5), uni2, L, 4 if near else 3)
		var mid := _m(KN, s).lerp(_m(AN, s), 0.3)
		tube(_m(KN, s), mid, 0.47, 0.43, uni2, L, false)
		var stripes := func(t: float) -> Color:
			return wrap.darkened(0.12) if near and int(t * 7.0) % 2 == 1 else wrap
		var put := func(t: float) -> Color: return wrap
		tube(mid, _m(AN, s) + Vector3(0, 0.12, 0), 0.43, 0.31, wrap, L, true, stripes if near else put)
		bone = FOOT_R if s > 0 else FOOT_L
		var an := _m(AN, s)
		if k.get("sandals", false):        # straw sandals: bare feet on a straw sole, cords over the instep
			sbox(an + Vector3(0, -0.45, -0.38), Vector3(0.27, 0.27, 0.68), skin.darkened(0.06), Basis(), 0.45, 7 if near else 5, 4)
			sbox(an + Vector3(0, -0.72, -0.4), Vector3(0.32, 0.06, 0.8), Color("c2a462"), Basis(), 0.3, 6, 3)
			if near:
				tube(an + Vector3(-0.3, -0.6, -0.55), an + Vector3(0.3, -0.6, -0.55), 0.06, 0.06, Color("8a6a3a"), 4)
				tube(an + Vector3(-0.28, -0.55, -0.05), an + Vector3(0.28, -0.55, -0.05), 0.06, 0.06, Color("8a6a3a"), 4)
		else:
			sbox(an + Vector3(0, -0.42, -0.36), Vector3(0.31, 0.36, 0.74), shoe, Basis(), 0.4, 7 if near else 5, 4)
	# ---- the weapon
	bone = GUN
	match gun:
		"lmg":
			_lmg(jp)
		"hmg":
			_hmg(jp)
		"mortar":
			_mortar()
		_:
			_rifle(jp, gun == "bayonet")


## Headgear on the head bone; the head is centred at (0, 13.15, 0), its brow at about 13.45.
func _headgear(kind: String, col: Color) -> void:
	var near := lod == 0
	var seg := 14 if near else 7
	match kind:
		"m35", "jp", "jpn":
			# a shell: a dome down to the brow, then a skirt that flares out; the German one deep at the sides and
			# back with a short visor, the Japanese one rounder with an even, shorter flare
			var german := kind == "m35"
			var base_y := 13.64 if german else 13.6       # the rim of the dome: the brim sits above the brows
			var rows := []
			var cols := []
			var inner := []
			var steps := 8 if near else 4
			for i in steps + 1:
				var v := float(i) / steps
				var row := PackedVector3Array()
				var crow := PackedColorArray()
				var irow := PackedVector3Array()
				for j in seg:
					var ph := TAU * j / seg
					var fx := sin(ph)
					var fz := -cos(ph)               # -1 the front
					var back := maxf(0.0, fz) if german else 0.0
					var side := absf(fx)
					var y: float
					var r: float
					var dome := 0.72
					if v <= dome:
						var th := v / dome * PI * 0.5
						var top := 14.62 if german else 14.6
						y = base_y + (top - base_y) * cos(th)
						r = sin(th)
					else:
						var s := (v - dome) / (1.0 - dome)
						var drop: float
						var flare: float
						if german:
							drop = lerpf(0.1, 0.8, side) + 0.6 * back
							flare = lerpf(0.3, 0.22, side) + 0.1 * back
						else:
							drop = 0.14 + 0.3 * side + 0.2 * maxf(0.0, fz)
							flare = 0.18
						y = base_y - drop * s
						r = 1.0 + flare * s * s
					var rx := 0.94 if german else 0.9
					var rz := 1.06 if german else 1.0
					row.append(Vector3(fx * r * rx, y, fz * r * rz - 0.03))
					irow.append(Vector3(fx * (r * rx - 0.07), y + 0.04, fz * (r * rz - 0.07) - 0.03))
					var c := col
					if v > dome and v < dome + 0.08 and german:
						c = col.darkened(0.12)       # the step where the skirt begins
					crow.append(c.lightened(0.06) if v < 0.25 else c)
				rows.append(row)
				cols.append(crow)
				inner.append(irow)
			_grid(rows, cols, true, Vector3(0, 13.2, 0))
			if near:
				var icols := []
				for crow: PackedColorArray in cols:
					icols.append(_cols(col.darkened(0.45), seg))
				_grid(inner, icols, true, Vector3(0, 13.2, 0), true)
			if kind == "jp":          # the yellow star on the front
				_star(Vector3(0, 14.02, -0.965), 0.2, Color("d0a84a"))
			elif kind == "jpn":       # the anchor of the naval landing forces
				var g := Color("d0a84a")
				var ab := Basis(Vector3.RIGHT, -0.3)
				sbox(Vector3(0, 14.0, -0.97), Vector3(0.035, 0.2, 0.04), g, ab)                     # the shank
				sbox(Vector3(0, 14.15, -0.93), Vector3(0.1, 0.03, 0.04), g, ab)                     # the stock
				ell(Vector3(0, 14.26, -0.9), Vector3(0.06, 0.06, 0.03), g, 6, 3, ab)              # the ring
				for sd: float in [-1.0, 1.0]:                                                       # the two arms curving up
					sbox(Vector3(0.1 * sd, 13.84, -0.99), Vector3(0.12, 0.03, 0.04), g, ab * Basis(Vector3.BACK, 0.55 * sd))
		"brodie":
			# the British "soup bowl": a shallow bowl and a wide flat brim
			ell(Vector3(0, 13.72, 0), Vector3(0.98, 0.84, 1.02), col, seg, 6 if near else 4)
			var brim := []
			var bcols := []
			for r: float in [0.92, 1.55, 1.72]:
				var row := PackedVector3Array()
				for j in seg:
					var ph := TAU * j / seg
					row.append(Vector3(sin(ph) * r * 0.97, 13.72 - (r - 0.92) * 0.18, -cos(ph) * r))
				brim.append(row)
				bcols.append(_cols(col.darkened(0.05), seg))
			_grid(brim, bcols, true, Vector3(0, 13.3, 0))
			var under := []
			for row: PackedVector3Array in brim:
				var r2 := PackedVector3Array()
				for p in row:
					r2.append(p - Vector3(0, 0.07, 0))
				under.append(r2)
			_grid(under, bcols, true, Vector3(0, 13.3, 0), true)
		"douli":
			# the Sichuan conical straw hat, wide and shallow, with a darker underside
			var rows := []
			var cols := []
			var steps := 5 if near else 3
			for i in steps + 1:
				var v := float(i) / steps
				var row := PackedVector3Array()
				var crow := PackedColorArray()
				for j in seg:
					var ph := TAU * j / seg
					var r := 2.1 * v
					row.append(Vector3(sin(ph) * r, 14.55 - 0.92 * pow(v, 0.85), -cos(ph) * r))
					crow.append(col.darkened(0.08 * float(j % 2)) if near else col)
				rows.append(row)
				cols.append(crow)
			_grid(rows, cols, true, Vector3(0, 13.0, 0))
			var under := []
			var ucols := []
			for row: PackedVector3Array in rows:
				var r2 := PackedVector3Array()
				for p in row:
					r2.append(p - Vector3(0, 0.08, 0))
				under.append(r2)
				ucols.append(_cols(col.darkened(0.35), seg))
			_grid(under, ucols, true, Vector3(0, 13.0, 0), true)
			ell(Vector3(0, 13.6, 0), Vector3(0.78, 0.3, 0.88), col.darkened(0.3), 8, 3)      # the inner band
		"peaked":
			# the Northeastern Army's peaked cap: band, a wide flat crown, a black visor
			loft([[13.52, 0.82, 0.92, -0.02], [13.86, 0.84, 0.94, -0.02]], [col.darkened(0.15), col.darkened(0.15)], seg, Transform3D(), false)
			loft([[13.84, 0.86, 0.96, -0.04], [14.09, 1.05, 1.16, -0.06], [14.19, 1.0, 1.1, -0.06]], [col, col, col.lightened(0.05)], seg)
			_visor(col.darkened(0.7), 13.56, 0.55)
			if near:
				ell(Vector3(0, 13.86, -0.96), Vector3(0.11, 0.11, 0.04), Color("d9d6cc"), 6, 3)
		_:
			# the soft field cap with a short visor and the round badge
			loft([[13.5, 0.82, 0.92, -0.02], [13.9, 0.85, 0.95, -0.02], [14.27, 0.84, 0.94, -0.03], [14.35, 0.7, 0.8, -0.03]],
					[col.darkened(0.08), col, col, col.lightened(0.04)], seg)
			_visor(col.darkened(0.2), 13.55, 0.45)
			if near:
				ell(Vector3(0, 13.87, -0.95), Vector3(0.13, 0.13, 0.04), Color("2c3e78"), 6, 3)
				ell(Vector3(0, 13.87, -0.975), Vector3(0.06, 0.06, 0.03), Color("e6e2d6"), 5, 3)


## A curved visor at the front of a cap, from height `y`, sticking out `out`.
func _visor(col: Color, y: float, out: float) -> void:
	var rows := []
	var cols := []
	var n := 7 if lod == 0 else 4
	for r: float in [0.0, 1.0]:
		var row := PackedVector3Array()
		for j in n:
			var ph := lerpf(-1.0, 1.0, float(j) / (n - 1))
			var rr := 0.9 + out * r * (1.0 - 0.35 * ph * ph)
			row.append(Vector3(sin(ph) * rr * 0.92, y - 0.12 * r, -cos(ph) * rr))
		rows.append(row)
		cols.append(_cols(col, n))
	_grid(rows, cols, false, Vector3(0, y + 1.0, 0))
	var under := []
	for row: PackedVector3Array in rows:
		var r2 := PackedVector3Array()
		for p in row:
			r2.append(p - Vector3(0, 0.05, 0))
		under.append(r2)
	_grid(under, cols, false, Vector3(0, y + 1.0, 0), true)


## A small five-pointed star facing forwards.
func _star(c: Vector3, r: float, col: Color) -> void:
	var pts: Array[Vector3] = []
	for i in 10:
		var a := TAU * i / 10.0
		var rr := r if i % 2 == 0 else r * 0.42
		pts.append(c + Vector3(sin(a) * rr, cos(a) * rr, -0.02))
	var mid := c + Vector3(0, 0, -0.06)
	var n := Vector3(0, 0.3, -1).normalized()
	for i in 10:
		_tri(mid, pts[i], pts[(i + 1) % 10], n, n, n, col, col, col)


# ---- the weapons, in their own frame: the grip of the right hand at the origin, the muzzle along -z

func _loftz(rings: Array, col: Color, sides: int) -> void:
	var xf := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)       # local y becomes -z
	var r2 := []
	var cols := []
	for r: Array in rings:
		r2.append([-float(r[0]), r[1], r[2], 0.0])
		cols.append(col)
	# y offsets: shift each ring by its own amount (r[3]) along y, after the turn
	var rows := []
	var crows := []
	var first: Array = rings[0]
	var last: Array = rings[-1]
	rows.append(_zring(first[0], 0.0, 0.0, first[3], sides))
	crows.append(_cols(col, sides))
	for r: Array in rings:
		rows.append(_zring(r[0], r[1], r[2], r[3], sides))
		crows.append(_cols(col, sides))
	rows.append(_zring(last[0], 0.0, 0.0, last[3], sides))
	crows.append(_cols(col, sides))
	var mid := Vector3(0, 0, (float(first[0]) + float(last[0])) * 0.5)
	_grid(rows, crows, true, mid)


static func _zring(z: float, hx: float, hy: float, dy: float, sides: int) -> PackedVector3Array:
	var row := PackedVector3Array()
	for j in sides:
		var ph := TAU * (j + 0.5) / sides
		row.append(Vector3(sin(ph) * hx, dy + cos(ph) * hy, z))
	return row


const RIFLE_MUZZLE := Vector3(0, 0.17, -7.0)
const RIFLE_MUZZLE_JP := Vector3(0, 0.17, -7.6)
const LMG_MUZZLE := Vector3(0, 0.15, -8.0)
const HMG_MUZZLE := Vector3(0, 0.08, -8.2)
const MORTAR_MUZZLE := Vector3(0, 4.4, 0)


func _rifle(jp: bool, bayonet: bool) -> void:
	var near := lod == 0
	var wood := Color("7a5432") if jp else WOOD
	var long := 0.6 if jp else 0.0
	var s := 6 if near else 4
	_loftz([[2.8, 0.15, 0.5, -0.33], [2.0, 0.14, 0.42, -0.26], [0.9, 0.12, 0.25, -0.1], [0.2, 0.11, 0.18, -0.02],
			[-0.6, 0.15, 0.24, 0.0], [-3.0, 0.14, 0.2, 0.02], [-5.3 - long, 0.12, 0.15, 0.05]], wood, s)
	tube(Vector3(0, 0.2, 0.3), Vector3(0, 0.2, -1.5), 0.13, 0.12, STEEL, s, true)
	tube(Vector3(0, 0.17, -1.5), Vector3(0, 0.17, -7.0 - long), 0.075, 0.065, STEEL, s, false)
	if near:
		tube(Vector3(0.12, 0.22, -0.05), Vector3(0.42, 0.06, 0.0), 0.04, 0.04, STEEL, 4)                 # bolt handle
		ell(Vector3(0.44, 0.05, 0.0), Vector3(0.07, 0.07, 0.07), STEEL, 5, 3)
		sbox(Vector3(0, -0.2, -0.45), Vector3(0.06, 0.13, 0.32), STEEL)                                   # trigger guard
		tube(Vector3(0, 0.14, -5.0 - long), Vector3(0, 0.14, -5.2 - long), 0.15, 0.15, STEEL, 5, false)  # band
	if bayonet:
		var o := -7.0 - long
		var steel := Color("b4b8ba")
		_loftz([[o + 0.25, 0.035, 0.1, 0.06], [o - 2.6, 0.03, 0.085, 0.06], [o - 3.3, 0.004, 0.012, 0.06]], steel, 4)
		if near:
			sbox(Vector3(0, 0.08, o + 0.3), Vector3(0.05, 0.18, 0.06), STEEL)


func _lmg(jp: bool) -> void:
	var near := lod == 0
	var s := 6 if near else 4
	var wood := Color("7a5432") if jp else WOOD
	_loftz([[3.0, 0.14, 0.42, -0.25], [1.8, 0.13, 0.32, -0.15], [0.6, 0.12, 0.2, 0.0]], wood, s)
	tube(Vector3(0, -0.05, 0.05), Vector3(0, -0.75, 0.3), 0.12, 0.11, wood, s)              # pistol grip
	sbox(Vector3(0, 0.15, -1.0), Vector3(0.2, 0.26, 1.05), STEEL)
	sbox(Vector3(0, 0.88, -0.85), Vector3(0.12, 0.5, 0.3), STEEL, Basis(Vector3.RIGHT, 0.25))      # magazine on top
	var fins := func(t: float) -> Color: return STEEL.lightened(0.12) if near and int(t * 12.0) % 2 == 0 else STEEL
	tube(Vector3(0, 0.15, -2.0), Vector3(0, 0.15, -6.3), 0.17, 0.16, STEEL, s, false, fins)
	tube(Vector3(0, 0.15, -6.3), Vector3(0, 0.15, -7.6), 0.08, 0.08, STEEL, s, false)
	tube(Vector3(0, 0.15, -7.55), Vector3(0, 0.15, -8.0), 0.13, 0.11, STEEL, s, false)      # flash hider
	for x: float in [-1.0, 1.0]:                                                                     # bipod
		tube(Vector3(0.05 * x, 0.0, -5.6), Vector3(0.62 * x, -1.85, -6.0), 0.055, 0.05, STEEL, 4)
	if near:
		tube(Vector3(0, 0.45, -2.6), Vector3(0, 0.75, -3.1), 0.05, 0.05, STEEL, 4)        # carrying handle


func _hmg(jp: bool) -> void:
	var near := lod == 0
	var s := 8 if near else 5
	sbox(Vector3(0, 0, -1.25), Vector3(0.36, 0.36, 1.25), STEEL)
	for x: float in [-1.0, 1.0]:
		tube(Vector3(0.3 * x, -0.05, 0.0), Vector3(0.3 * x, -0.05, 0.42), 0.1, 0.1, WOOD, 5)        # spade grips
	if jp:       # Type 92: a finned barrel
		var fins := func(t: float) -> Color: return STEEL.lightened(0.15) if near and int(t * 16.0) % 2 == 0 else STEEL
		tube(Vector3(0, 0.05, -2.5), Vector3(0, 0.05, -6.6), 0.28, 0.26, STEEL, s, false, fins)
		tube(Vector3(0, 0.05, -6.6), Vector3(0, 0.05, -8.2), 0.1, 0.1, STEEL, s, false)
	else:        # Type 24 (Maxim): the water jacket
		var ribs := func(t: float) -> Color: return Color("4a4e50") if near and int(t * 10.0) % 2 == 0 else Color("434749")
		tube(Vector3(0, 0.08, -2.5), Vector3(0, 0.08, -7.4), 0.42, 0.42, Color("434749"), s, false, ribs)
		tube(Vector3(0, 0.08, -7.4), Vector3(0, 0.08, -8.2), 0.2, 0.12, STEEL, s, false)
	sbox(Vector3(-0.5, -0.38, -1.0), Vector3(0.05, 0.42, 0.35), Color("8a7a3a"))       # the cartridge belt
	bone = GUN2       # the tripod and the ammunition box, standing on the ground
	for p in [Vector3(-1.4, 0, 1.6), Vector3(1.4, 0, 1.6), Vector3(0, 0, -2.0)]:
		tube(Vector3(0, 2.75, 0), p, 0.09, 0.08, Color("2c2f30"), 5)
	sbox(Vector3(0, 2.8, 0), Vector3(0.28, 0.2, 0.38), Color("2c2f30"))
	sbox(Vector3(1.7, 0.42, 1.2), Vector3(0.36, 0.42, 0.62), Color("4b4a3a"))
	bone = GUN


func _mortar() -> void:
	var s := 7 if lod == 0 else 5
	sbox(Vector3(0, 0.08, 0), Vector3(0.36, 0.08, 0.46), STEEL)
	tube(Vector3(0, 0.1, 0), Vector3(0, 2.2, 0), 0.12, 0.12, STEEL, s, false)
	tube(Vector3(0, 2.2, 0), Vector3(0, 4.4, 0), 0.21, 0.21, STEEL.lightened(0.05), s, false)
	if lod == 0:
		tube(Vector3(0, 1.6, 0), Vector3(0.35, 1.5, 0), 0.05, 0.05, STEEL, 4)


# ---- the poses and moves, worked out into rows of the picture

const ZERO_XF := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)


## A pose as numbers: pel (where the pelvis is), pr / cr / hr (how the pelvis, the chest on it, the head on that are
## turned), the weapon (ws: "chest" = w in the chest's frame, "model" = w in the man's frame, "aim" = shouldered and
## pointed along dir), rh / lh (where the hands go: ["w", point on the weapon] or ["c", point on the chest] or
## ["m", point]), rp / lp (which way the elbows point, chest frame), rf / lf (where the ankles go) with rfr / lfr (how
## the feet are turned), rk / lk (which way the knees point, pelvis frame).
static func _pose(over: Dictionary) -> Dictionary:
	var p := {"pel": P0, "pr": Vector3.ZERO, "cr": Vector3.ZERO, "hr": Vector3.ZERO, "ws": "chest", "w": Transform3D(),
		"dir": Vector3.FORWARD, "butt": 2.8, "kick": 0.0, "w2": ZERO_XF,
		"rh": ["w", Vector3.ZERO], "lh": ["w", Vector3(0, -0.12, -3.2)], "rp": Vector3(0.8, -0.6, 0.6), "lp": Vector3(-0.6, -0.8, 0.3),
		"rf": _m(AN, 1), "lf": _m(AN, -1), "rfr": Vector3.ZERO, "lfr": Vector3.ZERO, "rk": Vector3.FORWARD, "lk": Vector3.FORWARD}
	p.merge(over, true)
	return p


static func _resolve(p: Dictionary) -> Dictionary:
	var P := Transform3D(Basis.from_euler(p["pr"]), p["pel"]) * Transform3D(Basis(), -P0)
	var C := P * Transform3D(Basis.from_euler(p["cr"]), C0) * Transform3D(Basis(), -C0)
	var H := C * Transform3D(Basis.from_euler(p["hr"]), N0) * Transform3D(Basis(), -N0)
	var W: Transform3D
	match p["ws"]:
		"chest":
			W = C * (p["w"] as Transform3D)
		"model":
			W = p["w"]
		_:
			var kick: float = p["kick"]
			var dir: Vector3 = ((p["dir"] as Vector3).normalized() + Vector3(0, 0.12 * kick, 0)).normalized()
			var butt := C * (SH + Vector3(-0.5, 0.12, -0.62))
			W = Transform3D(Basis.looking_at(dir, Vector3.UP), butt + dir * (float(p["butt"]) - 0.4 * kick))
	var r := {"P": P, "C": C, "H": H, "W": W, "W2": p["w2"], "pel": p["pel"], "pb": Basis.from_euler(p["pr"]),
		"cb": Basis.from_euler(p["cr"]), "hb": Basis.from_euler(p["hr"])}
	for s in ["r", "l"]:
		var h: Array = p[s + "h"]
		var at: Vector3 = h[1]
		if h[0] == "w":
			at = W * at
		elif h[0] == "c":
			at = C * at
		r[s + "h"] = at
		r[s + "p"] = C.basis * (p[s + "p"] as Vector3)
		r[s + "f"] = p[s + "f"]
		r[s + "fr"] = p[s + "fr"]
		r[s + "k"] = P.basis * (p[s + "k"] as Vector3)
	return r


## Between two resolved poses: the pelvis, chest and head turn about their own joints (so that nothing comes apart
## on the way), the rest is blended directly.
static func _mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var o := {}
	for k in a:
		var x: Variant = a[k]
		var y: Variant = b[k]
		if k in ["P", "C", "H"]:
			continue
		if x is Basis:
			o[k] = (x as Basis).slerp(y, t)
		elif x is Transform3D:
			var xa := x as Transform3D
			var ya := y as Transform3D
			if xa.basis.determinant() == 0.0 or ya.basis.determinant() == 0.0:
				o[k] = ya if t > 0.5 else xa
			else:
				o[k] = xa.interpolate_with(ya, t)
		else:
			o[k] = (x as Vector3).lerp(y, t)
	var P := Transform3D(o["pb"], o["pel"]) * Transform3D(Basis(), -P0)
	var C := P * Transform3D(o["cb"], C0) * Transform3D(Basis(), -C0)
	o["P"] = P
	o["C"] = C
	o["H"] = C * Transform3D(o["hb"], N0) * Transform3D(Basis(), -N0)
	return o


## Two joints reaching from `s` to `t` (lengths l1, l2), the middle joint pointing towards `pole`.
## Returns [middle joint, first direction, second direction, hinge axis, end].
static func _ik(s: Vector3, t: Vector3, l1: float, l2: float, pole: Vector3) -> Array:
	var d := t - s
	var dl := clampf(d.length(), absf(l1 - l2) + 0.02, l1 + l2 - 0.002)
	var u := d.normalized() if d.length() > 0.001 else Vector3.DOWN
	var v := pole - u * pole.dot(u)
	if v.length() < 0.001:
		v = u.cross(Vector3.RIGHT if absf(u.x) < 0.9 else Vector3.BACK)
	v = v.normalized()
	var ca := clampf((l1 * l1 + dl * dl - l2 * l2) / (2.0 * l1 * dl), -1.0, 1.0)
	var sa := sqrt(maxf(0.0, 1.0 - ca * ca))
	var e := s + (u * ca + v * sa) * l1
	var end := s + u * dl
	return [e, (e - s).normalized(), (end - e).normalized(), v.cross(u).normalized(), end]


static func _frame(a: Vector3, h: Vector3) -> Basis:
	h = (h - a * a.dot(h)).normalized()
	return Basis(a, h, a.cross(h))


## A limb of two parts on a joint at `j0` (rest: `m0` middle joint, `e0` end), reaching for `t`: their two transforms.
static func _limb(j: Vector3, j0: Vector3, m0: Vector3, e0: Vector3, t: Vector3, pole: Vector3, h0: Vector3) -> Array:
	var l1 := (m0 - j0).length()
	var l2 := (e0 - m0).length()
	var k := _ik(j, t, l1, l2, pole)
	var b0u := _frame((m0 - j0).normalized(), h0)
	var b0f := _frame((e0 - m0).normalized(), h0)
	var b1u := Basis(k[1], k[3], (k[1] as Vector3).cross(k[3]))
	var b1f := Basis(k[2], k[3], (k[2] as Vector3).cross(k[3]))
	return [Transform3D(b1u * b0u.inverse(), j) * Transform3D(Basis(), -j0),
		Transform3D(b1f * b0f.inverse(), k[0]) * Transform3D(Basis(), -m0), k[4]]


static func _bones(r: Dictionary) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	out.resize(BONES)
	out[PELVIS] = r["P"]
	out[CHEST] = r["C"]
	out[HEAD] = r["H"]
	out[GUN] = r["W"]
	out[GUN2] = r["W2"]
	var C: Transform3D = r["C"]
	var P: Transform3D = r["P"]
	for s: float in [1.0, -1.0]:
		var side := "r" if s > 0 else "l"
		var arm := _limb(C * _m(SH, s), _m(SH, s), _m(EL, s), _m(FI, s), r[side + "h"], r[side + "p"], Vector3.RIGHT)
		out[UARM_R if s > 0 else UARM_L] = arm[0]
		out[FARM_R if s > 0 else FARM_L] = arm[1]
		var leg := _limb(P * _m(HI, s), _m(HI, s), _m(KN, s), _m(AN, s), r[side + "f"], r[side + "k"], Vector3.LEFT)
		out[THIGH_R if s > 0 else THIGH_L] = leg[0]
		out[SHIN_R if s > 0 else SHIN_L] = leg[1]
		out[FOOT_R if s > 0 else FOOT_L] = Transform3D(Basis.from_euler(r[side + "fr"]), leg[2]) * Transform3D(Basis(), -_m(AN, s))
	return out


# the stances

## Standing, feet apart, the left a little forward; `aim` 0 the rifle held ready at the hip, 1 at the shoulder.
static func _stand(aim: float, breath: float, kick := 0.0) -> Dictionary:
	var ready := Transform3D(Basis.looking_at(Vector3(-0.22, -0.1, -1).normalized(), Vector3.UP), Vector3(0.62, 8.5, -1.25))
	var legs := {"rf": Vector3(1.1, 0.78, 0.95), "rfr": Vector3(0, -0.6, 0), "lf": Vector3(-0.72, 0.78, -1.05), "lfr": Vector3(0, -0.25, 0)}
	var a := _pose(legs.merged({"pel": Vector3(0.05, 7.28 + 0.03 * breath, 0.05), "pr": Vector3(0, -0.3, 0),
		"cr": Vector3(-0.05 + 0.02 * breath, 0.25, 0), "hr": Vector3(0.03, 0.06 + 0.12 * breath, 0), "w": ready}))
	var b := _pose(legs.merged({"pel": Vector3(0.05, 7.25 + 0.02 * breath, 0.1), "pr": Vector3(0, -0.4, 0),
		"cr": Vector3(-0.1 + 0.01 * breath - 0.05 * kick, -0.32, 0), "hr": Vector3(-0.32, 0.7, -0.2), "ws": "aim",
		"kick": kick, "rp": Vector3(1.0, -0.45, 0.35), "lp": Vector3(-0.3, -1.0, 0.15)}))
	return _mix(_resolve(a), _resolve(b), aim)


## Kneeling on the right knee, the left foot forward.
static func _kneel(aim: float, breath: float, kick := 0.0) -> Dictionary:
	var ready := Transform3D(Basis.looking_at(Vector3(-0.2, 0.05, -1).normalized(), Vector3.UP), Vector3(0.55, 8.45, -1.4))
	var legs := {"pel": Vector3(0.05, 4.15 + 0.02 * breath, 0.55), "rf": Vector3(0.95, 1.3, 3.55), "rfr": Vector3(-1.3, 0, 0),
		"rk": Vector3(0, -1.0, -0.45), "lf": Vector3(-0.85, 0.78, -2.15), "lfr": Vector3(0, -0.15, 0), "lk": Vector3(0, 0.5, -1)}
	var a := _pose(legs.merged({"pr": Vector3(0, -0.25, 0), "cr": Vector3(-0.1 + 0.02 * breath, 0.2, 0), "hr": Vector3(0.05, 0.05 + 0.1 * breath, 0), "w": ready}))
	var b := _pose(legs.merged({"pr": Vector3(0, -0.4, 0), "cr": Vector3(-0.08 - 0.05 * kick, -0.3, 0), "hr": Vector3(-0.3, 0.7, -0.2),
		"ws": "aim", "kick": kick, "rp": Vector3(1.0, -0.5, 0.3), "lp": Vector3(-0.2, -1.0, 0.1)}))
	return _mix(_resolve(a), _resolve(b), aim)


## Lying on the belly, propped on the elbows, the rifle (or the light machine gun, `butt` 3.0) forward.
static func _prone(breath: float, kick := 0.0, butt := 2.8, lmg := false) -> Dictionary:
	var p := {"pel": Vector3(0.1, 1.12 + 0.02 * breath, 2.4), "pr": Vector3(-1.45, -0.06, 0.02), "cr": Vector3(0.3 + 0.015 * breath - 0.03 * kick, 0.06, 0),
		"hr": Vector3(0.95, -0.05, 0), "ws": "aim", "dir": Vector3(0, 0.03, -1), "butt": butt, "kick": kick,
		"rp": Vector3(0.75, -0.2, -1), "lp": Vector3(-0.75, -0.2, -1),
		"rf": Vector3(1.05, 0.45, 8.75), "rfr": Vector3(-2.7, 0.35, 0), "lf": Vector3(-1.2, 0.45, 8.6), "lfr": Vector3(-2.7, -0.35, 0)}
	if lmg:
		p["rh"] = ["w", Vector3(0, -0.6, 0.2)]
		p["lh"] = ["w", Vector3(0.05, 0.1, 1.5)]
	return _resolve(_pose(p))


## Walking with the rifle slung on the right shoulder, the left arm swinging; `ph` 0..1 one double step.
static func _walk(ph: float) -> Dictionary:
	var sl := Transform3D(Basis.looking_at(Vector3(0.08, 1.0, 0.28).normalized(), Vector3.BACK), Vector3(1.3, 9.0, 0.95))
	var p := {"pel": Vector3(0.06 * sin(TAU * ph), 7.26 - 0.13 * cos(2.0 * TAU * ph), 0), "pr": Vector3(0, 0.12 * sin(TAU * ph), -0.04 * sin(TAU * ph)),
		"cr": Vector3(-0.12, -0.17 * sin(TAU * ph), 0.03 * sin(TAU * ph)), "hr": Vector3(0.06, 0.05 * sin(TAU * ph), 0), "w": sl,
		"rh": ["c", Vector3(1.05, 10.55, -0.9)], "rp": Vector3(0.5, -1.0, 0.4),
		"lh": ["c", Vector3(-1.92, 6.4 + 0.35 * (0.5 - 0.5 * cos(2.0 * TAU * ph)), -1.3 * cos(TAU * ph))], "lp": Vector3(-0.2, -0.6, 1.0)}
	for s: float in [1.0, -1.0]:
		var q := fposmod(ph + (0.0 if s > 0 else 0.5), 1.0)
		var z: float
		var y := 0.78
		var pitch := 0.0
		if q < 0.5:                      # on the ground, from in front to behind
			z = lerpf(-1.3, 1.3, q / 0.5)
			pitch = -0.45 * smoothstep(0.35, 0.5, q)
		else:                            # lifted and brought forward
			var u := (q - 0.5) / 0.5
			z = lerpf(1.3, -1.3, smoothstep(0.0, 1.0, u))
			y = 0.78 + 1.05 * sin(PI * u)
			pitch = lerpf(-0.45, 0.25, u)
		var side := "r" if s > 0 else "l"
		p[side + "f"] = Vector3(0.82 * s, y, z)
		p[side + "fr"] = Vector3(pitch, 0, 0)
	return _resolve(_pose(p))


## The heavy machine gunner sitting on his heels behind the gun, hands on the grips.
static func _hmg_pose(breath: float, kick := 0.0) -> Dictionary:
	var gun := Transform3D(Basis(), Vector3(0, 3.45, -2.5) + Vector3(0, 0.02, 0.18) * kick)
	return _resolve(_pose({"pel": Vector3(0, 2.75 + 0.02 * breath, 1.7), "cr": Vector3(-0.38 - 0.04 * kick, 0, 0), "hr": Vector3(0.22, 0.0, 0),
		"ws": "model", "w": gun, "w2": Transform3D(Basis(), Vector3(0, 0.0, -4.85)),
		"rh": ["w", Vector3(0.3, -0.05, 0.3)], "lh": ["w", Vector3(-0.3, -0.05, 0.3)], "rp": Vector3(0.6, -1, 0.2), "lp": Vector3(-0.6, -1, 0.2),
		"rf": Vector3(0.9, 0.62, 2.45), "rfr": Vector3(-2.6, 0, 0), "rk": Vector3(0, -0.3, -1),
		"lf": Vector3(-0.9, 0.62, 2.45), "lfr": Vector3(-2.6, 0, 0), "lk": Vector3(0, -0.3, -1)}))


## The grenade discharger: kneeling, the tube at 45 degrees on the ground in front held by the left hand; `load` moves
## the right hand to the mouth of the tube to drop the round in.
static func _mortar_pose(breath: float, load := 0.0, kick := 0.0) -> Dictionary:
	var tube_ := Transform3D(Basis(Vector3.RIGHT, -0.72), Vector3(0.2, 0.05 - 0.08 * kick, -2.5))
	var rest := Vector3(0.95, 4.7, -1.4)
	var mouth := tube_ * Vector3(0.05, 4.7, 0.25)
	return _resolve(_pose({"pel": Vector3(0.05, 4.15 + 0.02 * breath, 0.55), "pr": Vector3(0, -0.1, 0), "cr": Vector3(-0.22 - 0.1 * load, 0, 0),
		"hr": Vector3(0.1, 0, 0), "ws": "model", "w": tube_,
		"rh": ["m", rest.lerp(mouth, load)], "rp": Vector3(0.9, -0.6, 0.3), "lh": ["w", Vector3(-0.2, 2.0, 0.0)], "lp": Vector3(-0.9, -0.6, 0.3),
		"rf": Vector3(0.95, 1.3, 3.55), "rfr": Vector3(-1.3, 0, 0), "rk": Vector3(0, -1.0, -0.45),
		"lf": Vector3(-0.85, 0.78, -2.15), "lfr": Vector3(0, -0.15, 0), "lk": Vector3(0, 0.5, -1)}))


## A pose of `block` in its loop at `ph` (0..1), or in its fire clip (`fire` 0..15).
static func _at(block: String, ph: float, fire := -1) -> Dictionary:
	var br := sin(TAU * ph)
	var aim := 1.0
	var kick := 0.0
	var load := 0.0
	if fire >= 0:
		br = 0.0
		if fire <= 5:
			aim = smoothstep(0.0, 1.0, fire / 5.0)
			load = aim
		elif fire <= 9:
			kick = [0.0, 1.0, 0.55, 0.2, 0.0][fire - 5]
			load = 1.0 if fire == 5 else 0.3
		else:
			aim = 1.0 - smoothstep(0.0, 1.0, (fire - 9) / 6.0)
			load = 0.0
	match block:
		"stand":
			return _stand(aim if fire >= 0 else 0.0, br, kick)
		"aim":
			return _stand(1.0, br * 0.4, kick)
		"kneel":
			return _kneel(1.0, br * 0.4, kick)
		"crouch":
			return _kneel(aim if fire >= 0 else 0.0, br, kick)
		"prone":
			return _prone(br * 0.5, kick)
		"mg":
			return _prone(br * 0.4, kick * 0.6, 3.0, true)
		"hmg":
			return _hmg_pose(br * 0.5, kick)
		"mortar":
			return _mortar_pose(br * 0.5, load if fire >= 0 else 0.0, kick)
		"walk":
			return _walk(ph if fire < 0 else 0.0)
	return _stand(0.0, br)


## How a man of `block` falls; `back` true: thrown backwards on his back, false: doubled up, forwards on his face.
## Keys at 0, 0.2, 0.5, 0.75, 1 of the fall, each a resolved pose.
static func _fall_keys(block: String, back: bool) -> Array:
	var s := _at(block, 0.0)
	var raw := _rest_raw(block)
	var W: Transform3D = s["W"]
	var low := block in ["kneel", "crouch", "mortar", "hmg"]
	var flat := block in ["prone", "mg"]
	var keep_gun := block in ["mg", "hmg", "mortar"]
	var pel: Vector3 = raw["pel"]
	var yaw: float = (raw["pr"] as Vector3).y
	var keys := [[0.0, s]]
	# where the rifle ends up: dropped beside him, lying flat
	var down := Transform3D(Basis(Vector3.UP, 0.9 if back else -0.6) * Basis(Vector3.FORWARD, PI * 0.5), Vector3(W.origin.x + (1.4 if back else -1.2), 0.22, W.origin.z + (-0.6 if back else 1.5)))
	var mid_gun := Transform3D(W.basis.rotated(Vector3.RIGHT, 0.9 if back else -0.9), W.origin.lerp(down.origin, 0.5) + Vector3(0, 0.8, 0))
	var gun1 := W if keep_gun else mid_gun
	var gun2 := W if keep_gun else down
	if flat:
		var a := raw.duplicate()
		a.merge({"cr": (raw["cr"] as Vector3) + Vector3(0.25, 0, 0), "hr": Vector3(1.3, 0.1, 0)}, true)
		var b := raw.duplicate()
		b.merge({"pel": pel + Vector3(0.2 if back else 0.0, -0.15, 0.2), "pr": Vector3(-1.52, yaw, 0.35 if back else -0.1), "cr": Vector3(-0.05, 0.1, 0.0),
			"hr": Vector3(0.55, 0.9 if back else -0.8, 0.2), "ws": "model", "w": gun2,
			"rh": ["c", Vector3(2.9, 10.4, -1.4)], "lh": ["c", Vector3(-2.6, 11.6, -1.8) if back else Vector3(-1.4, 8.2, -0.9)],
			"rp": Vector3(0.6, 1, 0.2), "lp": Vector3(-0.6, 1, 0.2)}, true)
		var a2 := a.duplicate()
		a2.merge({"ws": "model", "w": gun1 if keep_gun else W}, true)
		keys.append([0.2, _resolve(_pose(a2))])
		keys.append([0.55, _mix(_resolve(_pose(a2)), _resolve(_pose(b)), 0.6)])
		keys.append([1.0, _resolve(_pose(b))])
		return keys
	var feet_r: Vector3 = raw["rf"]
	var feet_l: Vector3 = raw["lf"]
	if back:
		var k1 := raw.duplicate()
		k1.merge({"pel": pel + Vector3(0, -0.2, 0.45), "pr": (raw["pr"] as Vector3) + Vector3(0.25, 0, 0), "cr": Vector3(0.35, 0.1, 0), "hr": Vector3(0.5, 0, 0),
			"ws": "model", "w": gun1, "rh": ["c", Vector3(3.5, 11.6, 0.7)], "lh": ["c", Vector3(-3.4, 11.9, 0.4)],
			"rp": Vector3(0.3, -1, 0.5), "lp": Vector3(-0.3, -1, 0.5)}, true)
		var k2 := k1.duplicate()
		k2.merge({"pel": Vector3(pel.x, minf(pel.y, 4.0), pel.z + 1.3), "pr": Vector3(0.55, yaw, 0.1), "cr": Vector3(0.4, 0.1, 0.05),
			"rh": ["c", Vector3(3.3, 10.5, 1.2)], "lh": ["c", Vector3(-3.3, 10.8, 1.0)], "ws": "model", "w": mid_gun.interpolate_with(gun2, 0.5) if not keep_gun else W,
			"rk": Vector3(0, 0.3, -1), "lk": Vector3(0, 0.3, -1)}, true)
		var k3 := k2.duplicate()
		k3.merge({"pel": Vector3(pel.x, 1.7, pel.z + (2.6 if not low else 2.2)), "pr": Vector3(1.2, yaw, 0.12), "cr": Vector3(0.2, 0.1, 0.05), "hr": Vector3(0.35, 0.2, 0),
			"rh": ["c", Vector3(3.6, 11.0, 0.6)], "lh": ["c", Vector3(-3.6, 11.4, 0.5)], "ws": "model", "w": gun2,
			"rf": feet_r + Vector3(0.1, 0, -0.3), "lf": feet_l + Vector3(-0.1, 0, 0.2)}, true)
		var k4 := k3.duplicate()
		var lie_z := pel.z + (3.6 if not low else 2.9)
		k4.merge({"pel": Vector3(pel.x, 0.98, lie_z), "pr": Vector3(1.53, yaw, 0.05), "cr": Vector3(0.02, 0.05, 0.0), "hr": Vector3(0.25, 0.75, 0),
			"rh": ["c", Vector3(3.9, 11.0, 0.15)], "lh": ["c", Vector3(-3.7, 11.9, 0.2)], "rp": Vector3(0, 0, 1), "lp": Vector3(0, 0, 1),
			"rf": Vector3(1.25, 0.55, lie_z - 5.2), "rfr": Vector3(1.25, 0.4, 0), "lf": Vector3(-0.85, 0.75, lie_z - 4.6), "lfr": Vector3(1.0, -0.4, 0)}, true)
		keys.append([0.18, _resolve(_pose(k1))])
		keys.append([0.45, _resolve(_pose(k2))])
		keys.append([0.72, _resolve(_pose(k3))])
		keys.append([1.0, _resolve(_pose(k4))])
	else:
		var k1 := raw.duplicate()
		k1.merge({"pel": pel + Vector3(0, -0.35, 0.1), "pr": (raw["pr"] as Vector3) + Vector3(-0.2, 0, 0), "cr": Vector3(-0.6, 0.15, 0), "hr": Vector3(-0.4, 0, 0),
			"ws": "model", "w": gun1, "rh": ["c", Vector3(0.45, 9.0, -1.35)], "lh": ["c", Vector3(-0.35, 9.3, -1.35)],
			"rp": Vector3(1, -0.5, 0.2), "lp": Vector3(-1, -0.5, 0.2)}, true)
		var k2 := k1.duplicate()
		k2.merge({"pel": Vector3(pel.x, 3.9, pel.z + 0.4), "pr": Vector3(-0.35, yaw, 0.12), "cr": Vector3(-0.5, 0.2, 0.1),
			"rf": Vector3(0.95, 1.2, pel.z + 3.6), "rfr": Vector3(-1.3, 0, 0), "lf": Vector3(-0.9, 1.2, pel.z + 3.5), "lfr": Vector3(-1.3, 0, 0),
			"rk": Vector3(0, -1, -0.4), "lk": Vector3(0, -1, -0.4), "ws": "model", "w": mid_gun.interpolate_with(gun2, 0.5) if not keep_gun else W}, true)
		var k3 := k2.duplicate()
		k3.merge({"pel": Vector3(pel.x - 0.5, 2.2, pel.z - 0.6), "pr": Vector3(-0.95, yaw + 0.15, -0.45), "cr": Vector3(-0.25, 0.1, 0.0), "hr": Vector3(0.2, -0.3, 0),
			"rh": ["c", Vector3(1.5, 9.8, -3.0)], "lh": ["c", Vector3(-1.6, 10.2, -3.2)], "ws": "model", "w": gun2,
			"rf": Vector3(1.0, 0.9, pel.z + 4.0), "lf": Vector3(-0.8, 0.9, pel.z + 3.9)}, true)
		var k4 := k3.duplicate()
		var lie_z := pel.z - 1.2
		k4.merge({"pel": Vector3(pel.x - 0.8, 1.0, lie_z), "pr": Vector3(-1.52, yaw + 0.25, -0.3), "cr": Vector3(0.0, 0.05, 0.0), "hr": Vector3(0.4, 0.95, 0.15),
			"rh": ["c", Vector3(2.7, 9.6, -1.2)], "lh": ["c", Vector3(-2.2, 12.6, -1.5)], "rp": Vector3(0.5, 0.5, -1), "lp": Vector3(-0.5, 0.5, -1),
			"rf": Vector3(1.3, 0.48, lie_z + 6.3), "rfr": Vector3(-2.75, 0.3, 0), "lf": Vector3(-0.5, 0.6, lie_z + 5.7), "lfr": Vector3(-2.6, -0.3, 0)}, true)
		keys.append([0.2, _resolve(_pose(k1))])
		keys.append([0.5, _resolve(_pose(k2))])
		keys.append([0.75, _resolve(_pose(k3))])
		keys.append([1.0, _resolve(_pose(k4))])
	return keys


## The pose numbers (unresolved) a man of this block rests in, for the falls to start from.
static func _rest_raw(block: String) -> Dictionary:
	match block:
		"stand":
			return _pose({"pel": Vector3(0.05, 7.28, 0.05), "pr": Vector3(0, -0.3, 0), "cr": Vector3(-0.05, 0.25, 0),
				"rf": Vector3(1.1, 0.78, 0.95), "rfr": Vector3(0, -0.6, 0), "lf": Vector3(-0.72, 0.78, -1.05), "lfr": Vector3(0, -0.25, 0)})
		"aim":
			return _pose({"pel": Vector3(0.05, 7.25, 0.1), "pr": Vector3(0, -0.4, 0), "cr": Vector3(-0.1, -0.32, 0),
				"rf": Vector3(1.1, 0.78, 0.95), "rfr": Vector3(0, -0.6, 0), "lf": Vector3(-0.72, 0.78, -1.05), "lfr": Vector3(0, -0.25, 0)})
		"walk":
			return _pose({"pel": Vector3(0, 7.13, 0), "cr": Vector3(-0.12, 0, 0), "rf": Vector3(0.82, 0.78, -1.3), "lf": Vector3(-0.82, 0.78, 1.3)})
		"kneel", "crouch", "mortar":
			return _pose({"pel": Vector3(0.05, 4.15, 0.55), "pr": Vector3(0, -0.3, 0), "rf": Vector3(0.95, 1.3, 3.55), "rfr": Vector3(-1.3, 0, 0),
				"rk": Vector3(0, -1.0, -0.45), "lf": Vector3(-0.85, 0.78, -2.15), "lfr": Vector3(0, -0.15, 0), "lk": Vector3(0, 0.5, -1)})
		"hmg":
			return _pose({"pel": Vector3(0, 2.75, 1.7), "cr": Vector3(-0.38, 0, 0), "w2": Transform3D(Basis(), Vector3(0, 0.0, -4.85)),
				"rf": Vector3(0.9, 0.62, 2.45), "rfr": Vector3(-2.6, 0, 0), "rk": Vector3(0, -0.3, -1),
				"lf": Vector3(-0.9, 0.62, 2.45), "lfr": Vector3(-2.6, 0, 0), "lk": Vector3(0, -0.3, -1)})
		_:
			return _pose({"pel": Vector3(0.1, 1.12, 2.4), "pr": Vector3(-1.45, -0.06, 0.02), "cr": Vector3(0.3, 0.06, 0), "hr": Vector3(0.95, -0.05, 0),
				"rp": Vector3(0.75, -0.2, -1), "lp": Vector3(-0.75, -0.2, -1),
				"rf": Vector3(1.05, 0.45, 8.75), "rfr": Vector3(-2.7, 0.35, 0), "lf": Vector3(-1.2, 0.45, 8.6), "lfr": Vector3(-2.7, -0.35, 0)})


static func _sample(keys: Array, t: float) -> Dictionary:
	for i in range(1, keys.size()):
		var k1: Array = keys[i]
		if t <= k1[0] or i == keys.size() - 1:
			var k0: Array = keys[i - 1]
			var u := clampf((t - float(k0[0])) / maxf(0.001, float(k1[0]) - float(k0[0])), 0.0, 1.0)
			return _mix(k0[1], k1[1], smoothstep(0.0, 1.0, u))
	return keys[-1][1]


## Works out every row once: the picture for the shader, the muzzles and the chests.
static func _bake_once() -> void:
	if _material != null:
		return
	var img := Image.create_empty(BONES * 3, BLOCKS.size() * BLOCK, false, Image.FORMAT_RGBAF)
	for bi in BLOCKS.size():
		var block: String = BLOCKS[bi]
		var rows: Array = []
		for i in LOOP:
			rows.append(_bones(_at(block, float(i) / LOOP)))
		for i in FIRE:
			rows.append(_bones(_at(block, 0.0, i)))
		for back: bool in [true, false]:
			var keys := _fall_keys(block, back)
			for i in FALL:
				rows.append(_bones(_sample(keys, float(i) / (FALL - 1))))
		for i in rows.size():
			var bs: Array[Transform3D] = rows[i]
			for j in BONES:
				var t := bs[j]
				for k in 3:
					img.set_pixel(j * 3 + k, bi * BLOCK + i, Color(t.basis.x[k], t.basis.y[k], t.basis.z[k], t.origin[k]))
		var aimed: Array[Transform3D] = rows[AIMED]
		var tip := RIFLE_MUZZLE
		match block:
			"mg":
				tip = LMG_MUZZLE
			"hmg":
				tip = HMG_MUZZLE
			"mortar":
				tip = MORTAR_MUZZLE
		_muzzles[block] = aimed[GUN] * tip
		var still: Array[Transform3D] = rows[0]
		_chests[block] = (still[CHEST] * Vector3(0, 10.2, 0)).y
	var tex := ImageTexture.create_from_image(img)
	_material = ShaderMaterial.new()
	_material.shader = preload("res://scripts/ui/view3d/men3d.gdshader")
	_material.set_shader_parameter("bones", tex)
