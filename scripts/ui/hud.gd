class_name Hud
extends CanvasLayer
## Side panel, day card and messages. Only shows things and reports button presses.

signal pressed(what: String)
signal place_chosen(place: Dictionary)

const WIDTH := 380.0
const PAPER := Color("ddd5c0")
const DIM := Color("b8aa84")
const GOLD := Color("c9a24a")

var font: Font
var state: BattleState
var grid_on := true
var names_on := true
var _title := Label.new()
var _sub := Label.new()
var _event := Label.new()
var _info := RichTextLabel.new()
var _goals := VBoxContainer.new()
var _places := GridContainer.new()
var _goal_flags: Dictionary[String, Label] = {}
var _buttons: Dictionary[String, Button] = {}
var _deploy := VBoxContainer.new()
var _play := VBoxContainer.new()
var _card := PanelContainer.new()
var _card_text := RichTextLabel.new()
var _toast := Label.new()
var _toast_tween: Tween
var _theme := Theme.new()


func setup(p_state: BattleState, p_font: Font) -> void:
	state = p_state
	font = p_font
	_theme.default_font = font
	_theme.default_font_size = 18
	_side_panel()
	_day_card()
	_toast.theme = _theme
	_toast.add_theme_font_size_override("font_size", 22)
	_toast.add_theme_color_override("font_color", PAPER)
	_toast.add_theme_stylebox_override("normal", _box(Color(0.1, 0.095, 0.085, 0.94), Color("8f7b45"), 14))
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_top = 26
	_toast.offset_left = -WIDTH * 0.5
	_toast.offset_right = -WIDTH * 0.5
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	add_child(_toast)


func _box(bg: Color, edge: Color, margin := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(2)
	if margin > 0:
		s.set_content_margin_all(margin)
	return s


func _side_panel() -> void:
	var bg := PanelContainer.new()
	bg.theme = _theme
	bg.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	bg.offset_left = -WIDTH
	var st := _box(Color(0.1, 0.095, 0.085, 0.97), Color("8f7b45"), 18)
	st.set_border_width_all(0)
	st.border_width_left = 2
	bg.add_theme_stylebox_override("panel", st)
	add_child(bg)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	bg.add_child(box)
	_style(_title, 29, PAPER)
	box.add_child(_title)
	_style(_sub, 17, DIM)
	box.add_child(_sub)
	_style(_event, 16, PAPER)
	_event.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_event.custom_minimum_size.x = WIDTH - 40
	box.add_child(_event)
	box.add_child(HSeparator.new())

	var tabs := HBoxContainer.new()
	box.add_child(tabs)
	var a := _button(tabs, "", "目标")
	var b := _button(tabs, "", "地点")
	for t: Button in [a, b]:
		t.toggle_mode = true
	a.button_pressed = true
	a.pressed.connect(func() -> void: _tab(a, b, true))
	b.pressed.connect(func() -> void: _tab(a, b, false))
	_goals.add_theme_constant_override("separation", 3)
	box.add_child(_goals)
	for id in state.objectives:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_goals.add_child(row)
		var p := state.map.place(id)
		var g := _button(row, "", "陆战队司令部" if id == "hq" else p["name"], 31)
		g.pressed.connect(func() -> void: place_chosen.emit(p))
		var l := Label.new()
		_style(l, 16, PAPER)
		l.custom_minimum_size.x = 92
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(l)
		_goal_flags[id] = l
	_places.columns = 2
	_places.add_theme_constant_override("h_separation", 6)
	_places.add_theme_constant_override("v_separation", 3)
	_places.visible = false
	box.add_child(_places)
	for p in state.map.places:
		if not p["id"] in state.objectives and not p["id"] in ["zhabei", "hongkou", "yangpu", "pudong", "consul"]:
			_button(_places, "", p["name"], 31).pressed.connect(func() -> void: place_chosen.emit(p))
	box.add_child(HSeparator.new())

	_info.bbcode_enabled = true
	_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info.add_theme_color_override("default_color", PAPER)
	_info.add_theme_font_size_override("normal_font_size", 18)
	box.add_child(_info)

	box.add_child(_deploy)
	_button(_deploy, "restore", "恢复历史部署")
	_main(_button(_deploy, "start", "部署完毕，开始战役", 48))
	box.add_child(_play)
	var r1 := HBoxContainer.new()
	_play.add_child(r1)
	_button(r1, "next", "下一个部队")
	_button(r1, "undo", "撤销移动")
	_main(_button(_play, "end", "结束回合", 48))
	var r2 := HBoxContainer.new()
	box.add_child(r2)
	_button(r2, "save", "保存")
	_button(r2, "load", "读取")
	_button(r2, "load_auto", "读自动存档")
	var r3 := HBoxContainer.new()
	box.add_child(r3)
	for k: Array in [["grid", "六角格"], ["names", "地名"]]:
		var t := _button(r3, k[0], k[1])
		t.toggle_mode = true
		t.button_pressed = true
	_button(r3, "all", "看全图")
	var help := Label.new()
	_style(help, 14, Color("8f866f"))
	help.text = "拖动地图；滚轮或双指开合缩放；右键取消选择"
	box.add_child(help)


func _tab(a: Button, b: Button, goals: bool) -> void:
	a.button_pressed = goals
	b.button_pressed = not goals
	_goals.visible = goals
	_places.visible = not goals


func _style(l: Label, fs: int, col: Color) -> void:
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)


