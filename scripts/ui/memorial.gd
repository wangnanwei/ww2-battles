class_name Memorial
extends CanvasLayer
## A quiet page in memory of the commanders and soldiers of a unit: a silhouette at dusk (no people, no faces),
## who they were, what they did and their words, with the source; beside each person his head from scripts/ui/portraits.gd
## (a drawing labelled 示意像, or the player's photo with its source). Used in a game when such a unit is destroyed,
## in the history film, and in the gallery of the main menu.
## Closed by 继续, a click, Enter, Space or Esc. `beside`: the width of the side panel on the right that it leaves free;
## `pass_side`: clicks on that panel still reach it (the film's buttons), otherwise they only close the page.

signal closed

const TEXT_W := 760.0
const PICTURE := Vector2(280, 360)
const HEAD := Vector2(132, 165)          ## the person's head beside the text: scripts/ui/portraits.gd
const GUARD_MS := 350           ## a click this soon after it opened belongs to what opened it

var people: Array
var beside := 0.0
var pass_side := false
var open := true
var ok: Button
var _area := Control.new()
var _panel := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()
var _shown_at := 0


func _init(p_people: Array, p_beside := 0.0, p_pass_side := false) -> void:
	people = p_people
	beside = p_beside
	pass_side = p_pass_side
	layer = 8


func _ready() -> void:
	_shown_at = Time.get_ticks_msec()
	var dim := ColorRect.new()       # in a game the whole screen waits; in the film its panel stays in use
	dim.color = Color(0.02, 0.018, 0.015, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.offset_right = -beside if pass_side else 0.0
	add_child(dim)
	_area.theme = Look.theme(true)
	_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_area.offset_right = -beside
	_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_area)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_area.add_child(center)
	var st := Look.box(Color(0.075, 0.07, 0.062, 0.99), Look.EDGE, 30)
	st.border_color = Color("6e5f3c")
	_panel.add_theme_stylebox_override("panel", st)
	_panel.modulate.a = 0.0
	center.add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 36)
	_panel.add_child(row)
	row.add_child(_left())
	row.add_child(_right())
	_fit()


func _left() -> Control:
	var any_fell := people.any(func(h: Dictionary) -> bool: return Heroes.fell(h))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	var head := Look.text(Label.new(), "纪　念" if any_fell else "致　敬", 30, Look.GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var pic := TextureRect.new()
	pic.texture = load("res://assets/memorial/%s.png" % ("fallen" if any_fell else "honour"))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = PICTURE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	v.add_child(pic)
	var foot := Look.text(Label.new(), "淞沪会战　1937", 16, Look.FAINT)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(foot)
	return v


func _right() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(TEXT_W + 20, 200)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_scroll)
	_list.add_theme_constant_override("separation", 22)
	_scroll.add_child(_list)
	for i in people.size():
		if i > 0:
			var line := HSeparator.new()
			line.add_theme_stylebox_override("separator", _line())
			_list.add_child(line)
		var r := Look.rich(RichTextLabel.new(), 20, true, Look.PAPER)      # the memorial stays dark and quiet
		r.custom_minimum_size.x = TEXT_W
		r.add_theme_constant_override("line_separation", 6)
		r.mouse_filter = Control.MOUSE_FILTER_PASS
		r.text = Heroes.bbcode(people[i])
		var who := Portraits.of_hero(people[i]["id"])
		var head := Portraits.texture(who["id"]) if not who.is_empty() else null
		if head == null:
			_list.add_child(r)
			continue
		var row := HBoxContainer.new()            # his head beside his story: a drawing (示意像) or the player's photo
		row.add_theme_constant_override("separation", 20)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		var side := VBoxContainer.new()
		var pic := TextureRect.new()
		pic.texture = head
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = HEAD
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.name = "Head"
		side.add_child(pic)
		var cap := Look.text(Label.new(), Portraits.caption(who["id"]), 12, Look.FAINT)
		cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cap.custom_minimum_size.x = HEAD.x
		side.add_child(cap)
		row.add_child(side)
		r.custom_minimum_size.x = TEXT_W - HEAD.x - 20
		row.add_child(r)
		_list.add_child(row)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	v.add_child(foot)
	var hint := Look.text(Label.new(), "点任意处，或按回车继续", 15, Look.FAINT)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	foot.add_child(hint)
	ok = Look.button("继续", 46, 19)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_END
	ok.custom_minimum_size.x = 180
	ok.pressed.connect(close)
	foot.add_child(ok)
	return v


func _line() -> StyleBoxLine:
	var s := StyleBoxLine.new()
	s.color = Color("4a4130")
	s.thickness = 1
	return s


## The text gets as much height as the screen allows; what is longer scrolls. Fades in once its size is known.
func _fit() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var room := get_viewport().get_visible_rect().size.y - 60 - 2 * 30 - 46 - 16
	_scroll.custom_minimum_size.y = minf(_list.get_combined_minimum_size().y, room)
	create_tween().tween_property(_panel, "modulate:a", 1.0, 0.5)


func _input(e: InputEvent) -> void:
	if not open:
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
		get_viewport().set_input_as_handled()
		close()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var at: Vector2 = e.position
		if pass_side and at.x >= get_viewport().get_visible_rect().size.x - beside:
			return
		var bar := _scroll.get_v_scroll_bar()
		if bar.visible and bar.get_global_rect().grow(6).has_point(at):
			return
		if ok.get_global_rect().has_point(at):
			return
		get_viewport().set_input_as_handled()
		if Time.get_ticks_msec() - _shown_at >= GUARD_MS:
			close()


func close() -> void:
	if not open:
		return
	open = false
	var tw := create_tween()
	tw.set_parallel()
	for c in get_children():
		tw.tween_property(c, "modulate:a", 0.0, 0.25)
	await tw.finished
	closed.emit()
	queue_free()
