class_name TheatrePage
extends CanvasLayer
## The whole of Shanghai on one page: where the divisions stood day by day and why a place mattered.
## During a battle its own troops are shown where they stand now.

signal closed

const LAND := Color8(150, 141, 116)
const WATER := Color8(67, 83, 84)
const BLUE := Color("3f6d99")
const RED := Color("96402f")
const SIDE := 470.0

var buttons: Dictionary[String, Button] = {}
var state: BattleState             ## null in the main menu
var day := 0                       ## index into the days of the data
var _d: Dictionary
var _region: Dictionary
var _today := -1                   ## the day that fits the battle now
var _lost := false                 ## showing what the loss of Luodian would mean
var _box := Control.new()
var _world := Node2D.new()
var _ink := Control.new()
var _text := RichTextLabel.new()
var _flags := {"CN": preload("res://assets/flag_cn.png"), "JP": preload("res://assets/flag_jp.png")}


func _init(p_state: BattleState = null) -> void:
	state = p_state
	layer = 6
	_d = JSON.parse_string(FileAccess.get_file_as_string("res://battles/theatre.json"))
	_region = JSON.parse_string(FileAccess.get_file_as_string("res://battles/luodian_1937/region.json"))
	var now := state.date() if state else 823 if Session.battle != BattleState.FIRST else 814
	for i in (_d["days"] as Array).size():
		if int(_d["days"][i]["date"]) <= now:
			day = i
	_today = day if state else -1
	var bg := ColorRect.new()
	bg.color = Look.INK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var all := HBoxContainer.new()
	all.theme = Look.theme()
	all.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 18)
	all.add_theme_constant_override("separation", 22)
	add_child(all)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 12)
	all.add_child(left)
	_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.clip_contents = true
	left.add_child(_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	left.add_child(row)
	for i in (_d["days"] as Array).size():
		var b := Look.button(_d["days"][i]["name"], 46, 20)
		b.toggle_mode = true
		b.pressed.connect(show_day.bind(i))
		buttons["day%d" % i] = b
		row.add_child(b)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = SIDE
	right.add_theme_constant_override("separation", 12)
	all.add_child(right)
	right.add_child(Look.text(Label.new(), "战区全图", 36))
	Look.rich(_text, 20, false)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.add_theme_constant_override("line_separation", 5)
	_text.meta_clicked.connect(func(url: Variant) -> void: OS.shell_open(str(url)))
	right.add_child(_text)
	var what := Look.button(_d["if_lost"]["button"], 52, 21)
	what.toggle_mode = true
	what.pressed.connect(func() -> void: show_loss(not _lost))
	buttons["lost"] = what
	right.add_child(what)
	var back := Look.main(Look.button("返回", 52))
	back.pressed.connect(func() -> void: closed.emit())
	buttons["back"] = back
	right.add_child(back)


func _ready() -> void:
	_box.add_child(_world)
	_world.draw.connect(_paint_land)
	for id: String in _d["maps"]:
		var k: Array = _d["maps"][id]
		var g := MapGround.new()
		g.setup("res://battles/%s/map" % id, HexMap.load_file("res://battles/%s/map.json" % id).size)
		g.position = Vector2(k[0], k[1])
		g.scale = Vector2.ONE * float(k[2])
		g.modulate = Color(0.94, 0.94, 0.9)
		_world.add_child(g)
	_ink.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink.draw.connect(_paint)
	_box.add_child(_ink)
	_box.resized.connect(_fit)
	_fit()
	show_day(day)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		closed.emit()


func _fit() -> void:
	var z := _box.size.x / float(_d["view"][2])
	_world.scale = Vector2.ONE * z
	_world.position = _box.size * 0.5 - Vector2(_d["view"][0], _d["view"][1]) * z
	_ink.queue_redraw()


func show_day(i: int) -> void:
	day = i
	_lost = false
	_tell()


func show_loss(on: bool) -> void:
	_lost = on
	_tell()


func _tell() -> void:
	for i in (_d["days"] as Array).size():
		buttons["day%d" % i].button_pressed = i == day
	buttons["lost"].button_pressed = _lost
	var d: Dictionary = _d["days"][day]
	var from: Dictionary = _d["if_lost"] if _lost else d
	var t := "[font_size=27][color=#c9a24a]%s[/color][/font_size]\n\n%s\n" % ["为什么要守罗店" if _lost else d["name"] + "　" + d["title"], from["text"]]
	if _live() and not _lost:
		t += "\n[color=#8fb7d6]小方块是你这一局里部队现在的位置，数字是兵力。其余各师按史料画。[/color]\n"
	t += "\n[font_size=15][color=#8f866f]来源：\n"
	for n: float in from["sources"]:
		var s: Array = _d["sources"][int(n) - 1]
		t += "[url=%s]%s[/url]%s\n" % [s[1], s[0], "（%s）" % s[2] if s[2] != "" else ""]
	_text.text = t + "\n" + _d["note"] + "[/color][/font_size]"
	_ink.queue_redraw()


## Does the page show the troops of the battle that is being played, instead of the history?
func _live() -> bool:
	return state != null and day == _today


# ---- drawing

func _poly(a: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for q: Array in a:
		p.append(Vector2(q[0], q[1]))
	return p


func _paint_land() -> void:
	_world.draw_rect(Rect2(-90000, -90000, 200000, 200000), WATER)
	for a: Array in _region["land"]:
		_world.draw_colored_polygon(_poly(a), LAND)
	for a: Array in _region["lakes"]:
		_world.draw_colored_polygon(_poly(a), WATER)
	var i := 0
	for a: Array in _region["rivers"]:
		_world.draw_polyline(_poly(a), WATER, 300.0 if i in _region["wide"] else 70.0, true)
		i += 1


func _p(a: Array) -> Vector2:
	return _world.position + Vector2(a[0], a[1]) * _world.scale.x


func _line(a: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for q: Array in a:
		p.append(_p(q))
	return p


func _write(at: Vector2, s: String, fs: int, col: Color, align := 0.5) -> void:
	var w := Look.FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var o := at + Vector2(-w * align, fs * 0.36)
	_ink.draw_string_outline(Look.FONT, o, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(0.07, 0.07, 0.06, 0.85))
	_ink.draw_string(Look.FONT, o, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _along(way: Dictionary, col: Color) -> void:
	if way["name"] == "":
		return
	var at := _p(way["at"])
	_ink.draw_set_transform(at, way["at"][2])
	_write(Vector2.ZERO, way["name"], 16, col)
	_ink.draw_set_transform(Vector2.ZERO)


func _paint() -> void:
	for r: Dictionary in _d["roads"]:
		_ink.draw_polyline(_line(r["line"]), Color(0.16, 0.13, 0.08, 0.75), 5.0, true)
		_ink.draw_polyline(_line(r["line"]), Color("d9cba0"), 2.6, true)
	for r: Dictionary in _d["rails"]:
		var p := _line(r["line"])
		_ink.draw_polyline(p, Color("211d18"), 5.0, true)
		for i in p.size() - 1:
			_ink.draw_dashed_line(p[i], p[i + 1], Color("e8e0cc"), 2.4, 9.0)
	for id: String in _d["maps"]:
		var k: Array = _d["maps"][id]
		var a := _p([k[0], k[1]])
		var size := Vector2(9920, 8314) * float(k[2]) * _world.scale.x
		var here := id == Session.battle
		_ink.draw_rect(Rect2(a, size), Color("c9a24a", 0.95 if here else 0.5), false, 2.5 if here else 1.5)
		_write(a + Vector2(8, 14), Session.about(id)["name"], 17, Color("e6c878", 1.0 if here else 0.75), 0.0)
	var d: Dictionary = _d["days"][day]
	if d.has("front") and not _lost:
		var p := _line(d["front"])
		_ink.draw_polyline(p, Color(0.95, 0.93, 0.85, 0.85), 11.0, true)
		_ink.draw_polyline(p, BLUE, 6.0, true)
	for w: Array in _d["waters"]:
		_write(_p([w[1], w[2]]), w[0], 24, Color("a9c8cb"))
	for r: Dictionary in _d["roads"] + _d["rails"]:
		_along(r, Color("efe4c4"))
	for t: Array in _d["places"]:
		var at := _p([t[1], t[2]])
		var big := int(t[3])
		if big == 2:
			_ink.draw_circle(at, 12.0, Color("e0604a", 0.9), false, 3.0, true)
		_ink.draw_circle(at, 5.0, Color("1a1712"), true, -1, true)
		_ink.draw_circle(at, 3.0, Look.PAPER, true, -1, true)
		_write(at + Vector2(0, -17 if big == 2 else 15), t[0], [16, 20, 28][big], Color("f3dcae") if big == 2 else Look.PAPER)
	for u: Dictionary in d["units"]:
		if not (_live() and u["battle"] == state.battle):
			_plate(_p(u["at"]), u["side"], u["name"] + ("？" if u["tag"] != "史实" else ""))
	if _live():
		_troops()
	if _lost:
		for a: Dictionary in _d["if_lost"]["arrows"]:
			_arrow(_line(a["line"]), a["text"])


func _plate(at: Vector2, side: String, text: String) -> void:
	var fs := 18
	var h := 27.0
	var w := Look.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 46.0
	var o := (at - Vector2(w, h) * 0.5).clamp(Vector2(4, 4), _box.size - Vector2(w + 4, h + 4))
	var col := BLUE if side == "CN" else RED
	_ink.draw_rect(Rect2(o + Vector2(2, 3), Vector2(w, h)), Color(0, 0, 0, 0.4))
	_ink.draw_rect(Rect2(o, Vector2(w, h)), Color(0.1, 0.095, 0.085, 0.95))
	_ink.draw_texture_rect(_flags[side], Rect2(o + Vector2(7, 5), Vector2(25, 17)), false)
	_ink.draw_string(Look.FONT, o + Vector2(38, h * 0.5 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Look.PAPER)
	_ink.draw_rect(Rect2(o, Vector2(w, h)), col.lightened(0.2), false, 2.0)


## The counters of the battle at their cells.
func _troops() -> void:
	var k: Array = _d["maps"][state.battle]
	var s := Vector2(23, 17)
	for u in state.units:
		if not u.on_map():
			continue
		var c := state.map.center(u.cell) * float(k[2]) + Vector2(k[0], k[1])
		var o := _p([c.x, c.y]) - s * 0.5
		_ink.draw_rect(Rect2(o, s), (BLUE if u.side == "CN" else RED).lightened(0.08))
		_ink.draw_rect(Rect2(o, s), Color(0.95, 0.92, 0.84, 0.9), false, 1.0)
		_ink.draw_string(Look.FONT, o + Vector2(0, 13.5), str(u.strength), HORIZONTAL_ALIGNMENT_CENTER, s.x, 14, Color.WHITE)


func _arrow(p: PackedVector2Array, text: String) -> void:
	var curve := Curve2D.new()
	for i in p.size():
		var d := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]) / 6.0
		curve.add_point(p[i], -d, d)
	var long := curve.get_baked_length()
	var tip := curve.sample_baked(long)
	var neck := curve.sample_baked(long - 24.0)
	var dir := (tip - neck).normalized()
	var side := dir.orthogonal()
	var t := 0.0
	while t < long - 22.0:
		var e := minf(t + 20.0, long - 22.0)
		_ink.draw_line(curve.sample_baked(t), curve.sample_baked(e), Color(0.95, 0.9, 0.8), 14.0, true)
		_ink.draw_line(curve.sample_baked(t), curve.sample_baked(e), Color("b8452f"), 9.0, true)
		t = e + 9.0
	_ink.draw_colored_polygon(PackedVector2Array([tip + dir * 5.0, neck + side * 21.0 - dir * 3.0, neck - side * 21.0 - dir * 3.0]), Color(0.95, 0.9, 0.8))
	_ink.draw_colored_polygon(PackedVector2Array([tip, neck + side * 16.0, neck - side * 16.0]), Color("b8452f"))
	if text != "":
		_write(curve.sample_baked(long * 0.5) + Vector2(16, 0), text, 22, Color("ffc9b8"), 0.0)
