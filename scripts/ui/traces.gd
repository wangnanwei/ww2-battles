class_name Traces
extends Node2D
## What days of fighting leave on the ground: craters and burnt patches where shells fell and men fought,
## smoke that keeps rising from what was hit hard, fires that glow there at night, and flares over the front.
## Only a picture: the rules never read it, and its chance comes from its own dice.

const SMOKE_FROM := 2         ## shells on a cell before it keeps smoking
const PUFFS := 7              ## puffs in one column of smoke
const WIND := Vector2(0.55, -1.0)     ## smoke rises and leans with a light wind from the west
const GLOW := Color(1.95, 1.6, 1.2)   ## fires and flares at night: brighter and warmer against the blue of the moonlit map

var state: BattleState
var flashes := true           ## the player's setting; without it the flares do not flicker
var fought: Dictionary[Vector2i, int] = {}     ## cells where an attack was fought, how often; kept in saved games
var _marks: Dictionary[Vector2i, Array] = {}   ## cell -> [node, weight painted]
var _ground := Node2D.new()   ## craters and burns, each cell a node painted once
var _air := Node2D.new()      ## smoke, fire and flares, painted every frame while any is in view
var _smoke: Array[Texture2D] = []
var _glow: Texture2D = preload("res://assets/glow.png")
var _add := CanvasItemMaterial.new()
var _light := Node2D.new()    ## the added light of fires and flares
var _view := Rect2()
var _night := 0.0             ## 0 by day, 1 at night; eased over a second
var _night_goal := 0.0
var _flares: Array[Dictionary] = []
var _next_flare := 2.0
var _t := 0.0
var _dice := RandomNumberGenerator.new()


func _init() -> void:
	for i in 4:
		_smoke.append(load("res://assets/smoke%d.png" % i))
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	add_child(_ground)
	add_child(_air)
	_light.material = _add
	add_child(_light)
	_air.draw.connect(_paint_air)
	_light.draw.connect(_paint_light)
	_dice.randomize()


## An event of the battle; attacks leave their marks where they were fought.
func note(e: Dictionary) -> void:
	if e.get("k", "") == "attack" and e.has("at"):
		var c: Vector2i = e["at"]
		fought[c] = fought.get(c, 0) + 1


func to_list() -> Array:
	var l := []
	for c in fought:
		l.append([c.x, c.y, fought[c]])
	return l


func from_list(l: Variant) -> void:
	fought.clear()
	if l is Array:
		for h: Variant in l:
			if h is Array and h.size() == 3:
				fought[Vector2i(int(h[0]), int(h[1]))] = int(h[2])


func show_view(view: Rect2) -> void:
	_view = view.grow(state.map.radius * 3.0)


## Brings the marks up to date with the battle; `night` is whether the dark has fallen.
func refresh(night: bool) -> void:
	_night_goal = 1.0 if night else 0.0
	var now := {}
	for c in state.shelled:
		now[c] = state.shelled[c] * 2
	for c in fought:
		now[c] = now.get(c, 0) + fought[c]
	for c: Vector2i in _marks.keys():
		if not now.has(c):
			_marks[c][0].queue_free()
			_marks.erase(c)
	for c: Vector2i in now:
		var w: int = mini(now[c], 12)
		if _marks.has(c) and _marks[c][1] == w:
			continue
		if _marks.has(c):
			_marks[c][0].queue_free()
		var n := Node2D.new()
		n.draw.connect(_paint_ground.bind(n, c, w))
		_ground.add_child(n)
		_marks[c] = [n, w]


