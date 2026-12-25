extends SceneTree
## The four battles one after another, computer against computer, with what each battle leaves carried into the next:
## godot --headless -s tests/campaign_games.gd -- 20 [level] [style1,style2,style3,style4]
## Prints, for every division, how much of it was kept in each battle and how its counters changed.

const BATTLES := ["shanghai_1937", "luodian_1937", "dachang_1937", "hangzhouwan_1937"]
const NAMES := {"decisive": "决定性", "campaign": "战役", "partial": "局部", "near": "接近历史", "defeat": "失败"}


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var n := int(a[0]) if a.size() > 0 else 10
	var lv := int(a[1]) if a.size() > 1 else 1
	var styles := (a[2] if a.size() > 2 else "careful,history,plan,plan").split(",")
	var kept := {}           ## "battle division" -> [shares]
	var change := {}         ## "battle division" -> [changes]
	var results := {}
	for g in n:
		var c := Campaign.open("user://campaign_test.json")
		c.clear()
		for i in BATTLES.size():
			var s := BattleState.load_battle("res://battles/" + BATTLES[i], g + 1, "history")
			s.level = lv as BattleState.Level
			var d := c.changes(s)
			s.apply_veterans(d)
			for f: Dictionary in c.in_battle(s.battle):
				for id: String in f["units"][s.battle]:
					if d.has(id):
						var k := "%d %s" % [i + 1, f["name"]]
						change[k] = change.get(k, []) + [d[id]]
						break
			_play(s, styles[i])
			c.record(s, {})
			var key := "%d %s" % [i + 1, NAMES[s.result]]
			results[key] = results.get(key, 0) + 1
			for f: String in c.done[s.battle]["kept"]:
				var k := "%d %s" % [i + 1, c.formation(f)["name"]]
				kept[k] = kept.get(k, []) + [float(c.done[s.battle]["kept"][f]["kept"])]
		c.clear()
	var keys := results.keys()
	keys.sort()
	for k: String in keys:
		print(k, " ", results[k])
	keys = kept.keys()
	keys.sort()
	for k: String in keys:
		var l: Array = kept[k]
		print("%s 保住 平均%d%% 最少%d%% 最多%d%%" % [k, roundi(l.reduce(func(x: float, y: float) -> float: return x + y, 0.0) / l.size() * 100), roundi(l.min() * 100), roundi(l.max() * 100)])
	keys = change.keys()
	keys.sort()
	for k: String in keys:
		var l: Array = change[k]
		var t := {}
		for x: int in l:
			t[x] = t.get(x, 0) + 1
		print(k, " 兵力变化 ", t)
	quit()


func _play(s: BattleState, style: String) -> void:
	s.start()
	var bot: Variant
	if s is RetreatState:
		bot = RetreatBot.new(s, style)
	elif s is CreekState:
		bot = CreekBot.new(s, style)
	elif s is FieldState:
		bot = FieldBot.new(s, style)
	else:
		bot = TestBot.new(s, style, "minor")
	var ai := BattleAI.for_battle(s)
	var guard := 0
	while s.phase != BattleState.Phase.OVER and guard < 60:
		guard += 1
		bot.play()
		if s.phase == BattleState.Phase.OVER:
			break
		s.end_turn()
		ai.begin()
		var steps := 0
		while not ai.next().is_empty() and steps < 400:
			steps += 1
		s.finish_enemy()
