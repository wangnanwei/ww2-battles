class_name ChoiceCard
extends CanvasLayer
## A battlefield choice: a telegram or a report from 1937 asks the player to decide. The map and the buttons wait
## until an option is taken. Then the card tells what was really done in 1937 and how it went, with the source;
## 继续, a click, Enter or Space closes it. The rules of the choices are in scripts/core/choices.gd, the events in
## battles/<battle>/events.json.

signal chosen(option_id: String)
signal closed

const TEXT_W := 720.0
const GUARD_MS := 350           ## a click this soon after the answer belongs to the answer

var event: Dictionary
var when := ""                  ## the date of the turn, as the panel writes it
var buttons: Array[Button] = []
var ok: Button
var answer := ""                ## the option taken, "" while the card still asks
var open := true
var _area := Control.new()
var _panel := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()
var _answered_at := 0


func _init(p_event: Dictionary, p_when: String) -> void:
	event = p_event
	when = p_when
	layer = 8


## Shows the card when the turn of the player begins with an event that waits for an answer, after the card of the
## day and the page in memory of the fallen. In the single-division mode the army decides by itself what does not
## concern the player's division (events without units are the army's), and only a line says so.
static func offer(screen: BattleScreen) -> void:
	var s := screen.state
	if screen.choice or screen.choice_wait or s.choices.pending == "" or not s.choices.ask:
		return
	screen.choice_wait = true          # nobody else offers it meanwhile
	while is_instance_valid(screen) and (screen.hud.card_open() or screen.memorial or screen._busy):
		await screen.get_tree().process_frame
	if not is_instance_valid(screen):
		return
	screen.choice_wait = false
	var e := s.choices.event(s.choices.pending)
	if e.is_empty() or s.phase != BattleState.Phase.PLAY:
		return
	if screen.friend and not (e.get("units", []) as Array).any(func(id: String) -> bool:
			var u := s.unit(id)
			return u != null and screen.friend.commands(u)):
		var o := s.choices.default_of(e)
		s.choices.choose(s, o)
		screen.hud.toast("战场抉择由上级决定：%s，%s" % [e["title"], Choices.option(e, o)["name"]], 4.0)
		screen._refresh()
		return
	var card := ChoiceCard.new(e, s.date_text())
	screen.choice = card
	screen.add_child(card)
	screen.hud.cover(true)
	screen.cam.set_process(false)
	screen.cam.set_process_unhandled_input(false)
	card.chosen.connect(func(id: String) -> void:
		s.choices.choose(s, id)
		screen.units.refresh()
		screen._refresh())
	card.closed.connect(func() -> void:
		screen.choice = null
		screen.hud.cover(false)
		screen.cam.set_process(true)
		screen.cam.set_process_unhandled_input(true)
		screen.select(null)
		screen.stepped.emit("choice"))


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.018, 0.015, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_area.theme = Look.theme()
	_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_area.offset_right = -Hud.WIDTH
	_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_area)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_area.add_child(center)
	var st := Look.box(Color(0.075, 0.07, 0.062, 0.99), Look.EDGE, 30)
	st.border_color = Color("8f7b45")
	_panel.add_theme_stylebox_override("panel", st)
	_panel.modulate.a = 0.0
	center.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_panel.add_child(v)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(TEXT_W + 20, 200)
	v.add_child(_scroll)
	_list.add_theme_constant_override("separation", 14)
	_scroll.add_child(_list)
	_ask()
	_fit()


func _rich(t: String, fs := 20) -> RichTextLabel:
	var r := Look.rich(RichTextLabel.new(), fs)
	r.custom_minimum_size.x = TEXT_W
	r.add_theme_constant_override("line_separation", 5)
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	r.text = t
	_list.add_child(r)
	return r


