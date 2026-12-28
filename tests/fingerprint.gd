extends SceneTree
## Plays the first battle with fixed seeds and prints one line per game: any change of a rule, a number or the order of
## the dice shows. "-- write FILE" keeps the lines, "-- check FILE" compares. The kept ones are in tests/golden/.
## The Japanese intentions are worked out every turn, as on the screen: they draw no chance, so the lines stay the same.

const F := "res://battles/shanghai_1937"
const KEYS := ["variant", "log", "turn", "phase", "level", "owners", "units", "forts", "mines", "shelled", "numbers", "result", "reason", "seed", "rng"]
const SEEDS := 8


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var lines: PackedStringArray = []
	for course: String in ["history", "early"]:
		for lv in 3:
			for st: Array in [["history", ""], ["dated", ""], ["careful", "minor"], ["careful", "hq"], ["careful", "wharf"]]:
				for g in SEEDS:
					lines.append(_game(course, lv, st, g + 1))
	if a.size() == 2 and a[0] == "write":
		var f := FileAccess.open(a[1], FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		print("写好了 %d 局" % lines.size())
	elif a.size() == 2 and a[0] == "check":
		var old := FileAccess.get_file_as_string(a[1]).strip_edges().split("\n")
		var bad := 0
		for i in maxi(old.size(), lines.size()):
			if i >= old.size() or i >= lines.size() or old[i] != lines[i]:
				bad += 1
				if bad <= 5:
					print("不同：\n  原来 ", old[i] if i < old.size() else "-", "\n  现在 ", lines[i] if i < lines.size() else "-")
		print("对局比对：%d 局，%d 局和原来不同" % [lines.size(), bad])
	quit()


func _game(course: String, lv: int, st: Array, seed_: int) -> String:
	var s := BattleState.load_battle(F, seed_, course)
	s.level = lv as BattleState.Level
	s.start()
	var bot := TestBot.new(s, st[0], st[1])
	var ai := BattleAI.new(s)
	var all := _look(s)
	while s.phase != BattleState.Phase.OVER:
		BattleAI.intentions(s)          # what the screen shows each turn: it must change nothing
		bot.play()
		all = (all + _look(s)).md5_text()
		if s.can_stop_here() and seed_ % 2 == 0:       # half of them fight on after a campaign victory
			s.stop_here()
			break
		s.end_turn()
		ai.begin()
		while true:
			var e := ai.next()
			if e.is_empty():
				break
			all = (all + str(e)).md5_text()
		s.finish_enemy()
		all = (all + _look(s) + s.date_text()).md5_text()
	all = (all + _look(s)).md5_text()
	return "%s %d %s/%s %d: %s %d %s" % [course, lv, st[0], st[1], seed_, s.result, s.turn, all]


func _look(s: BattleState) -> String:
	var d := s.to_dict()
	return JSON.stringify(KEYS.map(func(k: String) -> Variant: return d[k]))
