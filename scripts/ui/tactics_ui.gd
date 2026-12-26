class_name TacticsUI
extends RefCounted
## The special actions on the battle screen: the buttons in the side panel, choosing the target, the forecast and the
## lines that tell what happened. The rules are in BattleState (tactic_why, storm, raid, stand); words and the history
## notes are in battles/skills.json. The battle screen and the side panel call these few functions.

const PATH := "res://battles/skills.json"
static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {"order": [], "kinds": {}, "why_not": {}}
	return _data


## The kinds this battle offers, in the order of the buttons.
static func offered(s: BattleState) -> Array:
	return (data()["order"] as Array).filter(func(k: String) -> bool: return s.tactics.has(k))


static func title(k: String) -> String:
	return data()["kinds"][k]["name"]


## A text of the data with the battle's numbers put in: {cost}, {power}; a share as percent more or less,
## {force_more}, {back_less}, {share_less}.
static func _fill(s: BattleState, k: String, line: String) -> String:
	var n: Dictionary = s.tactics.get(k, {})
	for key: String in n:
		var v: float = float(n[key])
		line = line.replace("{%s}" % key, str(int(v)) if is_equal_approx(v, roundf(v)) else str(v))
		line = line.replace("{%s_more}" % key, str(roundi((v - 1.0) * 100.0))).replace("{%s_less}" % key, str(roundi((1.0 - v) * 100.0)))
	return line


static func why_not(s: BattleState, u: BattleUnit, k: String) -> String:
	var why := s.tactic_why(u, k)
	return "" if why == "" else data()["why_not"].get(why, why)


## Button text: the name and the uses left ("this night" for the raid).
static func button_text(s: BattleState, k: String) -> String:
	var n := int(s.tactic_left.get(k, 0))
	if k == "raid":
		return "%s 今夜%d" % [title(k), n] if s.is_night() else "%s 夜里" % title(k)
	return "%s 剩%d" % [title(k), n]


## The short line under the buttons: why those that are greyed out cannot be used. Empty when all can; what each
## costs is told in the forecast before it is done, and in the button's tooltip.
static func status(s: BattleState, u: BattleUnit) -> String:
	var lines: PackedStringArray = []
	for k: String in offered(s):
		var no := why_not(s, u, k)
		if no != "" and not (k == "raid" and no == data()["why_not"]["night_only"]):     # the button says so already
			lines.append("%s：%s" % [title(k), no])
	return "" if lines.is_empty() else "[font_size=14][color=#8f866f]%s[/color][/font_size]" % "　".join(lines)


static func tooltip(s: BattleState, u: BattleUnit, k: String) -> String:
	var d: Dictionary = data()["kinds"][k]
	var no := why_not(s, u, k)
	return "%s%s\n代价：%s%s" % [d["how"], _fill(s, k, d["rule"]), _fill(s, k, d["cost"]), "\n现在不能用：" + no if no != "" else ""]


## A button was pressed: choose a target, or for holding on ask at once.
static func press(bm: BattleScreen, k: String) -> void:
	var u := bm._selected()
	if u == null:
		return
	var no := why_not(bm.state, u, k)
	if no != "":
		bm.hud.toast("%s：%s" % [title(k), no])
		return
	match k:
		"storm":
			bm._choose(k, _cells(bm.state.storm_targets(u)))
		"raid":
			bm._choose(k, _cells(bm.state.targets(u)))
		"stand":
			_ask_stand(bm, u)


