extends "res://tests/looks_flow.gd"
## Mock-ups for the user's question "units look like army chess; make them read as great hosts of men".
## Not a test: draws three ways of showing a unit on the real map with the game's own soldier pictures, and saves pictures.
## SHOTS=folder xvfb-run ... godot -s tests/mock_masses.gd

var _flags := {"CN": preload("res://assets/flag_cn.png"), "JP": preload("res://assets/flag_jp.png")}
var _layer: Node2D


func _tex(side: String, kind: String) -> Texture2D:
	return load("res://assets/units/%s_%s.png" % ["cn" if side == "CN" else "jp", kind])


func _man(n: Node2D, t: Texture2D, at: Vector2, h: float, flip: bool) -> void:
	var sp := Sprite2D.new()
	sp.texture = t
	var k := h / t.get_height()
	sp.scale = Vector2(-k if flip else k, k)
	sp.position = at - Vector2(0, h * 0.5)
	n.add_child(sp)


func _flag(n: Node2D, side: String, at: Vector2, pole: float) -> void:
	var f := Node2D.new()
	n.add_child(f)
	var tex: Texture2D = _flags[side]
	f.draw.connect(func() -> void:
		f.draw_line(at, at - Vector2(0, pole), Color("1d1a16"), 3.0, true)
		var w := pole * 0.55
		f.draw_texture_rect(tex, Rect2(at - Vector2(0, pole), Vector2(w, w * tex.get_height() / tex.get_width())), false))


var _side := "CN"


func _shadow(n: Node2D, at: Vector2, size: Vector2) -> void:
	var f := Node2D.new()
	n.add_child(f)
	var tint := Color(0.15, 0.3, 0.55) if _side == "CN" else Color(0.6, 0.15, 0.12)
	f.draw.connect(func() -> void:
		for i in 6:
			f.draw_set_transform(at, 0, Vector2(1.0, size.y / size.x))
			f.draw_circle(Vector2.ZERO, size.x * (1.0 - i * 0.08), Color(tint.darkened(0.6), 0.07)))


func _label(n: Node2D, u: BattleUnit, at: Vector2) -> void:
	var f := Node2D.new()
	n.add_child(f)
	f.z_index = 5
	f.draw.connect(func() -> void:
		var t := "%s %d" % [u.name, u.strength]
		var w: float = s.font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 16
		f.draw_rect(Rect2(at - Vector2(w * 0.5, 0), Vector2(w, 34)), Color("1a1815") if u.side == "CN" else Color("3a1512"))
		f.draw_rect(Rect2(at - Vector2(w * 0.5, 0), Vector2(6, 34)), Color("3d6ea8") if u.side == "CN" else Color("b23a2e"))
		f.draw_string(s.font, at + Vector2(-w * 0.5 + 10, 26), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("e8dcc0")))


## A: a formation block, ranks and files; the number of men follows the strength.
func _block(n: Node2D, u: BattleUnit, o: Vector2, R: float, flip: bool) -> void:
	var men := clampi(u.strength * 2, 6, 20)
	var cols := 5
	var rows := ceili(men / float(cols))
	var h := R * 0.36
	_shadow(n, o + Vector2(0, R * 0.1), Vector2(R * 0.95, R * 0.5))
	var i := 0
	for r in rows:                      # back ranks first, so the front ones stand before them
		for c in cols:
			if i >= men:
				break
			var at := o + Vector2((c - (cols - 1) * 0.5) * R * 0.3 + (r % 2) * R * 0.1, (r - (rows - 1) * 0.5) * R * 0.17 + R * 0.12)
			_man(n, _tex(u.side, "rifle" if (r + c) % 3 else "kneel"), at, h * (0.9 + 0.1 * r / maxf(1, rows - 1)), flip)
			i += 1
	_flag(n, u.side, o + Vector2(-R * 0.75 if not flip else R * 0.75, -R * 0.05), R * 0.75)


