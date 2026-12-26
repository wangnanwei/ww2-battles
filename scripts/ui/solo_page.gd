class_name SoloPage
extends CenterContainer
## The single-division mode in the main menu: choosing the division, and its page between the battles, which at the end
## becomes the summary of what it did beside what the real division did. Starting a battle or a film leaves the menu.

signal back

const DATES := {"shanghai_1937": "8月14日至22日", "luodian_1937": "8月23日至9月5日", "dachang_1937": "10月14日至26日", "hangzhouwan_1937": "11月5日至12日"}

var buttons: Dictionary[String, Button] = {}
var _sure_until := 0            ## a second click before this time starts a new game over the old one
var _box: VBoxContainer


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Look.theme()


func _ready() -> void:
	var c := Solo.read()
	if c:
		show_division(c)
	else:
		show_choice()


func _sheet(width: float, heading: String) -> VBoxContainer:
	for k in get_children():
		k.queue_free()
	buttons.clear()
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(width, 0)
	p.add_theme_stylebox_override("panel", Look.box(Color(Look.INK, 0.97), Look.EDGE, 24))
	add_child(p)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 14)
	p.add_child(_box)
	_box.add_child(Look.text(Label.new(), heading, 36))
	return _box


func _button(to: Control, id: String, s: String, what: Callable, h := 46.0, fs := 19) -> Button:
	var b := Look.button(s, h, fs)
	b.pressed.connect(what)
	buttons[id] = b
	to.add_child(b)
	return b


func _rich(t: String, fs: int, w := 0.0) -> RichTextLabel:
	var r := Look.rich(RichTextLabel.new(), fs)
	if w > 0:
		r.custom_minimum_size.x = w
	r.text = t
	return r


## The foot of a page: a note, then the buttons on the right, "back" last.
func _foot(note: String) -> HBoxContainer:
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	var l := Look.text(Label.new(), note, 17, Look.DIM)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(l)
	_box.add_child(foot)
	return foot


func _right(b: Button, w: float) -> Button:
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.custom_minimum_size.x = w
	return b


# ---- choosing the division

func show_choice() -> void:
	var v := _sheet(1800, "单支部队：只带一个师，打完淞沪会战")
	v.add_child(_rich("你只指挥一个师，跟着它从8月打到11月。别的中国部队是友军，由电脑大致照当年的打法行动。你的师在哪一场有部队，就在哪一场打；它不在的那一场，改放这一场的历史经过。每一场剩下的兵力带到下一场，和“连着打四场”一样。", 18, 1740))
	var old := Solo.read()
	if old:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		v.add_child(row)
		var l := Look.text(Label.new(), "正在进行：%s，%s" % [old.info["name"], _where(old)], 19, Look.GOLD)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		_right(_button(row, "solo_resume", "接着打%s" % old.info["name"], func() -> void: show_division(old)), 300)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	v.add_child(grid)
	for f: Dictionary in Solo.all():
		grid.add_child(_card(f, old))
	var foot := _foot("金色边框的是德械师：受过德国顾问训练，装备最好。来源写在每一张卡片下面。")
	_right(_button(foot, "back", "返回", func() -> void: back.emit()), 180)


func _card(f: Dictionary, old: Solo) -> Control:
	var german: bool = f["german"]
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", Look.box(Color("23201a"), Look.GOLD if german else Color("5d5238"), 14))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	p.add_child(box)
	box.add_child(Look.text(Label.new(), "德械师" if german else "中央军", 17, Look.GOLD if german else Look.DIM))
	box.add_child(Look.text(Label.new(), f["name"], 27))
	box.add_child(Look.text(Label.new(), f["chief"], 17, Look.DIM))
	var r := _rich("%s\n[font_size=13][color=#8f866f]来源：%s【%s】[/color][/font_size]" % [f["text"], f["src"], f["tag"]], 16, 400)
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(r)
	var where: Array[String] = []
	for b: String in DATES:
		var n: String = Session.about(b)["name"]
		where.append(n if (f["units"] as Dictionary).has(b) else "[color=#5d5644]%s（历史经过）[/color]" % n)
	box.add_child(_rich("[color=#c9a24a]打哪几场[/color]　" + "、".join(where), 15, 400))
	var b := Look.main(Look.button("带领" + f["name"], 44, 19))
	b.pressed.connect(func() -> void:
		if old and old.started() and old.key != f["key"] and Time.get_ticks_msec() > _sure_until:
			_sure_until = Time.get_ticks_msec() + 4000         # throws away the game in progress, so it takes two clicks
			b.text = "再点一次：放弃%s的进度" % old.info["name"]
			return
		show_division(Solo.begin(f["key"]) if not (old and old.key == f["key"]) else old))
	buttons["solo_" + f["key"]] = b
	box.add_child(b)
	return p


