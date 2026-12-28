class_name SettingsBox
extends PanelContainer
## The settings window, used by the main menu and by the battle.

signal changed
signal closed

var ok := Look.button("完成", 42)


func _init(s: GameSettings) -> void:
	theme = Look.theme()
	add_theme_stylebox_override("panel", Look.box(Look.INK, Look.EDGE, 20))
	custom_minimum_size.x = 480
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	v.add_child(Look.text(Label.new(), "设置", 26))
	_choice(v, "战斗动画", GameSettings.SPEEDS, s, "speed")
	_choice(v, "背景音乐", GameSettings.MUSIC, s, "music")
	_choice(v, "历史解说", GameSettings.NARRATION, s, "narration")
	for k: Array in [["sound", "枪炮声"], ["shake", "镜头震动"], ["closeups", "交战时镜头推近"], ["flashes", "强闪光"], ["motion", "水面波光、雨的动画"], ["auto_next", "部队行动完，自动选下一个"], ["intents", "地图上标出日军意图（红箭头）"]]:
		var c := CheckButton.new()
		c.text = k[1]
		c.focus_mode = Control.FOCUS_NONE
		c.button_pressed = s.get(k[0])
		c.toggled.connect(func(on: bool) -> void: s.set(k[0], on); changed.emit())
		v.add_child(c)
	v.add_child(ok)
	ok.pressed.connect(func() -> void: closed.emit())


func _choice(to: Control, title: String, names: Array, s: GameSettings, key: String) -> void:
	var h := HBoxContainer.new()
	to.add_child(h)
	var l := Look.text(Label.new(), title, 18)
	l.custom_minimum_size.x = 100
	h.add_child(l)
	var group: Array[Button] = []
	for i in names.size():
		var b := Look.button(names[i], 40)
		b.toggle_mode = true
		b.button_pressed = i == s.get(key)
		h.add_child(b)
		group.append(b)
		b.pressed.connect(func() -> void:
			s.set(key, i)
			for k in group.size():
				group[k].button_pressed = k == i
			changed.emit())
