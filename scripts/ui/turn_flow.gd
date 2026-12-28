class_name TurnFlow
extends RefCounted
## Fewer clicks in the player's turn: when a unit has done what it can, the next one is chosen and, only if it is
## off the screen, the view glides to it; units can be put on hold for the turn; moves are taken back one by one;
## the end of the turn by key, with a second press while units can still act. Only the screen is involved: holding a
## unit changes nothing in the rules, and taking a move back is BattleState.undo(), which draws no chance.

const EDGE := 0.14          ## a unit this close to the edge of the map's part of the screen counts as off it
const NEAR_ZOOM := 0.42     ## the zoom "next unit" goes to when the map is too far away to see the soldiers
const AGAIN_MS := 3000      ## the second Enter that ends the turn must come within this

var held: Dictionary = {}   ## unit id -> true: on hold this turn, skipped by "next" and by the jump
var why := ""               ## why the moves of this turn cannot be taken back any more
var _turn := -1
var _deeds: Dictionary = {} ## undo steps -> the campaign's deeds before that move, put back when it is taken back
var _all_done := false
var asking := ""            ## unit id: it has done what it can but could still build, so it waits for 修 or 不修
var _ask: AskBox
var _end_until := 0


## A new turn, or a game loaded: nothing on hold, nothing to take back.
func reset() -> void:
	held.clear()
	_deeds.clear()
	why = ""
	_all_done = false
	_end_until = 0
	_turn = -1


func _sync(bm: BattleScreen) -> void:
	if bm.state.turn != _turn:
		reset()
		_turn = bm.state.turn
	bm.hud.undo_why = why


## A unit that takes the player's orders here (not a friend in single-division mode).
func mine(bm: BattleScreen, u: BattleUnit) -> bool:
	return u != null and u.side == BattleState.PLAYER and (bm.friend == null or bm.friend.commands(u))


## Can the unit still move somewhere or attack someone this turn? Digging and mines are left out: after a move that
## must stop, the player expects to go on to the next unit.
func can_do(bm: BattleScreen, u: BattleUnit) -> bool:
	var s := bm.state
	if not mine(bm, u) or not u.on_map() or s.phase != BattleState.Phase.PLAY:
		return false
	if not s.targets(u).is_empty():
		return true
	var r := s.reach(u)
	for c in r:
		if s.can_stop(r, c):
			return true
	return false


## The player's units that have not acted yet and can still do something, in the list's order.
func waiting(bm: BattleScreen) -> Array[BattleUnit]:
	return bm.state.waiting().filter(func(u: BattleUnit) -> bool: return can_do(bm, u))


## The same without those on hold: what "next" and the jump go to.
func left(bm: BattleScreen) -> Array[BattleUnit]:
	_sync(bm)
	return waiting(bm).filter(func(u: BattleUnit) -> bool: return not held.has(u.id))


func auto(bm: BattleScreen) -> bool:
	return bm.settings.auto_next and not is_instance_valid(bm.tutorial) and bm.replay == null and bm.review == null


## Is the cell well inside the part of the screen that shows the map?
func on_screen(bm: BattleScreen, c: Vector2i) -> bool:
	var size := bm.get_viewport().get_visible_rect().size - Vector2(Hud.WIDTH, 0)
	var area := Rect2(Vector2.ZERO, size).grow_individual(-size.x * EDGE, -size.y * EDGE, -size.x * EDGE, -size.y * EDGE)
	return area.has_point(bm._cell_on_screen(c).get_center())


## Glides to the cell only when it is not on the screen; the zoom stays as it is.
func show(bm: BattleScreen, c: Vector2i) -> void:
	if not on_screen(bm, c):
		bm.cam.fly_to(bm.map.center(c), bm.cam.zoom.x)


## Chooses the unit nearest to `from` that still has something to do. False when there is none.
func jump(bm: BattleScreen, from: Vector2i) -> bool:
	var list := left(bm)
	if list.is_empty():
		return false
	var best := list[0]
	if from != HexMap.NONE:
		for u in list:
			if bm.map.distance(from, u.cell) < bm.map.distance(from, best.cell):
				best = u
	bm.select(best)
	show(bm, best.cell)
	return true


