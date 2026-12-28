extends Node2D
## Title screen: new battle with the choice of its course, going on, the opening film, sources, settings.

const PAGES := ["时间线", "", "不同的说法", "怎么读标注", "没有查清的", "来源"]

var _settings := GameSettings.new()
var _ground := MapGround.new()
var _cam := MapCamera.new()
var _ui := CanvasLayer.new()
var _theme := Look.theme()
var _menu := VBoxContainer.new()
var _menu_sheet := PanelContainer.new()     ## the title and the buttons, on a sheet pinned to the map
var _frame := MapSheet.new()                 ## the margin, grid and legend of the map sheet: scripts/ui/map_sheet.gd
var _page: Control
var _buttons: Dictionary[String, Button] = {}
var _time := 0.0
var _history: Dictionary
var _texts: Dictionary
var _size := Vector2.ZERO
var _wipe_until := 0
var memorial: Memorial       ## one person of the gallery, while open


func _ready() -> void:
	View3D.wanted = false          # the battles open in 2D unless the 3D sample is asked for again
	RenderingServer.set_default_clear_color(Color("1d1a16"))
	_history = Session.json("history.json")
	_texts = Session.json("texts.json")
	var desk := SoundDesk.of(get_tree())
	SoundDesk.apply(_settings)
	desk.play("menu")
	FrameMeter.watch(self)
	_size = HexMap.load_file(Session.folder() + "/map.json").size
	add_child(_ground)
	_ground.setup(Session.folder() + "/map", _size)
	_cam.map_size = _size
	add_child(_cam)
	_cam.set_process(false)
	_cam.set_process_unhandled_input(false)
	add_child(_ui)
	_backdrop()
	_title()
	Session.solo = ""          # only the single-division page starts a battle of that mode
	Session.short = ""         # only the list of short levels starts one of them
	match Session.page:
		"solo":
			_solo()
		"short":
			_open(_short_page())
		"choice":
			_open(_choice_page())
		"campaign":
			_open(_campaign_page())
	Session.page = ""


func _process(dt: float) -> void:
	_time += dt
	_cam.set_view(_size * 0.5 + Vector2(sin(_time * 0.05) * 1300.0, cos(_time * 0.037) * 900.0), 0.34)
	_frame.follow(_cam.position, _cam.zoom.x)


## The slowly moving map below, printed like an old staff map (scripts/staff_map.gdshader), in its sheet's frame.
func _backdrop() -> void:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/staff_map.gdshader")
	m.set_shader_parameter("paper", ImageTexture.create_from_image(Look.paper()))
	m.set_shader_parameter("tile", float(Look.TILE))
	r.material = m
	_ui.add_child(r)
	_ui.add_child(_frame)


func _title() -> void:
	_menu_sheet.theme = _theme
	_menu_sheet.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_menu_sheet.offset_left = 96
	_menu_sheet.offset_right = 660
	_menu_sheet.offset_top = 56
	_menu_sheet.offset_bottom = -56
	_menu_sheet.add_theme_stylebox_override("panel", Look.sheet(28))
	_ui.add_child(_menu_sheet)
	_menu.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.add_theme_constant_override("separation", 9)
	_menu_sheet.add_child(_menu)
	_menu.add_child(Look.stamp(Label.new(), "作战要图", 22))
	_menu.add_child(Look.text(Label.new(), _texts["title"], 88))
	_menu.add_child(Look.text(Label.new(), _texts["sub"], 28, Look.SOFT))
	var gap := Control.new()
	gap.custom_minimum_size.y = 18
	_menu.add_child(gap)
	Look.main(_button(_menu, "new", "新战役", _new_battle))
	_button(_menu, "solo", "单支部队：只带一个师", _solo)
	_button(_menu, "short", "短关卡：十分钟一局", func() -> void: _open(_short_page()))
	var slot := SaveFile.newest()
	var b := _button(_menu, "continue", "继续上次", func() -> void:
		Session.slot = slot
		Session.battle = SaveFile.battle_of(slot)
		get_tree().change_scene_to_file(Session.FIGHT))
	b.disabled = slot == ""
	if slot != "":
		var when := str(SaveFile.read(slot).get("when", ""))
		b.text = "继续上次" + ("　" + when if when != "" else "")
	_button(_menu, "film", "开场动画", func() -> void: get_tree().change_scene_to_file(Session.OPENING))
	_button(_menu, "theatre", "战区全图", func() -> void: _theatre())
	_button(_menu, "history", "史料", func() -> void: _open(_history_page()))
	_button(_menu, "heroes", "将领与英烈", func() -> void: _open(_heroes_page()))
	_button(_menu, "settings", "设置", func() -> void: _open(_settings_page()))
	_button(_menu, "quit", "退出", func() -> void: _quit())
	var foot := Look.text(Label.new(), "这是有大量军人和平民死伤的真实战争。史实、推定和玩法设计的区别，见“史料”。", 16, Look.PALE)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.custom_minimum_size = Vector2(480, 56)
	foot.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_menu.add_child(foot)


