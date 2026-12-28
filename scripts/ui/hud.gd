class_name Hud
extends CanvasLayer
## Side panel, day card and messages. Only shows things and reports button presses.

signal pressed(what: String)
signal place_chosen(place: Dictionary)
signal settings_changed

const WIDTH := 380.0
const TEXT := Look.TEXT        ## the panel is a map sheet: scripts/ui/look.gd
const SOFT := Look.SOFT
const MARK := Look.MARK

var only: Dictionary = {}       ## single-division mode: the ids of the counters that take orders; empty for all
var font: Font
var state: BattleState
var grid_on := true
var names_on := true
var _title := Label.new()
var _sub := Label.new()
var _course := Label.new()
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
var _theme := Look.theme()
var _ask := PanelContainer.new()
var _ask_text := RichTextLabel.new()
var _ask_cell := Rect2()       ## the target on the screen, which the forecast must not cover
var _set: SettingsBox
var _levels: Array[Button] = []
var _shown_level := -1
var _covered := false          ## the result page lies over everything
var _level_note := Label.new()
var _settings: GameSettings
var _card_row := HBoxContainer.new()
var _guns := true              ## does the player have heavy guns in this battle
var _tactics := VBoxContainer.new()      ## the special actions of the chosen unit: scripts/ui/tactics_ui.gd
var _tactics_text := RichTextLabel.new()
var undo_why := ""             ## why the moves cannot be taken back now: scripts/ui/turn_flow.gd
var left_count := Callable()   ## how many units still have something to do; the battle screen sets it
var _glow: Tween               ## the end-turn button glows when everybody has acted
var held: Dictionary = {}      ## units on hold this turn, shared with scripts/ui/turn_flow.gd
var _lamp: Control             ## the side panel, which is lit by a lamp at night
var intent_line := ""          ## what reconnaissance makes out of the Japanese plan, in a line; the battle screen sets it
var planning := false          ## works are being put down before the battle: scripts/ui/plan_ui.gd
var _plan_text := RichTextLabel.new()


func setup(p_state: BattleState, p_font: Font, p_settings: GameSettings) -> void:
	state = p_state
	_settings = p_settings
	font = p_font
	_guns = state.support.any(func(d: Dictionary) -> bool: return d["side"] == BattleState.PLAYER)
	_side_panel()
	_day_card()
	_ask_box()
	_set_box()
	_toast.theme = _theme
	_toast.add_theme_font_size_override("font_size", 22)
	_toast.add_theme_color_override("font_color", TEXT)
	_toast.add_theme_stylebox_override("normal", Look.slip(16))
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_top = 26
	_toast.offset_left = -WIDTH * 0.5
	_toast.offset_right = -WIDTH * 0.5
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	add_child(_toast)


