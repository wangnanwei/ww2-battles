class_name Fx3D
extends Node3D
## Gunfire and shellfire in the 3D sample: muzzle flashes, tracers, smoke and dust, bursts, the numbers of the losses.
## Each kind is one set of flat cards turned to the camera and drawn in one go; nothing here touches the rules.

signal shake(amount: float)

const MOST := 1400             ## smoke puffs at one time

var cam: Camera3D
var _puffs: Array[Dictionary] = []      ## {at, vel, size, grow, life, age, col}
var _flashes: Array[Dictionary] = []    ## {at, size, life, age, col}
var _tracers: Array[Dictionary] = []    ## {from, to, age, life, col}
var _smoke: MultiMeshInstance3D
var _glow: MultiMeshInstance3D
var _lines: MeshInstance3D
var _im := ImmediateMesh.new()
var rng := RandomNumberGenerator.new()
var night := false


func _ready() -> void:
	rng.seed = 1937
	var soft := _soft_texture()
	_smoke = _cards(soft, false)
	_glow = _cards(soft, true)
	_lines = MeshInstance3D.new()
	_lines.mesh = _im
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	lm.no_depth_test = false
	_lines.material_override = lm
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lines)


static func _soft_texture() -> Texture2D:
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


func _cards(tex: Texture2D, add: bool) -> MultiMeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = q
	mm.instance_count = MOST
	mm.visible_instance_count = 0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3(-20000, -2000, -20000), Vector3(60000, 8000, 60000))
	add_child(n)
	return n


## A puff of smoke, dust or thrown earth. `acc` pulls it all the time (gravity for earth flung up, the wind for smoke);
## `wait` seconds pass before it shows.
## `solid`: it stays thick most of its life (earth thrown up) instead of thinning out from the start.
func puff(at: Vector3, vel: Vector3, size: float, grow: float, life: float, col: Color, drag := 1.6, acc := Vector3.ZERO, wait := 0.0, solid := false) -> void:
	if _puffs.size() >= MOST:
		_puffs.pop_front()
	_puffs.append({"at": at, "vel": vel, "size": size, "grow": grow, "life": life, "age": -wait, "col": col, "drag": drag, "acc": acc, "solid": solid})


func flash(at: Vector3, size: float, life: float, col: Color) -> void:
	if _flashes.size() >= MOST:
		_flashes.pop_front()
	_flashes.append({"at": at, "size": size, "life": life, "age": 0.0, "col": col})


## One shot: a flash at the muzzle, a streak of light that flies to where it lands, a little smoke.
func shot(from: Vector3, to: Vector3, big := false, delay := 0.0) -> void:
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(shot.bind(from, to, big, 0.0))
		return
	var k := 1.6 if night else 1.0
	flash(from, (18.0 if big else 12.0) * k, 0.09, Color(1.0, 0.78, 0.4, 1.0))
	flash(from, (7.0 if big else 5.0) * k, 0.05, Color(1.0, 0.95, 0.8, 1.0))
	var life := clampf(from.distance_to(to) / 1400.0, 0.08, 0.35)
	_tracers.append({"from": from, "to": to, "age": 0.0, "life": life, "col": Color(1.0, 0.85, 0.5, 1.0)})
	puff(from + Vector3(0, 1, 0), Vector3(rng.randf_range(-3, 3), 7, rng.randf_range(-3, 3)), 5.0, 14.0, 1.3, Color(0.85, 0.84, 0.8, 0.45))
	# where it lands: a spurt of dust
	get_tree().create_timer(life).timeout.connect(func() -> void:
		puff(to + Vector3(rng.randf_range(-4, 4), -3, rng.randf_range(-4, 4)), Vector3(0, 10, 0), 4.0, 9.0, 0.6, Color(0.55, 0.47, 0.36, 0.5)))


## A shell or a bomb bursting: a flash, a ring of dust, a column of smoke and earth; the screen shakes.
func blast(at: Vector3, size: float, delay := 0.0) -> void:
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(blast.bind(at, size, 0.0))
		return
	flash(at + Vector3(0, size * 0.3, 0), size * 3.2, 0.18, Color(1.0, 0.72, 0.35, 1.0))
	flash(at + Vector3(0, size * 0.2, 0), size * 1.6, 0.4, Color(1.0, 0.55, 0.2, 0.9))
	for i in 18:
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		puff(at + out * rng.randf_range(0, size * 0.3) + Vector3(0, size * 0.2, 0), out * rng.randf_range(30, 70) + Vector3(0, rng.randf_range(4, 20), 0),
				size * 0.45, size * 0.7, rng.randf_range(1.2, 2.2), Color(0.5, 0.43, 0.34, 0.75))
	for i in 12:
		puff(at + Vector3(rng.randf_range(-8, 8), size * (0.3 + i * 0.14), rng.randf_range(-8, 8)), Vector3(rng.randf_range(-6, 6), rng.randf_range(30, 75), rng.randf_range(-6, 6)),
				size * 0.6, size * 1.3, rng.randf_range(2.4, 4.2), Color(0.28, 0.26, 0.24, 0.85).lerp(Color(0.45, 0.4, 0.33, 0.75), rng.randf()))
	shake.emit(size / 12.0)


