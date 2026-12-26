class_name Replay
extends CanvasLayer
## The battle as it went in 1937, shown like a film: the steps in replay.json, each a few sentences of narration
## and what the units did. Only the picture follows the script; the rules are not asked, and nothing is saved.
## The player can stop, go on, skip a step, go back one or jump to a day; clicking a unit tells its story.

const READ := 0.12          ## seconds to read one character of the narration
const LEAST := 4.5          ## no step is shorter than this, whatever its text
const SPEEDS := [1.0, 2.0]  ## normal and fast
const BREATH := 0.9         ## seconds between the end of a line read aloud and the next step

var bm: BattleScreen
var state: BattleState
var steps: Array = []
var stories: Dictionary = {}
var at := 0                 ## the step being shown
var paused := false
var fast := false
var _jump := -1             ## the step to go to as soon as the one being shown lets go; -1 = none
var _skip := false          ## end the reading time of this step now
var _snaps: Array[Dictionary] = []    ## state before each step that has been reached
var _days: Dictionary = {}  ## day text -> first step of that day
var _sub := PanelContainer.new()
var _sub_date := Label.new()
var _sub_text := Label.new()
var _date := Label.new()
var _where := Label.new()
var _say := RichTextLabel.new()
var _src := RichTextLabel.new()
var _info := RichTextLabel.new()
var _pause: Button
var _speed: Button
var _day_row := HFlowContainer.new()
var _day_buttons: Dictionary[String, Button] = {}
var _end := false
var memorial: Memorial      ## the page in memory of the fallen, while the film waits for it
var photo := PhotoInset.new()   ## a photograph of 1937 over the map at the steps that name one ("photo")
var buttons: Dictionary[String, Button] = {}    ## for tests
var narr: Narrator          ## the woman's voice reading the narration (narrator.gd); without a voice the film is only read
var _voice_note := Label.new()
var _voiced := false        ## the line of this step is read aloud


static func exists(folder: String) -> bool:
	return FileAccess.file_exists(folder + "/replay.json")


func _init(screen: BattleScreen) -> void:
	bm = screen
	state = screen.state
	layer = 3
	var d: Dictionary = Session.json("replay.json")
	steps = d.get("steps", [])
	stories = Stories.of(state.battle)
	for i in steps.size():
		var k := state.date_text(int(steps[i]["turn"])).get_slice("　", 0)
		if not _days.has(k):
			_days[k] = i


func _ready() -> void:
	state.phase = BattleState.Phase.PLAY
	for u in state.units:          # the film brings everybody in when the history says so
		if u.turn > 1:
			state.put(u, HexMap.NONE)
			u.arrived = false
	_panel()
	_subtitle()
	add_child(photo)
	bm.settings.speed = 0
	narr = Narrator.new(bm.settings.narration)
	add_child(narr)
	_voice_note.text = narr.note
	_run()


# ---- what is on the screen

