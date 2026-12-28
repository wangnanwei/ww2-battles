class_name ResultPage
extends CanvasLayer
## The end of a battle: the player's result beside what happened in 1937.

signal pressed(what: String)

const NAMES := {"decisive": "决定性胜利", "campaign": "战役胜利", "partial": "局部胜利", "near": "接近历史", "defeat": "失败"}
const BETTER := ["decisive", "campaign", "partial"]

var buttons: Dictionary[String, Button] = {}
var state: BattleState
var camp: Campaign               ## null when the battle was played alone
var _h: Dictionary


func _init(p_state: BattleState, p_camp: Campaign = null) -> void:
	state = p_state
	camp = p_camp
	_h = Session.json("history.json")
	layer = 5
	var dark := ColorRect.new()
	dark.color = Color(0.05, 0.045, 0.04, 0.78)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dark)
	var mid := CenterContainer.new()
	mid.theme = Look.theme()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(mid)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(1640, 960)
	p.add_theme_stylebox_override("panel", Look.sheet(22))
	mid.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 26)
	v.add_child(head)
	head.add_child(Look.stamp(Label.new(), NAMES[state.result], 50))       # the verdict, stamped on the report
	var why := VBoxContainer.new()
	why.alignment = BoxContainer.ALIGNMENT_CENTER
	why.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(why)
	why.add_child(Look.text(Label.new(), state.reason, 21))
	why.add_child(Look.text(Label.new(), "%s结束，第%d回合，难度：%s" % [state.date_text().replace("　", ""), state.turn, ["简单", "普通", "困难"][state.level]], 18, Look.SOFT))
	if state.is_hypothesis():
		var tag := Look.text(Label.new(), "【历史假设】" + state.variant["name"], 22, Look.RED)
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(tag)
	v.add_child(HSeparator.new())

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 34)
	v.add_child(cols)
	_column(cols, 1.0, _places())
	_column(cols, 1.0, _days())
	v.add_child(HSeparator.new())
	var after := Look.rich(RichTextLabel.new(), 18)
	after.text = _after()
	v.add_child(after)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var keys := [["look", "看看战场"], ["review", "战后复盘"], ["again", "再打一次"], ["menu", "回主菜单"]]
	if state.texts.has("last"):
		keys.insert(2, ["last", "接着看：四行仓库"])
	if state.texts.has("ending"):
		keys.insert(2, ["ending", state.texts["ending"]])
	if camp:
		var next := camp.next_battle()
		keys.insert(2, ["camp", "部队战绩，接着打第%d场" % camp.number(next) if next != "" else "会战打完了：看部队战绩"])
		if camp is Solo:          # single-division mode: the division's own page
			keys[2][1] = "%s：战绩，接着往下" % (camp as Solo).info["name"] if next != "" else "%s打完了全场：看总结" % (camp as Solo).info["name"]
	for k: Array in keys:
		var b := Look.button(k[1], 48, 20)
		b.pressed.connect(func() -> void: pressed.emit(k[0]))
		buttons[k[0]] = b
		row.add_child(b)
	Look.main(buttons["camp" if camp else "last" if buttons.has("last") else "ending" if buttons.has("ending") else "menu"])


func _column(to: Control, share: float, text: String) -> void:
	var r := Look.rich(RichTextLabel.new(), 18, false)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.size_flags_stretch_ratio = share
	r.text = text
	to.add_child(r)


func _table(rows: Array, widths: Array) -> String:
	var t := "[table=%d]" % widths.size()
	for row: Array in rows:
		for i in widths.size():
			t += "[cell expand=%d padding=0,5,16,5]%s[/cell]" % [widths[i], row[i]]
	return t + "[/table]"


func _gold(s: String) -> String:
	return "[color=#6b440c]%s[/color]" % s


func _side(side: String) -> String:
	return "[color=#1b467a]中国军队[/color]" if side == "CN" else "[color=#98281a]日军[/color]" if side == "JP" else "没有人占领"


