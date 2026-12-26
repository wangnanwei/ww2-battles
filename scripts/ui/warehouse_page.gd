extends Node2D
## The short fight at the Sihang Warehouse on one painted scene. The rules are in WarehouseState.

const PANEL := 380.0
const NIGHT := Color(0.58, 0.65, 0.83)
const SAY := {"": "没有动静", "ok": "守得住", "tight": "吃紧", "bad": "会被冲破"}
const SIGN := {"": "·", "ok": "○", "tight": "△", "bad": "×"}
const TINT := {"": Color("8f866f"), "ok": Color("8fb7d6"), "tight": Color("e0b050"), "bad": Color("e0604a")}

## Where things are on the painted scene, from the level's data ("scene"): the scene is shown `Z` times enlarged,
## with the point `CORNER` of it in the upper left corner; counters and effects are `S` times the sample's size.
var S := 0.62
var Z := 1.3
var CORNER := Vector2(60, 249)
var ZONES: Dictionary = {}
var SPOTS: Dictionary = {}
var FOES: Dictionary = {}
var scene: Dictionary
var state: WarehouseState
var data: Dictionary
var buttons: Dictionary[String, Button] = {}
var picked := ""
var busy := false
var settings := GameSettings.new()
var fx := Fx.new()
var voices: BattleVoices        ## the attackers' cries and the defenders' shouts
var _world := Node2D.new()
var _men := Node2D.new()
var _pieces: Dictionary[String, Piece] = {}
var _ships: Array[Piece] = []
var _flag: Piece
var _signs := Control.new()
var _title: Label
var _sub: Label
var _goals: RichTextLabel
var _info: RichTextLabel
var _news: RichTextLabel
var _card := PanelContainer.new()
var _card_text: RichTextLabel
var _pop: Array[Dictionary] = []
var _shake := 0.0


static func _v(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


func _read_scene() -> void:
	scene = data["scene"]
	S = float(scene["piece"])
	Z = float(scene["zoom"])
	CORNER = _v(scene["corner"])
	for p: String in scene["zones"]:
		var r: Array = scene["zones"][p]
		ZONES[p] = Rect2(r[0], r[1], r[2], r[3])
		SPOTS[p] = (scene["spots"][p] as Array).map(_v)
	for p: String in scene["foes"]:
		FOES[p] = (scene["foes"][p] as Array).map(_v)


func _ready() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string(Session.short_data()))
	_read_scene()
	state = WarehouseState.new(data)
	RenderingServer.set_default_clear_color(Color("1d1a16"))
	_world.scale = Vector2(Z, Z)
	_world.position = -CORNER * Z
	add_child(_world)
	var g := Sprite2D.new()
	g.texture = load(scene["ground"])
	g.centered = false
	g.scale = Vector2.ONE * 1920.0 / g.texture.get_width()
	_world.add_child(g)
	var under := Node2D.new()
	under.scale = Vector2(S, S)
	_world.add_child(under)
	_men.y_sort_enabled = true
	_men.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_world.add_child(_men)
	_flag = Piece.new()
	_flag.show_plate = false
	_flag.set_meta("no_tag", true)
	_flag.flag_at = Vector2.ZERO
	_flag.flag_size = 104
	_flag.pole = 190
	_flag.setup(Piece.CN, "", 200, 1)
	_flag.scale = Vector2(S, S)
	_flag.position = _v(scene.get("flag", [0, 0]))
	_flag.visible = false
	_men.add_child(_flag)
	for at: Array in scene.get("ships", []):        # the warships on the river, all the time
		var ship := Piece.new()
		ship.show_plate = false
		ship.set_meta("no_tag", true)
		ship.flag_at = Vector2(330, -52)
		ship.flag_size = 44
		ship.pole = 56
		ship.setup(Piece.JP, "", 300, -1)
		ship.add_art("units/jp_izumo", 182, 0, 12)
		ship.scale = Vector2.ONE * S * 0.38
		ship.position = _v(at)
		_men.add_child(ship)
		_ships.append(ship)
	for u: Dictionary in data["units"]:
		var p := _soldiers(true)
		_men.add_child(p)
		_pieces[u["id"]] = p
	fx.scale = Vector2(S, S)
	fx.set_meta("font", Look.FONT)
	fx.child_entered_tree.connect(func(n: Node) -> void:
		if n is AudioStreamPlayer:
			n.bus = "Fx")
	SoundDesk.apply(settings)
	voices = BattleVoices.new(settings)
	add_child(voices)
	_world.add_child(fx)
	under.add_child(fx.ground)
	fx._layers[2].modulate.a = 1.0 if settings.flashes else 0.3
	fx.shake.connect(func(a: float) -> void:
		if settings.shake:
			_shake = maxf(_shake, a * 0.3))
	var grade := CanvasLayer.new()
	add_child(grade)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/grade.gdshader")
	r.material = mat
	grade.add_child(r)
	var top := CanvasLayer.new()
	top.layer = 2
	add_child(top)
	_signs.set_anchors_preset(Control.PRESET_FULL_RECT)
	_signs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signs.draw.connect(_paint)
	top.add_child(_signs)
	_panel(top)
	_card_box(top)
	FrameMeter.watch(self)
	_arrange()
	_update()
	_show("[font_size=32]%s[/font_size]\n[color=#b8aa84]%s[/color]\n\n%s\n\n[color=#c9a24a]怎么打[/color]\n%s" % [data["title"], data["sub"], data["intro"], data["how"]])


