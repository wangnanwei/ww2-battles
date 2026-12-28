class_name TheatrePage
extends CanvasLayer
## The whole of Shanghai on one page: where the divisions stood day by day and why a place mattered.
## During a battle its own troops are shown where they stand now.

signal closed

const BLUE := Color("3f6d99")
const RED := Color("96402f")
const SIDE := 470.0
const NEAREST := 0.42             ## the most the map can be enlarged

var buttons: Dictionary[String, Button] = {}
var state: BattleState             ## null in the main menu
var day := 0                       ## index into the days of the data
var _d: Dictionary
var _ground := MapGround.new()
var _outer := Sprite2D.new()       ## the coarse picture under the painted map, east to the sea
var _side: Control                 ## the column of text, which can be folded away for a bigger map
var _z := 0.0                     ## pixels on the screen for one unit of the map
var _mid := Vector2.ZERO           ## the point of the map in the middle
var _drag := false
var _today := -1                   ## the day that fits the battle now
var _lost := false                 ## showing what the loss of the key place of this day would mean
var _box := Control.new()
var _world := Node2D.new()
var _ink := Control.new()
var _text := RichTextLabel.new()
var _sizes: Dictionary[String, Vector2] = {}
var _flags := {"CN": preload("res://assets/flag_cn.png"), "JP": preload("res://assets/flag_jp.png")}


func _init(p_state: BattleState = null) -> void:
	state = p_state
	layer = 6
	_d = JSON.parse_string(FileAccess.get_file_as_string("res://battles/theatre.json"))
	var now: int = state.date() if state else {"luodian_1937": 823, "dachang_1937": 1014, "hangzhouwan_1937": 1105}.get(Session.battle, 813)
	for i in (_d["days"] as Array).size():
		if int(_d["days"][i]["date"]) <= now:
			day = i
	_today = day if state else -1
	var bg := Panel.new()            # a big map sheet; the map itself is drawn inside it
	bg.add_theme_stylebox_override("panel", Look.sheet(8))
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
	var row := HFlowContainer.new()          # nineteen days: they wrap onto a second line
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	left.add_child(row)
	for i in (_d["days"] as Array).size():
		var b := Look.button(_d["days"][i]["name"], 46, 20)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN      # a short second line keeps their width
		b.toggle_mode = true
		b.pressed.connect(show_day.bind(i))
		buttons["day%d" % i] = b
		row.add_child(b)
	var wide := Look.button("大图", 46, 20)
	row.add_child(VSeparator.new())
	wide.toggle_mode = true
	wide.custom_minimum_size.x = 110
	wide.size_flags_horizontal = Control.SIZE_SHRINK_END
	var out := Look.button("返回", 46, 20)          # the one in the column is folded away with it
	out.custom_minimum_size.x = 110
	out.size_flags_horizontal = Control.SIZE_SHRINK_END
	out.visible = false
	out.pressed.connect(func() -> void: closed.emit())
	buttons["back_wide"] = out
	wide.toggled.connect(func(on: bool) -> void:
		_side.visible = not on
		out.visible = on
		wide.text = "带说明" if on else "大图")
	buttons["wide"] = wide
	row.add_child(wide)
	row.add_child(out)
	var right := VBoxContainer.new()
	_side = right
	right.custom_minimum_size.x = SIDE
	right.add_theme_constant_override("separation", 12)
	all.add_child(right)
	right.add_child(Look.stamp(Label.new(), "战区全图", 36))
	Look.rich(_text, 20, false)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.add_theme_constant_override("line_separation", 5)
	_text.meta_clicked.connect(func(url: Variant) -> void: OS.shell_open(str(url)))
	right.add_child(_text)
	var what := Look.button("", 52, 21)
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
	var o: Array = _d["outer"]
	_outer.texture = load("res://battles/theatre/outer.webp")
	_outer.centered = false
	_outer.position = Vector2(o[0], o[1])
	_outer.scale = Vector2.ONE * float(o[2])
	_outer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_world.add_child(_outer)
	var k: Array = _d["ground"]
	_ground.setup("res://battles/theatre", Vector2(k[3], k[4]))
	_ground.position = Vector2(k[0], k[1])
	_ground.scale = Vector2.ONE * float(k[2])
	_world.add_child(_ground)
	for id: String in _d["maps"]:
		_sizes[id] = HexMap.load_file("res://battles/%s/map.json" % id).size
	_box.gui_input.connect(_on_box)
	_box.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_ink.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink.draw.connect(_paint)
	_box.add_child(_ink)
	_box.resized.connect(func() -> void: _home())
	_home()
	show_day(day)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		closed.emit()


## Shows the part of the map that belongs to the day.
func _home() -> void:
	var v: Array = _d["days"][day].get("view", _d["view"])
	_mid = Vector2(v[0], v[1])
	_z = maxf(1.0, _box.size.x) / float(v[2])
	_fit()


func _fit() -> void:
	var a := _area()
	_z = clampf(_z, minf(_box.size.x / a.size.x, _box.size.y / a.size.y), NEAREST)      # far enough to see all of it
	var half := _box.size * 0.5 / _z
	var lo := a.position + half
	var hi := a.end - half
	_mid = Vector2(clampf(_mid.x, lo.x, hi.x) if lo.x <= hi.x else a.get_center().x, clampf(_mid.y, lo.y, hi.y) if lo.y <= hi.y else a.get_center().y)
	_world.scale = Vector2.ONE * _z
	_world.position = _box.size * 0.5 - _mid * _z
	var u: float = _d["ground"][2]
	_ground.show_view(Rect2((_mid - half - a.position) / u, half * 2.0 / u), _z * u)
	_ink.queue_redraw()