## The day on which a place last changed hands, "" if it never did.
func _since(id: String) -> String:
	for i in range(state.log.size() - 1, -1, -1):
		var e := state.log[i]
		if e["k"] == "take" and e["id"] == id:
			return "，%s%s" % [state.day_text(e["turn"]), "占领" if e["side"] == "CN" else "夺占"]
	return ""


func _places() -> String:
	var rows := [[_gold("地点"), _gold("你的战局"), _gold("历史上")]]
	for id in state.objectives:
		var c: Array = _h["compare"][id]
		rows.append([state.texts["short"].get(id, state.map.place(id)["name"]), _side(state.owners[id]) + _since(id), "[font_size=16]%s%s[/font_size]" % [c[0], _refs(c[1])]])
	var gone := {"CN": 0, "JP": 0}
	for e in state.log:
		if e["k"] == "lost":
			gone[e["side"]] += 1
	var mine := "中国军队 %d / %d，%d个部队被消灭\n日军 %d / %d，%d个部队被消灭" % [state.losses("CN"), state.total("CN"), gone["CN"], state.losses("JP"), state.total("JP"), gone["JP"]]
	rows.append(["损失", "[font_size=16]%s\n[color=#5d4f37]一个满员的%s是10点[/color][/font_size]" % [mine, state.texts.get("full", "团")], "[font_size=16]%s%s[/font_size]" % [_h["losses"][0], _refs(_h["losses"][1])]])
	return _table(rows, [4, 5, 7])


func _days() -> String:
	var rows := [[_gold("日期"), _gold("你的战局"), _gold("历史上")]]
	var shown := 0
	for t in range(1, state.turns + 1):
		var d := state.date(t)
		if d == shown:
			continue
		shown = d
		var said: Array[String] = []
		for side: String in ["CN", "JP"]:
			var got: Array[String] = []
			for e in state.log:
				if state.date(e["turn"]) == d and e["k"] == "take" and e["side"] == side:
					var n: String = state.texts["shorter"].get(e["id"], state.map.place(e["id"])["name"])
					if not n in got:
						got.append(n)
			if not got.is_empty():
				said.append(("占领" if side == "CN" else "日军占领") + "、".join(got))
		var lost: Array[String] = []
		for e in state.log:
			if state.date(e["turn"]) == d and e["k"] == "lost":
				lost.append("[color=%s]%s[/color]" % ["#1b467a" if e["side"] == "CN" else "#98281a", state.unit(e["id"]).name])
		if not lost.is_empty():
			said.append("、".join(lost) + "被消灭")
		var mine := "[color=#5d4f37]%s[/color]" % ("已经结束" if d > state.date() else "战线没有变化") if said.is_empty() else "；".join(said)
		rows.append([state.day_text(t), "[font_size=16]%s[/font_size]" % mine, "[font_size=16]%s[/font_size]" % _h["days"].get(state.day_key(t), "")])
	return _table(rows, [2, 8, 7])


func _refs(list: Array) -> String:
	return "[font_size=13][color=#5d4f37]" + "".join(list.map(func(n: float) -> String: return "[lb]%d[rb]" % int(n))) + "[/color][/font_size]"


func _after() -> String:
	var t: String = _gold(_h["after_title"]) + "　" + _h["after"] + _refs(_h["after_sources"])
	var note := "你的结果好于历史，但这只是假设，不表示整个战争会因此改变。" if state.result in BETTER else ""
	if state.is_hypothesis():
		note = state.texts["not_history"][state.variant["id"]] + ("你的结果好于历史，但这只是假设，不表示整个战争会因此改变。" if note != "" else "这一局只是假设。")
	return t + ("\n" + _gold("【历史假设】") + note if note != "" else "") + "\n[font_size=15][color=#5d4f37]方括号里的数字是来源编号，见主菜单的“史料”。[/color][/font_size]"