func _button(to: Control, id: String, s: String, what: Callable) -> Button:
	var b := Look.button(s, 52, 22)
	b.pressed.connect(what)
	_buttons[id] = b
	to.add_child(b)
	return b


func _new_battle() -> void:
	_open(_battle_page())


## One division through the four battles, the others moved by the computer (scripts/ui/solo_page.gd).
func _solo() -> void:
	var p := SoloPage.new()
	p.back.connect(_close)
	_open(p)


func _begin(id: String) -> void:
	if not Session.about(id)["ready"]:       # only the map to look at
		Session.battle = id
		Session.course = "history"
		Session.slot = ""
		get_tree().change_scene_to_file(Session.FIGHT)
		return
	if Session.battle != id:             # the backdrop, the sources and the film belong to the battle
		Session.battle = id
		Session.page = "choice" if id in _settings.seen else ""
		if Session.page != "":
			get_tree().reload_current_scene()
			return
	if id in _settings.seen:
		_open(_choice_page())
	else:
		Session.page = "choice"
		get_tree().change_scene_to_file(Session.OPENING)


func _quit() -> void:
	SoundDesk.of(get_tree()).quit()


func _open(p: Control) -> void:
	_close()
	_page = p
	_menu_sheet.visible = false
	_ui.add_child(p)


func _close() -> void:
	if _page:
		_page.queue_free()
		_page = null
	_menu_sheet.visible = true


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
	p.add_theme_stylebox_override("panel", Look.sheet(26))
	back.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	p.add_child(v)
	if heading != "":
		v.add_child(Look.stamp(Label.new(), heading, 34))
	return [back, v]


## The whole of Shanghai and the divisions of both sides.
func _theatre() -> void:
	var t := TheatrePage.new()
	add_child(t)
	t.closed.connect(t.queue_free)


func _settings_page() -> Control:
	var back := CenterContainer.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	var s := SettingsBox.new(_settings)
	s.changed.connect(func() -> void: SoundDesk.apply(_settings); _settings.save())
	s.closed.connect(_close)
	_buttons["settings_ok"] = s.ok
	back.add_child(s)
	return back


# ---- choosing the battle

func _battle_page() -> Control:
	var a := _sheet(Vector2(1780, 0), "打哪一场？")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 20)
	a[1].add_child(grid)
	for b: Dictionary in Session.battles():
		grid.add_child(_card(b["date"] if b["ready"] else b["date"] + "　制作中", b["name"], "", b["text"], b["facts"], "选择" + b["name"] if b["ready"] else "先看地图", false, "battle_" + b["id"], func() -> void:
			Session.campaign = false
			_begin(b["id"]), true))
		_buttons["battle_" + b["id"]].disabled = not b["ready"] and not b["map"]
		if b["id"] != Session.LAST_AFTER:
			continue
		var w: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Session.LAST_DATA))       # the short fight stands beside the battles
		grid.add_child(_card(w["card"]["date"], w["title"], _best_line(w), w["card"]["text"], w["card"]["facts"], "选择" + w["title"], false, "last", func() -> void: get_tree().change_scene_to_file(Session.LAST), true))
	grid.add_child(_campaign_card())
	a[1].add_child(_foot("单独打的各场分开存档，互不影响。四行仓库不存档。", _close))
	return a[0]


# ---- the short levels of about ten minutes, with stars (battles/short.json, scripts/core/stars.gd)

