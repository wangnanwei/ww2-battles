class_name Review
extends CanvasLayer
## The review after a battle (战后复盘): the player's game turn by turn on the battle map, and beside it what the real
## units did in 1937. The map shows where each unit stood when a turn was over, from the record the game keeps
## (scripts/core/chronicle.gd); the panel on the right puts each unit of the player's in a row: what it did in this game,
## and what the history film (replay.json) and the unit stories (stories.json) say the real one did on that date.
## At the end each unit's fate in the game stands beside its fate in 1937; the summary puts places and losses beside
## the history (history.json), each with its source. Nothing here changes the game: the field is put back on closing.

signal closed

const W := 800.0               ## width of the panel on the right
const STEP_SECS := 1.7         ## seconds per turn while it plays
const KINDS := {"guns": "重炮", "ships": "日舰的舰炮", "air": "飞机", "battery": "炮兵"}
const WORKS := {"build": "修筑工事", "lay": "埋设地雷", "sweep": "排除地雷", "fall": "边打边退", "regroup": "调到集结地休整",
		"stand": "奉命死守", "blow": "炸毁桥梁", "push": "参加总反攻", "repair": "抢修桥梁", "dig": "挖掘工事", "raid": "夜袭"}
const TACTICS := {"storm": "敢死队", "raid": "夜袭"}
const DIRS := ["东", "东南", "南", "西南", "西", "西北", "北", "东北"]

var bm: BattleScreen
var state: BattleState
var chron: Chronicle
var from_file := false          ## opened from the menu, not from the result page: closing goes back to the menu
var frames: Array[Dictionary] = []
var at := 0
var playing := false
var mine: Array[String] = []    ## the player's own units, in the order of the data
var stories: Dictionary = {}
var steps: Array = []           ## the history film's steps: what is told of each date
var buttons: Dictionary[String, Button] = {}
var rows: Dictionary = {}       ## unit id -> {"mine": RichTextLabel, "real": RichTextLabel}: the rows now shown
var summary := ""               ## the text of the summary, worked out once from the field at the end
var picked := ""                ## the unit chosen in the list or on the map
var memorial: Memorial
var track: HistoryTrack         ## where the real units stood in 1937, from the history film's script
var view := "mine"              ## what the map shows: "mine" this game, "real" 1937, "both" this game with 1937 laid over
var ghosts := HistoryGhosts.new()
var _keep := {}                 ## the field at the end, put back on closing
var _h: Dictionary = {}         ## history.json
var _named: Dictionary = {}     ## unit id -> indices of the film's steps that name it
var _list := VBoxContainer.new()
var _list_box := ScrollContainer.new()
var _sum := RichTextLabel.new()
var _sum_box := ScrollContainer.new()
var _date := Label.new()
var _day := RichTextLabel.new()
var _heads := HBoxContainer.new()
var _bar_date := Label.new()
var _strip := Strip.new()
var _play: Button
var _timer := 0.0


## The saved game kept for the review of a battle, by the way it was played: alone, in the campaign, one division.
static func slot_for(battle: String, camp: Campaign) -> String:
	return Session.save_name("review_solo" if camp is Solo else "review_camp" if camp else "review", battle)


## The review kept for this battle of this campaign or division game, "" if there is none or it is of another game.
static func saved(battle: String, camp: Campaign) -> String:
	var slot := slot_for(battle, camp)
	if not SaveFile.exists(slot):
		return ""
	var d := SaveFile.read(slot)
	if camp and JSON.stringify(d.get("record", {})) != JSON.stringify(camp.done.get(battle, {})):
		return ""
	if camp is Solo and d.get("solo") != (camp as Solo).key:
		return ""
	return slot if d.get("chronicle") is Dictionary else ""


