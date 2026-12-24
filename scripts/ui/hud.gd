class_name Hud
extends CanvasLayer
## Side panel, day card and messages. Only shows things and reports button presses.

signal pressed(what: String)
signal place_chosen(place: Dictionary)
signal settings_changed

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
var _ask := PanelContainer.new()
var _ask_text := RichTextLabel.new()
var _set := PanelContainer.new()
var _levels: Array[Button] = []
var _level_note := Label.new()
var _settings: GameSettings
var _card_row := HBoxContainer.new()


func setup(p_state: BattleState, p_font: Font, p_settings: GameSettings) -> void:
	state = p_state
	_settings = p_settings
	font = p_font
	_theme.default_font = font
	_theme.default_font_size = 18
	_side_panel()
	_day_card()
	_ask_box()
	_set_box()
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
	var lv := HBoxContainer.new()
	_deploy.add_child(lv)
	for i in 3:
		var t := _button(lv, "", ["简单", "普通", "困难"][i])
		t.toggle_mode = true
		t.pressed.connect(func() -> void: _set_level(i))
		_levels.append(t)
	_style(_level_note, 15, DIM)
	_level_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_level_note.custom_minimum_size = Vector2(WIDTH - 40, 42)
	_deploy.add_child(_level_note)
	_set_level(1)
	_button(_deploy, "restore", "恢复历史部署")
	_main(_button(_deploy, "start", "部署完毕，开始战役", 48))
	box.add_child(_play)
	var r0 := HBoxContainer.new()
	_play.add_child(r0)
	_button(r0, "build", "修街垒", 34)
	_button(r0, "lay", "埋地雷", 34)
	_button(r0, "sweep", "排雷", 34)
	_button(_play, "guns", "重炮", 34).toggle_mode = true
	var r1 := HBoxContainer.new()
	_play.add_child(r1)
	_button(r1, "next", "下一个部队")
	_button(r1, "undo", "撤销移动")
	_main(_button(_play, "end", "结束回合", 48))
	_button(_play, "stop", "到此收兵，结算战役", 34)
	var r2 := HBoxContainer.new()
	box.add_child(r2)
	_button(r2, "save", "保存")
	_button(r2, "load", "读取")
	_button(r2, "load_auto", "自动存档")
	_button(r2, "settings", "设置")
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
	_card_text.custom_minimum_size.x = 606
	_card_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_text.add_theme_color_override("default_color", PAPER)
	_card_text.add_theme_font_size_override("normal_font_size", 20)
	v.add_child(_card_text)
	v.add_child(_card_row)
	_button(_card_row, "card_ok", "继续", 44)
	_button(_card_row, "again", "重新开始", 44)


func _set_level(i: int) -> void:
	state.level = i as BattleState.Level
	for k in 3:
		_levels[k].button_pressed = k == i
	_level_note.text = ["简单：日军经常判断失误，18日后不发动反攻。", "普通：日军正常判断，18日后发动一次有限反攻。", "困难：在普通的基础上，日军舰炮每个白天多打1次。"][i]


## Forecast of a fight, beside the target.
func _ask_box() -> void:
	_ask.theme = _theme
	_ask.add_theme_stylebox_override("panel", _box(Color("1a1815"), Color("e0604a"), 14))
	_ask.visible = false
	add_child(_ask)
	var v := VBoxContainer.new()
	_ask.add_child(v)
	_ask_text.bbcode_enabled = true
	_ask_text.fit_content = true
	_ask_text.custom_minimum_size.x = 300
	_ask_text.add_theme_color_override("default_color", PAPER)
	_ask_text.add_theme_font_size_override("normal_font_size", 18)
	v.add_child(_ask_text)
	var h := HBoxContainer.new()
	v.add_child(h)
	_main(_button(h, "ask_yes", "进攻", 40))
	_button(h, "ask_no", "取消", 40)


func ask(text: String, yes: String, at: Vector2) -> void:
	_ask_text.text = text
	_buttons["ask_yes"].text = yes
	_ask.reset_size()
	_ask.visible = true
	var screen := get_viewport().get_visible_rect().size
	await get_tree().process_frame
	_ask.position = Vector2(clampf(at.x + 70, 10, screen.x - WIDTH - _ask.size.x - 10), clampf(at.y - _ask.size.y * 0.5, 10, screen.y - _ask.size.y - 10))


func hide_ask() -> void:
	_ask.visible = false