func _soldiers(cn: bool, car := false) -> Piece:
	var p := Piece.new()
	p.setup(Piece.CN if cn else Piece.JP, "", 215, 1)
	p.set_meta("no_tag", true)
	p.scale = Vector2(S, S)
	var s := "cn" if cn else "jp"
	if car:
		p.add_gun("units/jp_car_gun", 3, 0.6, Vector2(6, 7), Vector2(24.5, -69), 0.0)
		p.add_art("units/jp_car", 100, 0, 10)
	else:
		p.add_art("units/%s_rifle" % s, 118, 44, -10)
		p.add_art("units/%s_rifle" % s, 118, -34, 0)
		p.add_art("units/%s_kneel" % s, 118, 10, 13)
	return p


# ---- panel

func _label(to: Control, s: String, fs: int, col := Look.PAPER) -> Label:
	var l := Look.text(Label.new(), s, fs, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	to.add_child(l)
	return l


func _button(to: Control, id: String, s: String, h: float, what: Callable) -> Button:
	var b := Look.button(s, h)
	b.pressed.connect(what)
	buttons[id] = b
	to.add_child(b)
	return b


func _panel(to: Node) -> void:
	var bg := PanelContainer.new()
	bg.theme = Look.theme()
	bg.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	bg.offset_left = -PANEL
	var st := Look.box(Color(0.1, 0.095, 0.085, 0.97), Look.EDGE, 18)
	st.set_border_width_all(0)
	st.border_width_left = 2
	bg.add_theme_stylebox_override("panel", st)
	to.add_child(bg)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	bg.add_child(box)
	_title = _label(box, "", 29)
	_sub = _label(box, "", 17, Look.DIM)
	_goals = Look.rich(RichTextLabel.new(), 15)
	_goals.text = "[color=#c9a24a]星级目标[/color]\n" + "\n".join((data.get("goals", []) as Array).map(func(g: Dictionary) -> String: return "☆ " + g["text"]))
	_goals.visible = data.has("goals")
	box.add_child(_goals)
	box.add_child(HSeparator.new())
	for u: Dictionary in data["units"]:
		_button(box, u["id"], u["name"], 40, func() -> void: _pick(u["id"]))
		buttons[u["id"]].toggle_mode = true
		buttons[u["id"]].alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(HSeparator.new())
	_info = Look.rich(RichTextLabel.new(), 18)
	box.add_child(_info)
	box.add_child(HSeparator.new())
	_news = Look.rich(RichTextLabel.new(), 17, false)
	_news.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_news)
	Look.main(_button(box, "end", "结束回合", 50, _end))
	var row := HBoxContainer.new()
	box.add_child(row)
	_button(row, "how", "怎么打", 36, func() -> void:
		if not busy:
			_show("[font_size=28]怎么打[/font_size]\n\n" + data["how"]))
	_button(row, "menu", "回主菜单", 36, _home)
	_label(box, "这一段很短，不存档；最好的星级记在主菜单的“短关卡”里。", 14, Look.FAINT)