func _side_panel() -> void:
	var bg := PanelContainer.new()
	bg.theme = _theme
	bg.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	bg.offset_left = -WIDTH
	bg.add_theme_stylebox_override("panel", Look.sheet(10))
	_lamp = bg
	add_child(bg)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	bg.add_child(box)
	_style(_title, 29, TEXT)
	box.add_child(_title)
	_style(_sub, 17, SOFT)
	box.add_child(_sub)
	_style(_course, 16, Look.RED)
	box.add_child(_course)
	_style(_event, 16, TEXT)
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
	if only_map():
		_tab(a, b, false)
	_goals.add_theme_constant_override("separation", 3)
	box.add_child(_goals)
	for id in state.objectives:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_goals.add_child(row)
		var p := state.map.place(id)
		var g := _button(row, "", state.texts["short"].get(id, p["name"]), 31)
		g.pressed.connect(func() -> void: place_chosen.emit(p))
		var l := Label.new()
		_style(l, 16, TEXT)
		l.custom_minimum_size.x = 92
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(l)
		_goal_flags[id] = l
	_places.columns = 2
	_places.add_theme_constant_override("h_separation", 6)
	_places.add_theme_constant_override("v_separation", 3)
	_places.visible = only_map()
	box.add_child(_places)
	for p in state.map.places:
		if not p["id"] in state.objectives and not p["id"] in state.texts["unlisted"]:
			_button(_places, "", p["name"], 31).pressed.connect(func() -> void: place_chosen.emit(p))
	box.add_child(HSeparator.new())

	_info.bbcode_enabled = true
	_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info.add_theme_color_override("default_color", TEXT)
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
	_style(_level_note, 15, SOFT)
	_level_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_level_note.custom_minimum_size = Vector2(WIDTH - 40, 42)
	_deploy.add_child(_level_note)
	if not only_map():
		_set_level(state.level)
	var rp := HBoxContainer.new()          # the plan before the battle: scripts/ui/plan_ui.gd
	_deploy.add_child(rp)
	_button(rp, "plan_work", "战前修街垒", 34).toggle_mode = true
	_button(rp, "plan_reserve", "留作预备队", 34)
	for k: String in ["plan_work", "plan_reserve"]:     # the counts in the labels must not make the panel wider
		_buttons[k].add_theme_font_size_override("font_size", 15)
		_buttons[k].text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	Look.rich(_plan_text, 15)
	_plan_text.custom_minimum_size.x = WIDTH - 40
	_deploy.add_child(_plan_text)
	_button(_deploy, "restore", "回到历史上的位置")
	_main(_button(_deploy, "start", "部署完毕，开始战役", 48))
	box.add_child(_play)
	var r0 := HBoxContainer.new()
	_play.add_child(r0)
	_button(r0, "build", state.texts.get("dig", "修街垒"), 34)
	_button(r0, "lay", "埋地雷", 34)
	_button(r0, "sweep", "排雷", 34)
	_button(_play, "guns", "重炮", 34).toggle_mode = true
	_tactics_bar()
	if state is CreekState:
		_button(_play, "blow", "炸桥", 34)
		_button(_play, "push", "下令总反攻", 40)
	if state is RetreatState:
		_button(_play, "fall", "边打边退", 34)
		_button(_play, "march", "照常撤退：大部队自己走", 40)
	_button(_play, "regroup", "重新调动", 34)
	_button(_play, "reserve", "投入预备队", 40)
	var r1 := HBoxContainer.new()
	_play.add_child(r1)
	_button(r1, "hold", "待命（H）").tooltip_text = "这一回合不动这个部队，跳到下一个。再按一次取消待命。\n离敌人两格以外原地不动的部队，每回合恢复兵力。"
	_button(r1, "next", "下一个")
	_button(r1, "undo", "撤销（Z）")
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
	_button(r3, "menu", "主菜单")
	_button(box, "theatre", "战区全图（M）：整个上海", 34)
	var help := Label.new()
	_style(help, 14, Look.PALE)
	help.text = "左键选中，右键移动和进攻（Mac触控板双指点按，或按住Ctrl点）；空格下一个，回车结束回合，Esc取消"      # the M key is named on the button above
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART        # a long line would widen the panel past the screen
	help.custom_minimum_size.x = WIDTH - 40
	box.add_child(help)


## A part of the panel that a guide can point at: a button by its id, or "goals" for the list of objectives.
func spot(id: String) -> Control:
	if id == "goals":
		return _goals
	return _buttons.get(id)


## A battle in the making: there is a map to look at but nobody on it yet.
func only_map() -> bool:
	return state.units.is_empty()


func _tab(a: Button, b: Button, goals: bool) -> void:
	a.button_pressed = goals
	b.button_pressed = not goals
	_goals.visible = goals
	_places.visible = not goals


func _style(l: Label, fs: int, col: Color) -> void:
	Look.label(l, fs, col)


func _button(to: Control, id: String, s: String, h := 36.0) -> Button:
	var b := Look.button(s, h)
	if id != "":
		_buttons[id] = b
		b.pressed.connect(func() -> void: pressed.emit(id))
	to.add_child(b)
	return b


func _main(b: Button) -> void:
	Look.main(b)


func _day_card() -> void:
	_card.theme = _theme
	_card.add_theme_stylebox_override("panel", Look.sheet(20))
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
	_card_text.add_theme_color_override("default_color", TEXT)
	_card_text.add_theme_font_size_override("normal_font_size", 20)
	v.add_child(_card_text)
	v.add_child(_card_row)
	_button(_card_row, "card_ok", "继续", 44)


func _set_level(i: int) -> void:
	state.level = i as BattleState.Level
	_shown_level = i
	for k in 3:
		_levels[k].button_pressed = k == i
	_level_note.text = state.texts["levels"][i]


