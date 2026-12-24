class_name Fx
extends Node2D
## All shooting and explosion effects. Everything is drawn from code; no video or sprite sheets.
## Three stacked layers: ground marks, solid particles (smoke, debris), light (flashes, tracers).

signal shake(amount: float)

const WIND := Vector2(16, -9)

class Layer extends Node2D:
	var painter: Callable
	func _draw() -> void:
		painter.call(self)

var _marks: Array[Dictionary] = []
var _solid: Array[Dictionary] = []
var _light: Array[Dictionary] = []
var _shots: Array[Dictionary] = []
var _smoke: Array[Texture2D] = []
var _flames: Array[Texture2D] = []
var _glow: Texture2D = preload("res://assets/glow.png")
var _sounds: Dictionary = {}
var _layers: Array[Layer] = []
var ground: Layer
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 1937
	for i in 4:
		_smoke.append(load("res://assets/smoke%d.png" % i))
	for i in 3:
		_flames.append(load("res://assets/flame%d.png" % i))
	for s in ["rifle1", "rifle2", "mg", "tank", "howitzer", "naval", "explosion", "splash", "whistle", "ping", "engine"]:
		_sounds[s] = load("res://assets/audio/%s.wav" % s)
	ground = Layer.new()
	ground.painter = _paint_marks
	var solid := Layer.new()
	solid.painter = _paint_solid
	var light := Layer.new()
	light.painter = _paint_light
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	light.material = add
	add_child(solid)
	add_child(light)
	_layers = [ground, solid, light]