## After something the player's side has done (BattleScreen._do). `before` is the campaign's deeds before it.
func after(bm: BattleScreen, e: Dictionary, u: BattleUnit, before: Dictionary) -> void:
	_sync(bm)
	_track(bm, e, before)
	var by_it := u != null and str(e.get("id", "")) == u.id
	if by_it:
		held.erase(u.id)
	if e["k"] == "build":
		drop()
	if by_it and bm.state.phase == BattleState.Phase.PLAY and auto(bm) and not can_do(bm, u) and u.on_map() and bm.state.can_build(u):
		ask(bm, u)          # it could still build a barricade or dig in: wait for the player's word instead of moving on
	elif by_it and bm.state.phase == BattleState.Phase.PLAY and auto(bm) and not can_do(bm, u):
		var at: Vector2i = u.cell if u.on_map() else (e["path"][-1] if e.has("path") else e.get("from", HexMap.NONE))
		jump(bm, at)
	tell(bm, true)


## Keeps what is needed to take the last moves back, and says why they cannot be once that is so.
func _track(bm: BattleScreen, e: Dictionary, before: Dictionary) -> void:
	var n := bm.state.undo_steps()
	if n == 0:
		_deeds.clear()
		if e["k"] != "move" or e.get("mine", false) or not (e.get("found", []) as Array).is_empty():
			why = reason(e)
	elif e["k"] == "move":
		_deeds[n] = before
	bm.hud.undo_why = why


static func reason(e: Dictionary) -> String:
	match str(e["k"]):
		"attack", "storm":
			return "进攻以后不能撤销"
		"guns":
			return "炮击以后不能撤销"
		"move":
			return "踩到地雷以后不能撤销" if e.get("mine", false) else "发现地雷以后不能撤销"
		"build":
			return "修工事以后不能撤销"
		"lay", "sweep":
			return "埋雷排雷以后不能撤销"
		"regroup":
			return "重新调动以后不能撤销"
		"blow":
			return "炸桥以后不能撤销"
		"fall":
			return "边打边退以后不能撤销"
		"stand":
			return "死守以后不能撤销"
		"push":
			return "下令总反攻以后不能撤销"
		"reserve":
			return "投入预备队以后不能撤销"
	return "这一步以后不能撤销"


## The end-turn button glows when nobody is left to act. `say`: also tell it in a line, once.
func tell(bm: BattleScreen, say := false) -> void:
	_sync(bm)
	var done := bm.state.phase == BattleState.Phase.PLAY and not bm.hud.only_map() and left(bm).is_empty()
	bm.hud.glow_end(done)
	if done and say and not _all_done:
		bm.hud.toast_more("都已行动，可以结束回合（回车）")
	_all_done = done


## "Next unit": the units that have something to do one after another; those on hold come last, once the rest are done.
func next(bm: BattleScreen) -> void:
	if bm.state.phase != BattleState.Phase.PLAY:
		return
	if asking != "":                    # "不修": the waiting unit stays as it is and the next one is chosen
		var u := bm.state.unit(asking)
		drop()
		if not jump(bm, u.cell if u and u.on_map() else HexMap.NONE):
			bm.hud.toast("都已行动，可以结束回合（回车）", 2.0)
		tell(bm, true)
		return
	var list := left(bm)
	if list.is_empty():
		list = waiting(bm)
	if list.is_empty():
		bm.hud.toast("都已行动，可以结束回合（回车）", 2.0)
		return
	var i := 0
	for k in list.size():
		if list[k].id == bm.over.selected:
			i = (k + 1) % list.size()
	bm.select(list[i])
	if bm.cam.zoom.x < NEAR_ZOOM:          # too far to see the soldiers: come closer
		bm.cam.fly_to(bm.map.center(list[i].cell), NEAR_ZOOM)
	else:
		show(bm, list[i].cell)


## "Hold": the chosen unit stays where it is this turn and is skipped; pressed again, it is not on hold any more.
func hold(bm: BattleScreen) -> void:
	_sync(bm)
	var u := bm._selected()
	if bm.state.phase != BattleState.Phase.PLAY or not mine(bm, u) or not u.on_map():
		bm.hud.toast("先左键选中一个自己的部队", 2.0)
		return
	if held.has(u.id):
		held.erase(u.id)
		bm.select(u)
		bm.hud.toast("%s 不再待命" % u.name, 1.6)
		tell(bm)
		return
	held[u.id] = true
	if not jump(bm, u.cell):
		bm.select(u)
	bm.hud.toast("%s 待命，这一回合不动它" % u.name, 1.6)
	tell(bm, true)


