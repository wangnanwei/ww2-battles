extends SceneTree
## PLAN=1: the plan before the battle as tests/plan_bot.gd makes it. SKILLS=1: the bots use the special actions (tests/tactic_bot.gd); TACTICS='{"stand": {...}}' tries other numbers.
## Computer against computer in the last battle: godot --headless -s tests/retreat_games.gd -- 50 [level] [style]
## COURSE=early plays the "what if" course; TRACE=1 prints every turn; TUNE='[["column","bridge",3]]' tries other numbers.
const NAMES := {"decisive": "决定性", "campaign": "战役", "partial": "局部", "near": "接近历史", "defeat": "失败"}


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var n := int(a[0]) if a.size() > 0 else 20
	for lv: int in ([int(a[1])] if a.size() > 1 else [0, 1, 2]):
		for st: String in ([a[2]] if a.size() > 2 else ["plan", "history", "hold", "march", "idle"]):
			_series(n, lv, st)
	quit()


func _series(n: int, lv: int, st: String) -> void:
	var count := {}
	var sum := {"main": 0, "dead": 0, "cover": 0, "cn": 0, "jp": 0, "songjiang": 0, "qingpu": 0, "baihe": 0, "turn": 0}
	var fell := {"songjiang": 0, "qingpu": 0, "baihe": 0}
	for g in n:
		var s: RetreatState = BattleState.load_battle("res://battles/hangzhouwan_1937", g + 1, "early" if OS.get_environment("COURSE") == "early" else "history")
		s.level = lv as BattleState.Level
		if OS.get_environment("TUNE") != "":
			for k: Array in JSON.parse_string(OS.get_environment("TUNE")):
				var at: Variant = s._rules["field"]
				for i in range(0, k.size() - 2):
					at = at[k[i]]
				at[k[-2]] = k[-1]
		if OS.get_environment("TACTICS") != "":        # try other numbers for the special actions
			s.tactics = JSON.parse_string(OS.get_environment("TACTICS"))
			s._reset_tactics()
		if OS.get_environment("PLAN") == "1":        # the plan before the battle: tests/plan_bot.gd
			PlanBot.use(s)
		s.start()
		var bot := RetreatBot.new(s, st)
		bot.tactics = OS.get_environment("SKILLS") == "1"
		var ai := BattleAI.for_battle(s)
		var guard := 0
		while s.phase != BattleState.Phase.OVER and guard < 40:
			guard += 1
			if OS.get_environment("PLAN") == "1":
				PlanBot.turn(s)
			bot.play()
			if s.phase == BattleState.Phase.OVER:
				break
			s.end_turn()
			ai.begin()
			var steps := 0
			while not ai.next().is_empty():
				steps += 1
				if steps > 400:
					print("卡住：种子", g + 1, " 回合", s.turn)
					break
			s.finish_enemy()
			if OS.get_environment("TRACE") != "":
				print(s.date_text(), "　撤走%d 灭%d　" % [s.saved_main(), s.dead_main()], s.main_units().filter(func(u: BattleUnit) -> bool: return u.on_map()).map(func(u: BattleUnit) -> String: return "%s%d%s" % [u.short, u.strength, u.cell]))
				print("　掩护 ", s.cover_units().filter(func(u: BattleUnit) -> bool: return u.on_map()).map(func(u: BattleUnit) -> String: return "%s%d%s" % [u.short, u.strength, u.cell]))
				print("　日军 ", s.side_units("JP").map(func(u: BattleUnit) -> String: return "%s%d%s" % [u.short, u.strength, u.cell]), s.notices)
		count[s.result] = count.get(s.result, 0) + 1
		sum["main"] += s.saved_main()
		sum["dead"] += s.dead_main()
		sum["cover"] += s.cover_safe()
		sum["cn"] += s.losses("CN")
		sum["jp"] += s.losses("JP")
		sum["turn"] += s.turn
		for id: String in fell:
			for e in s.log:
				if e["k"] == "take" and e["id"] == id and e["side"] == "JP":
					fell[id] += 1
					sum[id] += e["turn"]
					break
	var t := ""
	for k: String in NAMES:
		t += "%s %d%%  " % [NAMES[k], roundi(100.0 * count.get(k, 0) / n)]
	print("%s %-7s %s撤走%.1f 灭%.1f /14　掩护保住%.1f/14　损失 中%d 日%d　回合%.1f　" % [["简单", "普通", "困难"][lv], st, t, float(sum["main"]) / n, float(sum["dead"]) / n, float(sum["cover"]) / n, sum["cn"] / n, sum["jp"] / n, float(sum["turn"]) / n],
		" ".join(fell.keys().map(func(id: String) -> String: return "%s %d%%@%.1f" % [id, 100 * fell[id] / n, float(sum[id]) / maxi(1, fell[id])])))