func sound(sound_name: String, volume_db := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = _sounds[sound_name]
	p.volume_db = volume_db
	p.pitch_scale = pitch * rng.randf_range(0.95, 1.05)
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _r(a: float, b: float) -> float:
	return rng.randf_range(a, b)


func puff(pos: Vector2, vel: Vector2, r0: float, r1: float, life: float, color: Color, delay := 0.0) -> void:
	_solid.append({k = "puff", p = pos, v = vel, r0 = r0, r1 = r1, t = -delay, life = life, c = color,
		tex = _smoke[rng.randi() % 4], a = _r(0, TAU), w = _r(-0.5, 0.5)})


func debris(pos: Vector2, count: int, speed: float, color: Color, size := 4.0) -> void:
	for i in count:
		var a := _r(-PI * 0.94, -PI * 0.06)
		_solid.append({k = "chunk", p = pos, v = Vector2.from_angle(a) * _r(0.3, 1.0) * speed, t = 0.0,
			life = _r(0.7, 1.4), c = color.darkened(_r(0, 0.45)), s = _r(0.5, 1.0) * size, a = _r(0, TAU), w = _r(-12, 12),
			floor = pos.y + _r(-4, 26)})


func flash(pos: Vector2, radius: float, life: float, color := Color(1.0, 0.72, 0.32)) -> void:
	_light.append({k = "glow", p = pos, r = radius, t = 0.0, life = life, c = color})


## Star-shaped flame at the end of a barrel.
func muzzle(pos: Vector2, dir: Vector2, size: float, smoke := 5) -> void:
	_light.append({k = "flame", p = pos, d = dir, s = size, t = 0.0, life = 0.05 + size * 0.0007, tex = _flames[rng.randi() % 3], flip = 1.0 if rng.randf() < 0.5 else -1.0})
	flash(pos + dir * size * 0.4, size * 1.9, 0.08 + size * 0.0012, Color(1.0, 0.62, 0.28) * 0.75)
	for i in smoke:
		var spread := dir.rotated(_r(-0.32, 0.32))
		puff(pos + spread * _r(0, size * 0.7), spread * size * _r(0.5, 2.4) + WIND, size * 0.14, size * _r(0.45, 0.85),
			_r(0.7, 1.5) + size * 0.006, Color(0.66, 0.64, 0.6, 0.6), 0.02 * i)
	if size > 50.0:   # blast kicks dust off the ground
		for i in smoke:
			var side := Vector2(_r(-1, 1), _r(-0.12, 0.2))
			puff(pos + Vector2(_r(-20, 20), size * 0.55), side * size * 1.7, size * 0.12, size * 0.6, _r(0.6, 1.1), Color(0.55, 0.5, 0.4, 0.45))


## Rifle or machine-gun bullet with a dust hit at the far end.
func tracer(from: Vector2, to: Vector2, bright := 1.0, on_armor := false) -> void:
	_shots.append({k = "bullet", a = from, b = to, t = 0.0, life = from.distance_to(to) / 3000.0, bright = bright, armor = on_armor})


## Tank or field-gun shell. arc = height of the curve in pixels, 0 is a flat shot.
func shell(from: Vector2, to: Vector2, time: float, arc: float, size: float, done: Callable) -> void:
	_shots.append({k = "shell", a = from, b = to, t = 0.0, life = time, arc = arc, s = size, done = done, trail = 0.0})


func explosion(pos: Vector2, size: float, dirt := Color(0.42, 0.34, 0.22), scorch := true) -> void:
	flash(pos, size * 2.5, 0.2, Color(1.0, 0.55, 0.22) * 0.8)
	flash(pos, size * 0.9, 0.1, Color(1, 0.9, 0.72))
	for i in 16:   # jets of earth thrown up by the blast
		var up := Vector2.from_angle(-PI * 0.5 + _r(-0.62, 0.62) * _r(0.4, 1.0))
		_solid.append({k = "jet", p = pos + Vector2(_r(-0.25, 0.25) * size, 0), v = up * size * _r(2.6, 6.2), t = 0.0, life = _r(0.75, 1.35),
			c = dirt.darkened(_r(0.25, 0.65)), r0 = size * 0.1, r1 = size * _r(0.24, 0.42), tex = _smoke[rng.randi() % 4]})
	for i in 7:
		var d := Vector2.from_angle(_r(-PI, 0)) * Vector2(1, 0.8)
		_light.append({k = "fire", p = pos + d * size * 0.15, v = d * size * _r(0.8, 2.2), r = size * _r(0.22, 0.42), t = 0.0, life = _r(0.14, 0.34)})
	for i in 13:
		var d := Vector2.from_angle(_r(-PI * 0.95, -PI * 0.05))
		puff(pos + d * size * _r(0, 0.4), d * size * _r(0.5, 1.9) + WIND, size * 0.22, size * _r(0.6, 1.05), _r(1.6, 3.4),
			Color(0.16, 0.15, 0.14, 0.85).lerp(Color(dirt.darkened(0.3), 0.8), rng.randf()), _r(0, 0.09))
	for i in 7:
		puff(pos + Vector2(0, size * 0.12), Vector2(_r(-1, 1) * size * 2.6, _r(-14, 8)), size * 0.15, size * 0.65, _r(0.7, 1.3), Color(0.5, 0.45, 0.35, 0.5))
	debris(pos, int(size * 0.4), size * 5.4, dirt.darkened(0.2), 1.4 + size * 0.022)
	if scorch:
		_marks.append({p = pos + Vector2(0, size * 0.1), r = size * 0.8, a = _r(0, TAU)})
	shake.emit(size * 0.06)


func splash(pos: Vector2, size: float) -> void:
	for i in 60:
		var x := _r(-1, 1)
		_solid.append({k = "drop", p = pos + Vector2(x * size * 0.25, 0), v = Vector2(x * size * 1.3, -size * _r(3.0, 7.5) * (1.1 - absf(x) * 0.6)),
			t = 0.0, life = _r(0.7, 1.35), c = Color(0.78, 0.84, 0.85, 0.85), s = _r(1.2, 3.2) * size / 60.0, floor = pos.y + 6})
	for i in 9:
		puff(pos + Vector2(_r(-0.2, 0.2) * size, -size * 0.16 * i), Vector2(_r(-14, 14), -size * _r(0.7, 1.5)), size * 0.2, size * 0.55, _r(0.7, 1.2), Color(0.8, 0.86, 0.88, 0.75))
	for i in 3:
		_light.append({k = "ripple", p = pos, r = size * (1.4 + i * 0.7), t = -0.13 * i, life = 1.1, c = Color(0.8, 0.95, 1, 0.4)})


func burn(pos: Vector2, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		flash(pos + Vector2(_r(-16, 16), _r(-8, 4)), _r(38, 62), 0.16, Color(1, 0.5, 0.14))
		_light.append({k = "fire", p = pos + Vector2(_r(-22, 22), 0), v = Vector2(_r(-8, 8), _r(-85, -45)), r = _r(12, 23), t = 0.0, life = _r(0.3, 0.55)})
		puff(pos + Vector2(_r(-12, 12), -20), Vector2(_r(6, 30), _r(-85, -55)), 12, _r(40, 62), _r(1.5, 2.4), Color(0.12, 0.11, 0.1, 0.62))
		await get_tree().create_timer(0.07).timeout
		t += 0.07


func number(pos: Vector2, text: String) -> void:
	_solid.append({k = "text", p = pos, v = Vector2(0, -20), t = 0.0, life = 1.7, text = text})


func _process(dt: float) -> void:
	for list: Array in [_solid, _light]:
		for e: Dictionary in list:
			e.t += dt
			if e.t < 0.0 or not e.has("v"):
				continue
			match e.k:
				"jet":
					e.v.y += 430.0 * dt
					e.v *= pow(0.3, dt)
					e.p += e.v * dt
				"chunk", "drop":
					e.v.y += 620.0 * dt
					e.p += e.v * dt
					if e.p.y > e.floor and e.v.y > 0:
						e.p.y = e.floor
						e.v = e.v * Vector2(0.4, -0.25)
				_:
					e.v *= pow(0.12 if e.k == "puff" else 0.3, dt)
					if e.k == "puff":
						e.v += WIND * dt * 1.6
					e.p += e.v * dt
	_solid = _solid.filter(func(e: Dictionary) -> bool: return e.t < e.life)
	_light = _light.filter(func(e: Dictionary) -> bool: return e.t < e.life)
	var landed: Array[Dictionary] = []
	for s in _shots:
		s.t += dt
		if s.k == "shell" and s.arc > 0.0:
			s.trail += dt
			if s.trail > 0.028:
				s.trail = 0.0
				puff(_shell_pos(s, s.t / s.life), Vector2.ZERO, s.s * 0.6, s.s * 1.7, 0.5, Color(0.9, 0.88, 0.82, 0.3))
		if s.t >= s.life:
			landed.append(s)
	for s in landed:
		_shots.erase(s)
		if s.k == "bullet":
			if s.armor:
				flash(s.b, 26, 0.09, Color(1, 0.86, 0.5))
				debris(s.b, 3, 190, Color(1, 0.8, 0.4), 2.0)
				if rng.randf() < 0.4: sound("ping", -16)
			else:
				puff(s.b, Vector2(_r(-18, 18), _r(-55, -25)), 3, _r(10, 17), 0.5, Color(0.72, 0.63, 0.45, 0.75))
		else:
			(s.done as Callable).call()
	for l in _layers:
		l.queue_redraw()


func _shell_pos(s: Dictionary, u: float) -> Vector2:
	u = clampf(u, 0, 1)
	return (s.a as Vector2).lerp(s.b, u) - Vector2(0, 4.0 * s.arc * u * (1.0 - u))


func _paint_marks(n: Node2D) -> void:
	for m in _marks:
		n.draw_set_transform(m.p, 0, Vector2(1, 0.55))
		for i in 7:
			var o: Vector2 = Vector2.from_angle(m.a + i * TAU / 7) * m.r * 0.42
			n.draw_texture_rect(_smoke[i % 4], Rect2(o - Vector2.ONE * m.r * 0.6, Vector2.ONE * m.r * 1.2), false, Color(0.13, 0.11, 0.08, 0.5))
		n.draw_circle(Vector2.ZERO, m.r * 0.3, Color(0.1, 0.08, 0.06, 0.65))
	n.draw_set_transform(Vector2.ZERO)
	for s in _shots:   # shadow of flying shells on the ground
		if s.k == "shell" and s.arc > 0.0:
			var u: float = clampf(s.t / s.life, 0, 1)
			n.draw_set_transform((s.a as Vector2).lerp(s.b, u) + Vector2(0, 14), 0, Vector2(1, 0.4))
			n.draw_circle(Vector2.ZERO, s.s * 1.5, Color(0, 0, 0, 0.28))
	n.draw_set_transform(Vector2.ZERO)


func _paint_solid(n: Node2D) -> void:
	for e in _solid:
		if e.t < 0.0:
			continue
		var u: float = e.t / e.life
		match e.k:
			"puff":
				var r: float = lerpf(e.r0, e.r1, 1.0 - pow(1.0 - u, 2.4))
				var c: Color = e.c
				c.a *= minf(u * 14.0, 1.0) * pow(1.0 - u, 1.3)
				n.draw_set_transform(e.p, e.a + e.w * e.t)
				n.draw_texture_rect(e.tex, Rect2(-r, -r, r * 2, r * 2), false, c)
			"jet":
				var r: float = lerpf(e.r0, e.r1, sqrt(u))
				n.draw_set_transform(e.p, (e.v as Vector2).angle(), Vector2(2.3 - u, 0.75 + u * 0.5))
				n.draw_texture_rect(e.tex, Rect2(-r, -r, r * 2, r * 2), false, Color(e.c, 0.95 * pow(1.0 - u, 1.2)))
			"chunk":
				n.draw_set_transform(e.p, e.a + e.w * e.t)
				n.draw_rect(Rect2(-e.s, -e.s * 0.6, e.s * 2, e.s * 1.2), Color(e.c, minf(1.0, (1.0 - u) * 4.0)))
			"drop":
				n.draw_set_transform(e.p)
				n.draw_circle(Vector2.ZERO, e.s * (1.0 - u * 0.5), Color(e.c, e.c.a * (1.0 - u)))
			"text":
				n.draw_set_transform(e.p)
				var f: Font = get_meta("font")
				var a := minf(1.0, (1.0 - u) * 3.0)
				n.draw_string_outline(f, Vector2(-200, 0), e.text, HORIZONTAL_ALIGNMENT_CENTER, 400, 27, 6, Color(0.08, 0.06, 0.05, a))
				n.draw_string(f, Vector2(-200, 0), e.text, HORIZONTAL_ALIGNMENT_CENTER, 400, 27, Color(0.93, 0.88, 0.78, a))
	n.draw_set_transform(Vector2.ZERO)
	for s in _shots:
		if s.k == "shell":
			var u: float = s.t / s.life
			var p := _shell_pos(s, u)
			var d := (_shell_pos(s, u + 0.02) - p).normalized()
			n.draw_line(p - d * s.s * 1.5, p + d * s.s * 1.5, Color(0.16, 0.15, 0.13), s.s)


func _paint_light(n: Node2D) -> void:
	for e in _light:
		if e.t < 0.0:
			continue
		var u: float = e.t / e.life
		match e.k:
			"glow":
				var r: float = e.r * (0.75 + 0.25 * u)
				n.draw_texture_rect(_glow, Rect2(e.p - Vector2.ONE * r, Vector2.ONE * r * 2), false, Color(e.c, 0.85 * pow(1.0 - u, 1.6)))
			"fire":
				var r: float = e.r * (0.7 + u * 0.7)
				var c := Color(1, 0.78, 0.34).lerp(Color(0.85, 0.2, 0.04), u)
				n.draw_texture_rect(_glow, Rect2(e.p - Vector2.ONE * r, Vector2.ONE * r * 2), false, Color(c, 1.0 - u))
				n.draw_texture_rect(_glow, Rect2(e.p - Vector2.ONE * r * 0.5, Vector2.ONE * r), false, Color(1, 0.9, 0.6, 0.8 * (1.0 - u)))
			"flame":
				var s: float = e.s * (1.15 + 0.35 * u)
				n.draw_set_transform(e.p, (e.d as Vector2).angle(), Vector2(1, e.flip))
				n.draw_texture_rect(e.tex, Rect2(-2, -s * 0.36, s * 1.3, s * 0.72), false, Color(1, 1, 1, 1.0 - u * 0.8))
				n.draw_set_transform(Vector2.ZERO)
			"ring", "ripple":
				var r: float = e.r * (1.0 - pow(1.0 - u, 2.0))
				n.draw_set_transform(e.p, 0, Vector2(1, 0.5 if e.k == "ring" else 0.35))
				n.draw_arc(Vector2.ZERO, r, 0, TAU, 40, Color(e.c, e.c.a * 0.5 * (1.0 - u)), 2.0, true)
				n.draw_set_transform(Vector2.ZERO)
	for s in _shots:
		if s.k == "bullet":
			var d: Vector2 = ((s.b as Vector2) - s.a).normalized()
			var p: Vector2 = (s.a as Vector2).lerp(s.b, clampf(s.t / s.life, 0, 1))
			n.draw_line(p - d * 46, p, Color(1, 0.62, 0.25, 0.35 * s.bright), 2.6, true)
			n.draw_line(p - d * 26, p, Color(1, 0.88, 0.62, 0.85 * s.bright), 1.2, true)
		elif s.arc == 0.0:
			var p := _shell_pos(s, s.t / s.life)
			var d: Vector2 = ((s.b as Vector2) - s.a).normalized()
			n.draw_line(p - d * 74, p, Color(1, 0.6, 0.22, 0.6), 3.2, true)