func _card_box(to: Node) -> void:
	_card.theme = Look.theme()
	_card.add_theme_stylebox_override("panel", Look.box(Look.INK, Look.EDGE, 28))
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_card.offset_left = -390 - PANEL * 0.5
	_card.offset_right = 390 - PANEL * 0.5
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	to.add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	_card.add_child(v)
	_card_text = Look.rich(RichTextLabel.new(), 20)
	_card_text.custom_minimum_size.x = 720
	v.add_child(_card_text)
	var row := HBoxContainer.new()
	v.add_child(row)
	Look.main(_button(row, "ok", "继续", 46, _ok))
	_button(row, "again", "再打一次", 46, func() -> void: get_tree().reload_current_scene())
	_button(row, "history", "历史上", 46, func() -> void: _show(_history_text(), true))
	_button(row, "result", "我的战局", 46, func() -> void: _show(_result, true))
	_button(row, "hero", "", 46, _remember)
	_button(row, "home", "回主菜单", 46, _home)


## Back to the menu; from the list of short levels, back to that list, so the new stars can be seen.
func _home() -> void:
	if Session.short != "":
		Session.page = "short"
	get_tree().change_scene_to_file(Session.MENU)


func _show(text: String, over := false) -> void:
	_card_text.text = text
	buttons["ok"].visible = not over
	for k in ["again", "home"]:
		buttons[k].visible = over
	buttons["history"].visible = over and text != _history_text()
	buttons["result"].visible = over and text != _result
	var h := Heroes.one(data.get("hero", ""))
	buttons["hero"].visible = over and not h.is_empty()
	buttons["hero"].text = "纪念：" + str(h.get("name", ""))
	_card.offset_top = -60
	_card.offset_bottom = 60
	_card.visible = true
	_card.reset_size()


var _told := 0


func _ok() -> void:
	_card.visible = false
	if _told < state.turn:
		_tell()


func _tell() -> void:
	_told = state.turn
	var t := state.now()
	var s := "[font_size=30]%s[/font_size]\n\n[color=#b8aa84]历史上[/color]\n%s\n[font_size=15][color=#8f866f]来源：%s[/color][/font_size]" % [t["date"], t["text"], t["source"]]
	if t.get("last", false) and data.has("withdraw"):
		s += "\n\n[color=#c9a24a]撤退[/color]\n" + data["withdraw"]
	elif t.get("last", false):
		s += "\n\n[color=#c9a24a]最后一回合[/color]\n" + data["last_note"]
	if t.get("flag", false):
		_flag.visible = true
	if t.has("picture"):
		s = DayPicture.bbcode(DayPicture.find(t["picture"]), 720) + s
	_show(s)


func _update() -> void:
	var t := state.now()
	_title.text = t["date"]
	_sub.text = "%s　第%d回合，共%d回合\n被冲破 %d 次，满 %d 次就守不住" % [data["place"], state.turn, data["turns"].size(), state.breaches, data["breaches"]]
	if data.get("count_enemy", false):
		_sub.text += "\n日军损失 %d 点" % int(state.enemy)
	for u: Dictionary in data["units"]:
		var id: String = u["id"]
		buttons[id].text = "  %s　兵力 %d　%s" % [u["name"], state.strength[id], state.names[state.post[id]] if state.strength[id] > 0 else "已失去战斗力"]
		buttons[id].button_pressed = id == picked
		buttons[id].disabled = busy or state.strength[id] <= 0 or state.result != ""
	var s := "[color=#c9a24a]看到的日军[/color]"
	for side in state.sides:
		s += "\n%s　%s" % [state.names[side], state.seen(side)]
	if t.get("armor", false):
		s += "\n有轻型战车，墙会破得更快。"
	if int(t["guns"]) > 0:
		s += "\n" + data["guns_say"]
	if int(t.get("air", 0)) > 0:
		s += "\n有飞机，炸弹哪一处都可能落到。"
	if t.get("dig", false):
		s += "\n西边传来机器的声音，像在挖土。"
	if picked != "":
		s = "[color=#8fb7d6]点" + data.get("where", "楼上") + "的一个位置，把%s调过去。[/color]\n[font_size=15][color=#8f866f]%s[/color][/font_size]\n\n" % [_unit(picked)["name"], _unit(picked)["note"]] + s
	_info.text = s
	buttons["end"].disabled = busy or state.result != ""
	buttons["end"].text = "下令撤退" if state.is_last() and data.get("end", "cross") == "cross" else "结束回合"
	_world.modulate = NIGHT if t["night"] else Color.WHITE
	SoundDesk.of(get_tree()).play("night" if t["night"] else "day")
	SoundDesk.of(get_tree()).ambience(scene["ambience"]["night" if t["night"] else "day"])
	_signs.queue_redraw()


