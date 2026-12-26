extends SceneTree
## The short levels (battles/short.json) played many times by simple orders, with the stars each game would get:
## godot --headless -s tests/short_games.gd [-- games [level id]]   (400 games of both levels take about two minutes)
## think: tries every way of placing the companies and takes the one that looks safest (a careful player);
## busy: the heavy weapons where the how-to says, the companies to the sides with the biggest attacks, the rest inside
## (a newcomer who reads the how-to and the panel);
## still: nobody is moved from the start; random: every company to a random post each turn.

var bad := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var games := int(args[0]) if args.size() > 0 else 400
	for e: Dictionary in Session.shorts():
		if args.size() > 1 and e["id"] != args[1]:       # only the level named
			continue
		var d: Dictionary = e["level"]
		print("\n%s（%s）：%d局一种打法" % [d["title"], e["id"], games])
		for g: Dictionary in d["goals"]:
			print("　目标：", g["text"])
		for st: String in ["think", "busy", "still", "random"]:
			var stars := [0, 0, 0, 0]
			var held := 0
			var turns := 0.0
			var men := 0.0
			var enemy := 0.0
			var goal := [0, 0, 0]
			for k in games:
				var s := WarehouseState.new(d, k + 1)
				while s.result == "":
					_place(s, st)
					var before := s.total()
					var ev := s.play()
					var lost := 0
					for x in ev:
						for id: String in x.get("lost", {}):
							lost += x["lost"][id]
					if ev.is_empty() or s.total() != before - lost or s.wall.values().min() < 0 or s.wall.values().max() > int(d["wall"]) or s.strength.values().min() < 0:
						bad += 1
				var met := Stars.check(d["goals"], s.score())
				stars[Stars.count(met)] += 1
				for i in met.size():
					goal[i] += 1 if met[i] else 0
				held += 1 if s.result == "held" else 0
				turns += s.held_turns()
				men += s.total()
				enemy += s.enemy
			print("%-6s 0星 %3d%%  1星 %3d%%  2星 %3d%%  3星 %3d%%　| 各目标 %d%% %d%% %d%%　| 守到最后 %d%%　守住回合 %.1f　剩兵力 %.1f　日军损失 %.1f" % [st,
				stars[0] * 100 / games, stars[1] * 100 / games, stars[2] * 100 / games, stars[3] * 100 / games,
				goal[0] * 100 / games, goal[1] * 100 / games, goal[2] * 100 / games, held * 100 / games, turns / games, men / games, enemy / games])
	_check_stars()
	print("\n短关卡规则：", "全部通过" if bad == 0 else "%d处没通过" % bad)
	quit(bad)


## The goals are judged right, and the best result is kept.
func _check_stars() -> void:
	var goals := [{"k": "turns", "n": 4}, {"k": "enemy", "n": 30}, {"k": "held"}, {"k": "men", "n": 20}, {"k": "breaches", "n": 0}]
	var a := Stars.check(goals, {"result": "lost", "turns": 5, "men": 22, "breaches": 3, "enemy": 29})
	var b := Stars.check(goals, {"result": "held", "turns": 8, "men": 12, "breaches": 0, "enemy": 41})
	if a != [true, false, false, false, false] or b != [true, true, true, false, true]:
		bad += 1
		print("没通过：目标算错了 ", a, b)
	Stars.file = "user://short_levels_test.cfg"          # the player's own results stay as they are
	var keep := Stars.file
	DirAccess.remove_absolute(keep)
	Stars.record("test", [true, false, false], "一")
	Stars.record("test", [true, true, false], "二")
	Stars.record("test", [true, false, false], "三")         # fewer stars: the best stays
	var best := Stars.best("test")
	if best.get("stars", 0) != 2 or best["line"] != "二" or best["plays"] != 3 or not Stars.best("never").is_empty():
		bad += 1
		print("没通过：最好成绩没记对 ", best)
	DirAccess.remove_absolute(keep)


## The company that fires best from the post that helps every side.
func d_best(s: WarehouseState) -> String:
	var f: Dictionary = s.data.get("support_fire", {"mg": 0.6})
	return f.keys().filter(func(k: String) -> bool: return k != "*")[0]


func _place(s: WarehouseState, st: String) -> void:
	match st:
		"still":
			return
		"random":
			for id in s.strength:
				s.place(id, s.posts[s.rng.randi() % s.posts.size()])
			return
		"busy":
			var order := s.sides.duplicate()
			order.sort_custom(func(a: String, b: String) -> bool: return s.attack_on(a) > s.attack_on(b))
			var ids := s.strength.keys().filter(func(id: String) -> bool: return s.strength[id] > 0)
			ids.sort_custom(func(a: String, b: String) -> bool: return s.strength[a] > s.strength[b])
			if s.support != "":           # the how-to says where the heavy weapons are best
				var heavy: String = d_best(s)
				if s.strength.get(heavy, 0) > 0:
					s.place(heavy, s.support)
					ids.erase(heavy)
			var i := 0
			for id: String in ids:
				var to: String = order[i] if i < order.size() and s.attack_on(order[i]) > 0 else "inside"
				s.place(id, to)
				i += 1
			return
	# every way of placing the companies, judged by the outlook
	var ids := s.strength.keys()
	var n_posts := s.posts.size()
	var best := {}
	var top := -INF
	for k in int(pow(n_posts, ids.size())):
		var n := k
		for id: String in ids:
			s.post[id] = s.posts[n % n_posts]
			n /= n_posts
		var x := 0.0
		for side in s.sides:
			var a := s.attack_on(side)
			if a > 0:
				var r := a / maxf(1.0, s.defence(side))
				x -= r * r + (6.0 if s.outlook(side) == "bad" else 0.0)
		x += s.at("inside").size() * (0.5 if s.wall.values().min() < 8 else 0.1) + (3.0 if s.now().get("dig", false) and not s.at("inside").is_empty() else 0.0)
		if x > top:
			top = x
			best = s.post.duplicate()
	s.post.assign(best)
