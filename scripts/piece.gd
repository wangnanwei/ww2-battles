class_name Piece
extends Node2D
## One counter on the map: base plate, artwork, optional moving gun barrel, name and strength.

const CN := Color("35526f")
const JP := Color("7a3328")

var side := CN
var label := ""
var strength := 10
var width := 150.0
var facing := 1.0
var art := Node2D.new()
var guns: Array[Node2D] = []
var show_plate := true
var _recoil := 0.0
var _gun_kick: Array[float] = []
var flag_at := Vector2.INF   # foot of the flag pole; INF = default place behind the unit
var flag_size := 58.0
var pole := 128.0
var _flag: Texture2D
var _base: Texture2D   # kept as a member: a texture held only inside _draw() is freed at once
var _flag_node := Node2D.new()


func setup(p_side: Color, p_label: String, p_width: float, p_facing: float) -> Piece:
	side = p_side
	label = p_label
	width = p_width
	facing = p_facing
	art.scale.x = facing
	_flag = load("res://assets/flag_cn.png" if side == CN else "res://assets/flag_jp.png")
	_base = load("res://assets/units/base_cn.png" if side == CN else "res://assets/units/base_jp.png")
	_flag_node.draw.connect(_draw_flag)
	add_child(_flag_node)
	add_child(art)
	return self


## x, y = where the picture's bottom centre stands, in piece space.
func add_art(tex_name: String, height: float, x := 0.0, y := 0.0) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = load("res://assets/%s.png" % tex_name)
	var k := height / s.texture.get_height()
	s.scale = Vector2(k, k)
	s.position = Vector2(x, y - height * 0.5)
	art.add_child(s)
	return s


## pivot = point in the picture (own pixels at its 1x size) that sits on `at`.
func add_gun(tex_name: String, tex_scale: float, size: float, pivot: Vector2, at: Vector2, angle: float, behind := false) -> void:
	var holder := Node2D.new()
	holder.position = at
	holder.rotation = angle
	var s := Sprite2D.new()
	s.texture = load("res://assets/%s.png" % tex_name)
	s.centered = false
	s.scale = Vector2.ONE * size / tex_scale
	s.position = -pivot * size
	holder.add_child(s)
	holder.set_meta("len", (s.texture.get_width() / tex_scale - pivot.x) * size)
	art.add_child(holder)
	if behind:
		art.move_child(holder, 0)
	guns.append(holder)
	_gun_kick.append(0.0)


func muzzle(i := 0) -> Vector2:
	var g := guns[i]
	return g.global_transform * Vector2(g.get_meta("len"), 0)


func gun_dir(i := 0) -> Vector2:
	return (muzzle(i) - guns[i].global_position).normalized()


func kick(i: int, barrel: float, body: float) -> void:
	if i >= 0:
		_gun_kick[i] = barrel
	_recoil = body


func hit(amount: int) -> void:
	strength = maxi(0, strength - amount)
	queue_redraw()


func _process(dt: float) -> void:
	_recoil = move_toward(_recoil * pow(0.004, dt), 0, 2 * dt)
	art.position.x = -_recoil * facing
	_flag_node.queue_redraw()
	if not show_plate:
		queue_redraw()
	for i in guns.size():
		_gun_kick[i] = move_toward(_gun_kick[i] * pow(0.02, dt), 0, 3 * dt)
		guns[i].get_child(0).offset.x = -_gun_kick[i] / guns[i].get_child(0).scale.x


func _draw() -> void:
	var w := width * 0.5
	if show_plate:
		_plate(w)
	else:
		if not has_meta("no_tag"):
			_wake()
	if not has_meta("no_tag"):
		_name_tag()


## Water shadow and foam along a ship's hull.
func _wake() -> void:
	for i in 3:
		draw_set_transform(Vector2(10, -4 + i * 5), 0, Vector2(1, 0.055))
		draw_circle(Vector2.ZERO, 418 - i * 30, Color(0.03, 0.06, 0.07, 0.28))
	draw_set_transform(Vector2.ZERO)
	for i in 34:
		var x := -385.0 + i * 23.5
		var a := Time.get_ticks_msec() * 0.002 + i * 1.7
		draw_arc(Vector2(x, 7 + sin(a) * 2.5), 9.0 + 3.0 * sin(a * 0.7), PI * 1.08, TAU - 0.25, 8, Color(0.72, 0.78, 0.78, 0.4), 1.6, true)


func _plate(w: float) -> void:
	var h := w * 2.0 * _base.get_height() / _base.get_width()
	draw_set_transform(Vector2(9, 12), 0, Vector2(1, 0.3))
	draw_circle(Vector2.ZERO, w * 1.02, Color(0.04, 0.04, 0.03, 0.4))
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(_base, Rect2(-w, -h * 0.5, w * 2.0, h), false)


## National flag on a pole, moving in the wind.
func _draw_flag() -> void:
	var foot := flag_at if flag_at != Vector2.INF else Vector2(-facing * width * 0.4, -4)
	var top := foot + Vector2(0, -pole)
	_flag_node.draw_line(foot, top, Color("1d1a16"), 3.4, true)
	_flag_node.draw_line(foot + Vector2(-0.8, 0), top + Vector2(-0.8, 0), Color("7a6f58"), 1.2, true)
	_flag_node.draw_circle(top, 2.8, Color("8f7b45"))
	var fw := flag_size
	var fh := fw * _flag.get_height() / _flag.get_width()
	var now := Time.get_ticks_msec() * 0.0042 + position.x * 0.013
	var n := 14
	for i in n:
		var quad := PackedVector2Array()
		var uv := PackedVector2Array()
		var cols := PackedColorArray()
		for c: Array in [[i, 0], [i + 1, 0], [i + 1, 1], [i, 1]]:
			var u: float = float(c[0]) / n
			var wave := sin(now - u * 6.0) * 4.2 * u + sin(now * 1.7 - u * 9.0) * 1.4 * u
			quad.append(top + Vector2(1.5 + u * fw * 0.97, 3.0 + wave + u * 3.0 + c[1] * fh))
			uv.append(Vector2(u, c[1]))
			var l := 0.84 + 0.2 * cos(now - u * 6.0)
			cols.append(Color(l, l, l))
		_flag_node.draw_polygon(quad, cols, uv, _flag)


func _name_tag() -> void:
	var f: Font = get_meta("font")
	var tw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var full := tw + 86
	var o := Vector2(-full * 0.5, 34 if show_plate else 22)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.1, 0.095, 0.085, 0.94)
	box.border_color = side.lightened(0.12)
	box.set_border_width_all(2)
	box.set_corner_radius_all(2)
	draw_style_box(box, Rect2(o, Vector2(full, 29)))
	draw_texture_rect(_flag, Rect2(o + Vector2(6, 5), Vector2(28, 19)), false)
	draw_string(f, o + Vector2(41, 21), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("ddd5c0"))
	draw_rect(Rect2(o + Vector2(full - 34, 2), Vector2(32, 25)), side)
	draw_string(f, o + Vector2(full - 34, 21), str(strength), HORIZONTAL_ALIGNMENT_CENTER, 32, 18, Color("f1ebdc"))