func _panel() -> void:
	var bg := PanelContainer.new()
	bg.theme = Look.theme()
	bg.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	bg.offset_left = -Hud.WIDTH
	var st := Look.box(Color(0.1, 0.095, 0.085, 0.97), Look.EDGE, 18)
	st.set_border_width_all(0)
	st.border_width_left = 2
	bg.add_theme_stylebox_override("panel", st)
	add_child(bg)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	bg.add_child(box)
	box.add_child(Look.text(Label.new(), "历史经过", 29))
	var t := Look.text(Label.new(), "%s　%s" % [Session.about()["name"], Session.about()["date"]], 17, Look.DIM)
	box.add_child(t)
	var why := Look.text(Label.new(), "按史料重演1937年的经过，不是对局。文字按史料；部队走的路线、站的位置和兵力增减是示意。", 15, Look.FAINT)
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.custom_minimum_size.x = Hud.WIDTH - 40
	box.add_child(why)
	if bm.camp is Solo:            # single-division mode: the division was not in this battle
		box.add_child(SoloPage.elsewhere_label(bm.camp as Solo, state.battle, Hud.WIDTH - 40))
	box.add_child(HSeparator.new())
	box.add_child(Look.text(_date, "", 22, Look.GOLD))
	_day_row.add_theme_constant_override("h_separation", 4)
	_day_row.add_theme_constant_override("v_separation", 4)
	box.add_child(_day_row)
	for k: String in _days:
		var b := Look.button(k, 30, 15)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.toggle_mode = true
		b.pressed.connect(func() -> void: go_to(int(_days[k])))
		_day_row.add_child(b)
		_day_buttons[k] = b
	box.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 10)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	for r: RichTextLabel in [_say, _src, _info]:
		Look.rich(r, 18)
		r.custom_minimum_size.x = Hud.WIDTH - 52
		inner.add_child(r)
	_src.add_theme_font_size_override("normal_font_size", 15)
	_info.add_theme_font_size_override("normal_font_size", 17)
	box.add_child(Look.text(_where, "", 15, Look.FAINT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	var back := Look.button("上一段", 40, 17)
	back.pressed.connect(func() -> void: go_to(at - 1))
	row.add_child(back)
	_pause = Look.button("暂停", 40, 17)
	_pause.pressed.connect(toggle_pause)
	row.add_child(_pause)
	var next := Look.button("下一段", 40, 17)
	next.pressed.connect(skip)
	row.add_child(next)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	box.add_child(row2)
	_speed = Look.button("速度：正常", 40, 17)
	_speed.pressed.connect(func() -> void:
		fast = not fast
		_speed.text = "速度：快" if fast else "速度：正常"
		bm.settings.speed = 1 if fast else 0)
	row2.add_child(_speed)
	var out := Look.button("回主菜单", 40, 17)
	out.pressed.connect(func() -> void: bm.get_tree().change_scene_to_file(Session.MENU))
	row2.add_child(out)
	var voice := Look.button(_voice_label(), 40, 17)
	voice.pressed.connect(func() -> void:
		bm.settings.narration = (bm.settings.narration + 2) % 3        # normal -> soft -> off -> normal
		bm.settings.save()
		narr.level = bm.settings.narration
		if not narr.can_speak():
			narr.stop()
		voice.text = _voice_label())
	row2.add_child(voice)
	buttons["voice"] = voice
	if bm.camp is Solo:          # a row of its own: with the narration button, four would not fit in one
		var on := Look.main(Look.button("接着往下", 40, 17))
		on.pressed.connect(func() -> void: SoloPage.passed(bm.camp as Solo, state.battle, bm.get_tree()))
		box.add_child(on)
		buttons["solo_next"] = on
	var hint := Look.text(Label.new(), "空格暂停，→ 下一段，← 上一段。点地图上的部队，看它1937年的经历。", 14, Look.FAINT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = Hud.WIDTH - 40
	box.add_child(hint)
	Look.text(_voice_note, "", 13, Look.FAINT)
	_voice_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_voice_note.custom_minimum_size.x = Hud.WIDTH - 40
	box.add_child(_voice_note)


func _voice_label() -> String:
	return "解说：" + GameSettings.NARRATION[bm.settings.narration]


## The narration as a subtitle at the foot of the map, as in a documentary.
func _subtitle() -> void:
	_sub.theme = Look.theme()
	_sub.add_theme_stylebox_override("panel", Look.box(Color(0.07, 0.065, 0.06, 0.86), Color(0, 0, 0, 0), 18))
	_sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_sub.offset_left = -560 - Hud.WIDTH * 0.5
	_sub.offset_right = 560 - Hud.WIDTH * 0.5
	_sub.offset_bottom = -34
	_sub.offset_top = -34
	_sub.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sub)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_sub.add_child(v)
	v.add_child(Look.text(_sub_date, "", 17, Look.GOLD))
	Look.text(_sub_text, "", 25)
	_sub_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_text.custom_minimum_size.x = 1080
	v.add_child(_sub_text)


func _show(s: Dictionary) -> void:
	var day := state.date_text().get_slice("　", 0)
	_date.text = state.date_text()
	for k in _day_buttons:
		_day_buttons[k].set_pressed_no_signal(k == day)
	_sub_date.text = state.date_text() + ("　" + s["place"] if s.has("place") else "")
	_sub_text.text = s["say"]
	_sub.modulate.a = 0.0
	create_tween().tween_property(_sub, "modulate:a", 1.0, 0.4)
	var tag: String = s.get("tag", "史实")
	_say.text = "%s[color=#c9a24a]【%s】[/color]" % [s.get("more", s["say"]), tag]
	_src.text = "[color=#8f866f]来源：%s[/color]" % s["src"] if s.get("src", "") != "" else ""
	_where.text = "第%d段，共%d段" % [at + 1, steps.size()]
	photo.show_photo(s.get("photo", ""))
	narr.fast = fast
	_voiced = narr.say(s["say"])


## What the unit was and what became of it in 1937, for the film and for the game.
func tell(u: BattleUnit) -> void:
	_info.text = Stories.text(stories, u)


func clicked(c: Vector2i) -> void:
	var u := state.unit_at(c)
	if u:
		bm.over.selected = u.id
		bm.over.queue_redraw()
		tell(u)


func key(e: InputEventKey) -> void:
	match e.keycode:
		KEY_SPACE:
			toggle_pause()
		KEY_RIGHT:
			skip()
		KEY_LEFT:
			go_to(at - 1)
		KEY_ESCAPE:
			bm.get_tree().change_scene_to_file(Session.MENU)


func toggle_pause() -> void:
	paused = not paused
	_pause.text = "继续" if paused else "暂停"
	narr.set_paused(paused)


func skip() -> void:
	if at + 1 < steps.size() or _end:
		go_to(at + 1)


func go_to(i: int) -> void:
	i = clampi(i, 0, steps.size() - 1)
	_jump = i
	narr.stop()
	bm.show_.skip = true        # the animation being shown hurries to its end


# ---- the film itself

func _run() -> void:
	await get_tree().process_frame
	while is_inside_tree():
		if at >= steps.size():
			_end = true
			_finished()
			while _jump < 0 and is_inside_tree():
				await get_tree().create_timer(0.2).timeout
			_end = false
		if _jump >= 0:
			_go(_jump)
			continue
		_remember(at)
		await _play(steps[at], true)
		if _jump >= 0:
			continue
		await _read(steps[at])
		if _jump >= 0:
			continue
		at += 1


func _finished() -> void:
	_sub_date.text = ""
	_sub_text.text = "这一场到此为止。可以点右边的日子重看，或者回主菜单。"
	if bm.camp is Solo:
		_sub_text.text = "这一场到此为止。按右下角的“接着往下”，%s继续打下一场。" % (bm.camp as Solo).info["name"]
	var after: Dictionary = Session.json("history.json")
	_say.text = "[color=#c9a24a]%s[/color]\n%s" % [after.get("after_title", "后来"), after.get("after", "")]
	_src.text = ""
	_where.text = "放完了"
	photo.hide_now()
	narr.say(_sub_text.text)


func _read(s: Dictionary) -> void:
	var left := maxf(LEAST, String(s["say"]).length() * READ) / (SPEEDS[1] if fast else SPEEDS[0])
	_skip = false
	if _voiced:          # the line is read aloud: wait for its end (it may be over already), then a breath
		var most := 8.0 + String(s["say"]).length() * 0.6        # in case the computer never says the line is over
		while narr.busy() and narr.reading() < most:
			if _jump >= 0 or not is_inside_tree():
				return
			await get_tree().create_timer(0.1).timeout
		narr.stop()
		left = BREATH / (SPEEDS[1] if fast else SPEEDS[0])
	while left > 0.0 or paused:
		if _jump >= 0 or not is_inside_tree():
			return
		await get_tree().create_timer(0.1).timeout
		if not paused:
			left -= 0.1


## The state just before step i, kept the first time it is reached, so that going back costs nothing.
func _remember(i: int) -> void:
	if i < _snaps.size():
		return
	var d := {"turn": state.turn, "owners": state.owners.duplicate(), "units": {}}
	for u in state.units:
		d["units"][u.id] = [u.cell, u.strength, u.arrived]
	_snaps.append(d)


func _restore(d: Dictionary) -> void:
	state.turn = d["turn"]
	state.owners.assign(d["owners"])
	for u in state.units:
		state.put(u, HexMap.NONE)
	for u in state.units:
		var v: Array = d["units"][u.id]
		u.strength = v[1]
		u.arrived = v[2]
		if v[0] != HexMap.NONE:
			state.put(u, v[0])


func _go(i: int) -> void:
	_jump = -1
	bm.show_.skip = false
	paused = false
	_pause.text = "暂停"
	narr.stop()
	narr.set_paused(false)
	if i < _snaps.size():
		_restore(_snaps[i])
	else:            # forwards past what has been seen: the steps in between happen at once
		_restore(_snaps[-1])
		for k in range(_snaps.size() - 1, i):
			_play(steps[k], false)
			_remember(k + 1)
	at = i
	bm.over.selected = ""
	bm._refresh()


func _play(s: Dictionary, show: bool) -> void:
	var t := int(s["turn"])
	if t != state.turn:
		state.turn = t
		if show:
			bm._refresh()
	if not show:
		for a: Dictionary in s.get("do", []):
			_act(a, false)
		return
	_show(s)
	if s.has("look"):
		var c := _cell(s["look"])
		bm.cam.fly_to(state.map.center(c), float(s.get("zoom", maxf(bm.cam.zoom.x, 0.42))))
		await get_tree().create_timer(0.9).timeout
	for a: Dictionary in s.get("do", []):
		if _jump >= 0 or not is_inside_tree():
			return
		await _act(a, true)
	bm.units.refresh()
	bm.over.queue_redraw()


## One thing a unit did. `show` false: only the state changes, for jumping ahead.
func _act(a: Dictionary, show: bool) -> void:
	var sh := bm.show_
	match a["k"]:
		"enter":
			var u := state.unit(a["id"])
			u.arrived = true
			state.put(u, _free(_cell(a["at"]) if a.has("at") else u.home, u))
			if a.has("strength"):
				u.strength = int(a["strength"])
			if show:
				bm.units.refresh()
				var p := bm.units.piece(u.id)
				p.modulate.a = 0.0
				var tw := create_tween()
				tw.tween_property(p, "modulate:a", 1.0, 0.6)
				await tw.finished
		"go":
			var u := state.unit(a["id"])
			var path := _path(u, _cell(a["to"]), int(a.get("near", 0)))
			state.put(u, path[-1])
			if a.has("take"):
				state.owners[a["take"]] = u.side
			if show:
				await sh.play({"k": "move", "id": u.id, "path": path, "mine": false, "hit": 0, "dead": false, "found": [], "took": ""}, true)
		"hit":
			var u := state.unit(a["id"])
			var o := state.unit(a["target"])
			if state.map.distance(u.cell, o.cell) > 1:
				var path := _path(u, o.cell, 1)
				state.put(u, path[-1])
				if show:
					await sh.play({"k": "move", "id": u.id, "path": path, "mine": false, "hit": 0, "dead": false, "found": [], "took": ""}, true)
			var hit := mini(int(a.get("hit", 0)), o.strength)
			var back := mini(int(a.get("back", 0)), u.strength)
			var e := {"k": "attack", "id": u.id, "target": o.id, "at": o.cell, "hit": hit, "back": back, "fort": 0,
					"dead": o.strength - hit <= 0, "lost": u.strength - back <= 0, "broke": false}
			_hurt(o, hit)
			_hurt(u, back)
			if show:
				bm.traces.note(e)
				await sh.play(e, true)
		"fire":           # ships, guns, air or battery at a unit or a place
			var c := _cell(a["at"])
			var o := state.unit_at(c)
			var hit := mini(int(a.get("hit", 0)), o.strength) if o else 0
			var e := {"k": a["by"], "at": c, "target": o.id if o else "", "hit": hit, "fort": 0, "dead": o != null and o.strength - hit <= 0, "broke": false}
			if o:
				_hurt(o, hit)
			if show:
				bm.traces.note(e)
				await sh.play(e, true)
		"take":
			state.owners[a["place"]] = a["side"]
			if show:
				bm.over.queue_redraw()
		"lose":           # what days of fighting cost, without a single fight to show
			var u := state.unit(a["id"])
			var n := mini(int(a["hit"]), u.strength)
			var where := bm.units.spot(u.cell)
			_hurt(u, n)
			if show:
				sh.losses.show_loss(where, n, u.side)
				bm.units.thin(u.id)          # the men lost fall where they stand
				bm.units.refresh()
				await get_tree().create_timer(0.8).timeout
		"leave":          # walks off the field: to the rear, across the river, or back to rest
			var u := state.unit(a["id"])
			if a.has("to"):
				var path := _path(u, _cell(a["to"]), 0, true)
				state.put(u, path[-1])
				if show:
					await sh.play({"k": "move", "id": u.id, "path": path, "mine": false, "hit": 0, "dead": false, "found": [], "took": ""}, true)
			state.put(u, HexMap.NONE)
			if show:
				await sh._gone(bm.units.piece(u.id))
				bm.units.refresh()
		"fall":           # destroyed where it stands
			var u := state.unit(a["id"])
			var p := bm.units.piece(u.id)
			var had := u.strength
			u.strength = 0
			state.put(u, HexMap.NONE)
			if show:
				sh.losses.show_loss(p.position, had, u.side, "全部牺牲" if u.side == BattleState.PLAYER else "被消灭")
				await sh._rout(u.id, p.position + Vector2(p.facing * 300.0, 0))      # the men scatter, the flag goes down
				bm.units.refresh()
		"push":
			if show:
				await sh.play({"k": "push"}, false)
		"wait":
			if show:
				await get_tree().create_timer(float(a.get("s", 1.0))).timeout
		"remember":       # the film stops for the memorial of the people who fell here; "hero" is an id or a list of ids
			if show:
				await _memorial(a["hero"])


## Shows the memorial and waits until it is closed, or until the player goes on to another step or day.
func _memorial(who: Variant) -> void:
	var people: Array = []
	for id: String in (who if who is Array else [who]):
		var h := Heroes.one(id)
		if not h.is_empty():
			people.append(h)
	if people.is_empty():
		return
	var m := Memorial.new(people, Hud.WIDTH, true)
	memorial = m
	add_child(m)
	narr.set_held(true)           # the narrator waits while the names are read on the screen
	while m.open and _jump < 0 and is_inside_tree():
		await get_tree().create_timer(0.1).timeout
	if is_instance_valid(m) and m.open:
		m.close()
	memorial = null
	if is_inside_tree():
		narr.set_held(false)


func _hurt(u: BattleUnit, n: int) -> void:
	u.strength = maxi(0, u.strength - n)
	if u.strength == 0:
		state.put(u, HexMap.NONE)


## A unit id, a place id or [col, row].
func _cell(v: Variant) -> Vector2i:
	if v is String:
		var u := state.unit(v)
		return u.cell if u else state.map.place(v)["cell"]
	return Vector2i(int(v[0]), int(v[1]))


## The nearest cell to `c` that the unit may stand on and nobody else holds.
func _free(c: Vector2i, u: BattleUnit) -> Vector2i:
	var seen := {c: true}
	var todo: Array[Vector2i] = [c]
	while not todo.is_empty():
		var x: Vector2i = todo.pop_front()
		var o := state.unit_at(x)
		if state.can_enter(x, u) and (o == null or o == u):
			return x
		for n in state.map.neighbors(x):
			if not seen.has(n):
				seen[n] = true
				todo.append(n)
	return c


## The shortest way over ground the unit can cross. It stops `near` cells short of the goal and on a cell nobody
## else holds; others are passed through, as columns did. `edge`: the goal may be held, the unit leaves from there.
func _path(u: BattleUnit, to: Vector2i, near := 0, edge := false) -> Array[Vector2i]:
	var from := {u.cell: u.cell}
	var todo: Array[Vector2i] = [u.cell]
	var best := u.cell
	while not todo.is_empty():
		var x: Vector2i = todo.pop_front()
		if state.map.distance(x, to) < state.map.distance(best, to):
			best = x
		if x == to:
			break
		for n in state.map.neighbors(x):
			if not from.has(n) and state.can_enter(n, u):
				from[n] = x
				todo.append(n)
	var goal := to if from.has(to) else best
	var path: Array[Vector2i] = [goal]
	while path[0] != u.cell:
		path.push_front(from[path[0]])
	while path.size() > 1 and (state.map.distance(path[-1], to) < near or (not edge and state.unit_at(path[-1]) != null and state.unit_at(path[-1]) != u)):
		path.pop_back()
	return path