## Forecast of a fight, beside the target.
func _ask_box() -> void:
	_ask.theme = _theme
	_ask.add_theme_stylebox_override("panel", Look.marked(14))
	_ask.visible = false
	add_child(_ask)
	var v := VBoxContainer.new()
	_ask.add_child(v)
	_ask_text.bbcode_enabled = true
	_ask_text.fit_content = true
	_ask_text.custom_minimum_size.x = 300
	_ask_text.add_theme_color_override("default_color", TEXT)
	_ask_text.add_theme_font_size_override("normal_font_size", 18)
	v.add_child(_ask_text)
	var h := HBoxContainer.new()
	v.add_child(h)
	_main(_button(h, "ask_yes", "进攻", 40))
	_button(h, "ask_no", "取消", 40)


## `cell` is the target on the screen. The window stays beside it, because a second click there confirms.
func ask(text: String, yes: String, cell: Rect2) -> void:
	_ask_text.text = text
	_buttons["ask_yes"].text = yes
	_ask.reset_size()
	_ask.visible = true
	place_ask(cell)
	await get_tree().process_frame     # the height of the text is known only now
	place_ask(_ask_cell)


## Right of the target, else left, else below or above; always on the screen and clear of the side panel.
func place_ask(cell: Rect2) -> void:
	_ask_cell = cell
	var gap := 14.0
	var free := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size - Vector2(WIDTH, 0)).grow(-10)
	var box := _ask.size
	var last := (free.end - box).max(free.position)
	var at := (cell.get_center() - box * 0.5).clamp(free.position, last)
	if cell.end.x + gap <= last.x:
		at.x = maxf(cell.end.x + gap, free.position.x)
	elif cell.position.x - gap - box.x >= free.position.x:
		at.x = minf(cell.position.x - gap - box.x, last.x)
	elif cell.end.y + gap <= last.y:
		at.y = maxf(cell.end.y + gap, free.position.y)
	else:
		at.y = clampf(cell.position.y - gap - box.y, free.position.y, last.y)
	_ask.position = at


func hide_ask() -> void:
	_ask.visible = false


func _set_box() -> void:
	_set = SettingsBox.new(_settings)
	_set.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_set.offset_left = -240 - WIDTH * 0.5
	_set.offset_right = 240 - WIDTH * 0.5
	_set.grow_vertical = Control.GROW_DIRECTION_BOTH
	_set.visible = false
	add_child(_set)
	_buttons["settings_ok"] = _set.ok
	_set.changed.connect(func() -> void: settings_changed.emit())
	_set.closed.connect(func() -> void: pressed.emit("settings_ok"))


func show_settings(on: bool) -> void:
	_set.visible = on


# ---- called by the game

func show_card(text: String) -> void:
	_card_text.text = text
	_card.offset_top = -120      # shrink first; it grows both ways to fit the text
	_card.offset_bottom = 120
	_card.visible = true


## The card with the day or a farewell is open (not the settings, not the result).
func card_shown() -> bool:
	return _card.visible


func cover(on: bool) -> void:
	_covered = on


func hide_card() -> void:
	_card.visible = false


func card_open() -> bool:
	return _card.visible or _set.visible or _covered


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


## Adds a line to the message on the screen, or shows it alone when there is none.
func toast_more(s: String, seconds := 3.0) -> void:
	if _toast.visible and _toast.modulate.a > 0.6 and _toast.text != "" and not _toast.text.ends_with(s):
		toast(_toast.text + "\n" + s, seconds)
	else:
		toast(s, seconds)


## At night the map sheets lie under a lamp: a little darker and warmer, the ink as clear as by day.
## `night` goes from 0 (day) to 1 (night); the battle screen eases it with the light over the map.
func lamp(night: float) -> void:
	var c := Color.WHITE.lerp(Color(0.9, 0.86, 0.78), night)
	_lamp.self_modulate = c
	_card.self_modulate = c


## The end-turn button breathes while nobody is left to act.
func glow_end(on: bool) -> void:
	var b: Button = _buttons.get("end")
	if b == null or on == (_glow != null):
		return
	if _glow:
		_glow.kill()
		_glow = null
	b.self_modulate = Color.WHITE
	if on:
		_glow = create_tween().set_loops()
		_glow.tween_property(b, "self_modulate", Color(1.55, 1.5, 1.3), 0.7).set_trans(Tween.TRANS_SINE)
		_glow.tween_property(b, "self_modulate", Color.WHITE, 0.7).set_trans(Tween.TRANS_SINE)


