extends SceneTree
## The Sihang Warehouse played many times by simple rules: godot --headless -s tests/warehouse_games.gd


func _init() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://battles/dachang_1937/sihang/sihang.json"))
	var bad := 0
	for st: String in ["think", "still", "roof", "random"]:
		var held := 0
		var men := 0.0
		var br := 0.0
		var turns := 0.0
		for g in 400:
			var s := WarehouseState.new(d, g + 1)
			while s.result == "":
				_place(s, st)
				var before := s.total()
				var e := s.play()
				var lost := 0
				for x in e:
					for id: String in x.get("lost", {}):
						lost += x["lost"][id]
				if e.is_empty() or s.total() != before - lost or s.wall.values().min() < 0 or s.wall.values().max() > 10 or s.strength.values().min() < 0:
					bad += 1
			held += 1 if s.result == "held" else 0
			men += s.total()
			br += s.breaches
			turns += s.turn
		print("%-7s 守到最后 %d%%　剩下兵力 %.1f / 40　被冲破 %.1f 次　回合 %.1f" % [st, held / 4, men / 400, br / 400, turns / 400])
	print("四行仓库规则：", "全部通过" if bad == 0 else "%d处没通过" % bad)
	quit(bad)


func _place(s: WarehouseState, st: String) -> void:
	if st == "still":
		return
	if st == "random":
		for id in s.strength:
			s.place(id, s.POSTS[s.rng.randi() % 5])
		return
	if st == "roof":
		for id in s.strength:
			s.place(id, "roof")
		return
	# every way of placing four companies on five posts, judged by the outlook
	var ids := s.strength.keys()
	var best := {}
	var top := -INF
	for k in 625:
		var n := k
		for id: String in ids:
			s.post[id] = s.POSTS[n % 5]
			n /= 5
		var x := 0.0
		for side in s.SIDES:
			var a := s.attack_on(side)
			if a > 0:
				var r := a / maxf(1.0, s.defence(side))
				x -= r * r + (6.0 if s.outlook(side) == "bad" else 0.0)
		x += s.at("inside").size() * (0.5 if s.wall.values().min() < 8 else 0.1) + (3.0 if s.now()["dig"] and not s.at("inside").is_empty() else 0.0)
		if x > top:
			top = x
			best = s.post.duplicate()
	s.post.assign(best)