func _unit(id: String) -> Dictionary:
	for u: Dictionary in data["units"]:
		if u["id"] == id:
			return u
	return {}


func _arrange(moving := false) -> void:
	for p in state.posts:
		var i := 0
		for id in state.at(p):
			var to: Vector2 = SPOTS[p][i]
			_pieces[id].facing = -1.0 if p in scene["face_left"] else 1.0
			_pieces[id].art.scale.x = _pieces[id].facing
			if moving and settings.speed < 2:
				create_tween().tween_property(_pieces[id], "position", to, 0.35).set_trans(Tween.TRANS_SINE)
			else:
				_pieces[id].position = to
			i += 1
	for id in state.strength:
		if state.strength[id] <= 0:
			_pieces[id].visible = false


# ---- choosing

func _pick(id: String) -> void:
	if busy or _card.visible:
		buttons[id].button_pressed = id == picked
		return
	picked = "" if picked == id else id
	_update()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and not busy and not _card.visible and state.result == "":
		if e.button_index == MOUSE_BUTTON_RIGHT:
			picked = ""
			_update()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			click(_world.to_local(get_global_mouse_position()))


func click(at: Vector2) -> void:
	for id in _pieces:         # the soldiers themselves first
		if _pieces[id].visible and Rect2(_pieces[id].position + Vector2(-42, -78), Vector2(84, 88)).has_point(at) and (picked == "" or id == picked):
			_pick(id)
			return
	if picked != "":
		for p: String in ZONES:
			if (ZONES[p] as Rect2).grow(8).has_point(at):
				state.place(picked, p)
				picked = ""
				_arrange(true)
				break
	_update()


# ---- the enemy's turn

func _process(dt: float) -> void:
	_shake = maxf(0.0, _shake - dt * maxf(12.0, _shake * 5.0))
	_world.position = -CORNER * Z + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
	for p in _pop:
		p["t"] += dt
	_pop = _pop.filter(func(p: Dictionary) -> bool: return p["t"] < 1.9)
	if not _pop.is_empty() or busy:
		_signs.queue_redraw()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _end() -> void:
	if busy or _card.visible or state.result != "":
		return
	busy = true
	picked = ""
	var night: bool = state.now()["night"]
	var armor: bool = state.now().get("armor", false)
	var was := state.strength.duplicate()
	var events := state.play()
	_update_while(night)
	var lines: PackedStringArray = []
	Engine.time_scale = 2.5 if settings.speed == 1 else 1.0
	for e in events:
		lines.append(_line(e))
		if settings.speed < 2:
			await _act(e, armor)
	Engine.time_scale = 1.0
	busy = false
	_news.text = "[color=#c9a24a]上一回合[/color]\n" + "\n".join(lines)
	_arrange()
	_update()
	if state.result != "":
		_finish(was)
	else:
		_tell()


## The buttons go grey while the light of the old turn stays.
func _update_while(night: bool) -> void:
	var was := _title.text                # the rules are already in the next turn
	var info := _info.text
	var sub := _sub.text
	_update()
	_title.text = was
	_info.text = info
	_sub.text = sub
	_world.modulate = NIGHT if night else Color.WHITE
	buttons["end"].text = "日军进攻中"


func _lost(e: Dictionary) -> String:
	var a: PackedStringArray = []
	for id: String in e["lost"]:
		a.append("%s损失%d" % [_unit(id)["name"], e["lost"][id]])
	return "、".join(a)


func _line(e: Dictionary) -> String:
	var n := _lost(e) if e.has("lost") else ""
	match e["k"]:
		"guns":
			return data["guns_line"] + ("，" + n if n != "" else "")
		"air":
			return "日军飞机轰炸" + ("，" + n if n != "" else "，没有伤亡")
		"dig":
			return "楼里的人听出地道的方向，把它堵住了" if e["found"] else "[color=#e0b050]没人听到地道，西墙脚下被炸开[/color]"
		"repair":
			return "%s把%s修好 %d 点" % [_unit(e["id"])["name"], state.names[e["side"]], e["n"]]
		"cross":
			return "%s过桥%s" % [_unit(e["id"])["name"], "，损失%d" % e["lost"][e["id"]] if not (e["lost"] as Dictionary).is_empty() else ""]
	var t: String = "[color=#e0604a]%s被冲破，又把日军打了出去[/color]" % state.names[e["side"]] if e["broke"] else state.names[e["side"]] + "打退了日军"
	return t + ("，" + n if n != "" else "")


