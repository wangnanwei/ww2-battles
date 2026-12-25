extends Node2D
## The opening film, played from battles/<name>/opening.json: a map, signs, arrows and captions.
## All places are given in the coordinates of the battle map, so the view can fall from the Yangtze to a street.

const LAND := Color8(150, 141, 116)
const WATER := Color8(67, 83, 84)
const BAR := 0.115              ## height of the black bars, share of the screen
const FADE := 0.5
const BLUE := Color("3f6d99")
const RED := Color("96402f")

var time := 0.0
var _film: Dictionary
var _file := ""
var _region: Dictionary
var _size := Vector2.ZERO
var _world := Node2D.new()
var _coast := Node2D.new()
var _rivers := Node2D.new()
var _shores: Array[PackedVector2Array] = []     ## closed outlines of the land, map coordinates
var _streams: Array[PackedVector2Array] = []
var _boxes: Array[Rect2] = []                   ## where each of them lies, shores first
var _ground := MapGround.new()
var _signs := Control.new()
var _view := Rect2()
var _z := 1.0
var _heard := 0
var _over := false
var _settings := GameSettings.new()
var _score := AudioStreamPlayer.new()
var _flags := {"CN": preload("res://assets/flag_cn.png"), "JP": preload("res://assets/flag_jp.png")}


func _ready() -> void:
	RenderingServer.set_default_clear_color(WATER)
	_file = Session.film
	Session.film = "opening.json"
	_film = Session.json(_file)
	_region = Session.json("region.json")
	var m := HexMap.load_file(Session.folder() + "/map.json")
	_size = m.size
	SoundDesk.of(get_tree()).play("")
	SoundDesk.apply(_settings)
	# the opening films have no music; the summary at the very end has its own piece, played once with the picture
	var score := "res://assets/music/%s.ogg" % _film.get("music", "")
	if _film.has("music") and ResourceLoader.exists(score):
		_score.stream = load(score)
		_score.bus = "Music"
		add_child(_score)
		_score.play()
	FrameMeter.watch(self)
	add_child(_world)
	_world.add_child(_coast)
	_coast.draw.connect(_paint_coast)
	_world.add_child(_rivers)
	_rivers.draw.connect(_paint_rivers)
	_ground.setup(Session.folder() + "/map", _size)
	_world.add_child(_ground)
	var grade := CanvasLayer.new()
	add_child(grade)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/grade.gdshader")
	r.material = mat
	grade.add_child(r)
	var top := CanvasLayer.new()
	top.layer = 2
	add_child(top)
	_signs.set_anchors_preset(Control.PRESET_FULL_RECT)
	_signs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signs.draw.connect(_paint_signs)
	top.add_child(_signs)
	for a: Array in _region["land"]:
		var p := _poly(a)
		p.append(p[0])
		_shores.append(p)
	for a: Array in _region["rivers"]:
		_streams.append(_poly(a))
	for p in _shores + _streams:
		var b := Rect2(p[0], Vector2.ZERO)
		for q in p:
			b = b.expand(q)
		_boxes.append(b)
	_look(0.0)


func _process(dt: float) -> void:
	if _over:
		return
	time += minf(dt, 0.1)
	while _heard < _film["sounds"].size() and _film["sounds"][_heard][0] <= time:
		var s: Array = _film["sounds"][_heard]
		var p := AudioStreamPlayer.new()
		p.stream = load("res://assets/audio/%s.wav" % s[1])
		p.volume_db = s[2]
		p.bus = "Fx"
		add_child(p)
		p.play()
		_heard += 1
	_look(time)
	if time >= _film["length"]:
		_leave()


func _unhandled_input(e: InputEvent) -> void:
	if (e is InputEventKey or e is InputEventMouseButton) and e.pressed and not e.is_echo() and time > 0.3:
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	if _over:
		return
	_over = true
	if _file == "opening.json" and not Session.battle in _settings.seen:
		_settings.seen.append(Session.battle)
		_settings.save()
	get_tree().change_scene_to_file.call_deferred(Session.MENU)