func _button(to: Control, id: String, s: String, h := 36.0) -> Button:
	var b := Button.new()
	b.text = s
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = h
	b.add_theme_font_size_override("font_size", 17)
	for k: Array in [["normal", "2a261f", "5d5238"], ["hover", "3a3428", "a08a4e"], ["pressed", "4a4026", "c9a24a"], ["hover_pressed", "544a2e", "d8b45c"], ["disabled", "1d1a16", "3a3428"]]:
		b.add_theme_stylebox_override(k[0], _box(Color(k[1]), Color(k[2])))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, PAPER)
	b.add_theme_color_override("font_disabled_color", Color("5d5644"))
	if id != "":
		_buttons[id] = b
		b.pressed.connect(func() -> void: pressed.emit(id))
	to.add_child(b)
	return b


func _main(b: Button) -> void:
	b.add_theme_font_size_override("font_size", 21)
	b.add_theme_stylebox_override("normal", _box(Color("35526f"), Color("8fb7d6")))
	b.add_theme_stylebox_override("hover", _box(Color("41658a"), Color("cfe0ec")))
	b.add_theme_stylebox_override("pressed", _box(Color("2a415a"), Color("cfe0ec")))


func _day_card() -> void:
	_card.theme = _theme
	_card.add_theme_stylebox_override("panel", _box(Color("1a1815"), Color("8f7b45"), 26))
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_card.offset_left = -330 - WIDTH * 0.5
	_card.offset_right = 330 - WIDTH * 0.5
	_card.offset_top = -170
	_card.offset_bottom = 170
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card.visible = false
	add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_card.add_child(v)
	_card_text.bbcode_enabled = true
	_card_text.fit_content = true
	_card_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_text.add_theme_color_override("default_color", PAPER)
	_card_text.add_theme_font_size_override("normal_font_size", 20)
	v.add_child(_card_text)
	_button(v, "card_ok", "继续", 44)


# ---- called by the game

func show_card(text: String) -> void:
	_card_text.text = text
	_card.visible = true


func hide_card() -> void:
	_card.visible = false


func card_open() -> bool:
	return _card.visible


func toast(s: String, seconds := 2.6) -> void:
	_toast.text = s
	_toast.modulate.a = 1.0
	_toast.visible = true
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(seconds)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)
	_toast_tween.tween_callback(_toast.hide)


func describe(s: String) -> void:
	_info.text = s


func update(can_undo: bool, waiting: int) -> void:
	var deploy := state.phase == BattleState.Phase.DEPLOY
	_deploy.visible = deploy
	_play.visible = not deploy
	if deploy:
		_title.text = "战前部署"
		_sub.text = "淞沪会战　1937年8月14日"
		_event.text = "先点一个中国部队，再点一个发亮的格子。点到自己人就互换位置。"
	else:
		_title.text = state.date_text()
		var w: String = state.day_info().get("weather", "")
		_sub.text = "第%d回合，共%d回合%s" % [state.turn, state.turns, "　天气：" + w if w != "" else ""]
		_event.text = state.day_info().get("text", "")
	for id in state.objectives:
		var o := state.owners[id]
		_goal_flags[id].text = "中国军队" if o == "CN" else "日军" if o == "JP" else "争夺中"
		_goal_flags[id].add_theme_color_override("font_color", Color("8fb7d6") if o == "CN" else Color("d98a7a") if o == "JP" else GOLD)
	var over := state.phase == BattleState.Phase.OVER
	_buttons["undo"].disabled = not can_undo
	_buttons["next"].disabled = waiting == 0
	_buttons["next"].text = "下一个部队（%d）" % waiting if waiting > 0 else "都已行动"
	_buttons["end"].disabled = over
	_buttons["end"].text = "本章结束" if over else "结束回合"
