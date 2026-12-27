class_name Camps3D
extends Node3D
## The camps of the 3D sample, the same as the 2D map's (scripts/ui/camps.gd, which works out where they are and how
## far they have grown, from the record of the battle and the works of the rules), built as small 3D models:
## 1 turn held: foxholes along the front, a few sandbags; 2: a trench in fire bays toward the enemy, cut into the
## ground with a sandbag parapet on its heaped earth, a communication trench back to the rear, ammunition crates and
## stacked rifles; 3: a tent and a cooking fire with flames, a pot and a thin column of smoke that rises and drifts (at
## night the fire glows and lights the ground round it); 5: a second trench, a second tent and a flag pole.
## The Japanese have khaki tents and straw rice-bag sandbags. Works the rules built count as dug in at once (2D does it).
## When the unit leaves, what was dug stays: the trenches without their bags, the holes, a crate, the black ring of the
## fire. Everything stands on free ground of its cell (Footing3D), on the far side from the enemy where the men of the
## unit do not hide it, and tells the men where it stands so that they keep off it.
## Each kind of model is one MultiMesh for all the camps; the cuts in the ground are one mesh. No random numbers of the
## rules: the shapes come from the 2D camp's own seed. Only a picture: the rules never read it.

const HOLE := Color(0.11, 0.09, 0.07)
const EARTH := Color(0.33, 0.27, 0.2)
const SPOIL := Color(0.5, 0.42, 0.3)
const BURNT := Color(0.1, 0.08, 0.06)
const SEEN := 5200.0           ## camps further from the camera than this are not drawn
const PUFFS := 18              ## puffs of smoke in each fire's column
const LIGHTS := 4              ## fires nearest the point looked at that light the ground at night

var map: HexMap
var ground: Ground3D
var footing: Footing3D
var source: Camps              ## the 2D camps: where they are and how big
var cam: Camera3D              ## the smoke and the glow are cards turned to it (as Fx3D draws its smoke)
var night := false
var _key := ""
var _built: Array[Dictionary] = []          ## each camp as built: cell, side, level, left, and its parts
var _cut := MeshInstance3D.new()             ## the trenches, ditches and burnt rings, cut into the ground
var _kinds: Dictionary[String, MultiMeshInstance3D] = {}
var _flames: MultiMeshInstance3D
var _glows: MultiMeshInstance3D
var _smoke_mm: MultiMeshInstance3D           ## the smoke of all the fires, puff by puff
var _lights: Array[OmniLight3D] = []
var _flags: Array[Node3D] = []
var _fires: Array[Vector3] = []             ## the burning fires
var _cells_used: Array[Vector2i] = []
var _t := 0.0
var _smoke_mat: StandardMaterial3D
var _flag_mats: Dictionary[String, ShaderMaterial] = {}


func setup(p_map: HexMap, p_ground: Ground3D, p_footing: Footing3D, p_source: Camps) -> void:
	map = p_map
	ground = p_ground
	footing = p_footing
	source = p_source
	_cut.material_override = Meshes3D.painted()
	_cut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cut.visibility_range_end = SEEN
	add_child(_cut)
	for side in ["CN", "JP"]:
		var m := ShaderMaterial.new()
		m.shader = preload("res://scripts/ui/view3d/flag3d.gdshader")
		m.set_shader_parameter("tex", UnitLayer.FLAGS[side])
		_flag_mats[side] = m
	_smoke_mat = StandardMaterial3D.new()
	_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_mat.vertex_color_use_as_albedo = true
	_smoke_mat.vertex_color_is_srgb = true        # the greys as written, not paled by the light's colour space
	_smoke_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_smoke_mat.albedo_texture = _soft()
	_smoke_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	refresh(true)


## A soft round spot, for the smoke and the glow.
static func _soft() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


## Builds the camps again when the 2D camps have changed (a turn held, a unit gone, a work built, a game read) or night fell.
func refresh(force := false) -> void:
	var k := source._key + str(night)
	if k == _key and not force:
		return
	_key = k
	_build(source.camps())


