extends SceneTree
## PLAN=1: the plan before the battle as tests/plan_bot.gd makes it. SKILLS=1: the bots use the special actions (tests/tactic_bot.gd); TACTICS='{"raid": {...}}' tries other numbers.
## Computer against computer: godot --headless -s tests/auto_games.gd -- 200
## COURSE=early plays the "what if" course, STOP=0 never stops after a campaign victory.
const NAMES := {"decisive": "决定性胜利", "campaign": "战役胜利", "partial": "局部胜利", "near": "接近历史", "defeat": "失败"}

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var n := int(a[0]) if a.size() > 0 else 200
	var t0 := Time.get_ticks_msec()
	for lv: int in ([1] if a.size() > 1 else [0, 1, 2]):
		for st: Array in [["history", ""], ["dated", ""], ["careful", "minor"], ["careful", "hq"], ["careful", "wharf"]]:
			var count := {}
			var why := {}
			var cn := 0
			var jp := 0
			var turns := 0
			for g in n:
				var s := BattleState.load_battle("res://battles/shanghai_1937", g + 1, "early" if OS.get_environment("COURSE") == "early" else "history")
				s.level = lv as BattleState.Level
				if OS.get_environment("TACTICS") != "":        # try other numbers for the special actions
					s.tactics = JSON.parse_string(OS.get_environment("TACTICS"))
					s._reset_tactics()
				if OS.get_environment("PLAN") == "1":        # the plan before the battle: tests/plan_bot.gd
					PlanBot.use(s)
				s.start()
				var bot := TestBot.new(s, st[0], st[1])
				bot.tactics = OS.get_environment("SKILLS") == "1"
				var ai := BattleAI.new(s)
				var guard := 0
				while s.phase != BattleState.Phase.OVER and guard < 100:
					guard += 1
					if OS.get_environment("PLAN") == "1":
						PlanBot.turn(s)
					bot.play()
					if s.can_stop_here() and OS.get_environment("STOP") != "0":
						s.stop_here()
						break
					s.end_turn()
					ai.begin()
					var steps := 0
					while not ai.next().is_empty():
						steps += 1
						assert(steps < 200)
					s.finish_enemy()
				if guard >= 100:
					print("卡住了：种子 ", g + 1)
				count[s.result] = count.get(s.result, 0) + 1
				why[s.reason] = why.get(s.reason, 0) + 1
				cn += s.losses("CN")
				jp += s.losses("JP")
				turns += s.turn
			var line := "%s %s/%s：" % [["简单", "普通", "困难"][lv], st[0], st[1]]
			for k: String in NAMES:
				line += "%s %d%%  " % [NAMES[k], roundi(100.0 * count.get(k, 0) / n)]
			print(line, "损失 中%.0f/130 日%.0f/124  平均%.1f回合" % [float(cn) / n, float(jp) / n, float(turns) / n])
			if a.size() > 1:
				print("   ", why)
	print("用时 %.0f 秒" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit()