## Puts the camera where it is at the time t.
func _look(t: float) -> void:
	var k: Array = _film["camera"]
	var i := 0
	while i < k.size() - 2 and k[i + 1][0] <= t:
		i += 1
	var a: Array = k[i]
	var b: Array = k[i + 1]
	var u := smoothstep(0.0, 1.0, clampf((t - a[0]) / (b[0] - a[0]), 0.0, 1.0))
	var w := exp(lerpf(log(a[3]), log(b[3]), u))
	# far away the centre hardly matters: let it move with the width, not with the time
	var v := u if absf(a[3] - b[3]) < 0.2 * a[3] else clampf((w - a[3]) / (b[3] - a[3]), 0.0, 1.0)
	var at := Vector2(a[1], a[2]).lerp(Vector2(b[1], b[2]), v)
	var screen := get_viewport_rect().size
	_z = screen.x / w
	_view = Rect2(at - screen * 0.5 / _z, screen / _z)
	_world.scale = Vector2(_z, _z)
	_world.position = -_view.position * _z
	var fade: Array = _film.get("fade", [0.022, 0.05])        # from which scale on the painted map shows
	_ground.modulate.a = smoothstep(fade[0], fade[1], _z)
	_ground.visible = _ground.modulate.a > 0.0
	_rivers.queue_redraw()
	_signs.queue_redraw()


