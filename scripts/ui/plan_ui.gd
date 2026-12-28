class_name PlanUI
extends RefCounted
## The plan before the battle on the battle screen: the words in the side panel, putting works down and taking them
## away, keeping a unit back as the reserve and bringing the reserve up. The rules are in BattleState (the last
## section), the numbers in battles/plan.json. The battle screen and the side panel call these few functions.

const PATH := "res://battles/plan.json"
const SOLO_REACH := 2            ## single-division mode: works only this near the player's own counters
static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {"why_not": {}}
	return _data


## Barricades in the city, trenches in the country: the same works as in the battle.
static func work_name(s: BattleState) -> String:
	return "战壕" if s is FieldState else "街垒"


static func why(s: BattleState, key: String) -> String:
	return str(data()["why_not"].get(key, key)).replace("{from}", str(s.reserve_from()))


## One line at the top of the panel.
static func steps(_s: BattleState) -> String:
	return "左键选中部队，右键点蓝色虚线以内发亮的格子。什么都不改，就是1937年的部署。"


## What the reserve is, in two sentences.
static func reserve_rule(s: BattleState) -> String:
	return "开战时它不在地图上，躲过开头的炮击；第%d回合起按一次“投入预备队”，它从布阵时站的格子附近上来，当回合移动力加%d。全场只有一次，第%d回合开始时还没投入就自动上来。【玩法】" % \
		[s.reserve_from(), int(s.plan.get("dash", 0)), s.reserve_by()]


## The panel while nothing is chosen before the battle: the three things that can be done, short.
static func hint(s: BattleState) -> String:
	var t := "[font_size=16][color=#4f412a]① 换位置：选中部队，右键点发亮的格子。"
	if s.works_budget() > 0:
		t += "\n② 战前修%s（%d处）：守在上面伤害减半，日军进来多花%d点移动力。" % [work_name(s), s.works_budget(), BattleState.BARRICADE]
	if s.reserve_most() > 0:
		t += "\n③ 留作预备队（%d个）：开战时不在地图上，躲过开头的炮击；第%d回合起投入一次，当回合移动力加%d，第%d回合自动上来。" % \
			[s.reserve_most(), s.reserve_from(), int(s.plan.get("dash", 0)), s.reserve_by()]
	return t + "\n都是【玩法】，可以不改，直接开始。[/color][/font_size]"


## The line under the plan's buttons, while a unit is kept back.
static func panel_text(s: BattleState) -> String:
	if s.reserve.is_empty():
		return ""
	var names: Array[String] = []
	for id: String in s.reserve:
		names.append(s.unit(id).name)
	return "[font_size=15][color=#1b467a]预备队：%s[/color][color=#4f412a]。开战时不在地图上，第%d回合起可以投入一次，当回合移动力加%d。[/color][/font_size]" % \
		["、".join(names), s.reserve_from(), int(s.plan.get("dash", 0))]


static func work_button(s: BattleState, on: bool) -> String:
	if on:
		return "修好了（还能修%d）" % s.works_left()
	return "战前修%s（还能修%d）" % [work_name(s), s.works_left()]


static func reserve_button(s: BattleState, u: BattleUnit) -> String:
	if s.is_reserve(u):
		return "取消预备队"
	return "留作预备队（%d/%d）" % [s.reserve.size(), s.reserve_most()]


static func commit_button(s: BattleState) -> String:
	var held := s.held_reserve()
	if held.is_empty():
		return "预备队已经投入" if s.reserve_turn > 0 else "没有预备队"
	var names := "、".join(held.map(func(u: BattleUnit) -> String: return u.name))
	return "投入预备队：%s" % names if s.reserve_why() == "" else "预备队%s（第%d回合起能投入）" % [names, s.reserve_from()]


## Show the button to bring the reserve up while there is one waiting.
static func commit_shown(s: BattleState) -> bool:
	return s.phase == BattleState.Phase.PLAY and not s.held_reserve().is_empty()


static func commit_tooltip(s: BattleState) -> String:
	var no := s.reserve_why()
	return reserve_rule(s) + ("\n现在不能投入：" + why(s, no) if no != "" else "")


## A line for the panel when a unit is chosen before the battle or is the reserve.
static func unit_line(bm: BattleScreen, u: BattleUnit) -> String:
	var s := bm.state
	if u == null or u.side != BattleState.PLAYER or s.reserve_most() <= 0:
		return ""
	if s.phase == BattleState.Phase.DEPLOY and s.is_reserve(u):
		return "\n[color=#1b467a]预备队：开战时留在后方，在这一格附近集结。[/color]"
	if s.phase == BattleState.Phase.DEPLOY and s.reserve_pick_why(u) == "fixed" and bm.over.marks.is_empty():
		return "\n[color=#5d4f37]这个部队在史实固定的位置上，不能移动，也不能留作预备队。[/color]"
	if s.phase != BattleState.Phase.DEPLOY and s.reserve_turn > 0 and s.reserve_turn == s.turn and s.is_reserve(u):
		return "\n[color=#1b467a]预备队这一回合刚投入，移动力加%d。[/color]" % int(s.plan.get("dash", 0))
	return ""