## Dust kicked up on a cell, for digging in and laying mines.
func dust(at: Vector3) -> void:
	for i in 8:
		puff(at + Vector3(rng.randf_range(-40, 40), 2, rng.randf_range(-40, 40)), Vector3(rng.randf_range(-8, 8), rng.randf_range(6, 16), rng.randf_range(-8, 8)), 10, 22, 1.4, Color(0.58, 0.51, 0.4, 0.55))


## The men lost, rising over the unit: red for the Japanese, blue-grey for the Chinese side.
func loss(at: Vector3, n: int, side: String, font: Font, word := "") -> void:
	if n <= 0 and word == "":
		return
	var l := Label3D.new()
	l.font = font
	l.text = ("-%d" % n if n > 0 else "") + ("　" + word if word != "" else "")
	l.font_size = 52
	l.outline_size = 14
	l.pixel_size = 0.0004
	l.fixed_size = true
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 12
	l.outline_render_priority = 11
	l.modulate = Color(1.0, 0.62, 0.52) if side == "JP" else Color(0.62, 0.8, 1.0)
	l.outline_modulate = Color(0.12, 0.05, 0.04)
	l.position = at
	add_child(l)
	var t := l.create_tween()
	t.tween_property(l, "position", at + Vector3(0, 60, 0), 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(l, "modulate:a", 0.0, 0.6).set_delay(1.1)
	t.tween_callback(l.queue_free)


func busy() -> bool:
	return not (_puffs.is_empty() and _flashes.is_empty() and _tracers.is_empty())


func _process(dt: float) -> void:
	if cam == null:
		return
	var face := cam.global_transform.basis
	# smoke and dust
	var keep: Array[Dictionary] = []
	for p in _puffs:
		if p["age"] < 0.0:
			p["age"] = minf(0.0, p["age"] + dt)
			keep.append(p)
			continue
		p["age"] += dt
		if p["age"] < p["life"]:
			p["at"] += p["vel"] * dt
			p["vel"] += (p["acc"] as Vector3) * dt
			p["vel"] *= 1.0 - minf(1.0, dt * float(p["drag"]))
			keep.append(p)
	_puffs = keep
	var mm := _smoke.multimesh
	mm.visible_instance_count = _puffs.size()
	for i in _puffs.size():
		var p := _puffs[i]
		var k: float = maxf(0.0, p["age"]) / p["life"]
		var s: float = p["size"] + p["grow"] * k if p["age"] > 0.0 else 0.0
		mm.set_instance_transform(i, Transform3D(face.scaled(Vector3(s, s, s)), p["at"]))
		var c: Color = p["col"]
		c.a *= (1.0 - k * k if p["solid"] else 1.0 - k) * minf(1.0, p["age"] * 10.0)
		if night:
			c = Color(c.r * 0.45, c.g * 0.5, c.b * 0.62, c.a)
		mm.set_instance_color(i, c)
	# flashes
	var lit: Array[Dictionary] = []
	for f in _flashes:
		f["age"] += dt
		if f["age"] < f["life"]:
			lit.append(f)
	_flashes = lit
	var gm := _glow.multimesh
	gm.visible_instance_count = _flashes.size()
	for i in _flashes.size():
		var f := _flashes[i]
		var k: float = f["age"] / f["life"]
		var s: float = f["size"] * (0.7 + 0.5 * k)
		gm.set_instance_transform(i, Transform3D(face.scaled(Vector3(s, s, s)), f["at"]))
		var c: Color = f["col"]
		c.a *= 1.0 - k
		gm.set_instance_color(i, c)
	# tracers
	_im.clear_surfaces()
	var flying: Array[Dictionary] = []
	for t in _tracers:
		t["age"] += dt
		if t["age"] < t["life"]:
			flying.append(t)
	_tracers = flying
	if _tracers.is_empty():
		return
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var eye := cam.global_position
	for t in _tracers:
		var k: float = t["age"] / t["life"]
		var a: Vector3 = (t["from"] as Vector3).lerp(t["to"], clampf(k - 0.25, 0.0, 1.0))
		var b: Vector3 = (t["from"] as Vector3).lerp(t["to"], clampf(k + 0.05, 0.0, 1.0))
		var w := maxf(1.4, eye.distance_to(b) * 0.0024)
		var side := (b - a).cross(eye - b).normalized() * w
		var c: Color = t["col"]
		var c0 := Color(c.r, c.g, c.b, 0.0)
		_im.surface_set_color(c0)
		_im.surface_add_vertex(a - side)
		_im.surface_set_color(c)
		_im.surface_add_vertex(b - side)
		_im.surface_add_vertex(b + side)
		_im.surface_set_color(c0)
		_im.surface_add_vertex(a - side)
		_im.surface_set_color(c)
		_im.surface_add_vertex(b + side)
		_im.surface_set_color(c0)
		_im.surface_add_vertex(a + side)
	_im.surface_end()