static func _cells(list: Array[BattleUnit]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for o in list:
		out.append(o.cell)
	return out


## What the panel says while a target is being chosen.
static func hint(mode: String) -> String:
	return "[color=#b8aa84]%s[/color]" % data()["kinds"][mode]["pick"] if data()["kinds"].has(mode) else ""


static func _note(s: BattleState, k: String) -> String:
	var d: Dictionary = data()["kinds"][k]
	return "\n[font_size=14][color=#8f866f]%s【%s】来源：%s。次数和数字是游戏的设计【玩法】。[/color][/font_size]" % [d["history"], d["tag"], d["source"]]


static func _span(a: Array) -> String:
	return str(a[0]) if a[0] == a[1] else "%d到%d" % [a[0], a[1]]


## The forecast beside the chosen target.
static func target(bm: BattleScreen, u: BattleUnit, c: Vector2i, k: String) -> void:
	var s := bm.state
	var o := s.unit_at(c)
	if u == null or o == null:
		return
	var d: Dictionary = data()["kinds"][k]
	var f := s.storm_forecast(u, o) if k == "storm" else s.raid_forecast(u, o)
	var t := "[font_size=21]%s：%s 打 %s[/font_size]\n" % [d["name"], u.name, o.name]
	t += "预计敌军损失　[color=#e8a090]%s[/color]（现有%d）\n" % [_span(f["hit"]), o.strength]
	t += "预计我军损失　[color=#8fb7d6]%s[/color]（现有%d）" % [_span(f["back"]), u.strength]
	var w := s.fort_for(o.cell, o.side)
	if k == "raid" and not w.is_empty():
		t += "\n工事损失　%s（现有%d）" % [_span(f["fort"]), w["hp"]]
	t += "\n[color=#8fb7d6]%s%s[/color]" % [d["how"], _fill(s, k, d["rule"])]
	if k == "raid" and s is FieldState:
		t += "\n[color=#b8aa84]%s[/color]" % d["rule_more"]
	t += "\n[color=#d9a441]代价：%s。%s[/color]" % [_fill(s, k, d["cost"]), "这一场还能用%d次" % int(s.tactic_left[k]) if k != "raid" else "今夜还能用%d次" % int(s.tactic_left[k])]
	t += _note(s, k)
	var run := func() -> void: bm._do(s.storm(u, o) if k == "storm" else s.raid(u, o), u)
	bm._ask(c, t, d["name"], run)


static func _ask_stand(bm: BattleScreen, u: BattleUnit) -> void:
	var s := bm.state
	var d: Dictionary = data()["kinds"]["stand"]
	var t := "[font_size=21]%s：%s[/font_size]\n" % [d["name"], u.name]
	t += "[color=#8fb7d6]%s%s[/color]" % [d["how"], _fill(s, "stand", d["rule"])]
	t += "\n[color=#d9a441]代价：%s。这一场还能用%d次[/color]" % [_fill(s, "stand", d["cost"]), int(s.tactic_left["stand"])]
	t += _note(s, "stand")
	bm._ask(u.cell, t, d["name"], func() -> void: bm._do(s.stand(u), u))


## The message at the top after one of them.
static func news(bm: BattleScreen, e: Dictionary) -> String:
	var s := bm.state
	var u := s.unit(e["id"])
	match e["k"]:
		"storm":
			var o := s.unit(e["target"])
			return "%s 的敢死队炸了 %s，敌军损失 %d%s；我军损失 %d" % [u.name, o.name, e["hit"], "，被消灭" if e["dead"] else "", e["back"]]
		"stand":
			return "%s 奉命死守：到日军下一回合结束，受到的伤害减半；下一回合不能移动" % u.name
	if e.get("tactic", "") == "raid":
		return "%s 夜袭以后疲惫，要离开敌军休整一回合才能再进攻" % u.name
	return ""


## What the panel adds about a unit that holds or held to the death.
static func unit_line(bm: BattleScreen, u: BattleUnit) -> String:
	if u == null or bm.state.phase == BattleState.Phase.DEPLOY:
		return ""
	if bm.state.is_standing(u):
		return "\n[color=#8fb7d6]正在死守：到日军下一回合结束，受到的伤害减半[/color]"
	if bm.state.pinned(u) and bm.state.phase == BattleState.Phase.PLAY:
		return "\n[color=#d9a441]上一回合死守，这一回合不能移动，还能进攻[/color]"
	return ""