func _build(list: Array[Dictionary]) -> void:
	_built.clear()
	var parts := {}               # kind -> Array[Transform3D]
	var colors := {}              # kind -> Array[Color]
	var cut := Meshes3D.new()
	var fires: Array[Vector3] = []
	var flags: Array = []
	var used: Array[Vector2i] = []
	for camp in list:
		var c := Vector2i(camp["cell"][0], camp["cell"][1])
		var made := _camp(camp, c, cut, parts, colors, fires, flags)
		_built.append(made)
		used.append(c)
	for c in _cells_used:
		if not c in used:
			footing.set_camp(c, [])
	_cells_used = used
	_cut.mesh = cut.commit("camp_cuts")
	for kind: String in _kinds.keys():
		if not parts.has(kind):
			_kinds[kind].queue_free()
			_kinds.erase(kind)
	for kind: String in parts:
		var xfs: Array = parts[kind]
		var mmi: MultiMeshInstance3D = _kinds.get(kind)
		if mmi == null:
			mmi = MultiMeshInstance3D.new()
			mmi.material_override = Meshes3D.painted()
			mmi.visibility_range_end = SEEN
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind in ["tent_cn", "tent_jp", "rifles", "pot"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			_kinds[kind] = mmi
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Meshes3D.thing(kind)
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
			mm.set_instance_color(i, colors[kind][i])
		mmi.multimesh = mm
	_fires = fires
	_make_fires()
	_make_flags(flags)


## One camp: its parts placed on free ground of its cell, added to the lists. Returns what was built, for the tests.
func _camp(camp: Dictionary, c: Vector2i, cut: Meshes3D, parts: Dictionary, colors: Dictionary, fires: Array[Vector3], flags: Array) -> Dictionary:
	var R := map.radius
	var o := map.center(c)
	var dir := Vector2.from_angle(camp["dir"])
	var side := Vector2(-dir.y, dir.x)
	if side.y < 0:
		side = -side
	var r := RandomNumberGenerator.new()
	r.seed = camp["seed"]
	var jp: bool = camp["side"] != "CN"
	var lv: int = camp["level"]
	var left: bool = camp["left"]
	var count := {}
	var keep_off: Array = []          # what the men of the cell must keep off: [point, radius]
	var taken: Array[Vector2] = []
	var add := func(kind: String, at: Vector2, scale: Vector3, yaw: float, col := Color.WHITE, lift := 0.0) -> void:
		if not parts.has(kind):
			parts[kind] = []
			colors[kind] = []
		parts[kind].append(Transform3D(Basis(Vector3.UP, -yaw) * Basis.from_scale(scale), ground.point(at, lift)))
		colors[kind].append(col)
		count[kind] = count.get(kind, 0) + 1
	var spot := func(at: Vector2, rad: float) -> Vector2:
		var q := at
		if not footing.open_at(q, rad) or map.cell_at(q) != c or not Troops3D._apart(q, taken, rad):
			q = footing.nearest(q, [Vector2.ZERO], rad, c, rad + 2.0, taken, rad * 1.6)
		taken.append(q)
		return q
	var bag_kind := "ricebags" if jp else "sandbags"
	var front := o + dir * R * 0.72
	# ---- foxholes along the front, a few sandbags before each (only while the unit is there)
	var holes := 3 if lv == 1 else 4
	for i in holes:
		var t := (i - (holes - 1) * 0.5) * R * 0.3 + r.randf_range(-8, 8)
		var want := o + dir * R * (0.72 if lv == 1 else 0.5) + side * t
		var size := r.randf_range(7.5, 9.5)
		if not footing.open_at(want, size + 2.0) or map.cell_at(want) != c:
			continue          # no hole dug in a house, a street of a town or the water
		add.call("foxhole", want, Vector3(size, size * 0.9, size), r.randf() * TAU, Color.WHITE if not left else Color(0.9, 0.88, 0.85), 0.2)
		taken.append(want)
		if lv == 1 and not left:
			var p := want + dir * (size + 6.0)
			if footing.open_at(p, 5.0):
				add.call(bag_kind, p, Vector3(30, 15, 20), side.angle(), Color.WHITE, -0.3)
	# ---- the trench, the communication trench, the second trench
	if lv >= 2:
		_trench(cut, front, dir, side, R * 0.5, jp, not left, add, c)
		count["trench"] = count.get("trench", 0) + 1
		var rear_end := o - dir * R * 0.55 - side * R * 0.3
		_ditch(cut, [front - dir * 10.0 - side * R * 0.15, o - side * R * 0.42, rear_end], c)
	if lv >= 4:
		_trench(cut, o + dir * R * 0.38 + side * R * 0.45, dir, side, R * 0.3, jp, not left, add, c)
		count["trench"] = count.get("trench", 0) + 1
	# ---- the rear: crates, rifles, the fire, the tents, the flag
	var rear := o - dir * R * 0.7
	if lv >= 2:
		var cr: Vector2 = spot.call(rear + side * R * 0.36, 7.0)
		for i in (1 if left else r.randi_range(2, 4)):
			var at := cr + side * (i * 11.0) + Vector2(r.randf_range(-2, 2), r.randf_range(-2, 2))
			if footing.open_at(at, 5.0):
				add.call("crate", at, Vector3(11, 9, 11), side.angle() + (r.randf_range(-0.9, 0.9) if left else r.randf_range(-0.12, 0.12)),
						Color.WHITE if not left else Color(0.8, 0.78, 0.74))
				keep_off.append([at, 6.0])
		if not left:
			for i in r.randi_range(1, 2):
				var at: Vector2 = spot.call(cr - side * (16.0 + i * 13.0) + dir * 6.0, 5.0)
				add.call("rifles", at, Vector3(14, 16, 14), r.randf() * TAU)
				keep_off.append([at, 6.0])
	if lv >= 3:
		var fire: Vector2 = spot.call(rear + side * R * 0.02, 12.0)
		_ring(cut, fire, 10.0, BURNT, c)
		if left:
			_ring(cut, fire, 4.0, Color(0.32, 0.3, 0.28), c, 0.45)
		else:
			add.call("logs", fire, Vector3(9, 9, 9), r.randf() * TAU)
			add.call("pot", fire + side * 9.0, Vector3(8, 9, 8), 0.0)
			fires.append(ground.point(fire, 1.0))
			keep_off.append([fire, 12.0])
			for i in (1 if lv == 3 else 2):
				var at: Vector2 = spot.call(rear - side * (R * 0.36 + i * R * 0.3), 20.0)
				add.call("tent_jp" if jp else "tent_cn", at, Vector3(34, 38, 30), side.angle() + PI * 0.5 + r.randf_range(-0.1, 0.1))
				keep_off.append([at, 20.0])
	if lv >= 4 and not left:
		var pole: Vector2 = spot.call(rear - side * R * 0.05 - dir * R * 0.08, 4.0)
		flags.append([ground.point(pole), "JP" if jp else "CN"])
		keep_off.append([pole, 4.0])
		count["flag"] = 1
	if not left:
		footing.set_camp(c, keep_off)
	else:
		footing.set_camp(c, keep_off.filter(func(e: Array) -> bool: return e[1] <= 6.0))
	return {"cell": c, "side": camp["side"], "level": lv, "left": left, "parts": count}


## A trench across the front, dug in fire bays and traverses as the 2D map draws it: a dark floor between earthen
## walls, cut into the ground; the spoil heaped on the enemy's side, lit on top; sandbags along the parapet while the
## unit is there. Bays that would run through a house or the water are left out.
func _trench(cut: Meshes3D, mid: Vector2, dir: Vector2, side: Vector2, half: float, jp: bool, bags: bool, add: Callable, c: Vector2i) -> void:
	var bay := 34.0 if jp else 28.0
	var n := maxi(2, int(half * 2.0 / bay))
	var step := 2.0 * half / n
	var off := 7.0 if jp else 9.0
	var pts: Array[Vector2] = []
	for i in n:
		var t := -half + step * i
		var z := off if i % 2 == 0 else -off
		pts.append(mid + side * t + dir * z)
		pts.append(mid + side * (t + step) + dir * z)
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var good := true
		for k in 5:
			var q := a.lerp(b, k / 4.0)
			if not footing.open_at(q, 6.0) or map.cell_at(q) != c or not footing.open_at(q + dir * 12.0, 6.0):
				good = false
				break
		if not good:
			continue
		# the trench itself: across, from behind (-) to the enemy's side (+)
		var bay_ := i % 2 == 0          # a fire bay across the front; the others are the short traverses between them
		_strip(cut, a, b, dir, [[-7.0, 0.4], [-4.5, 0.3], [-3.5, 0.12], [3.5, 0.12], [4.5, 1.0], [6.5, 1.8]], [SPOIL.darkened(0.15), EARTH.darkened(0.3), HOLE, EARTH.darkened(0.1), EARTH], 3.5)
		if not bay_:
			continue
		# the earth thrown up toward the enemy, its top lit, sloping away
		_strip(cut, a + dir * 11.0, b + dir * 11.0, dir, [[-4.5, 1.8], [-1.5, 2.5], [2.0, 2.2], [5.5, 0.8], [9.0, 0.05]], [SPOIL, SPOIL.lightened(0.08), SPOIL.darkened(0.06), SPOIL.darkened(0.16)], 6.0, 9.0)
		if bags:
			var k_ := maxi(1, int(a.distance_to(b) / 22.0))
			for k in k_:
				var p := a.lerp(b, (k + 0.5) / k_) + dir * 9.0
				add.call("ricebags" if jp else "sandbags", p, Vector3(a.distance_to(b) / k_ + 1.0, 13, 16), (b - a).angle(), Color.WHITE, 2.0)


## A communication trench: a narrow dark ditch with its spoil beside it, from the front trench back to the rear.
func _ditch(cut: Meshes3D, pts: Array, c: Vector2i) -> void:
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var d := (b - a).normalized()
		var across := Vector2(-d.y, d.x)
		var n := int(a.distance_to(b) / 8.0)
		var run_from := -1
		for k in n + 1:
			var q := a.lerp(b, float(k) / maxi(1, n))
			var good := footing.open_at(q, 4.0) and map.cell_at(q) == c
			if good and run_from < 0:
				run_from = k
			if (not good or k == n) and run_from >= 0:
				var k_end := k if good else k - 1
				if k_end > run_from:
					_strip(cut, a.lerp(b, float(run_from) / maxi(1, n)), a.lerp(b, float(k_end) / maxi(1, n)), across,
							[[-6.0, 0.05], [-3.5, 0.45], [-2.0, 0.2], [-1.4, 0.1], [1.4, 0.1], [2.2, 0.25], [3.5, 0.05]],
							[SPOIL.darkened(0.05), EARTH.darkened(0.1), EARTH.darkened(0.35), EARTH.darkened(0.45), EARTH.darkened(0.25), SPOIL.darkened(0.15)], 1.0)
				run_from = -1


## A strip along a→b that follows the ground: `profile` is the cross-section, [offset across (toward `toward`), height
## above the ground] from one side to the other, `bands` the colour between each two. Extended by `ext` at each end,
## so the bays meet.
func _strip(cut: Meshes3D, a: Vector2, b: Vector2, toward: Vector2, profile: Array, bands: Array, ext: float, taper := 0.0) -> void:
	var d := (b - a).normalized()
	a -= d * ext
	b += d * ext
	var whole := a.distance_to(b)
	var across := Vector2(-d.y, d.x)
	if across.dot(toward) < 0.0:
		across = -across
	var n := maxi(1, int(whole / 6.0))
	if taper > 0.0:
		n = maxi(n, 6)
	for k in n:
		var p0 := a.lerp(b, float(k) / n)
		var p1 := a.lerp(b, float(k + 1) / n)
		# the ends of a heap of earth slope down to the ground instead of ending in a wall
		var f0 := 1.0 if taper <= 0.0 else 0.2 + 0.8 * smoothstep(0.0, taper, minf(whole * k / n, whole * (n - k) / n))
		var f1 := 1.0 if taper <= 0.0 else 0.2 + 0.8 * smoothstep(0.0, taper, minf(whole * (k + 1) / n, whole * (n - k - 1) / n))
		for j in profile.size() - 1:
			var e0: Array = profile[j]
			var e1: Array = profile[j + 1]
			var q00 := _at(p0 + across * float(e0[0]), float(e0[1]) * f0)
			var q01 := _at(p0 + across * float(e1[0]), float(e1[1]) * f0)
			var q10 := _at(p1 + across * float(e0[0]), float(e0[1]) * f1)
			var q11 := _at(p1 + across * float(e1[0]), float(e1[1]) * f1)
			cut.quad(q00, q10, q11, q01, bands[j])


func _at(p: Vector2, lift: float) -> Vector3:
	return ground.point(p, lift)


## A round patch on the ground: the black ring of a fire, its grey ash.
func _ring(cut: Meshes3D, at: Vector2, rad: float, col: Color, _c: Vector2i, lift := 0.35) -> void:
	var mid := _at(at, lift + 0.05)
	for i in 12:
		var a0 := TAU * i / 12.0
		var a1 := TAU * (i + 1) / 12.0
		var p0 := at + Vector2(cos(a0), sin(a0) * 0.85) * rad
		var p1 := at + Vector2(cos(a1), sin(a1) * 0.85) * rad
		cut.tri(mid, _at(p1, lift), _at(p0, lift), col)


# ---- the fires: flames, smoke, the glow at night

func _make_fires() -> void:
	if _flames == null:
		_flames = MultiMeshInstance3D.new()
		var fm := StandardMaterial3D.new()
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fm.vertex_color_use_as_albedo = true
		fm.vertex_color_is_srgb = true
		fm.cull_mode = BaseMaterial3D.CULL_DISABLED
		_flames.material_override = fm
		_flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flames.visibility_range_end = SEEN
		add_child(_flames)
		_glows = MultiMeshInstance3D.new()
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gm.albedo_texture = _soft()
		gm.vertex_color_use_as_albedo = true
		gm.cull_mode = BaseMaterial3D.CULL_DISABLED
		gm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		gm.no_depth_test = false
		_glows.material_override = gm
		_glows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glows.custom_aabb = AABB(Vector3(-20000, -2000, -20000), Vector3(60000, 8000, 60000))
		add_child(_glows)
		for i in LIGHTS:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.6, 0.28)
			l.omni_range = 95.0
			l.omni_attenuation = 1.6
			l.shadow_enabled = false
			l.visible = false
			add_child(l)
			_lights.append(l)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Meshes3D.thing("flame")
	mm.instance_count = _fires.size()
	_flames.multimesh = mm
	var gq := QuadMesh.new()
	gq.size = Vector2(1, 1)
	var gmm := MultiMesh.new()
	gmm.transform_format = MultiMesh.TRANSFORM_3D
	gmm.use_colors = true
	gmm.mesh = gq
	gmm.instance_count = _fires.size() if night else 0
	for i in gmm.instance_count:
		gmm.set_instance_transform(i, Transform3D(_face().scaled(Vector3(70, 70, 70)), _fires[i] + Vector3(0, 6, 0)))
		gmm.set_instance_color(i, Color(1.0, 0.5, 0.18, 0.75))
	_glows.multimesh = gmm
	# a thin column of smoke from each fire: puffs that rise, grow, drift with the breeze and fade
	if _smoke_mm == null:
		_smoke_mm = MultiMeshInstance3D.new()
		_smoke_mm.material_override = _smoke_mat
		_smoke_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_smoke_mm.custom_aabb = AABB(Vector3(-20000, -2000, -20000), Vector3(60000, 8000, 60000))
		add_child(_smoke_mm)
	var sq := QuadMesh.new()
	sq.size = Vector2(1, 1)
	var smm := MultiMesh.new()
	smm.transform_format = MultiMesh.TRANSFORM_3D
	smm.use_colors = true
	smm.mesh = sq
	smm.instance_count = _fires.size() * PUFFS
	_smoke_mm.multimesh = smm
	_animate(0.0)