func _act(e: Dictionary, armor: bool) -> void:
	SoundDesk.of(get_tree()).hush()
	match e["k"]:
		"guns":
			var r: Array = scene["guns"]["hit"]
			for i in 5:
				var hit := Vector2(r[0] + fx.rng.randf_range(0, r[2]), r[1] + fx.rng.randf_range(0, r[3])) / S
				if i % 2 == 0:
					if _ships.is_empty():
						fx.sound("howitzer", -9)
					else:            # a ship fires
						var ship := _ships[i % _ships.size()]
						fx.muzzle((ship.position + Vector2(-275, -70) * ship.scale.x) / S, Vector2(-1, -0.2), 30, 4)
						fx.sound("naval", -8)
				await _wait(0.16)
				fx.explosion(hit, 80, Color(0.4, 0.37, 0.3))
				fx.sound("explosion", -5)
				await _wait(0.16)
			_number(_v(scene["guns"]["number"]), e)
			await _wait(0.6)
		"air":
			fx.sound("whistle", -6, 1.15)
			await _wait(0.5)
			var spots: Array[Vector2] = []
			for p: String in ZONES:
				if not state.at(p).is_empty():
					spots.append((ZONES[p] as Rect2).get_center())
			for i in 4:
				var at: Vector2 = spots[i % spots.size()] if not spots.is_empty() else (ZONES.values()[0] as Rect2).get_center()
				fx.explosion((at + Vector2(fx.rng.randf_range(-50, 50), fx.rng.randf_range(-40, 40))) / S, 70)
				fx.sound("explosion", -5)
				await _wait(0.2)
			if not spots.is_empty():
				_number(spots[0], e)
			await _wait(0.5)
		"dig":
			var at := _v(scene["dig"])
			if e["found"]:
				fx.puff(at / S, Vector2(0, -20), 12, 60, 1.0, Color(0.5, 0.45, 0.36, 0.7))
				_pop.append({"at": at + Vector2(0, -20), "text": "地道被堵住", "t": 0.0})
			else:
				fx.explosion((at + Vector2(18, 10)) / S, 130)
				fx.sound("explosion", 0, 0.8)
			await _wait(0.9)
		"repair":
			pass
		"cross":
			await _cross(e)
		"attack":
			await _fight(e, armor)


func _number(at: Vector2, e: Dictionary) -> void:
	var n := 0
	for id: String in e["lost"]:
		n += e["lost"][id]
	_pop.append({"at": at, "text": "-%d" % n if n > 0 else "无损失", "t": 0.0})


func _fight(e: Dictionary, armor: bool) -> void:
	var side: String = e["side"]
	voices.fight(BattleState.ENEMY, BattleState.PLAYER)
	var foes: Array[Piece] = []
	var many: int = 1 if e["size"] < 8 else 2 if e["size"] < 13 else 3
	for i in many:
		var f := _soldiers(false, armor and i == 1 and not side in scene["no_cars"])
		f.position = FOES[side][i]
		var a: Array = scene["foes"][side][i]
		f.facing = float(a[2]) if a.size() > 2 else 1.0
		f.art.scale.x = f.facing
		f.modulate.a = 0.0
		_men.add_child(f)
		create_tween().tween_property(f, "modulate:a", 1.0, 0.25)
		foes.append(f)
	await _wait(0.3)
	var mine: Array[Piece] = []
	for id in state.at(side) + (state.at(state.support) if state.support != "" else []):
		mine.append(_pieces[id])
	for i in 13:
		var a := foes[i % foes.size()]
		var goal: Vector2 = mine[i % mine.size()].position if not mine.is_empty() else (ZONES[side] as Rect2).get_center()
		_shoot(a, goal)
		if not mine.is_empty():
			_shoot(mine[(i + 1) % mine.size()], a.position)
		if i == 8:
			_number((ZONES[side] as Rect2).get_center(), e)
			if e["broke"] or e["wall"] > 0:
				fx.explosion(((ZONES[side] as Rect2).get_center() + _v(scene["breach"][side])) / S, 70 if e["broke"] else 44)
				fx.sound("explosion", -6)
		await _wait(0.12)
	for f in foes:
		create_tween().tween_property(f, "modulate:a", 0.0, 0.35)
	await _wait(0.45)
	for f in foes:
		f.queue_free()


