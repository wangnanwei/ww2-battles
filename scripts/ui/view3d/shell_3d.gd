class_name Shell3D
extends Node3D
## Shells and bombs landing in the 3D sample (docs/改动记录.md, "罗店3D：炮弹掀起泥土"): a flash that lights the ground
## round it, a fountain of earth and clods flung up that fall back under their own weight, a ring of dust and a pale
## shock ring racing out over the ground, then a dark column of smoke that rises and leans with the wind. Naval shells are
## the biggest; air bombs are seen falling, under three aircraft that pass over. On water a white column of spray instead.
## The crater each one leaves stays on the ground (craters_3d.gd). Only a picture: the rules never read it, and its
## chance comes from Fx3D's own dice.

const G := 520.0               ## how fast thrown earth falls (map pixels per second per second): a sandbox, not life size
const MOST := 900              ## clods in the air or lying at one time
const RINGS := 24
const WIND := Vector3(16, 0, -9)       ## the smoke leans with a light wind from the west (as the 2D map's smoke)
const EARTH: Array[Color] = [Color(0.36, 0.28, 0.2), Color(0.29, 0.23, 0.17), Color(0.45, 0.37, 0.27), Color(0.24, 0.2, 0.16), Color(0.52, 0.47, 0.4)]
const HOUSE_BITS: Array[Color] = [Color(0.86, 0.84, 0.78), Color(0.72, 0.7, 0.64), Color(0.27, 0.28, 0.3), Color(0.5, 0.36, 0.28), Color(0.16, 0.13, 0.11)]
## how big each kind bursts, against a field gun's shell
const SIZE := {"guns": 1.0, "battery": 1.0, "ships": 1.45, "air": 1.25, "house": 0.8, "grenade": 0.45}

var fx: Fx3D
var ground: Ground3D
var night := false
var bursts := 0                ## shells and bombs burst so far, for the tests
var _clods: Array[Dictionary] = []      ## {at, vel, turn (axis * speed), b (Basis), size, col, age, rest, life}
var _rings: Array[Dictionary] = []      ## {at, r, life, age, col}
var _clod_mm: MultiMeshInstance3D
var _ring_mm: MultiMeshInstance3D
var _lights: Array[OmniLight3D] = []
var _light_t: Array[float] = []
var _flyers: Array[Node3D] = []


func _ready() -> void:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.mesh = _clod_mesh()
	m.instance_count = MOST
	m.visible_instance_count = 0
	_clod_mm = MultiMeshInstance3D.new()
	_clod_mm.multimesh = m
	_clod_mm.material_override = Meshes3D.painted()
	_clod_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_clod_mm.custom_aabb = AABB(Vector3(-20000, -2000, -20000), Vector3(60000, 8000, 60000))
	add_child(_clod_mm)
	var r := MultiMesh.new()
	r.transform_format = MultiMesh.TRANSFORM_3D
	r.use_colors = true
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	r.mesh = plane
	r.instance_count = RINGS
	r.visible_instance_count = 0
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.vertex_color_use_as_albedo = true
	rm.vertex_color_is_srgb = true
	rm.albedo_texture = _ring_texture()
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	rm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_ring_mm = MultiMeshInstance3D.new()
	_ring_mm.multimesh = r
	_ring_mm.material_override = rm
	_ring_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_mm.custom_aabb = AABB(Vector3(-20000, -2000, -20000), Vector3(60000, 8000, 60000))
	add_child(_ring_mm)
	for i in 2:            # the flash lights up the ground and the men round it, for a moment
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.7, 0.4)
		l.omni_attenuation = 1.6
		l.visible = false
		l.shadow_enabled = false
		add_child(l)
		_lights.append(l)
		_light_t.append(0.0)


## A clod of earth: a rough lump, 1 across.
static func _clod_mesh() -> ArrayMesh:
	var b := Meshes3D.new()
	b.blob(Vector3.ZERO, Vector3(0.55, 0.42, 0.5), Color(1, 1, 1), 0.4, 3)
	return b.commit("clod")