## B: men spread out in small groups across the cell, as an infantry company of 1937 really fought.
func _groups(n: Node2D, u: BattleUnit, o: Vector2, R: float, flip: bool) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(u.id)
	var groups := clampi(ceili(u.strength / 1.5), 3, 7)
	var spots: Array[Vector2] = []
	for g in groups:
		var a := TAU * g / groups + r.randf_range(-0.3, 0.3)
		spots.append(o + Vector2(cos(a) * R * 0.5, sin(a) * R * 0.32) + Vector2(0, R * 0.05))
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	for p in spots:
		_shadow(n, p + Vector2(0, R * 0.02), Vector2(R * 0.26, R * 0.12))
		var k := 2 + r.randi() % 3
		for j in k:
			var at := p + Vector2((j - (k - 1) * 0.5) * R * 0.13, r.randf_range(-1, 1) * R * 0.04)
			_man(n, _tex(u.side, ["rifle", "kneel", "kneel"][j % 3]), at, R * 0.34, flip)
		var sb := load("res://assets/sandbags.png") as Texture2D
		if u.side == "JP" or r.randf() < 0.5:
			var sp := Sprite2D.new()
			sp.texture = sb
			sp.scale = Vector2.ONE * (R * 0.34 / sb.get_width())
			sp.position = p + Vector2(R * 0.12 * (-1 if flip else 1), R * 0.03)
			n.add_child(sp)
	_flag(n, u.side, o + Vector2(0, -R * 0.05), R * 0.55)


## C: a great host seen from far: a dense crowd of small figures under a big banner.
func _host(n: Node2D, u: BattleUnit, o: Vector2, R: float, flip: bool) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(u.id) + 7
	var men := clampi(u.strength * 5, 12, 50)
	_shadow(n, o + Vector2(0, R * 0.12), Vector2(R * 0.9, R * 0.55))
	var pts: Array[Vector2] = []
	for i in men:
		pts.append(o + Vector2(r.randfn(0, R * 0.32), r.randfn(0, R * 0.18)) + Vector2(0, R * 0.15))
	pts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	for p in pts:
		_man(n, _tex(u.side, "rifle" if r.randf() < 0.7 else "march" if u.side == "CN" else "kneel"), p, R * 0.26, flip)
	_flag(n, u.side, o + Vector2(0, -R * 0.1), R * 0.85)


func _mock(kind: String, cells: Rect2i) -> void:
	if _layer:
		_layer.queue_free()
	_layer = Node2D.new()
	s._world.add_child(_layer)
	s._world.move_child(_layer, s.units.get_index())
	s.units.visible = false
	var st: BattleState = s.state
	var R: float = st.map.radius
	var list := st.units.filter(func(u: BattleUnit) -> bool: return cells.has_point(u.cell))
	list.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return a.cell.y < b.cell.y)
	for u: BattleUnit in list:
		var o := st.map.center(u.cell)
		_side = u.side
		var flip := u.side != "CN"
		match kind:
			"block": _block(_layer, u, o, R, flip)
			"groups": _groups(_layer, u, o, R, flip)
			"host": _host(_layer, u, o, R, flip)


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	await _open("dachang_1937")
	var st: BattleState = s.state
	var mid := st.unit("c134").cell
	var area := Rect2i(mid - Vector2i(9, 7), Vector2i(19, 15))
	for z: float in [0.8, 0.5]:
		s.units.visible = true
		if _layer:
			_layer.queue_free()
			_layer = null
		await _center(mid + Vector2i(1, -1), z)
		await _time(0.5)
		await _shot("%d_now" % roundi(z * 10))
		for k in ["block", "groups", "host"]:
			_mock(k, area)
			await _wait(0.3)
			await _shot("%d_%s" % [roundi(z * 10), k])
	# from farther away
	s.units.visible = true
	if _layer:
		_layer.queue_free()
		_layer = null
	await _center(mid, 0.3)
	await _time(0.5)
	await _shot("2_far_now")
	for k in ["block", "host"]:
		_mock(k, area)
		await _wait(0.3)
		await _shot("2_far_" + k)
	quit()
