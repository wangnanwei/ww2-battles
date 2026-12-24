extends Node2D
## Title screen: new battle with the choice of its course, going on, the opening film, sources, settings.

const PAGES := ["时间线", "为什么没有攻下", "不同的说法", "怎么读标注", "没有查清的", "来源"]

var _settings := GameSettings.new()
var _ground := MapGround.new()
var _cam := MapCamera.new()
var _ui := CanvasLayer.new()
var _theme := Look.theme()
var _menu := VBoxContainer.new()
var _page: Control
var _buttons: Dictionary[String, Button] = {}
var _time := 0.0
var _history: Dictionary
var _size := Vector2.ZERO


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("1d1a16"))
	_history = Session.json("history.json")
	var desk := SoundDesk.of(get_tree())
	SoundDesk.apply(_settings)
	desk.play("menu")
	FrameMeter.watch(self)
	_size = HexMap.load_file(Session.BATTLE + "/map.json").size
	add_child(_ground)
	_ground.setup(Session.BATTLE + "/map", _size)
	_cam.map_size = _size
	add_child(_cam)
	_cam.set_process(false)
	_cam.set_process_unhandled_input(false)
	add_child(_ui)
	_backdrop()
	_title()
	match Session.page:
		"choice":
			_open(_choice_page())
	Session.page = ""


func _process(dt: float) -> void:
	_time += dt
	_cam.set_view(_size * 0.5 + Vector2(sin(_time * 0.05) * 1300.0, cos(_time * 0.037) * 900.0), 0.34)


func _backdrop() -> void:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/grade.gdshader")
	r.material = m
	_ui.add_child(r)
	var g := Gradient.new()
	g.set_color(0, Color(0.06, 0.055, 0.045, 0.96))
	g.set_color(1, Color(0.06, 0.055, 0.045, 0.45))
	var t := GradientTexture2D.new()
	t.gradient = g
	var shade := TextureRect.new()
	shade.texture = t
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	_ui.add_child(shade)


func _title() -> void:
	_menu.theme = _theme
	_menu.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_menu.offset_left = 130
	_menu.offset_right = 610
	_menu.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.add_theme_constant_override("separation", 12)
	_ui.add_child(_menu)
	_menu.add_child(Look.text(Label.new(), "淞沪会战", 104))
	_menu.add_child(Look.text(Label.new(), "1937年8月　上海市区攻坚", 30, Look.DIM))
	var gap := Control.new()
	gap.custom_minimum_size.y = 34
	_menu.add_child(gap)
	Look.main(_button(_menu, "new", "新战役", _new_battle))
	var slot := SaveFile.newest()
	var b := _button(_menu, "continue", "继续上次", func() -> void:
		Session.slot = slot
		get_tree().change_scene_to_file(Session.FIGHT))
	b.disabled = slot == ""
	if slot != "":
		var when := str(SaveFile.read(slot).get("when", ""))
		b.text = "继续上次" + ("　" + when if when != "" else "")
	_button(_menu, "film", "开场动画", func() -> void: get_tree().change_scene_to_file(Session.OPENING))
	_button(_menu, "history", "史料", func() -> void: _open(_history_page()))
	_button(_menu, "settings", "设置", func() -> void: _open(_settings_page()))
	_button(_menu, "quit", "退出", func() -> void: _quit())
	var foot := Look.text(Label.new(), "这是有大量军人和平民死伤的真实战争。史实、推定和玩法设计的区别，见“史料”。", 16, Look.FAINT)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.custom_minimum_size = Vector2(480, 80)
	foot.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_menu.add_child(foot)


func _button(to: Control, id: String, s: String, what: Callable) -> Button:
	var b := Look.button(s, 58, 23)
	b.pressed.connect(what)
	_buttons[id] = b
	to.add_child(b)
	return b


func _new_battle() -> void:
	if _settings.seen_opening:
		_open(_choice_page())
	else:
		Session.page = "choice"
		get_tree().change_scene_to_file(Session.OPENING)


func _quit() -> void:
	SoundDesk.of(get_tree()).quit()


func _open(p: Control) -> void:
	_close()
	_page = p
	_menu.visible = false
	_ui.add_child(p)


func _close() -> void:
	if _page:
		_page.queue_free()
		_page = null
	_menu.visible = true


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE and _page:
		_close()


## A panel in the middle of the screen with a heading.
func _sheet(size: Vector2, heading: String) -> Array:
	var back := CenterContainer.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.theme = _theme
	var p := PanelContainer.new()
	p.custom_minimum_size = size
	p.add_theme_stylebox_override("panel", Look.box(Color(Look.INK, 0.97), Look.EDGE, 34))
	back.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	p.add_child(v)
	if heading != "":
		v.add_child(Look.text(Label.new(), heading, 36))
	return [back, v]


func _settings_page() -> Control:
	var back := CenterContainer.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	var s := SettingsBox.new(_settings)
	s.changed.connect(func() -> void: SoundDesk.apply(_settings); _settings.save())
	s.closed.connect(_close)
	_buttons["settings_ok"] = s.ok
	back.add_child(s)
	return back


# ---- choosing the course of events