func _shoot(p: Piece, to: Vector2) -> void:
	var from := (p.position + Vector2(fx.rng.randf_range(-20, 56) * p.facing, -fx.rng.randf_range(38, 60))) / S
	var hit := (to + Vector2(fx.rng.randf_range(-34, 34), fx.rng.randf_range(-44, 6))) / S
	fx.muzzle(from, (hit - from).normalized(), 24, 2)
	fx.tracer(from, hit)
	fx.sound("mg" if p == _pieces.get("mg") else "rifle1" if fx.rng.randf() < 0.5 else "rifle2", -9)
	p.kick(-1, 0, 2.5)


## Out of the door, along the road and over the bridge.
func _cross(e: Dictionary) -> void:
	var p := _pieces[e["id"]]
	var c: Dictionary = scene["cross"]
	p.facing = 1.0
	p.art.scale.x = 1.0
	p.position = _v(c["door"])
	var t := create_tween()
	var path: Array = c["path"]
	t.tween_property(p, "position", _v(path[0]), 0.7)
	t.tween_property(p, "position", _v(path[1]), 0.65)
	for i in 6:
		var from := (_v(c["fire"]) - Vector2(i * 60, 0)) / S
		fx.tracer(from, (Vector2(path[1][0], path[0][1] + 24 + i * 22) + Vector2(fx.rng.randf_range(-40, 40), 0)) / S)
		fx.sound("mg", -10)
		await _wait(0.2)
	_number(p.position, e)
	await _wait(0.25)
	p.visible = false


var _result := ""          ## the text of the end card
var met: Array[bool] = []     ## which goals this game met
var new_best := false


func _finish(_was: Dictionary) -> void:
	var n := state.total()
	var w: Dictionary = data["ends"]
	var held := state.result == "held"
	var s := "[font_size=36]%s[/font_size]\n%s\n" % [w.get("held_title", "奉命撤出") if held else w.get("lost_title", "没有守住"), w["held"] if held else w["lost"]]
	s += "\n[color=#c9a24a]你的战局[/color]\n"
	s += ("守到%s，" if held else "在%s失守，") % state.now()["date"]
	s += "守住了%d个回合，共%d个。剩下兵力 %d / %d，日军冲破 %d 次" % [state.held_turns(), data["turns"].size(), n, int(data["strength"]) * state.strength.size(), state.breaches]
	if data.get("count_enemy", false):
		s += "，日军损失 %d 点" % int(state.enemy)
	s += "。\n"
	var goals: Array = data.get("goals", [])
	if not goals.is_empty():
		met = Stars.check(goals, state.score())
		var before := Stars.best(data["id"])
		var line := "%s%s，剩下兵力%d" % ["守到" if held else "在", str(state.now()["date"]).replace("　", "") + ("" if held else "失守"), n]
		if data.get("count_enemy", false):
			line += "，日军损失%d点" % int(state.enemy)
		new_best = Stars.record(data["id"], met, line) and Stars.count(met) > int(before.get("stars", -1))
		s += "\n[font_size=44][color=#e8c060]%s[/color][/font_size]%s\n" % [Stars.marks(Stars.count(met), goals.size()), "　[color=#8fb7d6]新的最好成绩[/color]" if new_best else ""]
		for i in goals.size():
			s += "%s %s\n" % ["[color=#e8c060]★[/color]" if met[i] else "[color=#8f866f]☆[/color]", goals[i]["text"] if met[i] else "[color=#8f866f]%s（没有做到）[/color]" % goals[i]["text"]]
	s += "\n[font_size=15][color=#8f866f]兵力点数和星级是游戏里的设定。按“历史上”看1937年真实的经过。[/color][/font_size]"
	_result = s
	SoundDesk.of(get_tree()).play("menu")
	_show(s, true)


## What really happened, with the sources and, when it was downloaded, a photograph of 1937.
func _history_text() -> String:
	var w: Dictionary = data["ends"]
	var s := "[font_size=32]历史上[/font_size]\n\n"
	if data.has("photo") and OldPhoto.has(data["photo"]):
		s += OldPhoto.bbcode(data["photo"], 600)
	s += "%s\n\n[font_size=15][color=#8f866f]来源：%s[/color][/font_size]" % [w["history"], w["source"]]
	for src: Array in w.get("sources", []):
		s += "\n[font_size=14][color=#8fb7d6]%s[/color][/font_size]" % src[1]
	if data["id"] == "sihang":
		s += "\n[font_size=15][color=#8f866f]这一段不改变大场那一场的胜负。[/color][/font_size]"
	return s