## Craters where shells fell, trampled and burnt earth where men fought; more of both as the days go by.
func _paint_ground(n: Node2D, c: Vector2i, w: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = c.x * 7919 + c.y * 104729
	var o := state.map.center(c)
	var big := state.map.radius
	for i in 2 + w:          # burnt and trampled earth: soft, uneven patches
		var p := o + Vector2.from_angle(r.randf() * TAU) * sqrt(r.randf()) * big * 0.75
		var s := Vector2(r.randf_range(0.22, 0.5), r.randf_range(0.12, 0.3)) * big
		n.draw_set_transform(p, r.randf() * TAU)
		n.draw_texture_rect(_smoke[r.randi() % 4], Rect2(-s, s * 2.0), false, Color(0.10, 0.08, 0.06, 0.16 + 0.02 * w))
	n.draw_set_transform(Vector2.ZERO)
	var holes: int = state.shelled.get(c, 0) * 2
	for i in mini(holes, 14):        # craters: a dark bowl and a pale rim of thrown earth
		var p := o + Vector2.from_angle(r.randf() * TAU) * sqrt(r.randf()) * big * 0.8
		var s := big * r.randf_range(0.022, 0.05)
		n.draw_circle(p + Vector2(s * 0.15, s * 0.2), s * 1.5, Color(0.50, 0.45, 0.36, 0.22))
		n.draw_circle(p, s, Color(0.13, 0.11, 0.08, 0.42))


func _process(delta: float) -> void:
	if state == null:
		return
	_t += delta
	_night = move_toward(_night, _night_goal, delta)
	_light.modulate = Color.WHITE.lerp(GLOW, _night)
	if _night > 0.0 and state.phase != BattleState.Phase.DEPLOY:
		_next_flare -= delta
		if _next_flare <= 0.0:
			_next_flare = _dice.randf_range(2.5, 6.0)
			_launch()
	for f in _flares:
		f["t"] += delta
	_flares = _flares.filter(func(f: Dictionary) -> bool: return f["t"] < f["life"])
	if not _burning().is_empty() or not _flares.is_empty():
		_air.queue_redraw()
		_light.queue_redraw()


## Cells that smoke, as [cell, strength 0..1]: those shelled again and again, ruins most of all.
func _burning() -> Array:
	var l := []
	for c in state.shelled:
		var n: int = state.shelled[c]
		if n >= SMOKE_FROM and _view.has_point(state.map.center(c)):
			l.append([c, clampf((n - 1) / 4.0, 0.25, 1.0) if not state.is_ruin(c) else 1.0])
	return l


func _paint_air() -> void:
	var big := state.map.radius
	for b: Array in _burning():
		var c: Vector2i = b[0]
		var k: float = b[1]
		var base := state.map.center(c) + Vector2(fmod(c.x * 37.0, 60.0) - 30.0, fmod(c.y * 53.0, 50.0) - 25.0)
		var speed := 0.045 + fmod(c.x * 0.013 + c.y * 0.007, 0.02)
		for i in PUFFS:
			var u := fmod(_t * speed + float(i) / PUFFS + c.x * 0.31, 1.0)        # 0 born .. 1 gone
			var p := base + WIND * big * (1.6 + 1.4 * k) * u + Vector2(sin(_t * 0.4 + i * 1.7) * big * 0.08 * u, 0.0)
			var s := big * (0.22 + 0.75 * u) * (0.6 + 0.4 * k)
			var a := minf(u * 6.0, 1.0) * pow(1.0 - u, 1.4) * minf(0.6 + 0.5 * k, 0.95)
			var tone := lerpf(0.24, 0.10, _night)
			var col := Color(tone, tone * 0.93, tone * 0.85, a)
			if _night > 0.0:         # the fire below lights the lowest smoke
				col = col.lerp(Color(0.55, 0.26, 0.10, a), _night * k * maxf(0.0, 1.0 - u * 2.5) * 0.6)
			_air.draw_set_transform(p, i * 1.3 + _t * 0.03)
			_air.draw_texture_rect(_smoke[(i + c.x) % 4], Rect2(-Vector2.ONE * s, Vector2.ONE * s * 2.0), false, col)
	_air.draw_set_transform(Vector2.ZERO)
	for f in _flares:       # the flare itself and its thin trail
		var at := _flare_at(f)
		for j in 5:
			var q: Vector2 = at + Vector2(0, -big * 0.25 * (j + 1))
			_air.draw_texture_rect(_smoke[j % 4], Rect2(q - Vector2.ONE * big * 0.12 * (j + 1), Vector2.ONE * big * 0.24 * (j + 1)), false, Color(0.75, 0.75, 0.72, 0.08 * _flare_power(f)))


## Light is added on top of the darkened map, so fires and flares stay bright at night.
func _paint_light() -> void:
	if _night <= 0.0:
		return
	var big := state.map.radius
	for b: Array in _burning():
		var c: Vector2i = b[0]
		var k: float = b[1]
		var o := state.map.center(c)
		var flick := 0.8 + 0.2 * sin(_t * 7.0 + c.x) * sin(_t * 4.3 + c.y)
		var r := big * (0.7 + 0.6 * k)
		_light.draw_texture_rect(_glow, Rect2(o - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, Color(1.0, 0.42, 0.12, 0.55 * k * flick * _night))
		r *= 0.35
		_light.draw_texture_rect(_glow, Rect2(o - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, Color(1.0, 0.75, 0.35, 0.7 * k * flick * _night))
	for f in _flares:
		var at := _flare_at(f)
		var p := _flare_power(f) * _night
		var ground: Vector2 = f["p"]
		var r := big * 3.6
		_light.draw_texture_rect(_glow, Rect2(ground - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, Color(0.95, 0.92, 0.80, 0.6 * p))
		r = big * 1.6
		_light.draw_texture_rect(_glow, Rect2(ground - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, Color(0.9, 0.9, 0.8, 0.35 * p))
		r = big * 0.35
		_light.draw_texture_rect(_glow, Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, Color(1.0, 1.0, 0.92, p))
		r = big * 0.1
		_light.draw_texture_rect(_glow, Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, Color(1.0, 1.0, 1.0, p))


## A flare goes up over the front where the two sides touch: a cell of ours beside one of theirs, in view.
func _launch() -> void:
	var front: Array[Vector2] = []
	for u in state.side_units(BattleState.PLAYER):
		if u.cell == HexMap.NONE or u.cell.x < 0:
			continue
		var at := state.map.center(u.cell)
		if not _view.has_point(at):
			continue
		for n in state.map.neighbors(u.cell):
			var o := state.unit_at(n)
			if o and o.side != BattleState.PLAYER:
				front.append((at + state.map.center(n)) * 0.5)
				break
	if front.is_empty() or _flares.size() >= 3:
		return
	var p := front[_dice.randi() % front.size()] + Vector2(_dice.randf_range(-1, 1), _dice.randf_range(-1, 1)) * state.map.radius * 0.6
	_flares.append({"p": p, "t": 0.0, "life": _dice.randf_range(6.0, 8.0), "sway": _dice.randf_range(0, TAU)})


## Where the flare hangs: shot up fast, then sinking slowly under its little parachute, drifting with the wind.
func _flare_at(f: Dictionary) -> Vector2:
	var t: float = f["t"]
	var life: float = f["life"]
	var big := state.map.radius
	var h := big * 2.6 * minf(t / 0.6, 1.0) - big * 1.7 * maxf(0.0, (t - 0.6) / (life - 0.6))
	return f["p"] + Vector2(sin(t * 0.9 + f["sway"]) * big * 0.15 + t * big * 0.06, -h)


func _flare_power(f: Dictionary) -> float:
	var t: float = f["t"]
	var p := minf((t - 0.4) / 0.6, 1.0) * minf((f["life"] - t) / 1.5, 1.0)
	if flashes:
		p *= 0.85 + 0.15 * sin(t * 23.0 + f["sway"]) * sin(t * 9.0)
	return clampf(p, 0.0, 1.0)