## Which battle comes next, in words.
func _where(c: Solo) -> String:
	var next := c.next_battle()
	if next == "":
		return "四场都打完了"
	return "下一场：第%d场 %s" % [c.number(next), Session.about(next)["name"]]


# ---- the division between the battles, and its summary at the end

func show_division(c: Solo) -> void:
	var next := c.next_battle()
	var v := _sheet(1760, "%s的淞沪会战" % c.info["name"] if next != "" else "%s打完了淞沪会战" % c.info["name"])
	v.add_child(_rich("[color=#c9a24a]%s　%s[/color]　%s" % ["德械师" if c.info["german"] else "中央军", c.info["chief"], c.info["text"]], 17, 1700))
	v.add_child(_heads(c.info))
	var rows: Array = [["[color=#c9a24a]战役[/color]", "[color=#c9a24a]你的%s[/color]" % c.info["name"], "[color=#c9a24a]1937年的%s[/color]" % c.info["name"]]]
	for b in c.order:
		rows.append(["[font_size=20]%d　%s[/font_size]\n[color=#8f866f]%s[/color]" % [c.number(b), Session.about(b)["name"], DATES.get(b, "")], _yours(c, b), _real(c, b)])
	var t := "[table=3]"
	for row: Array in rows:
		for i in 3:
			t += "[cell expand=%d padding=0,6,20,6]%s[/cell]" % [[3, 6, 9][i], row[i]]
	v.add_child(_rich(t + "[/table]", 16, 1700))
	var reviews := Review.links(c, func(to: Control, id: String, s: String, what: Callable) -> Button: return _button(to, id, s, what, 40, 17))
	if reviews.get_child_count() > 0:
		v.add_child(reviews)
	if next == "":
		v.add_child(_rich(_summary(c), 18, 1700))
	var note := "兵力怎么往下带是【玩法】：保住得比历史上多，下一场兵力就多。部队的史实来自各场的部队资料。"
	var foot := _foot(note)
	if next == "":
		_right(Look.main(_button(foot, "solo_film", "看总结：会战的三个月", func() -> void:
			Session.battle = c.order[-1]
			Session.film = "ending.json"
			get_tree().change_scene_to_file(Session.OPENING))), 300)
	elif c.present(next):
		var slot := _saved(c, next)
		if slot != "":            # this battle was begun and saved: it can be taken up where it was left
			_right(Look.main(_button(foot, "solo_resume_battle", "继续第%d场（%s）" % [c.number(next), str(SaveFile.read(slot).get("when", "")).trim_prefix("单支部队　")], func() -> void:
				Session.slot = slot
				Session.battle = next
				get_tree().change_scene_to_file(Session.FIGHT))), 340)
		_right(_button(foot, "solo_next", "重新开始第%d场" % c.number(next) if slot != "" else "开始第%d场：%s" % [c.number(next), Session.about(next)["name"]], func() -> void: start(c, next)), 340)
		if slot == "":
			Look.main(buttons["solo_next"])
	else:
		_right(_button(foot, "solo_skip", "跳过这一场", func() -> void:
			c.pass_by(next)
			c.save()
			show_division(c)), 180)
		_right(Look.main(_button(foot, "solo_next", "看第%d场的历史经过" % c.number(next), func() -> void: start(c, next))), 340)
	_right(_button(foot, "solo_other", "换一个师", func() -> void: show_choice()), 180)
	_right(_button(foot, "back", "返回", func() -> void: back.emit()), 160)