func hide_toast() -> void:
	_toast.visible = false


func describe(s: String) -> void:
	_info.text = s


## `sel` is the chosen unit, `aiming` tells that the heavy guns are looking for a target.
func update(sel: BattleUnit, aiming: bool) -> void:
	var deploy := state.phase == BattleState.Phase.DEPLOY
	var mine := state.phase == BattleState.Phase.PLAY
	var foe := state.phase == BattleState.Phase.ENEMY
	_course.visible = state.is_hypothesis()
	_course.text = "【历史假设】%s" % state.variant["name"]
	_deploy.visible = deploy
	_play.visible = not deploy
	if deploy:
		_title.text = "战前部署"
		_sub.text = "%s　%d年%s" % [state.texts["title"], state.texts["year"], state.date_text().replace("　白天", "")]
		if state.level != _shown_level:
			_set_level(state.level)
		_event.text = PlanUI.steps(state)
		_plan_update(sel)
	else:
		_title.text = state.date_text()
		var w: String = state.day_info().get("weather", "")
		_sub.text = "第%d回合，共%d回合%s" % [state.turn, state.turns, "　天气：" + w if w != "" else ""]
		_event.text = "损失　中国军队 %d / %d　日军 %d" % [state.losses("CN"), state.total("CN"), state.losses("JP")]
		for s in state.progress():
			_event.text += "\n" + s
		if mine and intent_line != "":
			_event.text += "\n" + intent_line
	for id in state.objectives:
		var o := state.owners[id]
		_goal_flags[id].text = "中国军队" if o == "CN" else "日军" if o == "JP" else "争夺中"
		_goal_flags[id].add_theme_color_override("font_color", Look.BLUE if o == "CN" else Look.RED if o == "JP" else MARK)
	var n: int = left_count.call() if left_count.is_valid() else state.waiting().filter(func(u: BattleUnit) -> bool: return only.is_empty() or only.has(u.id)).size()
	# not greyed out while it cannot be used: a press says why (scripts/ui/turn_flow.gd)
	_buttons["undo"].disabled = not mine
	_buttons["undo"].text = "撤销（Z）" if state.can_undo() or not mine else "不能撤销"
	_buttons["undo"].add_theme_color_override("font_color", TEXT if state.can_undo() else Look.OFF)
	_buttons["undo"].tooltip_text = "撤回这一回合的移动，从最后一步往回退。进攻、炮击、发现地雷以后就不能撤销了。" + ("\n现在：" + undo_why if not state.can_undo() and undo_why != "" else "")
	_buttons["hold"].disabled = not mine or sel == null or sel.side != BattleState.PLAYER
	_buttons["hold"].text = "取消待命" if sel and held.has(sel.id) else "待命（H）"
	_buttons["end"].tooltip_text = "回车键也能结束回合；还有部队能行动时，要按两次回车"
	_buttons["next"].disabled = n == 0
	_buttons["next"].text = "下一个（%d）" % n if n > 0 else "都已行动"
	_buttons["end"].text = "跳过日军动画" if foe else "结束回合" if mine else "看结算"
	_buttons["stop"].visible = state.can_stop_here()
	_buttons["build"].disabled = sel == null or not state.can_build(sel)
	_buttons["lay"].disabled = sel == null or state.mine_cells(sel).is_empty()
	_buttons["lay"].text = "埋地雷（%d）" % state.mines_left
	_buttons["sweep"].disabled = sel == null or state.sweep_cells(sel).is_empty()
	_buttons["guns"].visible = _guns
	var f := state as FieldState
	_buttons["regroup"].visible = f != null and mine and f.regroup_left > 0
	if f:
		_buttons["regroup"].disabled = sel == null or f.regroup_cells(sel).is_empty()
		_buttons["regroup"].text = "重新调动这个部队（还能调 %d 个）" % f.regroup_left
	var k := state as CreekState
	if k:
		_buttons["blow"].visible = sel != null and not k.blow_cells(sel).is_empty()
		_buttons["push"].visible = mine and k.can_push()
		_buttons["guns"].visible = k.pushing()
	var r := state as RetreatState
	if r:
		_buttons["blow"].text = "毁掉旁边的桥或渡口"
		_buttons["fall"].visible = sel != null and not r.fall_cells(sel).is_empty()
		_buttons["march"].visible = mine and r.withdrawing()
		_buttons["march"].disabled = r.side_units("CN").all(func(u: BattleUnit) -> bool: return not r.is_main(u) or u.moved or not r.ordered(u) or r.may_leave(u))
		_buttons["guns"].visible = false
	_buttons["guns"].disabled = state.gun_targets().is_empty()
	_buttons["guns"].button_pressed = aiming
	_tactics_update(sel)
	_buttons["reserve"].visible = PlanUI.commit_shown(state)
	_buttons["reserve"].text = PlanUI.commit_button(state)
	_buttons["reserve"].disabled = not mine or state.reserve_why() != ""
	_buttons["reserve"].tooltip_text = PlanUI.commit_tooltip(state)
	_buttons["guns"].text = "重炮：选一个目标" if aiming else "重炮（%d日才能开火）" % state.variant["guns_from_day"] if not state.guns_ready() else "重炮（夜间不能开火）" if mine and state.is_night() and k == null else "重炮（还能打 %d 次）" % state.guns_left
	for i: String in ["save", "load", "load_auto", "menu"]:
		_buttons[i].disabled = foe
	if only_map():
		_title.text = state.texts["sub"].get_slice("　", 1)
		_sub.text = "制作中：先看地图"
		_event.text = "每格%d米。点地名可以跳过去，点格子看地形。" % state.map.meters
		_deploy.visible = false
		for i: String in ["save", "load", "load_auto"]:
			_buttons[i].disabled = true


