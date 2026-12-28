class_name SoloPlay
extends RefCounted
## The single-division mode on the battle screen: which counters take the player's orders, the friends' turn shown
## like the enemy's, and the lines that tell the player which units are theirs. The rules are in scripts/core
## (Solo, FriendAI); the battle screen calls these few functions.


## Joins the friendly player to the battle when the battle is part of a single-division game; undoes it otherwise.
static func setup(bm: BattleScreen) -> void:
	bm.friend = null
	bm.hud.only = {}
	bm.over.own = {}
	if not bm.camp is Solo:
		return
	var mine := (bm.camp as Solo).own(bm.state.battle)
	bm.friend = FriendAI.for_battle(bm.state, mine)
	for id: String in mine:
		bm.hud.only[id] = true
		bm.over.own[id] = true


## The friends' turn, at the end of the player's: each step shown as the enemy's are. The player may hurry it.
static func friends_act(bm: BattleScreen) -> void:
	bm._busy = true
	bm._friends = true
	bm.show_.skip = false
	bm.hud.update(null, false)
	bm.hud.toast("友军行动")
	bm.hud._buttons["end"].text = "跳过友军动画"
	bm.stepped.emit("friends")
	bm.friend.begin()
	while true:
		var list := bm.friend.next()
		if list.is_empty():
			break
		for e in list:
			await bm.show_.play(e, true)
			bm._tally(e)
			if not bm.show_.off():
				bm._news(e)
	bm._friends = false
	bm.show_.skip = false
	bm._busy = false
	bm.units.refresh()
	bm.over.queue_redraw()
	bm.stepped.emit("friends_done")


## Under the description of a Chinese unit: whether it is the player's or a friend.
static func unit_line(bm: BattleScreen, u: BattleUnit) -> String:
	if bm.friend == null or u == null or u.side != BattleState.PLAYER:
		return ""
	if bm.friend.own.has(u.id):
		return "\n[color=#6b440c]你的部队[/color]　%s的一部分，听你的命令。" % (bm.camp as Solo).info["name"]
	return "\n[color=#1b467a]友军[/color]　由电脑指挥，在你结束回合以后行动，大致按当年的打法。可以看，不能下命令。"


## For the first day's card: which division the player leads here, and when the rest of it arrives.
static func intro(bm: BattleScreen) -> String:
	var c := bm.camp as Solo
	var t := "\n\n[color=#6b440c]单支部队：你指挥%s（%s）[/color]\n" % [c.info["name"], c.info["chief"]]
	var names: Array[String] = []
	var late: Array[String] = []
	for id: String in c.own(bm.state.battle):
		var u := bm.state.unit(id)
		if u == null:
			continue
		names.append(u.name)
		if not u.arrived and not bm.state.is_reserve(u):         # the reserve is told of on the same card: scripts/ui/plan_ui.gd
			late.append("%s在%s到达" % [u.name, bm.state.date_text(u.turn).replace("　", "")])
	t += "你的部队：%s，地图上有金色三角的就是。" % "、".join(names)
	if not late.is_empty():
		t += "\n" + "，".join(late) + "。在那之前，你只能看友军打。"
	t += "\n其他中国部队是友军，在你结束回合以后由电脑指挥，大致照当年的打法行动。"
	return t