## The best result of a short level in one line: its stars and how it went, or that it was never played.
static func _best_line(level: Dictionary) -> String:
	var b := Stars.best(level["id"])
	if b.is_empty():
		return "还没有打过　" + Stars.marks(0, level["goals"].size())
	return "最好成绩 %s　%s" % [Stars.marks(b["stars"], level["goals"].size()), b["line"]]


func _short_page() -> Control:
	var a := _sheet(Vector2(1500, 0), "短关卡：十分钟一局")
	var why := Look.text(Label.new(), "几个连守一座城、一栋楼，回合少、目标清楚。每一关有三个目标，做到一个得一颗星，记下最好的成绩。打完可以看历史上真实的经过。", 19, Look.SOFT)
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.custom_minimum_size.x = 1400
	a[1].add_child(why)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	a[1].add_child(row)
	for e: Dictionary in Session.shorts():
		var d: Dictionary = e["level"]
		var met: Array = Stars.best(d["id"]).get("met", [])          # the goals of the best game are filled in
		var goals := ""
		for i in d["goals"].size():
			goals += "\n%s %s" % ["[color=#7a5000]★[/color]" if i < met.size() and met[i] else "☆", d["goals"][i]["text"]]
		var c := _card(d["card"]["date"], d["title"], _best_line(d), d["card"]["text"] + "\n\n[color=#6b440c]星级目标[/color]" + goals, d["card"]["facts"], "开始：" + d["title"], e["id"] == "baoshan", "short_" + e["id"], func() -> void:
			Session.short = e["data"]
			get_tree().change_scene_to_file(Session.LAST))
		row.add_child(c)
	a[1].add_child(_foot("短关卡不存档，也不影响战役和会战。", _close))
	return a[0]


# ---- the four battles one after another