## All that can be shown: the painted part and the coarse picture east of it.
func _area() -> Rect2:
	var k: Array = _d["ground"]
	var o: Array = _d["outer"]
	return Rect2(k[0], k[1], float(k[3]) * k[2], float(k[4]) * k[2]).merge(Rect2(o[0], o[1], float(o[3]) * o[2], float(o[4]) * o[2]))


## Enlarges the map around a point of the box.
func zoom_at(at: Vector2, by: float) -> void:
	var under := _mid + (at - _box.size * 0.5) / _z
	_z *= by
	_fit()
	_mid = under - (at - _box.size * 0.5) / _z
	_fit()


func _on_box(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				_drag = e.pressed
			MOUSE_BUTTON_WHEEL_UP:
				zoom_at(e.position, 1.12)
			MOUSE_BUTTON_WHEEL_DOWN:
				zoom_at(e.position, 1.0 / 1.12)
	elif e is InputEventMagnifyGesture:
		zoom_at(e.position, e.factor)
	elif e is InputEventPanGesture:
		_mid += e.delta * 14.0 / _z
		_fit()
	elif e is InputEventMouseMotion and _drag:
		_mid -= e.relative / _z
		_fit()


func show_day(i: int) -> void:
	var moved: bool = _d["days"][i].get("view", _d["view"]) != _d["days"][day].get("view", _d["view"])
	day = i
	if moved:
		_home()
	_lost = false
	_tell()


func show_loss(on: bool) -> void:
	_lost = on
	_tell()


func _tell() -> void:
	for i in (_d["days"] as Array).size():
		buttons["day%d" % i].button_pressed = i == day
	_lost = _lost and not _loss().is_empty()
	buttons["lost"].visible = not _loss().is_empty()
	buttons["lost"].button_pressed = _lost
	buttons["lost"].text = _loss().get("button", "")
	var d: Dictionary = _d["days"][day]
	var from: Dictionary = _loss() if _lost else d
	var t := "[font_size=27][color=#6b440c]%s[/color][/font_size]\n\n%s\n" % [_loss()["title"] if _lost else d["name"] + "　" + d["title"], from["text"]]
	if _live() and not _lost:
		t += "\n[color=#1b467a]小方块是你这一局里部队现在的位置，数字是兵力。其余各师按史料画。[/color]\n"
	t += "\n[font_size=15][color=#5d4f37]来源：\n"
	for n: float in from["sources"]:
		var s: Array = _d["sources"][int(n) - 1]
		t += "[url=%s]%s[/url]%s\n" % [s[1], s[0], "（%s）" % s[2] if s[2] != "" else ""]
	_text.text = t + "\n" + _d["note"] + "[/color][/font_size]"
	_ink.queue_redraw()


## The question that belongs to this day: Luodian from the landing on Aug 23 to mid-October, then Dachang, then Songjiang;
## none on the days when nothing hung on one place (the city battle, the warehouse, the last days).
func _loss() -> Dictionary:
	var date := int(_d["days"][day]["date"])
	for l: Dictionary in _d["if_lost"]:
		if int(l["from"]) <= date and date <= int(l.get("to", 9999)):
			return l
	return {}


## Does the page show the troops of the battle that is being played, instead of the history?
func _live() -> bool:
	return state != null and day == _today


# ---- drawing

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


func _paint() -> void:
	for id: String in _d["maps"]:
		var k: Array = _d["maps"][id]
		var a := _p([k[0], k[1]])
		var size := _sizes[id] * float(k[2]) * _world.scale.x
		var turn: float = k[3] if k.size() > 3 else 0.0            # one map stands a little askew to the others
		var here := id == Session.battle
		_ink.draw_set_transform(a, turn)
		_ink.draw_rect(Rect2(Vector2.ZERO, size), Color("c9a24a", 0.95 if here else 0.5), false, 2.5 if here else 1.5)
		_ink.draw_set_transform(Vector2.ZERO)
		_write(a + Vector2(8, 14), Session.about(id)["name"], 17, Color("e6c878", 1.0 if here else 0.75), 0.0)
	var d: Dictionary = _d["days"][day]
	if d.has("front") and not _lost:
		var p := _line(d["front"])
		_ink.draw_polyline(p, Color(0.95, 0.93, 0.85, 0.85), 11.0, true)
		_ink.draw_polyline(p, BLUE, 6.0, true)
	for w: Array in _d["waters"]:
		_write(_p([w[1], w[2]]), w[0], 24, Color("a9c8cb"))
	for r: Array in _d["names"]:
		_ink.draw_set_transform(_p([r[1], r[2]]), r[3])
		_write(Vector2.ZERO, r[0], 16, Color("efe4c4"))
	_ink.draw_set_transform(Vector2.ZERO)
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
	_write(Vector2(12, _box.size.y - 16), "滚轮放大缩小，按住拖动；缩到最小能看到整个上海", 16, Look.DIM, 0.0)
	if _lost:
		for a: Dictionary in _loss()["arrows"]:
			_arrow(_line(a["line"]), a["text"])


func _plate(at: Vector2, side: String, text: String) -> void:
	var fs := 18
	var h := 27.0
	var w := Look.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 46.0
	if not Rect2(Vector2.ZERO, _box.size).grow(60).has_point(at):
		return
	var o := at - Vector2(w, h) * 0.5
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
		var c := state.map.center(u.cell).rotated(k[3] if k.size() > 3 else 0.0) * float(k[2]) + Vector2(k[0], k[1])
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