# ---- special actions: bundled grenades, a night raid, holding to the death

func _tactics_bar() -> void:
	_tactics.add_theme_constant_override("separation", 3)
	_tactics.visible = false
	_play.add_child(_tactics)
	var row := HBoxContainer.new()
	_tactics.add_child(row)
	for k: String in TacticsUI.offered(state):
		_button(row, k, TacticsUI.title(k), 34)
	Look.rich(_tactics_text, 15)
	_tactics_text.custom_minimum_size.x = WIDTH - 40
	_tactics.add_child(_tactics_text)


## Shown only while one of the player's units is chosen in the player's turn and the battle offers any.
func _tactics_update(sel: BattleUnit) -> void:
	var ks: Array = TacticsUI.offered(state)
	_tactics.visible = not ks.is_empty() and sel != null and sel.side == BattleState.PLAYER and state.phase == BattleState.Phase.PLAY
	if not _tactics.visible:
		return
	for k: String in ks:
		_buttons[k].text = TacticsUI.button_text(state, k)
		_buttons[k].disabled = TacticsUI.why_not(state, sel, k) != ""
		_buttons[k].tooltip_text = TacticsUI.tooltip(state, sel, k)
	_tactics_text.text = TacticsUI.status(state, sel)
	_tactics_text.visible = _tactics_text.text != ""


# ---- the plan before the battle: scripts/ui/plan_ui.gd

func _plan_update(sel: BattleUnit) -> void:
	var w := _buttons["plan_work"]
	w.visible = state.works_budget() > 0
	w.text = PlanUI.work_button(state, planning)
	w.button_pressed = planning
	w.disabled = not planning and state.works_left() <= 0 and state.planned.is_empty()
	w.tooltip_text = "开战前在布阵区里先修%s。和打仗时修的一样：守在上面的部队受到的伤害减半，日军走进来要多花移动力。" % PlanUI.work_name(state)
	var r := _buttons["plan_reserve"]
	r.visible = state.reserve_most() > 0
	var mine := sel != null and (only.is_empty() or only.has(sel.id))
	r.text = PlanUI.reserve_button(state, sel if mine else null)
	r.disabled = not mine or state.reserve_pick_why(sel) != ""
	r.tooltip_text = PlanUI.reserve_rule(state) + ("" if r.disabled == false or not mine else "\n现在不能：" + PlanUI.why(state, state.reserve_pick_why(sel)))
	_plan_text.text = PlanUI.panel_text(state)
	_plan_text.visible = _plan_text.text != ""