## A pale ring, sharp on its outer edge and fading inwards: the shock wave over the ground.
static func _ring_texture() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.55, Color(1, 1, 1, 0.0))
	g.add_point(0.86, Color(1, 1, 1, 0.55))
	g.add_point(0.95, Color(1, 1, 1, 1.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t


## One shell or bomb bursting at a point of the map (2D map coordinates), `wait` seconds from now. `kind` is the event's
## kind ("guns", "ships", "battery", "air") or "house" (a shell into a house: more dust and broken plaster).
func burst(p: Vector2, kind: String, wait := 0.0) -> void:
	if wait > 0.0:
		get_tree().create_timer(wait).timeout.connect(burst.bind(p, kind, 0.0))
		return
	bursts += 1
	var k: float = SIZE.get(kind, 1.0)
	var at := ground.point(p)
	var wet := ground.is_water(p)
	var r := fx.rng
	var hot := 1.5 if night else 1.0
	# the flash: a white core, a ball of fire, a moment of light on the ground
	fx.flash(at + Vector3(0, 9 * k, 0), 120.0 * k * hot, 0.16, Color(1.0, 0.78, 0.42, 1.0))
	fx.flash(at + Vector3(0, 5 * k, 0), 60.0 * k * hot, 0.38, Color(1.0, 0.5, 0.16, 0.95))
	fx.flash(at + Vector3(0, 4 * k, 0), 26.0 * k, 0.08, Color(1.0, 0.96, 0.86, 1.0))
	_light(at + Vector3(0, 30 * k, 0), k)
	# the shock ring over the ground
	_ring(at + Vector3(0, 1.2, 0), 150.0 * k, 0.42, Color(0.92, 0.86, 0.74, 0.75) if not wet else Color(0.95, 0.97, 1.0, 0.8))
	if wet:
		_splash(at, k)
		fx.shake.emit(2.2 * k)
		return
	var house := kind == "house"
	# the fountain: a dense core of earth blown straight up, and spray thrown up in a narrow cone, that falls back.
	# (The smoke cards take their colours as linear light: these dark browns show as the brown of wet earth.)
	for i in int(4 * k):
		fx.puff(at + Vector3(r.randf_range(-3, 3), r.randf_range(2, 14) * k, r.randf_range(-3, 3)), Vector3(r.randf_range(-12, 12), r.randf_range(70, 150) * k, r.randf_range(-12, 12)),
				r.randf_range(11, 16) * k, r.randf_range(20, 32) * k, r.randf_range(0.9, 1.3), Color(0.08, 0.06, 0.04, 0.92), 1.4, Vector3(0, -G * 0.25, 0), 0.0, true)
	for i in int(22 * k):
		var a := r.randf() * TAU
		var lean := r.randf_range(0.0, 0.34)
		var dir := Vector3(cos(a) * sin(lean), cos(lean), sin(a) * sin(lean))
		var speed := r.randf_range(170.0, 470.0) * sqrt(k)
		var c: Color = Color(0.08, 0.06, 0.04).lerp(Color(0.2, 0.15, 0.1), r.randf())
		c.a = r.randf_range(0.85, 1.0)
		fx.puff(at + Vector3(0, 4, 0), dir * speed, r.randf_range(6, 10) * k, r.randf_range(20, 34) * k, r.randf_range(1.3, 1.9), c, 0.55, Vector3(0, -G * 0.85, 0), r.randf_range(0.0, 0.05), true)
	# clods and stones flung out, each falling on its own and lying where it lands
	for i in int(40 * k):
		var a := r.randf() * TAU
		var lean := r.randf_range(0.05, 0.75)
		var dir := Vector3(cos(a) * sin(lean), cos(lean), sin(a) * sin(lean))
		var cols := HOUSE_BITS if house and r.randf() < 0.7 else EARTH
		_clod(at + Vector3(r.randf_range(-3, 3), 2, r.randf_range(-3, 3)), dir * r.randf_range(110.0, 340.0) * sqrt(k), r.randf_range(0.9, 2.8) * sqrt(k), cols[r.randi() % cols.size()])
	# the dust that rolls out low over the ground
	for i in int(16 * k):
		var a := r.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		fx.puff(at + out * r.randf_range(4, 14) * k + Vector3(0, 6, 0), out * r.randf_range(60, 130) * k + Vector3(0, r.randf_range(4, 16), 0),
				r.randf_range(12, 18) * k, r.randf_range(34, 56) * k, r.randf_range(1.8, 3.0), Color(0.36, 0.29, 0.21, 0.6) if not house else Color(0.62, 0.6, 0.55, 0.7), 2.4, Vector3.ZERO, 0.05)
	# the dark column: brown at the foot, grey-black above, rising and drifting for several seconds, thinning as it goes
	for i in int(4 * k) + 2:
		var h := r.randf_range(0.0, 1.0)
		var c := Color(0.11, 0.1, 0.09, 0.5).lerp(Color(0.22, 0.19, 0.15, 0.42), r.randf() * 0.6)
		fx.puff(at + Vector3(r.randf_range(-5, 5) * k, (10 + 45 * h) * k, r.randf_range(-5, 5) * k), Vector3(r.randf_range(-6, 6), r.randf_range(34, 64) * k, r.randf_range(-6, 6)),
				r.randf_range(11, 16) * k, r.randf_range(30, 52) * k, r.randf_range(3.2, 5.0), c, 0.35, WIND, 0.15 + h * 0.25)
	fx.shake.emit(3.2 * k)


## A shell into the river or a creek: a white column of spray that falls back, and a ring on the water.
func _splash(at: Vector3, k: float) -> void:
	var r := fx.rng
	for i in int(26 * k):
		var a := r.randf() * TAU
		var lean := r.randf_range(0.0, 0.3)
		var dir := Vector3(cos(a) * sin(lean), cos(lean), sin(a) * sin(lean))
		fx.puff(at + Vector3(0, 2, 0), dir * r.randf_range(240, 430) * sqrt(k), r.randf_range(6, 11) * k, r.randf_range(10, 22) * k, r.randf_range(1.0, 1.5),
				Color(0.86, 0.9, 0.92, 0.85), 0.6, Vector3(0, -G, 0), r.randf_range(0.0, 0.08))
	for i in 10:
		var a := r.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		fx.puff(at + out * 6.0 + Vector3(0, 3, 0), out * r.randf_range(50, 90) * k, 10 * k, 30 * k, 1.8, Color(0.85, 0.88, 0.9, 0.5), 2.2)


## Broken pieces of a house thrown out as it falls: plaster, tiles, bricks, beams.
func debris(at: Vector3, n: int, spread: float) -> void:
	var r := fx.rng
	for i in n:
		var a := r.randf() * TAU
		var lean := r.randf_range(0.3, 1.0)
		var dir := Vector3(cos(a) * sin(lean), cos(lean), sin(a) * sin(lean))
		_clod(at + Vector3(r.randf_range(-spread, spread), r.randf_range(2, 10), r.randf_range(-spread, spread)), dir * r.randf_range(50.0, 150.0), r.randf_range(1.0, 2.8), HOUSE_BITS[r.randi() % HOUSE_BITS.size()])


func _clod(at: Vector3, vel: Vector3, size: float, col: Color) -> void:
	if _clods.size() >= MOST:
		_clods.pop_front()
	var r := fx.rng
	var axis := Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)).normalized()
	_clods.append({"at": at, "vel": vel, "turn": axis * r.randf_range(4.0, 14.0), "b": Basis(axis, r.randf() * TAU), "size": size,
			"col": col, "age": 0.0, "rest": -1.0, "life": r.randf_range(2.2, 4.0)})