func _campaign_card() -> Control:
	var c := Campaign.open()
	var next := c.next_battle()
	var facts: Array = []
	for b in c.order:
		if c.done.has(b):
			facts.append("%s：%s" % [c.short[b], ResultPage.NAMES[c.done[b]["result"]]])
	if facts.is_empty():
		facts = ["四场，约要十几个小时", "也可以随时停下，下次接着打"]
	var yes := "从第一场开始" if not c.started() else "继续：第%d场 %s" % [c.number(next), Session.about(next)["name"]] if next != "" else "重新开始会战"
	var p := _card("连着打四场", "整个会战", "", "从8月的市区攻坚打到11月的大撤退。打过仗的师带着番号和战绩往下走：上一场保得好，下一场兵力多；打残了，下一场就弱。历史走向不变。", facts, yes, true, "campaign", func() -> void:
		if next == "":
			c.clear()
		Session.campaign = true
		_begin(c.order[0] if next == "" else next), true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	p.get_child(0).add_child(row)
	var see := Look.button("部队战绩", 40, 17)
	see.disabled = not c.started()
	see.pressed.connect(func() -> void: _open(_campaign_page()))
	_buttons["campaign_roster"] = see
	row.add_child(see)
	var again := Look.button("从头再来", 40, 17)
	again.disabled = not c.started() or next == ""
	again.pressed.connect(func() -> void:
		if Time.get_ticks_msec() > _wipe_until:      # throws away the record of the battles played, so it takes two clicks
			_wipe_until = Time.get_ticks_msec() + 4000
			again.text = "再点一次：清掉战绩"
			return
		c.clear()
		_open(_battle_page()))
	_buttons["campaign_again"] = again
	row.add_child(again)
	return p


## What the battles so far left of each division, and the next battle.
func _campaign_page() -> Control:
	var c := Campaign.open()
	var next := c.next_battle()
	var a := _sheet(Vector2(1760, 0), "整个会战：部队战绩")
	var change := {}
	if next != "":
		change = c.changes(BattleState.load_battle(Session.BATTLES + "/" + next, 0))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 8)
	const WIDE := [230, 300, 300, 300, 300, 200]
	var cell := func(t: String, i: int) -> void:
		var r := Look.rich(RichTextLabel.new(), 16)
		r.custom_minimum_size.x = WIDE[i]
		r.text = t
		grid.add_child(r)
	cell.call("[color=#6b440c]部队[/color]", 0)
	for i in c.order.size():
		cell.call("[color=#6b440c]%d　%s[/color]" % [i + 1, c.short[c.order[i]]], i + 1)
	cell.call("[color=#6b440c]%s[/color]" % ("下一场：" + c.short[next] if next != "" else ""), 5)
	var rows := 0
	for f: Dictionary in c.formations:
		var any: bool = next != "" and f["units"].has(next) and not c.before(f, next).is_empty()
		for b in c.order:
			any = any or c.done.get(b, {}).get("kept", {}).has(f["key"])
		if not any:
			continue
		rows += 1
		cell.call("[font_size=19]%s[/font_size]" % f["name"], 0)
		for i in c.order.size():
			var r: Dictionary = c.done.get(c.order[i], {}).get("kept", {}).get(f["key"], {})
			cell.call(c.deeds_line(r) if not r.is_empty() else "[color=#8c7d60]还没打[/color]" if f["units"].has(c.order[i]) and not c.done.has(c.order[i]) else "", i + 1)
		var n: Variant = change.get(f["units"].get(next, [""])[0]) if next != "" else null
		cell.call("" if n == null else ("兵力不变" if n == 0 else "[color=%s]兵力%+d[/color]" % ["#1b467a" if n > 0 else "#98281a", n]), 5)
	if rows > 0:
		a[1].add_child(grid)
	else:
		a[1].add_child(Look.text(Label.new(), "还没有打完一场。", 20, Look.SOFT))
	var reviews := Review.links(c, func(to: Control, id: String, s: String, what: Callable) -> Button:
		var b := _button(to, id, s, what)
		b.custom_minimum_size.y = 44
		b.add_theme_font_size_override("font_size", 18)
		return b)
	if reviews.get_child_count() > 0:
		a[1].add_child(reviews)
	var note := Look.rich(RichTextLabel.new(), 16)
	note.text = "[color=#5d4f37]保住：这一场结束时，这个师还剩多少兵力。下一场的兵力按它比历史上多保住还是少保住来定【玩法】：照历史打法，兵力和单独打时一样。番号的对应来自各场的部队资料【史实】。[/color]"
	a[1].add_child(note)
	var foot := _foot("会战打完了。" if next == "" else "下一场：第%d场 %s" % [c.number(next), Session.about(next)["name"]], func() -> void: _open(_battle_page()))
	var go := Look.main(Look.button("开始第%d场" % c.number(next) if next != "" else "看总结：会战的三个月", 50, 20))
	go.size_flags_horizontal = Control.SIZE_SHRINK_END
	go.custom_minimum_size.x = 300
	go.pressed.connect(func() -> void:
		if next == "":
			Session.battle = c.order[-1]
			Session.film = "ending.json"
			get_tree().change_scene_to_file(Session.OPENING)
			return
		Session.campaign = true
		_begin(next))
	_buttons["campaign_next"] = go
	foot.add_child(go)
	foot.move_child(go, 1)
	a[1].add_child(foot)
	return a[0]


# ---- choosing the course of events