## Buttons that open the review of each battle of this campaign or division game that has one; empty if none.
static func links(camp: Campaign, button: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for b in camp.order:
		var slot := saved(b, camp)
		if slot != "":
			var bt: Button = button.call(row, "review_" + b, "战后复盘：第%d场 %s" % [camp.number(b), camp.short.get(b, "")], func() -> void: open_file(slot, b, camp))
			bt.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			bt.custom_minimum_size.x = 300
	return row


## Opens the battle screen with the review of a finished battle.
static func open_file(slot: String, battle: String, camp: Campaign) -> void:
	Session.battle = battle
	Session.slot = slot
	Session.review = slot
	Session.solo = (camp as Solo).key if camp is Solo else ""
	Session.campaign = camp != null and not camp is Solo
	Session.watch = false
	Session.teach = false
	(Engine.get_main_loop() as SceneTree).change_scene_to_file(Session.FIGHT)


func _init(screen: BattleScreen, p_from_file := false) -> void:
	bm = screen
	state = screen.state
	chron = screen.chronicle
	from_file = p_from_file
	layer = 4
	var path := "%s/%s/" % [Session.BATTLES, state.battle]
	var r: Variant = JSON.parse_string(FileAccess.get_file_as_string(path + "replay.json")) if FileAccess.file_exists(path + "replay.json") else {}
	steps = r.get("steps", []) if r is Dictionary else []
	var h: Variant = JSON.parse_string(FileAccess.get_file_as_string(path + "history.json")) if FileAccess.file_exists(path + "history.json") else {}
	_h = h if h is Dictionary else {}
	stories = Stories.of(state.battle)
	track = HistoryTrack.of(path.trim_suffix("/"))
	for i in steps.size():
		for a: Dictionary in steps[i].get("do", []):
			for k: String in ["id", "target", "at"]:
				var id: Variant = a.get(k)
				if id is String and state.unit(id):
					if not _named.has(id):
						_named[id] = []
					if not i in _named[id]:
						_named[id].append(i)


func _ready() -> void:
	_keep = {"turn": state.turn, "owners": state.owners.duplicate(), "units": {}}
	for u in state.units:
		_keep["units"][u.id] = [u.cell, u.strength, u.arrived]
	if chron.final.is_empty() and state.phase == BattleState.Phase.OVER:
		chron.snap(state, state.turn, true)
	frames = chron.timeline()
	var own: Array = (bm.camp as Solo).own(state.battle) if bm.camp is Solo else []
	for u in state.units:
		if u.side == BattleState.PLAYER and (own.is_empty() or u.id in own) and frames.any(func(f: Dictionary) -> bool: return not Chronicle.where(f, u.id).is_empty()):
			mine.append(u.id)
	summary = _summary()
	if not track.is_empty():
		ghosts.map = state.map
		ghosts.cam = bm.cam
		ghosts.font = Look.FONT
		bm.over.add_sibling(ghosts)
		bm.cam.view_changed.connect(ghosts.queue_redraw)
	_panel()
	_bar()
	bm.hud.visible = false
	bm.over.intents = []
	bm.cam.panel = W
	bm.select(null)
	show_frame(0)
	_frame_view()


# ---- what is on the screen

func _panel() -> void:
	var bg := PanelContainer.new()
	bg.theme = Look.theme()
	bg.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	bg.offset_left = -W
	var st := Look.box(Color(0.1, 0.095, 0.085, 0.97), Look.EDGE, 18)
	st.set_border_width_all(0)
	st.border_width_left = 2
	bg.add_theme_stylebox_override("panel", st)
	add_child(bg)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	bg.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	box.add_child(top)
	top.add_child(Look.text(Label.new(), "战后复盘", 30))
	var sub := Look.text(Label.new(), "%s　%s" % [Session.about(state.battle).get("name", ""), ResultPage.NAMES.get(state.result, "")], 19, Look.DIM)
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(sub)
	var why := Look.text(Label.new(), "地图按你这一局每个回合打完时的样子重放；右边是同一天1937年的真实部队。弹坑和废墟是战斗结束时的样子。", 15, Look.FAINT)
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.custom_minimum_size.x = W - 40
	box.add_child(why)
	if bm.camp is Solo:
		var s := Look.text(Label.new(), "单支部队：只列出%s的部队，友军由电脑指挥。" % (bm.camp as Solo).info["name"], 15, Look.FAINT)
		box.add_child(s)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	box.add_child(tabs)
	for k: Array in [["days", "逐个回合"], ["sum", "总结：你的一局和1937年"]]:
		var b := Look.button(k[1], 38, 17)
		b.toggle_mode = true
		b.pressed.connect(func() -> void: show_tab(k[0]))
		tabs.add_child(b)
		buttons[k[0]] = b
	box.add_child(Look.text(_date, "", 24, Look.GOLD))
	Look.rich(_day, 16)
	_day.custom_minimum_size.x = W - 40
	box.add_child(_day)
	box.add_child(HSeparator.new())
	_heads.add_theme_constant_override("separation", 16)
	box.add_child(_heads)
	for t: String in ["你的部队（这一局）", "1937年"]:
		var l := Look.text(Label.new(), t, 17, Look.GOLD)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_heads.add_child(l)
	for sc: ScrollContainer in [_list_box, _sum_box]:
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		box.add_child(sc)
	_list.add_theme_constant_override("separation", 8)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_child(_list)
	Look.rich(_sum, 17)
	_sum.custom_minimum_size.x = W - 56
	_sum.text = summary
	_sum.meta_clicked.connect(func(m: Variant) -> void: _remember(str(m)))
	_sum_box.add_child(_sum)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	var out := Look.main(Look.button("返回" if from_file else "回到结算", 44, 18))
	out.pressed.connect(close)
	row.add_child(out)
	buttons["close"] = out
	var hint := Look.text(Label.new(), "空格：播放或暂停　←→：上一回合、下一回合　点部队：看它在地图上的位置", 14, Look.FAINT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = W - 40
	box.add_child(hint)
	show_tab("days")


## The bar under the map: back, play, on, the date, and the turns of the battle to click or drag along.
func _bar() -> void:
	var bg := PanelContainer.new()
	bg.theme = Look.theme()
	bg.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bg.offset_right = -W - 16
	bg.offset_left = 16
	bg.offset_bottom = -14
	bg.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bg.add_theme_stylebox_override("panel", Look.box(Color(0.07, 0.065, 0.06, 0.9), Look.EDGE, 12))
	add_child(bg)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	bg.add_child(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	for k: Array in [["back", "上一回合"], ["play", "播放"], ["next", "下一回合"]]:
		var b := Look.button(k[1], 40, 17)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.custom_minimum_size.x = 104
		row.add_child(b)
		buttons[k[0]] = b
	buttons["back"].pressed.connect(func() -> void: step(-1))
	buttons["next"].pressed.connect(func() -> void: step(1))
	buttons["play"].pressed.connect(toggle_play)
	_play = buttons["play"]
	if not track.is_empty():
		row.add_child(VSeparator.new())
		for k: Array in [["mine", "你这一局"], ["real", "1937年"], ["both", "叠起来对照"]]:
			var b := Look.button(k[1], 40, 17)
			b.toggle_mode = true
			b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			b.custom_minimum_size.x = 112 if k[0] != "both" else 136
			b.pressed.connect(func() -> void: set_view(k[0]))
			row.add_child(b)
			buttons["view_" + k[0]] = b
		buttons["view_mine"].set_pressed_no_signal(true)
	Look.text(_bar_date, "", 20, Look.PAPER)
	_bar_date.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar_date.clip_text = true
	_bar_date.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_bar_date.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_bar_date)
	_strip.custom_minimum_size.y = 74
	_strip.setup(self)
	_strip.picked.connect(func(i: int) -> void:
		playing = false
		_play.text = "播放"
		show_frame(i))
	v.add_child(_strip)
	var key := Look.text(Label.new(), "浅色：白天　深蓝：夜里　红色三角：有部队被打光或撤出　金点：攻占地点", 13, Look.FAINT)
	v.add_child(key)
	if not track.is_empty():
		var k2 := Look.text(Label.new(), "H 键换地图：你这一局、1937年、叠起来对照（金色虚线圈是1937年同一时间这支部队在哪里）。地点、日期和损失有出处；部队落在哪一格是按“看历史经过”的走法推定的【推定】。", 13, Look.FAINT)
		k2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(k2)


func show_tab(which: String) -> void:
	for k: String in ["days", "sum"]:
		buttons[k].set_pressed_no_signal(k == which)
	_list_box.visible = which == "days"
	_heads.visible = which == "days"
	_date.visible = which == "days"
	_day.visible = which == "days"
	_sum_box.visible = which == "sum"


## What the map shows: this game, 1937 at the same time, or this game with 1937 laid over it.
func set_view(which: String) -> void:
	if track.is_empty():
		return
	view = which
	for k: String in ["mine", "real", "both"]:
		buttons["view_" + k].set_pressed_no_signal(k == which)
	show_frame(at)
	if which != "mine":
		_fit_both()


## Moves the view so that the player's units in this game and where they stood in 1937 can both be seen.
func _fit_both() -> void:
	var hf := history_frame(at)
	var box := Rect2()
	var first := true
	for f: Dictionary in [frames[at], hf]:
		for id in mine:
			var w := Chronicle.where(f, id)
			if w.is_empty() or int(w[0]) < 0:
				continue
			var p := state.map.center(Vector2i(int(w[0]), int(w[1])))
			box = Rect2(p, Vector2.ZERO) if first else box.expand(p)
			first = false
	if first:
		return
	box = box.grow(state.map.hex * 1.2)
	var v := bm.get_viewport().get_visible_rect().size - Vector2(W, 220)
	var z := minf(v.x / maxf(box.size.x, 1.0), v.y / maxf(box.size.y, 1.0))
	var lim := bm.cam.limits()
	bm.cam.fly_to(box.get_center() + Vector2(0, 70 / maxf(z, 0.01)), clampf(z, lim.x, minf(lim.y, 0.55)))


func toggle_play() -> void:
	playing = not playing
	if playing and at >= frames.size() - 1:
		show_frame(0)
	_timer = STEP_SECS
	_play.text = "暂停" if playing else "播放"


func step(d: int) -> void:
	playing = false
	_play.text = "播放"
	show_frame(clampi(at + d, 0, frames.size() - 1), d == 1)


func _process(dt: float) -> void:
	if not playing:
		return
	_timer -= dt
	if _timer <= 0.0:
		_timer = STEP_SECS
		if at < frames.size() - 1:
			show_frame(at + 1, true)
		else:
			playing = false
			_play.text = "播放"


## Puts the field as it was in frame i on the map and tells it in the panel. `walk`: the units that moved slide there.
func show_frame(i: int, walk := false) -> void:
	i = clampi(i, 0, frames.size() - 1)
	var before := {}
	if walk:
		for u in state.units:
			if u.on_map():
				before[u.id] = bm.units.piece(u.id).position
	at = i
	var f := frames[i]
	var hf := history_frame(i)
	var src := hf if view == "real" and not hf.is_empty() else f
	state.turn = int(f["t"])
	for id: String in src["o"]:
		state.owners[id] = src["o"][id]
	for u in state.units:
		state.put(u, HexMap.NONE)
	for u in state.units:
		var w := Chronicle.where(src, u.id)
		u.arrived = not w.is_empty()
		u.strength = int(w[2]) if not w.is_empty() else int(chron.full.get(u.id, u.full_strength))
		if not w.is_empty() and int(w[0]) >= 0:
			state.put(u, Vector2i(int(w[0]), int(w[1])))
	bm.over.selected = picked if state.unit(picked) and state.unit(picked).on_map() else ""
	bm._refresh()
	if walk:
		for id: String in before:
			var u := state.unit(id)
			var p := bm.units.piece(id)
			if u.on_map() and p.position != before[id]:
				var to := p.position
				p.position = before[id]
				create_tween().tween_property(p, "position", to, 0.7).set_trans(Tween.TRANS_SINE)
	_ghosts(f, hf)
	_date.text = when(i) + ("　地图：1937年同一时间" if view == "real" else "")
	_bar_date.text = when(i)
	_day.text = _day_text(f)
	_strip.at = i
	_strip.queue_redraw()
	_fill_list()


## The field of 1937 at the time of frame i: the start for the start, else the end of the turn of the same date and
## time of day in the historical course; the last the film tells after it ends. {} without a film.
func history_frame(i: int) -> Dictionary:
	if track.is_empty():
		return {}
	var f := frames[i]
	if int(f["key"]) == 0 and not f.get("end", false):
		return track.frames[0]
	return track.at(history_turn(int(f["t"])))


## The turn of the historical course on the same date and at the same time of day as turn t of this game.
func history_turn(t: int) -> int:
	var d := state.date(t)
	if d < state.history_date(1):
		return 0
	for h in range(1, track.last + 1):
		if state.history_date(h) == d and h % 2 == t % 2:
			return h
	return track.last


## The rings of 1937 and the tags of the places held otherwise, for the map laid over.
func _ghosts(f: Dictionary, hf: Dictionary) -> void:
	var m: Array[Dictionary] = []
	var g: Array[Dictionary] = []
	if view == "both" and not hf.is_empty():
		for id in mine:
			var h := Chronicle.where(hf, id)
			if h.is_empty() or int(h[0]) < 0:
				continue
			var w := Chronicle.where(f, id)
			var p: Variant = state.map.center(Vector2i(int(w[0]), int(w[1]))) if not w.is_empty() and int(w[0]) >= 0 else null
			m.append({"q": state.map.center(Vector2i(int(h[0]), int(h[1]))), "p": p, "name": state.unit(id).name})
		for d: Dictionary in place_diffs(f, hf):
			g.append({"at": state.map.center(state.map.place(d["id"])["cell"]), "text": "1937年此时：%s" % ("日军已占" if d["real"] == BattleState.ENEMY else "守军还在"), "side": d["real"]})
	ghosts.show_marks(m, g)


## The places that matter that one side held in this game and the other in 1937 at the same time.
func place_diffs(f: Dictionary, hf: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if hf.is_empty():
		return out
	for p: Dictionary in state.map.places:
		var id: String = p.get("id", "")
		if id == "" or not track.places.has(id) or not f["o"].has(id) or not hf["o"].has(id):
			continue
		if f["o"][id] != hf["o"][id]:
			out.append({"id": id, "mine": f["o"][id], "real": hf["o"][id]})
	return out


## Where the unit was in this game and in 1937 in frame i, in words, with how far apart.
func where_text(id: String, i: int) -> String:
	var hf := history_frame(i)
	if hf.is_empty():
		return ""
	var w := Chronicle.where(frames[i], id)
	var h := Chronicle.where(hf, id)
	var a := "不在战场上" if w.is_empty() or int(w[0]) < 0 else near(Vector2i(int(w[0]), int(w[1])))
	var b := "还没到" if h.is_empty() else "已不在战场上" if int(h[0]) < 0 else near(Vector2i(int(h[0]), int(h[1])))
	var gap := ""
	if not w.is_empty() and not h.is_empty() and int(w[0]) >= 0 and int(h[0]) >= 0:
		var n := state.map.distance(Vector2i(int(w[0]), int(w[1])), Vector2i(int(h[0]), int(h[1])))
		var km := n * state.map.meters / 1000.0
		gap = "　[color=#8f866f]同一处[/color]" if n == 0 else "　[color=#8f866f]相差约%s公里[/color]" % str(snappedf(maxf(km, 0.5), 0.5)).trim_suffix(".0")
	return "[font_size=15][color=#8f866f]位置[/color]　这一局：%s　[color=#e6cf8a]1937年：%s[/color]%s[/font_size]" % [a, b, gap]


## How the frame is called: the start, a turn, the end.
func when(i: int) -> String:
	var f := frames[i]
	var t := int(f["t"])
	if f.get("end", false):
		return "战斗结束　%s　第%d回合" % [state.date_text(t), t]
	if int(f["key"]) == 0:
		return "开战时　%s" % state.date_text(1)
	return "第%d回合打完　%s" % [t, state.date_text(t)]


## Where the view should be to see the player's units over the whole battle.
func _frame_view() -> void:
	var box := Rect2()
	var first := true
	for f in frames:
		for id in mine:
			var w := Chronicle.where(f, id)
			if w.is_empty() or int(w[0]) < 0:
				continue
			var p := state.map.center(Vector2i(int(w[0]), int(w[1])))
			box = Rect2(p, Vector2.ZERO) if first else box.expand(p)
			first = false
	if first:
		return
	box = box.grow(state.map.hex * 1.5)
	var v := bm.get_viewport().get_visible_rect().size - Vector2(W, 200)
	var z := minf(v.x / maxf(box.size.x, 1.0), v.y / maxf(box.size.y, 1.0))
	var lim := bm.cam.limits()
	bm.cam.fly_to(box.get_center() + Vector2(0, 60 / maxf(z, 0.01)), clampf(z, lim.x, minf(lim.y, 0.5)))


# ---- the rows of the units

func _fill_list() -> void:
	for c in _list.get_children():
		c.queue_free()
	rows.clear()
	var f := frames[at]
	var prev: Dictionary = frames[at - 1] if at > 0 else {}
	var gone: Array[String] = []
	for id in mine:
		var w := Chronicle.where(f, id)
		if w.is_empty():
			continue
		var p: Array = Chronicle.where(prev, id) if not prev.is_empty() else []
		if not f.get("end", false) and int(w[0]) < 0 and not p.is_empty() and int(p[0]) < 0:
			var u := state.unit(id)
			gone.append("%s（%s）" % [u.name, "被打光" if int(w[2]) <= 0 else "撤出"])
			continue
		_row(id)
	if not gone.is_empty():
		var l := Look.rich(RichTextLabel.new(), 15)
		l.custom_minimum_size.x = W - 56
		l.text = "[color=#8f866f]已经不在战场上：%s[/color]" % "、".join(gone)
		_list.add_child(l)
	if _list.get_child_count() == 0:
		_list.add_child(Look.text(Label.new(), "这时还没有你的部队到达战场。", 17, Look.DIM))


func _row(id: String) -> void:
	var u := state.unit(id)
	var panel := PanelContainer.new()
	var sel := id == picked
	panel.add_theme_stylebox_override("panel", Look.box(Color(0.16, 0.145, 0.12, 0.95) if sel else Color(0.13, 0.12, 0.105, 0.9), Look.GOLD if sel else Color("3a3428"), 10))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			pick(id))
	_list.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(v)
	var head := Look.rich(RichTextLabel.new(), 18)
	head.mouse_filter = Control.MOUSE_FILTER_PASS
	head.custom_minimum_size.x = W - 76
	var w := Chronicle.where(frames[at], id)
	var full := int(chron.full.get(id, u.full_strength))
	head.text = "[color=#8fb7d6]%s[/color]　[color=#b8aa84]%s[/color]　兵力 %d / %d" % [u.name, u.full, int(w[2]), full]
	v.add_child(head)
	var wt := where_text(id, at)
	if wt != "":
		var pl := Look.rich(RichTextLabel.new(), 15)
		pl.mouse_filter = Control.MOUSE_FILTER_PASS
		pl.custom_minimum_size.x = W - 76
		pl.text = wt
		v.add_child(pl)
		rows[id + "@where"] = pl
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	cols.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(cols)
	var a := Look.rich(RichTextLabel.new(), 16)
	var b := Look.rich(RichTextLabel.new(), 16)
	for r: RichTextLabel in [a, b]:
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.custom_minimum_size.x = (W - 92) * 0.5
		r.mouse_filter = Control.MOUSE_FILTER_PASS
		cols.add_child(r)
	a.text = mine_text(id, at)
	b.text = real_text(id, at)
	rows[id] = {"mine": a, "real": b, "head": head, "where": rows.get(id + "@where")}
	rows.erase(id + "@where")
	var people := _people(id)
	if not people.is_empty():
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		v.add_child(hb)
		for h: Dictionary in people:
			var m := Look.button("纪念：%s" % h["name"], 32, 15)
			m.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			m.pressed.connect(func() -> void: _remember(h["id"]))
			hb.add_child(m)
			buttons["hero_" + h["id"]] = m


## The people of this unit to remember at this point: when it was destroyed in the game, from then on;
## at the end, also those who fell in 1937.
func _people(id: String) -> Array:
	var all := Heroes.of_unit(state.battle, id)
	if all.is_empty():
		return []
	var w := Chronicle.where(frames[at], id)
	if not w.is_empty() and int(w[0]) < 0 and int(w[2]) <= 0:
		return all
	if frames[at].get("end", false):
		return all.filter(func(h: Dictionary) -> bool: return Heroes.fell(h))
	return []


func _remember(hero: String) -> void:
	var h := Heroes.one(hero)
	if h.is_empty() or memorial:
		return
	playing = false
	_play.text = "播放"
	memorial = Memorial.new([h], 0.0)
	add_child(memorial)
	memorial.closed.connect(func() -> void:
		memorial.queue_free()
		memorial = null)


## Chooses a unit: it is marked on the map and in the list, and the view goes to it.
func pick(id: String) -> void:
	picked = id
	var u := state.unit(id)
	bm.over.selected = id if u and u.on_map() else ""
	bm.over.queue_redraw()
	if u and u.on_map():
		bm.cam.fly_to(state.map.center(u.cell), maxf(bm.cam.zoom.x, 0.42))
	_fill_list()
	if rows.has(id):
		await get_tree().process_frame
		var r: Control = (rows[id]["head"] as Control).get_parent().get_parent()
		if is_instance_valid(r):
			_list_box.ensure_control_visible(r)


func clicked(c: Vector2i) -> void:
	var u := state.unit_at(c)
	if u and u.id in mine:
		show_tab("days")
		pick(u.id)


func key(e: InputEventKey) -> void:
	if memorial:
		return
	match e.keycode:
		KEY_SPACE:
			toggle_play()
		KEY_RIGHT:
			step(1)
		KEY_LEFT:
			step(-1)
		KEY_HOME:
			step(-frames.size())
		KEY_END:
			step(frames.size())
		KEY_H:
			set_view({"mine": "real", "real": "both", "both": "mine"}[view])
		KEY_ESCAPE:
			close()


## Puts the field back as it was at the end and goes back where the review was opened from.
func close() -> void:
	playing = false
	state.turn = _keep["turn"]
	state.owners.assign(_keep["owners"])
	for u in state.units:
		state.put(u, HexMap.NONE)
	for u in state.units:
		var v: Array = _keep["units"][u.id]
		u.strength = v[1]
		u.arrived = v[2]
		if v[0] != HexMap.NONE:
			state.put(u, v[0])
	bm.cam.panel = Hud.WIDTH
	bm.over.selected = ""
	if is_instance_valid(ghosts) and ghosts.get_parent():
		ghosts.queue_free()
	closed.emit()
	if from_file:
		Session.page = "solo" if bm.camp is Solo else "campaign" if bm.camp else ""
		bm.get_tree().change_scene_to_file(Session.MENU)
		return
	bm.hud.visible = true
	bm._refresh()
	queue_free()


# ---- what the panel says

## Near which named place a cell lies: "罗店镇", "罗店镇附近", or "罗店镇西北约2公里".
func near(c: Vector2i) -> String:
	var best := {}
	var d := 9999
	for p: Dictionary in state.map.places:
		if int(p.get("level", 0)) <= 0:
			continue
		var n := state.map.distance(c, p["cell"])
		if n < d:
			d = n
			best = p
	if best.is_empty():
		return "第%d列第%d行" % [c.x, c.y]
	if d == 0:
		return best["name"]
	if d <= 1:
		return best["name"] + "附近"
	var v: Vector2 = state.map.center(c) - state.map.center(best["cell"])
	var k := posmod(roundi(v.angle() / (PI / 4.0)), 8)
	var km := d * state.map.meters / 1000.0
	return "%s%s约%s公里" % [best["name"], DIRS[k], str(snappedf(km, 0.5)).trim_suffix(".0")] if km >= 1.0 else best["name"] + DIRS[k] + "边"


func _name(id: String) -> String:
	var u := state.unit(id)
	if u == null:
		return ""
	return ("[color=#8fb7d6]%s[/color]" if u.side == BattleState.PLAYER else "[color=#d98a7a]%s[/color]") % u.name


func _place(id: String) -> String:
	return state.texts.get("shorter", {}).get(id, state.map.place(id).get("name", id))


## What the unit did in the game in frame i: where it went, what it fought, what it took, what it lost.
func mine_text(id: String, i: int) -> String:
	var f := frames[i]
	var w := Chronicle.where(f, id)
	var full := int(chron.full.get(id, 0))
	if w.is_empty():
		return "[color=#8f866f]还没有到达[/color]"
	if f.get("end", false):
		return _fate_text(id)
	if int(f["key"]) == 0:
		return "开战时在%s，兵力%d / %d。" % [near(Vector2i(int(w[0]), int(w[1]))), int(w[2]), full]
	var p: Array = Chronicle.where(frames[i - 1], id) if i > 0 else []
	var said: Array[String] = []
	var here := Vector2i(int(w[0]), int(w[1]))
	if p.is_empty():
		said.append("到达战场，在%s" % near(here) if int(w[0]) >= 0 else "到达战场")
	elif int(p[0]) >= 0 and int(w[0]) >= 0:
		var was := Vector2i(int(p[0]), int(p[1]))
		said.append("守在%s" % near(here) if was == here else "从%s到%s" % [near(was), near(here)])
	var shells := {}            # fire of one kind, told once: twice by the aircraft, 3 lost in all
	for e: Dictionary in chron.events_of(int(f["t"]), id):
		if e["k"] == "shell":
			var k: String = e["by"]
			if not shells.has(k):
				shells[k] = [0, 0]
				said.append("shell:" + k)
			shells[k][0] += 1
			shells[k][1] += int(e["h"])
		else:
			said.append(_event_text(e, id))
	for k: String in shells:
		var n: Array = shells[k]
		said[said.find("shell:" + k)] = "挨%s轰击%s，损失%d" % [KINDS.get(k, "炮火"), "" if n[0] == 1 else "%d次" % n[0], n[1]]
	if not p.is_empty() and int(p[0]) >= 0 and int(w[0]) < 0:
		said.append("[color=#e8a090]被打光了[/color]" if int(w[2]) <= 0 else "[color=#c9a24a]撤出了战场[/color]")
	var t := "；".join(said.filter(func(s: String) -> bool: return s != ""))
	var change := int(w[2]) - (int(p[2]) if not p.is_empty() else full)
	var n := "兵力%d / %d" % [int(w[2]), full]
	if change != 0 and not p.is_empty():
		n += "（[color=%s]%+d[/color]）" % ["#8fb7d6" if change > 0 else "#e8a090", change]
	return "%s。\n[color=#b8aa84]%s[/color]" % [t, n]


func _event_text(e: Dictionary, id: String) -> String:
	match e["k"]:
		"fight":
			var how := "派%s" % TACTICS[e["x"]] if TACTICS.has(e["x"]) else ""
			if e["a"] == id:
				return "%s进攻%s，对方损失%d、自己损失%d%s" % [how, _name(e["o"]), e["h"], e["b"], "，[color=#8fb7d6]把它消灭[/color]" if e["d"] == 1 else ""]
			return "被%s进攻，损失%d、对方损失%d%s" % [_name(e["a"]), e["h"], e["b"], "，[color=#8fb7d6]把对方打光[/color]" if e["l"] == 1 else ""]
		"shell":
			return "挨%s轰击，损失%d" % [KINDS.get(e["by"], "炮火"), e["h"]]
		"take":
			return "[color=#c9a24a]占领%s[/color]" % _place(e["p"])
	return WORKS.get(e["k"], "")


## How the unit left the game, or where it was at the end, with what it did in all.
func _fate_text(id: String) -> String:
	var fa := chron.fate(id)
	var full := int(chron.full.get(id, 0))
	var w := Chronicle.where(frames[-1], id)
	var t := ""
	match fa["k"]:
		"on":
			t = "打到最后，在%s，兵力%d / %d。" % [near(Vector2i(int(w[0]), int(w[1]))), int(w[2]), full]
		"lost":
			t = "[color=#e8a090]%s被打光。[/color]" % _lost_day(id, int(fa["t"])).replace("　", "")
		"left":
			t = "[color=#c9a24a]%s撤出战场[/color]，还剩兵力%d / %d。" % [state.date_text(int(fa["t"])).replace("　", ""), int(w[2]), full]
	var d := chron.deeds(id)
	var more: Array[String] = []
	if not (d["took"] as Array).is_empty():
		more.append("占领过" + "、".join((d["took"] as Array).map(func(p: String) -> String: return _place(p))))
	if int(d["kills"]) > 0:
		more.append("消灭日军%d个部队" % int(d["kills"]))
	return t + ("\n" + "，".join(more) + "。" if not more.is_empty() else "")


func _lost_day(id: String, t: int) -> String:
	for e in state.log:
		if e["k"] == "lost" and e["id"] == id:
			return state.date_text(int(e["turn"]))
	return state.date_text(t)


## What 1937 says of the unit at the date of frame i: the steps of the history film on that date that name it; else
## the last one before; at the start its story, at the end its fate. Each with its source and tag.
func real_text(id: String, i: int) -> String:
	var f := frames[i]
	var s: Dictionary = stories.get(id, {})
	if f.get("end", false):
		if s.is_empty():
			return "[color=#8f866f]这支部队的结局还没有查到【待核实】[/color]"
		return "%s%s" % [s["end"] if s.get("end", "") != "" else s["story"], _src(s["src"], s["tag"])]
	if int(f["key"]) == 0:
		return "%s%s" % [s["story"], _src(s["src"], s["tag"])] if not s.is_empty() else "[color=#8f866f]还没有查到【待核实】[/color]"
	var t := int(f["t"])
	var day := state.date(t)
	var same: Array[String] = []
	var last := -1
	for k: int in _named.get(id, []):
		var st: Dictionary = steps[k]
		var sd := state.history_date(int(st["turn"]))
		if sd == day:
			same.append("[color=#b8aa84]%s[/color]　%s%s" % ["夜间" if state.is_night(int(st["turn"])) else "白天", st["say"], _src(st.get("src", ""), st.get("tag", "史实"))])
		elif sd < day and (last < 0 or k > last):
			last = k
	if not same.is_empty():
		return "\n".join(same)
	if last >= 0:
		var st: Dictionary = steps[last]
		return "[color=#8f866f]这一天的历史经过没有单独写到它。上一次写到它是%s：[/color]\n%s%s" % [_history_when(int(st["turn"])), st["say"], _src(st.get("src", ""), st.get("tag", "史实"))]
	return "[color=#8f866f]“看历史经过”里没有单独写到它。它在1937年的经过，见开战时和战斗结束时的这一栏。[/color]"


## "8月21日白天": the date of a turn of the historical course.
func _history_when(t: int) -> String:
	var d := state.history_date(t)
	return "%d月%d日%s" % [d / 100, d % 100, "夜间" if state.is_night(t) else "白天"]


func _src(src: String, tag: String) -> String:
	return "\n[font_size=13][color=#8f866f]%s【%s】[/color][/font_size]" % ["来源：" + src if src != "" else "", tag]


## History of this day, from the battle's data, with its source; and the places held otherwise than in 1937.
func _day_text(f: Dictionary) -> String:
	var t := _day_history(f)
	var c := _compare_text(f)
	return t + ("\n" if t != "" and c != "" else "") + c


## The places that matter held otherwise in this game than in 1937 at the same time, or that they were held the same.
func _compare_text(f: Dictionary) -> String:
	var i := frames.find(f)
	var hf := history_frame(i) if i >= 0 else {}
	if hf.is_empty():
		return ""
	if track.places.is_empty():
		return ""
	var diffs := place_diffs(f, hf)
	if diffs.is_empty():
		var names: Array[String] = []
		for id: String in track.places:
			names.append(_place(id))
		return "[color=#e6cf8a]和1937年比[/color]　历史经过写到得失的地方（%s），这一局和历史上这个时候一样。" % "、".join(names)
	var parts: Array[String] = []
	for d in diffs:
		parts.append("%s：这一局%s，1937年此时%s" % [_place(d["id"]), "在守军手里" if d["mine"] == BattleState.PLAYER else "被日军占了",
				"还在守军手里" if d["real"] == BattleState.PLAYER else "已被日军占领"])
	return "[color=#e6cf8a]和1937年比[/color]　%s。" % "；".join(parts)


func _day_history(f: Dictionary) -> String:
	if f.get("end", false):
		return "[color=#b8aa84]历史上，这一场之后[/color]　%s%s" % [_h.get("after", ""), _refs(_h.get("after_sources", []), "史实")]
	var d := state.day_info(int(f["t"]))
	if d.is_empty():
		return ""
	return "[color=#b8aa84]历史上的这一天[/color]　%s\n[font_size=13][color=#8f866f]来源：%s【史实】[/color][/font_size]" % [d["text"], d["source"]]


## Source numbers of history.json as the names of the sources, with the tag.
func _refs(list: Array, tag: String) -> String:
	var names: Array[String] = []
	var all: Array = _h.get("sources", [])
	for n: Variant in list:
		var i := int(n) - 1
		if i >= 0 and i < all.size():
			names.append(str(all[i][0]))
	return "\n[font_size=13][color=#8f866f]%s【%s】[/color][/font_size]" % ["来源：" + "；".join(names) if not names.is_empty() else "", tag]


## The tag of a sourced line of history.json: what it says of itself, else a fact.
static func tag_of(s: String) -> String:
	if s.contains("待核实") or s.contains("没有查到"):
		return "待核实"
	if s.contains("推算") or s.contains("推定"):
		return "推定"
	return "史实"


## Places, losses and the units' fates in the game beside 1937. Worked out from the field at the end.
func _summary() -> String:
	var t := "[font_size=24][color=#c9a24a]%s[/color][/font_size]　%s\n" % [ResultPage.NAMES.get(state.result, ""), state.reason]
	t += "[font_size=14][color=#8f866f]%s　第%d回合结束，难度：%s%s[/color][/font_size]\n\n" % [state.date_text().replace("　", ""), state.turn, ["简单", "普通", "困难"][state.level], "　【历史假设】" + str(state.variant.get("name", "")) if state.is_hypothesis() else ""]
	var compare: Dictionary = _h.get("compare", {})
	if not compare.is_empty():
		t += "[color=#c9a24a]要地：最后在谁手里[/color]\n"
		var rows_: Array = [["[color=#b8aa84]地点[/color]", "[color=#b8aa84]你的一局[/color]", "[color=#b8aa84]1937年[/color]"]]
		for id in state.objectives:
			if not compare.has(id):
				continue
			var c: Array = compare[id]
			var who: String = state.owners.get(id, "")
			var side := "[color=#8fb7d6]中国军队[/color]" if who == "CN" else "[color=#d98a7a]日军[/color]" if who == "JP" else "没有人占领"
			rows_.append([state.texts.get("short", {}).get(id, state.map.place(id).get("name", id)), side + _since(id), "%s%s" % [c[0], _refs(c[1], tag_of(c[0]))]])
		t += _table(rows_, [3, 4, 7]) + "\n"
	var gone := {"CN": 0, "JP": 0}
	for e in state.log:
		if e["k"] == "lost":
			gone[e["side"]] += 1
	var left := 0
	for id in mine:
		if chron.fate(id)["k"] == "left":
			left += 1
	t += "[color=#c9a24a]损失[/color]\n"
	var cn := state.losses("CN")
	var mine_l := "中国军队损失%d点，是开战以来到过战场的兵力的%d%%；%d个部队被打光，%d个撤出战场。\n日军损失%d点，%d个部队被消灭。" % [cn, roundi(100.0 * cn / maxi(1, _arrived_total("CN"))), gone["CN"], left, state.losses("JP"), gone["JP"]]
	var losses: Array = _h.get("losses", ["", []])
	t += _table([["[color=#b8aa84]你的一局[/color]", "[color=#b8aa84]1937年[/color]"], [mine_l + "\n[font_size=13][color=#8f866f]兵力是游戏的点数，一个满员的%s是10点【玩法】[/color][/font_size]" % state.texts.get("full", "团"), "%s%s" % [losses[0], _refs(losses[1], tag_of(losses[0]))]]], [1, 1]) + "\n"
	t += "[color=#c9a24a]你的部队：这一局的结局和1937年的结局[/color]\n"
	var on := 0
	var rows2: Array = [["[color=#b8aa84]部队[/color]", "[color=#b8aa84]你的一局[/color]", "[color=#b8aa84]1937年[/color]"]]
	for id in mine:
		var u := state.unit(id)
		if chron.fate(id)["k"] == "on":
			on += 1
		var s: Dictionary = stories.get(id, {})
		var real := "%s%s" % [s["end"] if s.get("end", "") != "" else s["story"], _src(s["src"], s["tag"])] if not s.is_empty() else "[color=#8f866f]还没有查到【待核实】[/color]"
		var heroes := Heroes.of_unit(state.battle, id)
		for h: Dictionary in heroes:
			real += "\n[url=%s][color=#c9a24a]纪念：%s[/color][/url]" % [h["id"], h["name"]]
		rows2.append(["[color=#8fb7d6]%s[/color]\n[font_size=13][color=#8f866f]%s[/color][/font_size]" % [u.name, u.full], _fate_text(id), real])
	t += "[font_size=15]%s[/font_size]\n" % _table(rows2, [3, 5, 7])
	t += "[color=#b8aa84]打到最后还在战场上的：%d个部队，一共%d个。[/color]\n" % [on, mine.size()]
	return t + "[font_size=14][color=#8f866f]你的一局只是推演，不表示历史会因此改变。1937年一栏来自各场的部队资料和史料，方括号里是标注：史实有来源支持，推定是根据史实推断。[/color][/font_size]"


func _arrived_total(side: String) -> int:
	var n := 0
	for u in state.units:
		if u.side == side and u.arrived:
			n += u.full_strength
	return n


func _since(id: String) -> String:
	for i in range(state.log.size() - 1, -1, -1):
		var e := state.log[i]
		if e["k"] == "take" and e["id"] == id:
			return "，%s%s" % [state.day_text(e["turn"]), "占领" if e["side"] == "CN" else "夺占"]
	return ""


func _table(list: Array, widths: Array) -> String:
	var t := "[table=%d]" % widths.size()
	for row: Array in list:
		for i in widths.size():
			t += "[cell expand=%d padding=0,4,14,6]%s[/cell]" % [widths[i], row[i]]
	return t + "[/table]"


## The turns of the battle along the bar: day light, night dark; red where a unit of the player's left the field,
## gold where it took a place. Click or drag to go to a turn.
class Strip:
	extends Control
	signal picked(i: int)
	var at := 0
	var review: Review
	var _night: Array[bool] = []
	var _lost: Array[bool] = []
	var _took: Array[bool] = []
	var _label: Array[String] = []

	func setup(r: Review) -> void:
		review = r
		mouse_filter = Control.MOUSE_FILTER_STOP
		var last_day := -1
		for i in r.frames.size():
			var f: Dictionary = r.frames[i]
			var t := int(f["t"])
			_night.append(int(f["key"]) != 0 and r.state.is_night(t))
			var lost := false
			var took := false
			if i > 0:
				for id in r.mine:
					var a := Chronicle.where(r.frames[i - 1], id)
					var b := Chronicle.where(f, id)
					if not a.is_empty() and not b.is_empty() and int(a[0]) >= 0 and int(b[0]) < 0:
						lost = true
					for e: Dictionary in r.chron.events_of(t, id):
						took = took or (e["k"] == "take" and e["a"] == id)
			_lost.append(lost)
			_took.append(took)
			var d := r.state.day(t)
			_label.append(("开战" if i == 0 else "结束" if f.get("end", false) else str(d) + "日") if i == 0 or f.get("end", false) or d != last_day else "")
			last_day = d

	func _gui_input(e: InputEvent) -> void:
		var down: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
		var drag: bool = e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if (down or drag) and not _night.is_empty():
			var x: float = (e as InputEventMouse).position.x
			var i := clampi(int(x / (size.x / _night.size())), 0, _night.size() - 1)
			if i != at or down:
				picked.emit(i)
			accept_event()

	func _draw() -> void:
		var n := _night.size()
		if n == 0:
			return
		var seg := size.x / n
		var f := Look.FONT
		for i in n:
			var r := Rect2(i * seg + 1, 24, maxf(seg - 2, 1), 26)
			draw_rect(r, Color("1f2a3d") if _night[i] else Color("6b5f45"))
			if _label[i] != "":
				draw_string(f, Vector2(i * seg + 2, 18), _label[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Look.DIM)
				draw_line(Vector2(i * seg, 20), Vector2(i * seg, 50), Look.FAINT, 1.0)
			if _lost[i]:
				var c := Vector2(i * seg + seg * 0.5, 58)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-6, 10), c + Vector2(6, 10), c + Vector2(0, 0)]), Color("e8a090"))
			if _took[i]:
				draw_circle(Vector2(i * seg + seg * 0.5, 37), 5, Look.GOLD)
		var cur := Rect2(at * seg, 21, seg, 32)
		draw_rect(cur, Color("efe6cf"), false, 3.0)