func _poly(a: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for q: Array in a:
		p.append(Vector2(q[0], q[1]))
	return p


func _paint_coast() -> void:
	for a: Array in _region["land"]:
		_coast.draw_colored_polygon(_poly(a), LAND)
	for a: Array in _region["lakes"]:
		_coast.draw_colored_polygon(_poly(a), WATER)


func _paint_rivers() -> void:
	for i in _shores.size():
		_line(_shores[i], _boxes[i], Color8(45, 55, 54), 2.0 / _z)
	var wide: Array = _film.get("river", [330.0, 70.0])
	for i in _streams.size():
		var big: bool = i in _region.get("wide", [3, 5])        # the Huangpu
		_line(_streams[i], _boxes[_shores.size() + i], WATER, maxf((wide[0] if big else wide[1]), (3.0 if big else 1.8) / _z))


## The lines keep their width on the screen, so they are drawn anew in every frame; those out of sight are left out.
func _line(p: PackedVector2Array, box: Rect2, col: Color, w: float) -> void:
	if _view.intersects(box.grow(w * 4.0)):
		_rivers.draw_polyline(p, col, w, true)


# ---- signs, in screen units

func _at(x: float, y: float) -> Vector2:
	return (Vector2(x, y) - _view.position) * _z


## 0 to 1 to 0 around the time in which something is shown.
func _seen(a: float, b: float) -> float:
	return clampf(minf((time - a) / FADE, (b - time) / FADE), 0.0, 1.0)


func _write(at: Vector2, s: String, fs: int, col: Color, halo: Color, hs := 8, align := 0.5) -> void:
	var w := Look.FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := at + Vector2(-w * align, fs * 0.36)
	if hs > 0:
		_signs.draw_string_outline(Look.FONT, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, hs, halo)
	_signs.draw_string(Look.FONT, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _paint_signs() -> void:
	var screen := _signs.size
	var frame := Rect2(_at(0, 0), _size * _z)
	if frame.size.x < screen.x * 0.98 and _film.get("fade", [0])[0] < 1:
		_signs.draw_rect(frame, Color("c9a24a", 0.85), false, 2.0)
	for a: Array in _film["areas"]:
		var s := _seen(a[0], a[1])
		if s > 0:
			var water: bool = a[5] == "water"
			var p := _at(a[2], a[3])
			if a[5] == "city":
				_signs.draw_circle(p, 6.0, Color(0.1, 0.09, 0.08, s))
				_signs.draw_circle(p, 3.6, Color(0.93, 0.89, 0.78, s))
				p.y += 26.0
			_write(p, a[4], 30 if water else 28, Color(0.84, 0.91, 0.92, s) if water else Color(0.95, 0.91, 0.8, s), Color(0.08, 0.09, 0.09, 0.8 * s))
	for a: Dictionary in _film["arrows"]:
		_arrow(a)
	for a: Array in _film["units"]:
		var s := _seen(a[0], a[1])
		if s > 0:
			_plate(_at(a[2], a[3]), a[4], a[5], a[6], s)
	for c: Array in _film.get("cards", []):
		_card(c, _seen(c[0], c[1]))
	var bar := screen.y * BAR
	_signs.draw_rect(Rect2(0, 0, screen.x, bar), Color("0e0d0b"))
	_signs.draw_rect(Rect2(0, screen.y - bar, screen.x, bar), Color("0e0d0b"))
	for c: Array in _film["captions"]:
		var s := _seen(c[0], c[1])
		if s > 0:
			_write(Vector2(screen.x * 0.5, screen.y - bar * 0.5), c[2], 40, Color(0.92, 0.88, 0.78, s), Color.BLACK, 0)
	for c: Array in _film["dates"]:
		var s := _seen(c[0], c[1])
		if s > 0:
			_write(Vector2(40, bar * 0.5), c[2], 30, Color(0.79, 0.64, 0.29, s), Color.BLACK, 0, 0.0)
	_write(Vector2(screen.x - 40, bar * 0.36), "按任意键跳过", 20, Look.DIM, Color.BLACK, 0, 1.0)
	_write(Vector2(screen.x - 40, bar * 0.70), _film["note"], 16, Look.FAINT, Color.BLACK, 0, 1.0)
	var dark := maxf(1.0 - time / 0.8, clampf((time - _film["length"] + 0.7) / 0.6, 0.0, 1.0))
	if dark > 0:
		_signs.draw_rect(Rect2(Vector2.ZERO, screen), Color(0.05, 0.045, 0.04, dark))


## A few lines over the darkened map: the first is the heading.
func _card(c: Array, s: float) -> void:
	if s <= 0:
		return
	var screen := _signs.size
	_signs.draw_rect(Rect2(Vector2.ZERO, screen), Color(0.055, 0.05, 0.043, 0.82 * s))
	var lines: Array = c[2]
	var y := screen.y * 0.5 - (lines.size() - 1) * 36.0
	for i in lines.size():
		_write(Vector2(screen.x * 0.5, y + i * 72.0), lines[i], 40 if i == 0 else 30, Color(0.86, 0.72, 0.4, s) if i == 0 else Color(0.92, 0.88, 0.78, s), Color.BLACK, 0)


## Flag, sign of the arm and name.
func _plate(at: Vector2, side: String, text: String, kind: String, s: float) -> void:
	var fs := 24
	var h := 38.0
	var w := Look.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 118.0
	var o := at - Vector2(w * 0.5, h * 0.5)
	var col := BLUE if side == "CN" else RED
	_signs.draw_rect(Rect2(o + Vector2(3, 4), Vector2(w, h)), Color(0, 0, 0, 0.4 * s))
	_signs.draw_rect(Rect2(o, Vector2(w, h)), Color(0.1, 0.095, 0.085, 0.95 * s))
	_signs.draw_rect(Rect2(o, Vector2(46, h)), Color(col, s))
	_sign(o + Vector2(23, h * 0.5), kind, Color(0.95, 0.92, 0.84, s))
	_signs.draw_texture_rect(_flags[side], Rect2(o + Vector2(54, 7), Vector2(36, 24)), false, Color(1, 1, 1, s))
	_signs.draw_string(Look.FONT, o + Vector2(100, h * 0.5 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Look.PAPER, s))
	_signs.draw_rect(Rect2(o, Vector2(w, h)), Color(col.lightened(0.25), s), false, 2.0)


func _sign(c: Vector2, kind: String, col: Color) -> void:
	match kind:
		"infantry":
			_signs.draw_rect(Rect2(c - Vector2(14, 9), Vector2(28, 18)), col, false, 2.0)
			_signs.draw_line(c - Vector2(14, 9), c + Vector2(14, 9), col, 2.0, true)
			_signs.draw_line(c + Vector2(-14, 9), c + Vector2(14, -9), col, 2.0, true)
		"gun":
			_signs.draw_rect(Rect2(c - Vector2(14, 9), Vector2(28, 18)), col, false, 2.0)
			_signs.draw_circle(c, 5.0, col)
		"fort":
			_signs.draw_rect(Rect2(c + Vector2(-12, -3), Vector2(24, 12)), col)
			for x in [-12, -3, 6]:
				_signs.draw_rect(Rect2(c + Vector2(x, -10), Vector2(6, 8)), col)
		"ship":
			_signs.draw_colored_polygon(PackedVector2Array([c + Vector2(-16, 2), c + Vector2(16, 2), c + Vector2(11, 10), c + Vector2(-12, 10)]), col)
			_signs.draw_rect(Rect2(c + Vector2(-6, -4), Vector2(12, 6)), col)
			_signs.draw_rect(Rect2(c + Vector2(-2, -11), Vector2(3, 8)), col)


## A curved arrow that grows from its tail; broken lines stand for what has not happened yet.
func _arrow(a: Dictionary) -> void:
	var s := _seen(a["from"], a["to"])
	if s <= 0:
		return
	var curve := Curve2D.new()
	var pts: Array = a["points"]
	for i in pts.size():
		var p := _at(pts[i][0], pts[i][1])
		var q := _at(pts[maxi(i - 1, 0)][0], pts[maxi(i - 1, 0)][1])
		var r := _at(pts[mini(i + 1, pts.size() - 1)][0], pts[mini(i + 1, pts.size() - 1)][1])
		var d := (r - q) / 6.0
		curve.add_point(p, -d, d)
	var full := curve.get_baked_length()
	var long := full * smoothstep(0.0, 1.0, clampf((time - a["from"]) / a["grow"], 0.0, 1.0))
	if long < 34.0:
		return
	var col := Color(BLUE if a["side"] == "CN" else RED, 0.95 * s)
	var edge := Color(0.93, 0.89, 0.78, 0.9 * s)
	var tip := curve.sample_baked(long)
	var neck := curve.sample_baked(long - 32.0)
	var dir := (tip - neck).normalized()
	var side := dir.orthogonal()
	var parts: Array[PackedVector2Array] = []
	var t := 0.0
	while t < long - 30.0:
		var e := minf(t + (26.0 if a.get("dashed", false) else 1e6), long - 30.0)
		var line := PackedVector2Array()
		for k in 25:
			line.append(curve.sample_baked(lerpf(t, e, k / 24.0)))
		parts.append(line)
		t = e + 14.0
	var head := PackedVector2Array([tip, neck + side * 23.0, neck - side * 23.0])
	var rim := PackedVector2Array([tip + dir * 7.0, neck + side * 30.0 - dir * 4.0, neck - side * 30.0 - dir * 4.0])
	for line in parts:
		_signs.draw_polyline(line, edge, 20.0, true)
	_signs.draw_colored_polygon(rim, edge)
	for line in parts:
		_signs.draw_polyline(line, col, 14.0, true)
	_signs.draw_colored_polygon(head, col)
	_write(_at(a["at"][0], a["at"][1]), a["text"], 28, Color(0.75, 0.87, 0.97, s) if a["side"] == "CN" else Color(0.98, 0.78, 0.7, s), Color(0.07, 0.07, 0.07, 0.9 * s), 10)