func _make_flags(list: Array) -> void:
	for f in _flags:
		f.queue_free()
	_flags.clear()
	for e: Array in list:
		var n := Node3D.new()
		n.position = e[0]
		var pole := MeshInstance3D.new()
		pole.mesh = Meshes3D.thing("pole")
		pole.material_override = Meshes3D.painted()
		pole.scale = Vector3(44, 34, 44)
		n.add_child(pole)
		var cloth := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(15, 10)
		q.subdivide_width = 6
		q.center_offset = Vector3(7.5, 0, 0)
		cloth.mesh = q
		cloth.material_override = _flag_mats[e[1]]
		cloth.position = Vector3(0.5, 29.0, 0)
		n.add_child(cloth)
		n.scale = Vector3(1, 1, 1)
		add_child(n)
		_flags.append(n)


func _process(dt: float) -> void:
	if _fires.is_empty() or not is_visible_in_tree():
		return
	_t += dt
	_animate(_t)


## The flames lick up and down; the smoke rises and drifts; the glow shows at night.
func _animate(t: float) -> void:
	var mm := _flames.multimesh
	var smm := _smoke_mm.multimesh
	var face := _face()
	var col := Color(0.42, 0.42, 0.44) if not night else Color(0.36, 0.32, 0.3)       # grey against the fields; warm from the fire below at night
	for i in _fires.size():
		var f := _fires[i]
		var ph := fposmod(f.x * 0.013 + f.z * 0.007, 1.0)
		for j in PUFFS:
			var k := fposmod(float(j) / PUFFS + t * 0.075 + ph, 1.0)
			var wob := sin(t * 0.7 + j + ph * 6.0) * 2.5
			var at := f + Vector3(k * k * 40.0 + wob, 7.0 + k * 125.0, -k * k * 28.0 + wob * 0.6)     # straight up, then bent by the breeze
			var size := 7.0 + k * 30.0
			smm.set_instance_transform(i * PUFFS + j, Transform3D(face.scaled(Vector3(size, size, size)), at))
			var a := (1.0 if not night else 0.75) * pow(1.0 - k, 0.8) * smoothstep(0.0, 0.05, k)
			smm.set_instance_color(i * PUFFS + j, Color(col, a))
		var k := 1.0 + 0.22 * sin(t * 11.0 + f.x * 0.3) + 0.14 * sin(t * 17.3 + f.z * 0.2)
		var w := 1.0 + 0.1 * sin(t * 7.0 + f.z)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, t * 0.7 + f.x).scaled(Vector3(6.0 * w, 9.0 * k, 6.0 * w)), f))
		mm.set_instance_color(i, Color.WHITE if night else Color(1, 1, 1))
	_glows.visible = night
	if night:
		var gmm := _glows.multimesh
		for i in gmm.instance_count:
			var fl := 1.0 + 0.08 * sin(t * 9.0 + _fires[i].x)
			gmm.set_instance_transform(i, Transform3D(face.scaled(Vector3(70, 70, 70) * fl), _fires[i] + Vector3(0, 6, 0)))


