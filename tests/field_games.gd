extends SceneTree
## PLAN=1: the plan before the battle as tests/plan_bot.gd makes it. SKILLS=1: the bots use the special actions (tests/tactic_bot.gd); TACTICS='{"stand": {...}}' tries other numbers.
## Computer against computer in the battle for Luodian: godot --headless -s tests/field_games.gd -- 50 [level] [style]
## COURSE=early plays the "what if" course; TRACE=1 prints every turn.
const NAMES := {"decisive": "决定性", "campaign": "战役", "partial": "局部", "near": "接近历史", "defeat": "失败"}

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var n := int(a[0]) if a.size() > 0 else 50
	var t0 := Time.get_ticks_msec()
	for lv: int in ([int(a[1])] if a.size() > 1 else [0, 1, 2]):
		for st: String in ([a[2]] if a.size() > 2 else ["history", "town", "village", "cut", "line"]):
			_series(n, lv, st)
	print("用时 %.0f 秒" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit()


func _series(n: int, lv: int, st: String) -> void:
	var count := {}
	var why := {}
	var sum := {"cn": 0.0, "jp": 0.0, "held": 0.0, "flips": 0.0, "turn": 0.0, "day": 0.0, "night": 0.0, "first": 0.0}
	for g in n:
		var s: FieldState = BattleState.load_battle("res://battles/luodian_1937", g + 1, "early" if OS.get_environment("COURSE") == "early" else "history")
		s.level = lv as BattleState.Level
		if OS.get_environment("TUNE") != "":        # try other numbers without touching the data
			for k: Array in JSON.parse_string(OS.get_environment("TUNE")):
				var at: Variant = s._rules
				for i in range(0, k.size() - 2):
					at = at[k[i]]
				at[k[-2]] = k[-1]
		if OS.get_environment("TACTICS") != "":        # try other numbers for the special actions
			s.tactics = JSON.parse_string(OS.get_environment("TACTICS"))
			s._reset_tactics()
		if OS.get_environment("PLAN") == "1":        # the plan before the battle: tests/plan_bot.gd
			PlanBot.use(s)
		s.start()
		var bot := FieldBot.new(s, st)
		bot.tactics = OS.get_environment("SKILLS") == "1"
		var ai := BattleAI.for_battle(s)
		var guard := 0
		var most := 0           # most battalions cut off at once
		while s.phase != BattleState.Phase.OVER and guard < 60:
			guard += 1
			if OS.get_environment("PLAN") == "1":
				PlanBot.turn(s)
			bot.play()
			if s.phase == BattleState.Phase.OVER:
				break
			s.end_turn()
			ai.begin()
			var steps := 0
			while true:
				var list := ai.next()
				if list.is_empty():
					break
				for e in list:
					if e["k"] == "attack":
						sum["night" if s.is_night() else "day"] += 1
				steps += 1
				if steps > 200:
					print("日军停不下来：种子 ", g + 1)
					break
			if OS.get_environment("TRACE") == "1":
				print(s.date_text(), " 罗店", s.owners["luodian"], " 易手", s.flips("luodian"), " 损失", s.losses("CN"), "/", s.losses("JP"), " 防线", s.line_left(), " 切断", s.cut_off("JP").size(), "/", s.cut_off("CN").size(),
					"\n   中 ", " ".join(s.side_units("CN").map(func(u: BattleUnit) -> String: return "%s:%d@%d,%d" % [u.id, u.strength, u.cell.x, u.cell.y])),
					"\n   日 ", " ".join(s.side_units("JP").map(func(u: BattleUnit) -> String: return "%s:%d@%d,%d" % [u.id, u.strength, u.cell.x, u.cell.y])))
			most = maxi(most, s.cut_off("JP").size())
			s.finish_enemy()
		if guard >= 60:
			print("卡住了：种子 ", g + 1)
		count[s.result] = count.get(s.result, 0) + 1
		why[s.reason] = why.get(s.reason, 0) + 1
		sum["cn"] += s.losses("CN")
		sum["jp"] += s.losses("JP")
		sum["held"] += s.held_turns()
		sum["flips"] += s.flips("luodian")
		sum["turn"] += s.turn
		sum["cut"] = sum.get("cut", 0.0) + most
	var line := "%s %-8s" % [["简单", "普通", "困难"][lv], st]
	for k: String in NAMES:
		line += "%s %d%%  " % [NAMES[k], roundi(100.0 * count.get(k, 0) / n)]
	print(line, "损失 中%.0f/143 日%.0f/90  坚守%.1f 易手%.1f 回合%.1f 日军进攻 昼%.1f夜%.1f 最多切断%.1f" % [sum["cn"] / n, sum["jp"] / n, sum["held"] / n, sum["flips"] / n, sum["turn"] / n, sum["day"] / n, sum["night"] / n, sum["cut"] / n])
	if OS.get_environment("WHY") == "1":
		print("   ", why)
