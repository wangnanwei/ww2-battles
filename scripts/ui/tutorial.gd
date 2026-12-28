class_name Tutorial
extends CanvasLayer
## Leads a new player through the first two turns of the first battle, one step at a time.
## The steps are data (tutorial.json beside the battle); this only shows them and watches the battle screen.
## Each step waits for one thing (see _done). A step of a turn that has already passed is left out.

signal finished

const RING := Color("d8452c")     ## red grease pencil, seen on the paper panel and on the map

var steps: Array = []
var at := -1                     ## the step on the screen
var _b: BattleScreen
var _seen: Dictionary[String, bool] = {}     ## what the battle screen reported since this step began
var _box := PanelContainer.new()
var _text := RichTextLabel.new()
var _count := Label.new()
var _ok := Look.main(Look.button("知道了", 46, 19))
var _skip := Look.button("跳过教学", 46, 17)
var _ink := Control.new()
var _time := 0.0
var _wait := 0.0
var _alt := false                ## showing the "else" text of a step that cannot be done in this course


func _init(battle: BattleScreen, data: Dictionary) -> void:
	_b = battle
	steps = data["steps"]
	layer = 4
	_ink.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink.draw.connect(_rings)
	add_child(_ink)
	_box.theme = Look.theme()
	_box.add_theme_stylebox_override("panel", Look.marked(18))
	_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_box.offset_left = 24
	_box.offset_bottom = -24
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_box.add_child(v)
	Look.text(_count, "", 16, Look.MARK)
	v.add_child(_count)
	Look.rich(_text, 20)
	_text.custom_minimum_size.x = 560
	_text.add_theme_constant_override("line_separation", 4)
	v.add_child(_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	row.add_child(_ok)
	row.add_child(_skip)
	_ok.pressed.connect(func() -> void: _next())
	_skip.pressed.connect(func() -> void: finish())
	_b.stepped.connect(func(what: String) -> void:
		_seen[what] = true
		_check.call_deferred())


func _ready() -> void:
	_next()


func _process(dt: float) -> void:
	_time += dt
	_wait += dt
	if _wait > 0.25:
		_wait = 0.0
		_check()
	_ink.queue_redraw()


## The id of the step on the screen, "" when it is over.
func step_id() -> String:
	return "" if at < 0 or at >= steps.size() else str(at)


func _step() -> Dictionary:
	return steps[at] if at >= 0 and at < steps.size() else {}


func _unit() -> BattleUnit:
	var s := _step()
	return _b.state.unit(s["unit"]) if s.has("unit") else null


## The enemy beside the step's unit that the step points at.
func _foe() -> BattleUnit:
	var u := _unit()
	if u == null or not u.on_map():
		return null
	var best: BattleUnit = null
	for n in _b.map.neighbors(u.cell):
		var o := _b.state.unit_at(n)
		if o and o.side != u.side and (best == null or o.strength < best.strength):
			best = o
	return best


func _left_out(s: Dictionary) -> bool:
	var st := _b.state
	if st.phase == BattleState.Phase.OVER:
		return true
	var t := int(s["turn"])
	if t == 0:
		return st.phase != BattleState.Phase.DEPLOY and s["wait"] != "start"
	if st.turn > t and s["wait"] != "ok":
		return true
	if s.get("needs", "") == "guns" and not st.guns_ready() and not s.has("else"):
		return true
	var u: BattleUnit = st.unit(s["unit"]) if s.has("unit") else null
	return u != null and not u.on_map()


func _next() -> void:
	at += 1
	_seen.clear()
	while at < steps.size() and _left_out(steps[at]):
		at += 1
	if at >= steps.size():
		finish()
		return
	var s := _step()
	_alt = s.get("needs", "") == "guns" and not _b.state.guns_ready()
	_show(s["else"] if _alt else s["text"])
	var u := _unit()
	if u and u.on_map() and s["wait"] in ["select", "beside"]:
		_b.cam.fly_to(_b.map.center(u.cell), maxf(_b.cam.zoom.x, 0.42))
	_check()


func _show(t: String) -> void:
	var s := _step()
	_text.text = t
	_count.text = "教学　%d / %d" % [at + 1, steps.size()]
	_ok.visible = _alt or s["wait"] == "ok"
	_ok.text = "开始自己指挥" if at == steps.size() - 1 else "知道了"


## Is the battle in the state that this step waits for?
func _done(s: Dictionary) -> bool:
	var st := _b.state
	var u := _unit()
	match str(s["wait"]):
		"start":
			return st.phase != BattleState.Phase.DEPLOY
		"card":
			return st.phase == BattleState.Phase.PLAY and not _b.hud.card_open()
		"select":
			return _b.over.selected == s["unit"] or (u != null and (u.moved or u.acted))
		"beside":
			return u != null and (u.acted or (u.moved and not st.targets(u).is_empty()))
		"attack":
			return _seen.has("attack") or (u != null and u.acted)
		"guns_mode":
			return _b._mode == "guns" or _seen.has("guns") or st.guns_left <= 0
		"guns":
			return _seen.has("guns") or st.guns_left <= 0
		"end":
			return _seen.has("end_turn") or st.turn > int(s["turn"])
		"play":
			return st.turn >= int(s["turn"]) and st.phase == BattleState.Phase.PLAY and not _b.hud.card_open()
	return false


## Shown only when the battle has come to the step: not under the day's card, not in the enemy's turn.
func _due(s: Dictionary) -> bool:
	var st := _b.state
	if s["wait"] in ["card", "play", "start"] or int(s["turn"]) == 0:
		return true
	return st.phase == BattleState.Phase.PLAY and st.turn >= int(s["turn"]) and not _b.hud.card_open()


func _check() -> void:
	var s := _step()
	if s.is_empty():
		return
	if _b.state.phase == BattleState.Phase.OVER:
		finish()
		return
	_box.visible = _due(s)
	if _alt or s["wait"] == "ok":
		return
	if _done(s):
		_next()
		return
	var u := _unit()
	if s["wait"] == "beside" and u and u.moved and _b.state.targets(u).is_empty():
		_show(s["text"] + "\n\n[color=#98281a]" + s["stuck"] + "[/color]")
	elif _text.text != s["text"]:
		_show(s["text"])


func finish() -> void:
	if at >= steps.size() + 1:
		return
	at = steps.size() + 1
	_b.settings.taught = true
	_b.settings.save()
	finished.emit()
	queue_free()


## Rings around what the step points at: a unit, a cell, an enemy, a button.
func _rings() -> void:
	var s := _step()
	if s.is_empty() or not _box.visible or _alt:
		return
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	var col := Color(RING, 0.55 + 0.45 * pulse)
	var cells: Array[Vector2i] = []
	var u := _unit()
	match str(s["wait"]):
		"select":
			if u and _b.over.selected != u.id:
				cells.append(u.cell)
		"beside":
			if s.has("cell") and u and not u.moved:
				cells.append(Vector2i(s["cell"][0], s["cell"][1]))
		"attack", "guns":
			var f := _foe()
			if f and (s["wait"] == "attack" or _b._mode == "guns"):
				cells.append(f.cell)
	for c in cells:
		var r := _b._cell_on_screen(c)
		var rad := r.size.x * (0.58 + 0.06 * pulse)
		_ink.draw_arc(r.get_center(), rad, 0, TAU, 48, col, 5.0, true)
		_ink.draw_arc(r.get_center(), rad + 9.0, 0, TAU, 48, Color(col, col.a * 0.35), 3.0, true)
	var spot: String = s.get("button", "")
	if s["wait"] == "guns" and _b._mode != "guns":
		spot = "guns"
	elif s["wait"] == "beside" and u and u.moved and _b.state.targets(u).is_empty():
		spot = "undo"
	if spot != "":
		var b := _b.hud.spot(spot)
		if b and b.is_visible_in_tree():
			_ink.draw_rect(b.get_global_rect().grow(4.0 + 3.0 * pulse), col, false, 4.0)