## The turn of the camera: the cards of smoke and glow face it.
func _face() -> Basis:
	return cam.global_transform.basis if cam and cam.is_inside_tree() else Basis.IDENTITY


## Lights for the fires nearest `focus` (map pixels) at night.
func light(focus: Vector2) -> void:
	var order: Array[Vector3] = _fires.duplicate()
	order.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return Vector2(a.x, a.z).distance_squared_to(focus) < Vector2(b.x, b.z).distance_squared_to(focus))
	var now := Time.get_ticks_msec()
	for i in _lights.size():
		var l := _lights[i]
		l.visible = night and i < order.size()
		if l.visible:
			l.position = order[i] + Vector3(0, 14, 0)
			l.light_energy = 1.3 + 0.35 * sin(now * 0.013 + i) * sin(now * 0.008 + i * 2.0)


# ---- for the tests

func level_at(c: Vector2i) -> int:
	for b in _built:
		if b["cell"] == c and not b["left"]:
			return b["level"]
	return 0


func camp_at(c: Vector2i) -> Dictionary:
	for b in _built:
		if b["cell"] == c:
			return b
	return {}


func smokes() -> int:
	return _smoke_mm.multimesh.instance_count / PUFFS if _smoke_mm and _smoke_mm.is_visible_in_tree() else 0


func glows() -> int:
	var n := 0
	for l in _lights:
		n += 1 if l.visible else 0
	return n + (_glows.multimesh.instance_count if night and _glows and _glows.visible else 0)


func summary() -> Dictionary:
	var kinds := {}
	for k: String in _kinds:
		kinds[k] = _kinds[k].multimesh.instance_count
	var lv := [0, 0, 0, 0, 0]
	var left := 0
	for b in _built:
		lv[b["level"]] += 1
		left += 1 if b["left"] else 0
	var ks := kinds.keys()
	ks.sort()
	var sorted := {}
	for k in ks:
		sorted[k] = kinds[k]
	return {"camps": _built.size(), "levels": lv, "left": left, "fires": _fires.size(), "flags": _flags.size(), "parts": sorted}
