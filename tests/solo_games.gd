extends SceneTree
## The single-division mode, computer against computer: for each division on offer, the four battles one after another.
## The division's own counters are played by the same friendly player as the others, so that the whole battle goes as
## the friends would fight it; the division carries what each battle left into the next one.
## godot --headless -s tests/solo_games.gd -- [games] [division keys, comma separated]

const NAMES := {"decisive": "决定性", "campaign": "战役", "partial": "局部", "near": "接近历史", "defeat": "失败"}


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var n := int(a[0]) if a.size() > 0 else 2
	var keys: Array = (a[1].split(",") if a.size() > 1 else Solo.all().map(func(f: Dictionary) -> String: return f["key"]))
	var bad := 0
	for k: String in keys:
		for g in n:
			var c := Solo.begin(k, "user://solo_test.json")
			var line: Array[String] = []
			for b in c.order:
				if not c.present(b):
					c.pass_by(b)
					line.append("%s 历史经过" % c.short[b])
					continue
				var s := BattleState.load_battle("res://battles/" + b, g + 1, "history")
				s.apply_veterans(c.changes(s))
				var moved := play(s, c.own(b))
				c.record(s, {})
				var r := c.kept(b)
				line.append("%s %s 保住%d%% 友军动作%d" % [c.short[b], NAMES[s.result], roundi(float(r.get("kept", 0)) * 100), moved])
				if moved == 0:
					bad += 1
			print(c.info["name"], "  ", "；".join(line))
			c.clear()
	print("友军不动的局：", bad)
	quit()


## Plays a battle to its end; returns how many things the friends did.
static func play(s: BattleState, own: Array) -> int:
	s.start()
	var others: Array = s.units.filter(func(u: BattleUnit) -> bool: return u.side == "CN" and not u.id in own).map(func(u: BattleUnit) -> String: return u.id)
	var me := FriendAI.for_battle(s, others)      # stands in for the player: moves only the division
	var friend := FriendAI.for_battle(s, own)
	var ai := BattleAI.for_battle(s)
	var moved := 0
	var guard := 0
	while s.phase != BattleState.Phase.OVER and guard < 60:
		guard += 1
		me.play()
		if s.phase == BattleState.Phase.OVER:
			break
		moved += friend.play()
		if s.phase == BattleState.Phase.OVER:
			break
		s.end_turn()
		ai.begin()
		var steps := 0
		while not ai.next().is_empty() and steps < 400:
			steps += 1
		s.finish_enemy()
	return moved