func _choice_page() -> Control:
	var c := Campaign.open() if Session.campaign else null
	var a := _sheet(Vector2(1480, 0), "第%d场　%s：从哪里开始？" % [c.number(Session.battle), Session.about()["name"]] if c else "从哪里开始？")
	if c:
		var lines := c.roster(Session.battle, c.changes(BattleState.load_battle(Session.folder(), 0)))
		if not lines.is_empty():
			var r := Look.rich(RichTextLabel.new(), 18)
			r.custom_minimum_size.x = 1400
			r.text = "[color=#6b440c]从前面几场带来的部队[/color]\n" + "\n".join(lines)
			a[1].add_child(r)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	a[1].add_child(row)
	var teach: Button = null
	if FileAccess.file_exists(Session.folder() + "/tutorial.json"):      # only the first battle teaches
		teach = Look.button("", 50, 19)
		teach.toggle_mode = true
		teach.toggled.connect(func(on: bool) -> void: teach.text = "边打边教：%s　　头两个回合一步一步带你玩" % ("开" if on else "关"))
		teach.button_pressed = not _settings.taught
		teach.toggled.emit(teach.button_pressed)
		_buttons["teach"] = teach
	for v: Dictionary in Session.json("units.json")["variants"]:
		var what_if: bool = v["hypothesis"]
		row.add_child(_card("【历史假设】" if what_if else "【史实】", v["name"], v["sub"], v["text"], v["facts"], "选择" + v["name"], what_if, "course_" + v["id"], func() -> void:
			Session.course = v["id"]
			Session.level = BattleState.Level.NORMAL
			Session.slot = ""
			Session.teach = teach != null and teach.button_pressed
			get_tree().change_scene_to_file(Session.FIGHT)))
	if teach:
		a[1].add_child(teach)
	var note := "下一步可以选难度，也可以调整部队的位置。"
	if SaveFile.exists(Session.save_name("auto")):
		note += "开始以后会覆盖这场战役的自动存档，手动保存的不受影响。"
	var foot := _foot(note, func() -> void: _open(_battle_page()))
	if Replay.exists(Session.folder()):     # watch the battle as it went in 1937, like a documentary
		var w := Look.button("看历史经过：像纪录片一样", 46, 19)
		w.size_flags_horizontal = Control.SIZE_SHRINK_END
		w.custom_minimum_size.x = 280
		w.pressed.connect(func() -> void:
			Session.watch = true
			Session.course = "history"
			Session.level = BattleState.Level.NORMAL
			Session.slot = ""
			Session.teach = false
			get_tree().change_scene_to_file(Session.FIGHT))
		_buttons["watch"] = w
		foot.add_child(w)
		foot.move_child(w, 1)
	if Session.battle == View3D.BATTLE:     # the same battle as a 3D sandbox model (scripts/ui/view3d/view_3d.gd)
		var d := Look.button("3D样板：立体沙盘", 46, 19)
		d.size_flags_horizontal = Control.SIZE_SHRINK_END
		d.custom_minimum_size.x = 230
		d.tooltip_text = "按史实路线开局，用立体沙盘看。规则和2D一样，打的时候随时可以切回2D。"
		d.pressed.connect(func() -> void:
			View3D.wanted = true
			Session.course = "history"
			Session.level = BattleState.Level.NORMAL
			Session.slot = ""
			Session.teach = false
			get_tree().change_scene_to_file(Session.FIGHT))
		_buttons["three_d"] = d
		foot.add_child(d)
		foot.move_child(d, 1)
	if Session.json("texts.json").has("ending"):     # the campaign in one minute
		var b := Look.button("看总结：会战的三个月", 46, 19)
		b.size_flags_horizontal = Control.SIZE_SHRINK_END
		b.custom_minimum_size.x = 260
		b.pressed.connect(func() -> void:
			Session.film = "ending.json"
			get_tree().change_scene_to_file(Session.OPENING))
		_buttons["ending"] = b
		foot.add_child(b)
		foot.move_child(b, 1)
	a[1].add_child(foot)
	return a[0]