## Takes back the last move of this turn: the one before it with the next press, and so on.
func undo(bm: BattleScreen) -> void:
	_sync(bm)
	var s := bm.state
	if not s.can_undo():
		bm.hud.toast(why if why != "" else "这一回合还没有可以撤销的移动", 2.2)
		return
	var n := s.undo_steps()
	var u := s.undo()
	if _deeds.has(n):
		bm.deeds = _deeds[n]
		_deeds.erase(n)
	bm.chronicle.forget_undone(s)
	bm._marks = s.marks.duplicate()
	bm._refresh()
	bm.select(u)
	show(bm, u.cell)
	var more := s.undo_steps()
	bm.hud.toast("%s 退回原处%s" % [u.name, "，还能再撤销%d步" % more if more > 0 else ""], 1.8)
	tell(bm)


## Enter: ends the turn, but while units can still act only when pressed twice.
func end_key(bm: BattleScreen) -> void:
	if bm.state.phase != BattleState.Phase.PLAY or bm._friends:
		bm._on_button("end")               # skips the enemy's moves, or opens the result
		return
	if bm._busy or bm.hud.card_open():
		return
	var n := left(bm).size()
	if n > 0 and Time.get_ticks_msec() > _end_until:
		_end_until = Time.get_ticks_msec() + AGAIN_MS
		bm.hud.toast("还有%d个部队可以行动。再按一次回车，结束回合" % n, 3.0)
		return
	_end_until = 0
	bm._on_button("end")


## The unit has moved or fought as far as it can but could still build: it stays chosen, and two buttons beside it
## ask whether to build (B) or not (Space). Either way the next unit is chosen after.
func ask(bm: BattleScreen, u: BattleUnit) -> void:
	drop()
	asking = u.id
	if bm.over.selected != u.id:
		bm.select(u)
	show(bm, u.cell)
	_ask = AskBox.new(bm, self, u.id, str(bm.state.texts.get("dig", "修街垒")))
	bm.hud.add_child(_ask)


func drop() -> void:
	asking = ""
	if is_instance_valid(_ask):
		_ask.queue_free()
	_ask = null


## The two buttons beside the waiting unit. They go away by themselves as soon as the unit is not chosen any more,
## can move or fight again (a move taken back), or cannot build any longer.
class AskBox extends PanelContainer:
	var bm: BattleScreen
	var flow: TurnFlow
	var id := ""
	var yes: Button
	var no: Button

	func _init(p_bm: BattleScreen, p_flow: TurnFlow, p_id: String, what: String) -> void:
		bm = p_bm
		flow = p_flow
		id = p_id
		theme = Look.theme()
		add_theme_stylebox_override("panel", Look.box(Color(0.1, 0.095, 0.085, 0.94), Color("8f7b45"), 8))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		add_child(h)
		yes = Look.main(Look.button("%s（B）" % what, 40, 18))
		no = Look.button("不修（空格）", 40, 18)
		for b in [yes, no]:
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size.x = 150
			h.add_child(b)
		yes.pressed.connect(func() -> void: bm._on_button("build"))
		no.pressed.connect(func() -> void: flow.next(bm))
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.2)

	func _process(_dt: float) -> void:
		var u := bm.state.unit(id)
		if flow.asking != id or u == null or not u.on_map() or bm.over.selected != id \
				or bm.state.phase != BattleState.Phase.PLAY or not bm.state.can_build(u) or flow.can_do(bm, u):
			if flow.asking == id:
				flow.asking = ""
			queue_free()
			return
		var r := bm._cell_on_screen(u.cell)
		var room := bm.get_viewport().get_visible_rect().size - Vector2(Hud.WIDTH, 0)
		position = Vector2(clampf(r.get_center().x - size.x * 0.5, 8, room.x - size.x - 8),
				clampf(r.position.y - size.y - 6, 8, room.y - size.y - 8))