func _ring(at: Vector3, r: float, life: float, col: Color) -> void:
	if _rings.size() >= RINGS:
		_rings.pop_front()
	_rings.append({"at": at, "r": r, "life": life, "age": 0.0, "col": col})


func _light(at: Vector3, k: float) -> void:
	var best := 0
	for i in _lights.size():
		if _light_t[i] < _light_t[best]:
			best = i
	var l := _lights[best]
	l.position = at
	l.omni_range = 300.0 * k
	l.visible = true
	_light_t[best] = 0.3 if not night else 0.45


## Bombs from the aircraft: each seen falling the last stretch, nose down, before it bursts at `p` after `wait` seconds.
func bomb(p: Vector2, way: Vector2, wait: float) -> void:
	var fall := 0.55
	if wait > fall:
		get_tree().create_timer(wait - fall).timeout.connect(bomb.bind(p, way, fall))
		return
	var b := MeshInstance3D.new()
	b.mesh = Meshes3D.thing("bomb")
	b.material_override = Meshes3D.painted()
	add_child(b)
	var to := ground.point(p)
	var from := to + Vector3(-way.x * 90.0, 330.0, -way.y * 90.0)
	b.position = from
	b.look_at_from_position(from, to, Vector3(way.x, 0, way.y))
	var t := b.create_tween()
	t.tween_property(b, "position", to, fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(b.queue_free)
	t.tween_callback(burst.bind(p, "air", 0.0))


## Three aircraft passing over `p` along `way` in `secs` seconds, high up; their shadows race over the ground.
func planes(p: Vector2, way: Vector2, secs: float) -> void:
	var mid := ground.point(p, 420.0)
	var dir := Vector3(way.x, 0, way.y).normalized()
	for k in 3:
		var n := MeshInstance3D.new()
		n.mesh = Meshes3D.thing("plane")
		n.material_override = Meshes3D.painted()
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(n)
		_flyers.append(n)
		var side := dir.cross(Vector3.UP) * (0.0 if k == 0 else (-90.0 if k == 1 else 90.0))
		var back := -dir * (0.0 if k == 0 else 70.0)
		var a := mid - dir * 1700.0 + side + back
		var b := mid + dir * 2300.0 + side + back
		n.look_at_from_position(a, b, Vector3.UP)
		var t := n.create_tween()
		t.tween_property(n, "position", b, secs)
		t.tween_callback(func() -> void:
			_flyers.erase(n)
			n.queue_free())


func busy() -> bool:
	return not _clods.is_empty() or not _rings.is_empty()


func _process(dt: float) -> void:
	for i in _lights.size():
		if _light_t[i] > 0.0:
			_light_t[i] -= dt
			_lights[i].light_energy = maxf(0.0, _light_t[i]) * (26.0 if night else 14.0)
			_lights[i].visible = _light_t[i] > 0.0
	# clods: fly, bounce once, lie, then sink away
	var keep: Array[Dictionary] = []
	for c in _clods:
		c["age"] += dt
		if c["age"] >= c["life"]:
			continue
		if c["rest"] < 0.0:
			var v: Vector3 = c["vel"]
			v.y -= G * dt
			var at: Vector3 = c["at"] + v * dt
			c["b"] = (c["b"] as Basis).rotated((c["turn"] as Vector3).normalized(), (c["turn"] as Vector3).length() * dt)
			var floor_: float = ground.height_at(Vector2(at.x, at.z)) + float(c["size"]) * 0.3
			if at.y <= floor_ and v.y < 0.0:
				at.y = floor_
				if v.y < -110.0:            # one bounce, much weaker
					v = Vector3(v.x * 0.35, -v.y * 0.22, v.z * 0.35)
					c["turn"] = (c["turn"] as Vector3) * 0.4
				else:
					c["rest"] = c["age"]
					v = Vector3.ZERO
			c["vel"] = v
			c["at"] = at
		keep.append(c)
	_clods = keep
	var mm := _clod_mm.multimesh
	mm.visible_instance_count = _clods.size()
	for i in _clods.size():
		var c := _clods[i]
		var s: float = c["size"]
		var left: float = c["life"] - c["age"]
		if left < 0.6:          # sinking into the ground at the end
			s *= left / 0.6
		mm.set_instance_transform(i, Transform3D((c["b"] as Basis).scaled(Vector3(s, s, s)), c["at"]))
		var col: Color = c["col"]
		mm.set_instance_color(i, col if not night else Color(col.r * 0.5, col.g * 0.55, col.b * 0.7))
	# shock rings
	var live: Array[Dictionary] = []
	for g in _rings:
		g["age"] += dt
		if g["age"] < g["life"]:
			live.append(g)
	_rings = live
	var rm := _ring_mm.multimesh
	rm.visible_instance_count = _rings.size()
	for i in _rings.size():
		var g := _rings[i]
		var k: float = g["age"] / g["life"]
		var rad: float = g["r"] * (1.0 - pow(1.0 - k, 2.2))
		rm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(rad, 1, rad)), g["at"]))
		var col: Color = g["col"]
		col.a *= (1.0 - k) * (1.0 - k)
		rm.set_instance_color(i, col)