func _set_box() -> void:
	_set.theme = _theme
	_set.add_theme_stylebox_override("panel", _box(Color("1a1815"), Color("8f7b45"), 20))
	_set.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_set.offset_left = -240 - WIDTH * 0.5
	_set.offset_right = 240 - WIDTH * 0.5
	_set.grow_vertical = Control.GROW_DIRECTION_BOTH
	_set.visible = false
	add_child(_set)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_set.add_child(v)
	var t := Label.new()
	_style(t, 26, PAPER)
	t.text = "设置"
	v.add_child(t)
	var h := HBoxContainer.new()
	v.add_child(h)
	var l := Label.new()
	l.text = "战斗动画"
	l.custom_minimum_size.x = 100
	h.add_child(l)
	var group: Array[Button] = []
	for i in 3:
		var b := _button(h, "", GameSettings.SPEEDS[i], 40)
		b.toggle_mode = true
		b.button_pressed = i == _settings.speed
		group.append(b)
		b.pressed.connect(func() -> void:
			_settings.speed = i
			for k in 3:
				group[k].button_pressed = k == i
			settings_changed.emit())
	for k: Array in [["shake", "镜头震动"], ["flashes", "强闪光"], ["sound", "声音"]]:
		var c := CheckButton.new()
		c.text = k[1]
		c.focus_mode = Control.FOCUS_NONE
		c.button_pressed = _settings.get(k[0])
		c.toggled.connect(func(on: bool) -> void: _settings.set(k[0], on); settings_changed.emit())
		v.add_child(c)
	_button(v, "settings_ok", "完成", 42)


func show_settings(on: bool) -> void:
	_set.visible = on


# ---- called by the game

func show_card(text: String, ended := false) -> void:
	_card_text.text = text
	_buttons["card_ok"].text = "看看战场" if ended else "继续"
	_buttons["again"].visible = ended
	_card.offset_top = -120      # shrink first; it grows both ways to fit the text
	_card.offset_bottom = 120
	_card.visible = true


func hide_card() -> void:
	_card.visible = false


func card_open() -> bool:
	return _card.visible or _set.visible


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


func hide_toast() -> void:
	_toast.visible = false


func describe(s: String) -> void:
	_info.text = s


## `sel` is the chosen unit, `aiming` tells that the heavy guns are looking for a target.
func update(sel: BattleUnit, aiming: bool) -> void:
	var deploy := state.phase == BattleState.Phase.DEPLOY
	var mine := state.phase == BattleState.Phase.PLAY
	var foe := state.phase == BattleState.Phase.ENEMY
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
		_event.text = "损失　中国军队 %d / %d　日军 %d" % [state.losses("CN"), state.total("CN"), state.losses("JP")]
		if state.owners["huishan"] == "CN" and not state.cut:
			_event.text += "\n汇山码头已守住 %d 回合，还要 %d 回合" % [state.hold, 2 - state.hold]
	for id in state.objectives:
		var o := state.owners[id]
		_goal_flags[id].text = "中国军队" if o == "CN" else "日军" if o == "JP" else "争夺中"
		_goal_flags[id].add_theme_color_override("font_color", Color("8fb7d6") if o == "CN" else Color("d98a7a") if o == "JP" else GOLD)
	var n := state.waiting().size()
	_buttons["undo"].disabled = not state.can_undo()
	_buttons["next"].disabled = n == 0
	_buttons["next"].text = "下一个部队（%d）" % n if n > 0 else "都已行动"
	_buttons["end"].disabled = not mine and not foe
	_buttons["end"].text = "跳过日军动画" if foe else "结束回合" if mine else "本章结束"
	_buttons["stop"].visible = state.can_stop_here()
	_buttons["build"].disabled = sel == null or not state.can_build(sel)
	_buttons["lay"].disabled = sel == null or state.mine_cells(sel).is_empty()
	_buttons["lay"].text = "埋地雷（%d）" % state.mines_left
	_buttons["sweep"].disabled = sel == null or state.sweep_cells(sel).is_empty()
	_buttons["guns"].disabled = state.gun_targets().is_empty()
	_buttons["guns"].button_pressed = aiming
	_buttons["guns"].text = "重炮：选一个目标" if aiming else "重炮（夜间不能开火）" if mine and state.is_night() else "重炮（还能打 %d 次）" % state.guns_left
	for k in ["save", "load", "load_auto"]:
		_buttons[k].disabled = foe