## The division's commanders in the four battles, each with his head (示意像, or the player's photo) and the days.
func _heads(f: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.name = "Heads"
	for e: Array in Portraits.of_division(f["units"]):
		var who: Dictionary = e[0]
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var pic := TextureRect.new()
		pic.texture = Portraits.texture(who["id"])
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(88, 110)
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		h.add_child(pic)
		var lines: Array = []
		for q: Dictionary in e[1]:
			lines.append("%s %s（%s）%s" % [Session.about(q["battle"])["name"], q["post"], Portraits.days(q), "【推定】" if q.get("tag", "") == "推定" else ""])
		h.add_child(_rich("[font_size=21]%s[/font_size]　[color=#8f866f]%s[/color]\n[font_size=14]%s[/font_size]\n[font_size=12][color=#c9a24a]%s[/color]　[color=#8f866f]来源：%s[/color][/font_size]" % [
				who["name"], who["life"], "\n".join(lines), Portraits.caption(who["id"]), who["src"]], 15, 470))
		row.add_child(h)
	return row


## The battle, or its film when the division was not in it.
func start(c: Solo, battle: String) -> void:
	Session.solo = c.key
	Session.campaign = false
	Session.battle = battle
	Session.course = "history"
	Session.level = BattleState.Level.NORMAL
	Session.slot = ""
	Session.teach = false
	Session.watch = not c.present(battle)
	get_tree().change_scene_to_file(Session.FIGHT)


## The newest saved game of this battle that belongs to this division's game, "" if none.
func _saved(c: Solo, battle: String) -> String:
	var best := ""
	var when := 0
	for kind: String in ["auto", "manual"]:
		var slot := Session.save_name(kind, battle)
		var p := "%s/%s.json" % [SaveFile.DIR, slot]
		if SaveFile.exists(slot) and SaveFile.read(slot).get("solo") == c.key and FileAccess.get_modified_time(p) >= when:
			when = FileAccess.get_modified_time(p)
			best = slot
	return best


func _yours(c: Solo, b: String) -> String:
	if not c.done.has(b):
		return "[color=#5d5644]还没打[/color]" if c.present(b) else "[color=#5d5644]不在这一场，放历史经过[/color]"
	var d: Dictionary = c.done[b]
	if d["result"] == Solo.ELSEWHERE:
		return "[color=#8f866f]不在这一场[/color]"
	var r := c.kept(b)
	var t: String = ResultPage.NAMES.get(d["result"], "")
	return t + ("。" + c.deeds_line(r) if not r.is_empty() else "。这一场没有赶上")


func _real(c: Solo, b: String) -> String:
	if not c.present(b):
		var e := c.elsewhere(b)
		return "%s\n[font_size=13][color=#8f866f]%s【%s】[/color][/font_size]" % [e["text"], "来源：" + e["src"] if e["src"] != "" else "", e["tag"]]
	var all := Stories.of(b)
	var s: Dictionary = all.get(c.own(b)[0], {})
	if s.is_empty():
		return "[color=#8f866f]还没有查到【待核实】[/color]"
	return "%s\n[font_size=13][color=#8f866f]来源：%s【%s】[/color][/font_size]" % [s["end"] if s.get("end", "") != "" else s["story"], s["src"], s["tag"]]


func _summary(c: Solo) -> String:
	var t := c.totals()
	if int(t["fought"]) == 0:
		return "[color=#c9a24a]总结[/color]　这个师一场也没有打。"
	var s := "[color=#c9a24a]总结[/color]　你带着%s打了%d场。各场开战时兵力合计%d点，打完还剩%d点，保住%d%%。" % [c.info["name"], t["fought"], t["start"], t["end"], roundi(float(t["end"]) / maxi(1, int(t["start"])) * 100)]
	if not (t["took"] as Array).is_empty():
		s += "攻占过%s。" % "、".join(t["took"])
	if int(t["kills"]) > 0:
		s += "消灭日军%d个部队。" % int(t["kills"])
	if int(t["lost"]) > 0:
		s += "%d个部队被打光。" % int(t["lost"])
	return s + "\n[font_size=15][color=#8f866f]右边一栏是这个师在1937年的真实经过。游戏里的走向和兵力只是推演，不表示历史会因此改变。[/color][/font_size]"


# ---- used by the history film when the division was not in the battle

## The line in the film's panel that says where the division was meanwhile.
static func elsewhere_label(c: Solo, battle: String, width: float) -> RichTextLabel:
	var e := c.elsewhere(battle)
	var r := Look.rich(RichTextLabel.new(), 16)
	r.custom_minimum_size.x = width
	r.text = "[color=#c9a24a]%s不在这一场[/color]　%s\n[font_size=13][color=#8f866f]%s【%s】[/color][/font_size]" % [c.info["name"], e["text"], "来源：" + e["src"] if e["src"] != "" else "", e["tag"]]
	return r


## The film is done with: the battle goes by without the division, and the division's page comes next.
static func passed(c: Solo, battle: String, tree: SceneTree) -> void:
	c.pass_by(battle)
	c.save()
	Session.page = "solo"
	tree.change_scene_to_file(Session.MENU)