## Cells where a work may go, as the battle screen offers them; in the single-division mode only near the player's own.
static func free_cells(bm: BattleScreen) -> Array[Vector2i]:
	var s := bm.state
	var cells := s.work_cells()
	if bm.hud.only.is_empty():
		return cells
	return cells.filter(func(c: Vector2i) -> bool:
		return bm.hud.only.keys().any(func(id: String) -> bool:
			var u := s.unit(id)
			return u != null and u.on_map() and s.map.distance(u.cell, c) <= SOLO_REACH))


## A button of the plan was pressed.
static func press(bm: BattleScreen, what: String) -> void:
	var s := bm.state
	match what:
		"plan_work":
			if bm._mode == "plan":
				bm.select(null)
				return
			if s.works_left() <= 0 and s.planned.is_empty():
				bm.hud.toast("这一场开战前不能修%s" % work_name(s))
				return
			begin(bm)
			bm.stepped.emit("mode")
		"plan_reserve":
			var u := bm._selected()
			if u == null:
				bm.hud.toast("先左键选中一个中国部队")
				return
			var no := s.reserve_pick_why(u)
			if no != "":
				bm.hud.toast(why(s, no))
				return
			s.toggle_reserve(u)
			bm.select(u)
			bm._refresh()
			bm.hud.toast(("%s留作预备队。开战时它不在地图上，第%d回合起可以投入，从这一格附近上来。" % [u.name, s.reserve_from()]) if s.is_reserve(u) else "%s不再是预备队" % u.name, 3.5)
		"reserve":
			var no := s.reserve_why()
			if no != "":
				bm.hud.toast(why(s, no))
				return
			var first: BattleUnit = s.held_reserve()[0]
			bm._do(s.commit_reserve(), first)


## Choosing where the works go: dashed cells take one, a crossed one is taken away again.
static func begin(bm: BattleScreen) -> void:
	var s := bm.state
	bm.select(null)
	bm._mode = "plan"
	bm.hud.planning = true
	for c in free_cells(bm):
		bm.over.marks[c] = "work"
	for c in s.planned:
		bm.over.marks[c] = "unwork"
	var t := "[color=#4f412a]点虚线格修%s，点带叉的拆掉。还能修%d处。\n守在上面的部队受到的伤害减半，日军走进来要多花%d点移动力【玩法】；开战后日军占了那一格，%s就归日军。\n再点一次按钮或按Esc，就不修了。[/color]" % \
		[work_name(s), s.works_left(), BattleState.BARRICADE, work_name(s)]
	if not bm.hud.only.is_empty():
		t += "\n[color=#5d4f37]单支部队：只能修在自己的部队旁边%d格以内。[/color]" % SOLO_REACH
	bm.hud.describe(t)
	bm.hud.update(null, false)
	bm.over.queue_redraw()


## A cell chosen while placing works.
static func special(bm: BattleScreen, c: Vector2i) -> void:
	var s := bm.state
	var name := work_name(s)
	if c in s.planned:
		s.remove_work(c)
		bm.hud.toast("拆掉了，还能修%d处%s" % [s.works_left(), name])
	elif c in free_cells(bm) and s.place_work(c):
		bm.hud.toast(("%s修好了，还能修%d处" % [name, s.works_left()]) if s.works_left() > 0 else "%s都修好了。点带叉的格子可以拆掉换地方" % name, 3.0)
	bm._refresh()
	begin(bm)
	bm.stepped.emit("plan")


## What the screen says when the reserve has come up.
static func news(bm: BattleScreen, e: Dictionary) -> String:
	var names: Array[String] = []
	for id: String in e.get("ids", []):
		names.append(bm.state.unit(id).name)
	if names.is_empty():
		return "预备队没有地方上来"
	return "预备队投入：%s，从集结地上来，这一回合移动力加%d" % ["、".join(names), int(bm.state.plan.get("dash", 0))]


## For the card of the first day, and of the day on which the reserve came up by itself.
static func day_line(bm: BattleScreen, come: Array[BattleUnit]) -> String:
	var s := bm.state
	if s.reserve.is_empty():
		return ""
	if s.turn == 1 and not s.held_reserve().is_empty():
		var names := "、".join(s.held_reserve().map(func(u: BattleUnit) -> String: return u.name))
		return "\n\n[color=#6b440c]预备队[/color]\n%s留在后方集结地。第%d回合起可以按“投入预备队”；%s开始时还没投入，就自动上来。" % [names, s.reserve_from(), s.date_text(s.reserve_by()).replace("　", "")]
	var auto := come.filter(func(u: BattleUnit) -> bool: return s.is_reserve(u))
	if not auto.is_empty():
		return "\n\n[color=#6b440c]预备队自动投入[/color]\n%s从集结地上来，这一回合移动力加%d。" % ["、".join(auto.map(func(u: BattleUnit) -> String: return u.name)), int(s.plan.get("dash", 0))]
	return ""