## The page in memory of the commander (scripts/ui/memorial.gd).
func _remember() -> void:
	var h := Heroes.one(data.get("hero", ""))
	if h.is_empty() or get_node_or_null("Memorial"):
		return
	var m := Memorial.new([h])
	m.name = "Memorial"
	add_child(m)


# ---- posts, marks and numbers

## Place in the scene -> place on the screen. Texts are drawn unscaled, so that they stay sharp.
func _m(at: Vector2) -> Vector2:
	return (at - CORNER) * Z


func _paint() -> void:
	var f := Look.FONT
	for p: String in ZONES:
		var r := Rect2(_m(ZONES[p].position), ZONES[p].size * Z)
		var open := picked != "" and not busy
		var o := state.outlook(p) if p in state.sides else ""
		var col: Color = Color("f0d890") if open else TINT[o] if p in state.sides else Color("b8aa84")
		if open:
			_signs.draw_rect(r, Color(0.94, 0.85, 0.56, 0.16))
		_signs.draw_rect(r, Color(0, 0, 0, 0.5), false, 5.0)
		_signs.draw_rect(r, col, false, 2.0)
	for id in _pieces:
		var q := _pieces[id]
		if q.visible:
			_tag(_m(q.position + Vector2(0, 13)), "%s %d" % [_unit(id)["name"].replace("第", ""), state.strength[id]], id == picked)
	for p: String in ZONES:
		var o := state.outlook(p) if p in state.sides else ""
		var t: String = state.names[p]
		if p in state.sides:
			t += " %d/%d" % [state.wall[p], int(data["wall"])]
			if not busy:
				t += "　%s %s" % [SIGN[o], SAY[o]]
		elif p == state.support and p != "inside":
			t += "　" + scene["support_tag"]
		elif p == "inside":
			t += "　" + (scene["support_tag"] + "，" if p == state.support else "") + scene["inside_tag"]
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 18
		var tag: Array = scene["tags"][p]
		var at: Vector2 = _m(_v(tag)) - Vector2(w if tag[2] == "right" else 0.0 if tag[2] == "left" else w * 0.5, 0)
		_signs.draw_rect(Rect2(at, Vector2(w, 27)), Color(0.1, 0.095, 0.085, 0.92))
		_signs.draw_rect(Rect2(at, Vector2(w, 27)), TINT[o] if p in state.sides else Look.EDGE, false, 1.5)
		_signs.draw_string(f, at + Vector2(9, 20), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Look.PAPER)
	for k: Array in scene["labels"]:
		var w := f.get_string_size(k[0], HORIZONTAL_ALIGNMENT_LEFT, -1, k[3]).x
		var at: Vector2 = _m(Vector2(k[1], k[2])) + Vector2(-w * 0.5, k[3] * 0.36)
		_signs.draw_string_outline(f, at, k[0], HORIZONTAL_ALIGNMENT_LEFT, -1, k[3], 8, Color(0.08, 0.09, 0.09, 0.75))
		_signs.draw_string(f, at, k[0], HORIZONTAL_ALIGNMENT_LEFT, -1, k[3], Color("d5e4e4") if k.size() > 4 else Color("efe6cd"))
	for p in _pop:
		var u: float = p["t"] / 1.9
		var a := clampf((1.0 - u) * 3.0, 0.0, 1.0)
		var w := f.get_string_size(p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
		var at: Vector2 = _m(p["at"]) + Vector2(-w * 0.5, -50.0 - 26.0 * minf(1.0, u * 3.0))
		_signs.draw_string_outline(f, at, p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 32, 10, Color(0.1, 0.08, 0.06, a))
		_signs.draw_string(f, at, p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color(1.0, 0.86, 0.6, a))


func _tag(at: Vector2, t: String, on: bool) -> void:
	var w := Look.FONT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 10
	var r := Rect2(at - Vector2(w * 0.5, 9), Vector2(w, 19))
	_signs.draw_rect(r, Piece.CN)
	_signs.draw_rect(r, Color("f0d890") if on else Color("8fb7d6"), false, 2.0 if on else 1.0)
	_signs.draw_string(Look.FONT, r.position + Vector2(5, 14.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("f1ebdc"))