## The line under the cards with the way back.
func _foot(note: String, back: Callable) -> Control:
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 20)
	var l := Look.text(Label.new(), note, 18, Look.SOFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(l)
	var b := Look.button("返回", 46, 19)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.custom_minimum_size.x = 180
	b.pressed.connect(back)
	_buttons["back"] = b
	foot.add_child(b)
	return foot


func _card(kind: String, heading: String, sub: String, text: String, facts: Array, yes: String, gold: bool, id: String, what: Callable, low := false) -> Control:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", Look.marked(20 if low else 26) if gold else Look.slip(20 if low else 28))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8 if low else 14)
	p.add_child(box)
	box.add_child(Look.text(Label.new(), kind, 19, Look.MARK if gold else Look.SOFT))
	box.add_child(Look.text(Label.new(), heading, 40))
	if sub != "":
		box.add_child(Look.text(Label.new(), sub, 21, Look.SOFT))
	var r := Look.rich(RichTextLabel.new(), 20)
	r.custom_minimum_size = Vector2(510 if low else 600, 0 if low else 250)
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.text = text + "\n\n" + "\n".join(facts.map(func(s: String) -> String: return "[color=#6b440c]·[/color] " + s))
	box.add_child(r)
	var b := Look.main(Look.button(yes, 54))
	b.pressed.connect(what)
	_buttons[id] = b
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
		var b := Look.button(PAGES[i] if PAGES[i] != "" else _history["why_title"], 44, 19)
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


## The commanders and the fallen of the four battles, a column for each battle and one for those beyond the maps.
func _heroes_page() -> Control:
	var a := _sheet(Vector2(1700, 0), "将领与英烈")
	var why := Look.text(Label.new(), "淞沪会战中阵亡、殉国或负伤的中国将领和军官，以及几处著名的坚守。只收有出处的话；没有出处的，宁可不写。点名字，看他们的事迹。在战役里，这些人所在的部队被打光时，也会出现这一页。名字旁边的头像是用代码画的示意像，不是照片，也不是本人的相貌。", 18, Look.SOFT)
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.custom_minimum_size.x = 1600
	a[1].add_child(why)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	a[1].add_child(cols)
	var groups: Array = []
	for b: Dictionary in Session.battles():
		groups.append([b["id"], b["name"], b["date"]])
	groups.append(["", "四场地图以外", "宝山、月浦、四行仓库"])
	for g: Array in groups:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(v)
		v.add_child(Look.text(Label.new(), g[1], 24, Look.MARK))
		v.add_child(Look.text(Label.new(), g[2], 16, Look.PALE))
		for h: Dictionary in Heroes.all():
			if h["battle"] != g[0]:
				continue
			var b := Look.button("%s　%s\n%s" % [h["name"], h["fate"], String(h["date"]).trim_prefix("1937年")], 68, 18)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			for k in ["normal", "hover", "pressed", "hover_pressed"]:
				var sb: StyleBox = b.get_theme_stylebox(k).duplicate()
				sb.content_margin_left = 16
				b.add_theme_stylebox_override(k, sb)
			var who := Portraits.of_hero(h["id"])         # his head beside his name (示意像, or the player's photo)
			if not who.is_empty():
				b.icon = Portraits.badge(who["id"])
				b.expand_icon = true
				b.add_theme_constant_override("icon_max_width", 52)
			b.pressed.connect(func() -> void: _remember(h))
			_buttons["hero_" + h["id"]] = b
			v.add_child(b)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	foot.alignment = BoxContainer.ALIGNMENT_END
	a[1].add_child(foot)
	var all := Look.button("各部队的将领（%d位，示意像）" % Portraits.all().size(), 46, 19)
	all.custom_minimum_size.x = 360
	all.pressed.connect(func() -> void:
		var c := CommanderPage.new()
		c.back.connect(func() -> void: _open(_heroes_page()))
		_open(c))
	_buttons["commanders"] = all
	foot.add_child(all)
	var back := Look.button("返回", 46, 19)
	back.custom_minimum_size.x = 180
	back.pressed.connect(_close)
	_buttons["back"] = back
	foot.add_child(back)
	return a[0]


func _remember(h: Dictionary) -> void:
	if memorial:
		return
	memorial = Memorial.new([h])
	add_child(memorial)
	memorial.closed.connect(func() -> void: memorial = null)


static func refs(list: Array) -> String:
	return "[font_size=16][color=#5d4f37]" + "".join(list.map(func(n: float) -> String: return "[lb]%d[rb]" % int(n))) + "[/color][/font_size]"


func _cells(rows: Array, widths: Array) -> String:
	var t := "[table=%d]" % widths.size()
	for row: Array in rows:
		for i in widths.size():
			t += "[cell expand=%d padding=0,7,26,7]%s[/cell]" % [widths[i], row[i]]
	return t + "[/table]"


func _history_text(i: int) -> String:
	var h := _history
	var head := func(s: String) -> String: return "[color=#6b440c]%s[/color]" % s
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
			return "这些还没有查到可靠资料。游戏里凡是用到的地方，都标了【待核实】或【推定】。\n\n" + "\n".join((h["unknown"] as Array).map(func(s: String) -> String: return "[color=#6b440c]·[/color] " + s))
	var t := "点网址会在浏览器里打开。\n"
	var n := 0
	for s: Array in h["sources"]:
		n += 1
		t += "\n[color=#6b440c][lb]%d[rb][/color] %s\n[font_size=16][color=#1b467a][url=%s]%s[/url][/color]%s[/font_size]" % [n, s[0], s[1], s[1], "　[color=#5d4f37]%s[/color]" % s[2] if s[2] != "" else ""]
	return t