## The question: what has happened, and the options with what each does in the game.
func _ask() -> void:
	_rich("[color=#c9a24a]战场抉择[/color]　[color=#b8aa84]1937年%s[/color]\n[font_size=30]%s[/font_size]" % [when, event["title"]])
	_rich("%s\n[font_size=15][color=#8f866f]来源：%s[/color][/font_size]" % [event["text"], event["source"]])
	_rich("[color=#b8aa84]你来决定。选了就不能改。[/color]", 17)
	var i := 0
	for o: Dictionary in event["options"]:
		i += 1
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		_list.add_child(box)
		var b := Look.button("%d　%s" % [i, o["name"]], 48, 20)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_pick.bind(o["id"]))
		box.add_child(b)
		buttons.append(b)
		var r := Look.rich(RichTextLabel.new(), 16)
		r.custom_minimum_size.x = TEXT_W
		r.mouse_filter = Control.MOUSE_FILTER_PASS
		r.text = "[color=#b8aa84]%s[/color]" % o["text"]
		box.add_child(r)


func _pick(id: String) -> void:
	if answer != "":
		return
	answer = id
	_answered_at = Time.get_ticks_msec()
	chosen.emit(id)
	for c in _list.get_children():
		c.queue_free()
	buttons.clear()
	var o := Choices.option(event, id)
	var h: Dictionary = event["history"]
	var real := Choices.historical(event)
	_rich("[color=#c9a24a]战场抉择[/color]　[color=#b8aa84]1937年%s[/color]\n[font_size=30]%s[/font_size]" % [when, event["title"]])
	var mine := "[color=#b8aa84]你的决定[/color]　%s\n[font_size=16][color=#b8aa84]%s[/color][/font_size]" % [o["name"], o["text"]]
	if o.get("history", false):
		mine += "\n[color=#8fb7d6]和1937年的决定一样。[/color]"
	else:
		mine += "\n[color=#c9a24a]【历史假设】[/color]1937年不是这样做的。当时的决定是：%s。" % real["name"]
	_rich(mine)
	var line := HSeparator.new()
	var sl := StyleBoxLine.new()
	sl.color = Color("4a4130")
	line.add_theme_stylebox_override("separator", sl)
	_list.add_child(line)
	_rich("[color=#c9a24a]1937年[/color]\n%s\n[font_size=15][color=#8f866f]来源：%s　【%s】[/color][/font_size]" % [h["text"], h["source"], h["tag"]])
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	_list.add_child(foot)
	var hint := Look.text(Label.new(), "点任意处，或按回车继续", 15, Look.FAINT)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	foot.add_child(hint)
	ok = Look.main(Look.button("继续", 46, 19))
	ok.size_flags_horizontal = Control.SIZE_SHRINK_END
	ok.custom_minimum_size.x = 180
	ok.pressed.connect(close)
	foot.add_child(ok)
	_fit()


## The text gets as much height as the screen allows; what is longer scrolls. Fades in once its size is known.
func _fit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var room := get_viewport().get_visible_rect().size.y - 60 - 2 * 30
	_scroll.custom_minimum_size.y = minf(_list.get_combined_minimum_size().y, room)
	_panel.reset_size()
	if _panel.modulate.a < 1.0:
		create_tween().tween_property(_panel, "modulate:a", 1.0, 0.4)


## Everything waits for the card: the keys do not reach the map. 1, 2, 3 take an option; after the answer Enter,
## Space or a click closes it.
func _input(e: InputEvent) -> void:
	if not open:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		get_viewport().set_input_as_handled()
		if answer == "":
			var i: int = e.keycode - KEY_1
			if i >= 0 and i < event["options"].size():
				_pick(event["options"][i]["id"])
		elif e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
			close()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and answer != "":
		var at: Vector2 = e.position
		var bar := _scroll.get_v_scroll_bar()
		if bar.visible and bar.get_global_rect().grow(6).has_point(at):
			return
		if ok and ok.get_global_rect().has_point(at):
			return
		get_viewport().set_input_as_handled()
		if Time.get_ticks_msec() - _answered_at >= GUARD_MS:
			close()


func close() -> void:
	if not open or answer == "":
		return
	open = false
	var tw := create_tween()
	tw.set_parallel()
	for c in get_children():
		tw.tween_property(c, "modulate:a", 0.0, 0.25)
	await tw.finished
	closed.emit()
	queue_free()