func _choice_page() -> Control:
	var a := _sheet(Vector2(1480, 0), "从哪里开始？")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	a[1].add_child(row)
	for v: Dictionary in Session.json("units.json")["variants"]:
		row.add_child(_course_card(v))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 20)
	a[1].add_child(foot)
	var note := "下一步可以选难度，也可以调整部队的位置。"
	if FileAccess.file_exists(SaveFile.DIR + "/auto.json"):
		note += "开始以后会覆盖自动存档，手动保存的不受影响。"
	var l := Look.text(Label.new(), note, 18, Look.DIM)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(l)
	var b := Look.button("返回", 46, 19)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.custom_minimum_size.x = 180
	b.pressed.connect(_close)
	_buttons["back"] = b
	foot.add_child(b)
	return a[0]


func _course_card(v: Dictionary) -> Control:
	var what_if: bool = v["hypothesis"]
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", Look.box(Color("23201a"), Look.GOLD if what_if else Color("5d5238"), 28))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	p.add_child(box)
	var kind := Look.text(Label.new(), "【历史假设】" if what_if else "【史实】", 19, Look.GOLD if what_if else Look.DIM)
	box.add_child(kind)
	box.add_child(Look.text(Label.new(), v["name"], 40))
	box.add_child(Look.text(Label.new(), v["sub"], 21, Look.DIM))
	var r := Look.rich(RichTextLabel.new(), 20)
	r.custom_minimum_size = Vector2(600, 250)
	r.text = v["text"] + "\n\n" + "\n".join((v["facts"] as Array).map(func(s: String) -> String: return "[color=#c9a24a]·[/color] " + s))
	box.add_child(r)
	var b := Look.main(Look.button("选择" + v["name"], 54))
	b.pressed.connect(func() -> void:
		Session.course = v["id"]
		Session.level = BattleState.Level.NORMAL
		Session.slot = ""
		get_tree().change_scene_to_file(Session.FIGHT))
	_buttons["course_" + v["id"]] = b
	box.add_child(b)
	return p


# ---- history and sources

func _history_page() -> Control:
	var a := _sheet(Vector2(1560, 900), "史料")
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	a[1].add_child(tabs)
	var r := Look.rich(RichTextLabel.new(), 21, false)
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.add_theme_constant_override("line_separation", 7)
	r.meta_underlined = true
	r.meta_clicked.connect(func(url: Variant) -> void: OS.shell_open(str(url)))
	var group: Array[Button] = []
	for i in PAGES.size():
		var b := Look.button(PAGES[i], 44, 19)
		b.toggle_mode = true
		tabs.add_child(b)
		group.append(b)
		_buttons["page%d" % i] = b
		b.pressed.connect(func() -> void:
			for k in group.size():
				group[k].button_pressed = k == i
			r.text = _history_text(i)
			r.scroll_to_line(0))
	a[1].add_child(r)
	var back := Look.button("返回", 46, 19)
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	back.custom_minimum_size.x = 180
	back.pressed.connect(_close)
	_buttons["back"] = back
	a[1].add_child(back)
	group[0].button_pressed = true
	r.text = _history_text(0)
	return a[0]


static func refs(list: Array) -> String:
	return "[font_size=16][color=#8f866f]" + "".join(list.map(func(n: float) -> String: return "[lb]%d[rb]" % int(n))) + "[/color][/font_size]"


func _cells(rows: Array, widths: Array) -> String:
	var t := "[table=%d]" % widths.size()
	for row: Array in rows:
		for i in widths.size():
			t += "[cell expand=%d padding=0,7,26,7]%s[/cell]" % [widths[i], row[i]]
	return t + "[/table]"


func _history_text(i: int) -> String:
	var h := _history
	var head := func(s: String) -> String: return "[color=#c9a24a]%s[/color]" % s
	match i:
		0:
			return _cells((h["timeline"] as Array).map(func(e: Array) -> Array: return [head.call(e[0]), e[1] + " " + refs(e[2])]), [2, 9])
		1:
			var rows := [[head.call("历史原因【史实】" + refs(h["why_sources"])), head.call("游戏里怎么体现【玩法】")]]
			return _cells(rows + h["why"], [1, 1])
		2:
			var rows := [[head.call("问题"), head.call("不同的说法"), head.call("游戏采用")]]
			return "资料互相冲突的地方，不要当成定论。\n\n" + _cells(rows + (h["disputes"] as Array).map(func(e: Array) -> Array:
				return [e[0], (e[1] as String).replace("[", "[lb]"), e[2]]), [3, 6, 4])
		3:
			return _cells((h["tags"] as Array).map(func(e: Array) -> Array: return [head.call("【%s】" % e[0]), e[1]]), [2, 9])
		4:
			return "这些还没有查到可靠资料。游戏里凡是用到的地方，都标了【待核实】或【推定】。\n\n" + "\n".join((h["unknown"] as Array).map(func(s: String) -> String: return "[color=#c9a24a]·[/color] " + s))
	var t := "点网址会在浏览器里打开。\n"
	var n := 0
	for s: Array in h["sources"]:
		n += 1
		t += "\n[color=#c9a24a][lb]%d[rb][/color] %s\n[font_size=16][color=#8fb7d6][url=%s]%s[/url][/color]%s[/font_size]" % [n, s[0], s[1], s[1], "　[color=#8f866f]%s[/color]" % s[2] if s[2] != "" else ""]
	return t
