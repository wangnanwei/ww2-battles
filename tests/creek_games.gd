extends SceneTree
## PLAN=1: the plan before the battle as tests/plan_bot.gd makes it. SKILLS=1: the bots use the special actions (tests/tactic_bot.gd); TACTICS='{"stand": {...}}' tries other numbers.
## Computer against computer between the two creeks: godot --headless -s tests/creek_games.gd -- 50 [level] [style]
## COURSE=gather plays the "what if" course; TRACE=1 prints every turn; TUNE tries other numbers.
const NAMES := {"decisive": "决定性", "campaign": "战役", "partial": "局部", "near": "接近历史", "defeat": "失败"}


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var n := int(a[0]) if a.size() > 0 else 20
	for lv: int in ([int(a[1])] if a.size() > 1 else [0, 1, 2]):
		for st: String in ([a[2]] if a.size() > 2 else ["history", "plan", "flee", "hold", "guard", "idle"]):
			_series(n, lv, st)
	quit()


func _series(n: int, lv: int, st: String) -> void:
	var count := {}
	var sum := {"kept": 0.0, "cn": 0.0, "jp": 0.0, "saved": 0.0, "bound": 0.0, "fell": 0.0, "fallen": 0, "turn": 0.0}
	var shares: Array[float] = []
	var held: Array[Array] = []          ## saved, still here, to be saved: of the games in which Dachang was held
	var died := {}          ## units lost after the withdrawal was allowed
	var cut := 0
	var why := {}
	for g in n:
		var s: CreekState = BattleState.load_battle("res://battles/dachang_1937", g + 1, "gather" if OS.get_environment("COURSE") == "gather" else "history")
		s.level = lv as BattleState.Level
		if OS.get_environment("TUNE") != "":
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
		var bot := CreekBot.new(s, st)
		bot.tactics = OS.get_environment("SKILLS") == "1"
		if OS.get_environment("WORN") != "":
			bot.worn = int(OS.get_environment("WORN"))
		if OS.get_environment("STAY") != "":
			bot.stay = int(OS.get_environment("STAY"))
		if OS.get_environment("FROM") != "":
			bot.worn_from = int(OS.get_environment("FROM"))
		var ai := BattleAI.for_battle(s)
		var guard := 0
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
			while not ai.next().is_empty():
				steps += 1
				if steps > 300:
					print("日军停不下来：种子 ", g + 1)
					break
			if OS.get_environment("TRACE") == "1":
				print(s.date_text(), " ", " ".join(s.objectives.duplicate() if false else Array(s.objectives).map(func(id: String) -> String: return s.map.place(id)["name"].left(2) + ("中" if s.owners[id] == "CN" else "日"))), " 损失", s.losses("CN"), "/", s.losses("JP"), " 切断", s.cut_off("CN").size(), "/", s.cut_off("JP").size(), " 撤", s.saved.size(), "/", s.bound,
					"\n   中 ", " ".join(s.side_units("CN").map(func(u: BattleUnit) -> String: return "%s:%d@%d,%d" % [u.id, u.strength, u.cell.x, u.cell.y])),
					"\n   日 ", " ".join(s.side_units("JP").map(func(u: BattleUnit) -> String: return "%s:%d@%d,%d" % [u.id, u.strength, u.cell.x, u.cell.y])))
			s.finish_enemy()
		if guard >= 60:
			print("卡住了：种子 ", g + 1)
		count[s.result] = count.get(s.result, 0) + 1
		why[s.reason.left(12)] = why.get(s.reason.left(12), 0) + 1
		for e in s.log:
			if e["k"] == "lost" and e["side"] == "CN" and e["turn"] >= 17:
				died[e["id"]] = died.get(e["id"], 0) + 1
		for u in s.cut_off("CN"):
			cut += 1 if u.id != "ctax" else 0
		sum["cn"] += s.losses("CN")
		sum["jp"] += s.losses("JP")
		sum["saved"] += s.saved.size()
		sum["bound"] += s.bound
		sum["kept"] += s.kept()
		if s.owners["dachang"] == "CN" and s.bound > 0:
			shares.append(float(s.kept()) / s.bound)
			held.append([s.saved.size(), s.staying(), s.bound])
		sum["turn"] += s.turn
		for e in s.log:
			if e["k"] == "take" and e["id"] == "dachang" and e["side"] == "JP":
				sum["fell"] += e["turn"]
				sum["fallen"] += 1
				break
	var line := "%s %-8s" % [["简单", "普通", "困难"][lv], st]
	for k: String in NAMES:
		line += "%s %d%%  " % [NAMES[k], roundi(100.0 * count.get(k, 0) / n)]
	print(line, "损失 中%.0f 日%.0f　撤出%.1f/%.1f　大场首次失守：%d%%的局，平均第%.1f回合　回合%.1f" % [sum["cn"] / n, sum["jp"] / n, sum["saved"] / n, sum["bound"] / n, 100 * sum["fallen"] / n, sum["fell"] / maxi(1, sum["fallen"]), sum["turn"] / n])
	var t := "    平均保住%.1f　守住大场 %d%%　守住并且保住" % [sum["kept"] / n, 100 * shares.size() / n]
	for k: float in [0.5, 0.6, 0.65, 0.7, 0.75, 0.8, 0.85]:
		t += "　%d%%以上：%d%%" % [roundi(k * 100), roundi(100.0 * shares.filter(func(x: float) -> bool: return x >= k).size() / n)]
	print(t)
	if OS.get_environment("SCAN") != "":
		for most: int in [4, 5, 6, 7, 8]:
			t = "    留守最多算%d" % most
			for k: float in [0.5, 0.55, 0.6, 0.65, 0.7, 0.75]:
				t += "　%d%%：%d%%" % [roundi(k * 100), roundi(100.0 * held.filter(func(x: Array) -> bool: return x[0] + mini(most, x[1]) >= ceili(x[2] * k)).size() / n)]
			print(t)
	if OS.get_environment("WHY") == "1":
		print("    ", why)
	if OS.get_environment("DIED") != "":
		print("    24日以后被消灭：", died, "　最后被切断：", cut)
