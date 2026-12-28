extends SceneTree
## Where the units stood in 1937, worked out from the history film (scripts/core/history_track.gd), for the review.
## godot --headless -s tests/test_history_track.gd

var ok := true


func _expect(good: bool, what: String) -> void:
	print(("  通过　" if good else "  没通过　") + what)
	ok = ok and good


func _init() -> void:
	for b: String in ["shanghai_1937", "luodian_1937", "dachang_1937", "hangzhouwan_1937"]:
		var folder := "res://battles/" + b
		var h := HistoryTrack.of(folder)
		var steps: Array = JSON.parse_string(FileAccess.get_file_as_string(folder + "/replay.json"))["steps"]
		_expect(not h.is_empty() and h.last == int(steps[-1]["turn"]), "%s：算到历史经过的最后一个回合（%d）" % [b, h.last])
		var every := true
		for t in h.last + 1:
			every = every and h.frames.has(t) and int(h.frames[t]["t"]) == t
		_expect(every, "%s：从开战到最后每个回合都有" % b)
		_expect(JSON.stringify(h.frames) == JSON.stringify(HistoryTrack.of(folder).frames), "%s：算两次一样" % b)
		var s := BattleState.load_battle(folder, 1)
		var cells := true
		var fell := true
		for t: int in h.frames:
			for id: String in h.frames[t]["u"]:
				var w: Array = h.frames[t]["u"][id]
				cells = cells and s.unit(id) != null and (int(w[0]) < 0 or s.map.has_cell(Vector2i(int(w[0]), int(w[1]))))
		for st: Dictionary in steps:
			for a: Dictionary in st.get("do", []):
				if a["k"] == "fall":
					var w := Chronicle.where(h.at(h.last), a["id"])
					fell = fell and not w.is_empty() and int(w[0]) < 0 and int(w[2]) == 0
		_expect(cells, "%s：每个位置都在地图上，部队都是这一场的" % b)
		_expect(fell, "%s：历史上全部牺牲的部队，最后不在战场上、兵力为零" % b)
		_expect(h.at(999) == h.frames[h.last] and h.at(-3) == h.frames[0], "%s：历史经过之后是最后的样子，之前是开战时" % b)
		var later := s.units.filter(func(u: BattleUnit) -> bool: return u.turn > 1)
		_expect(later.all(func(u: BattleUnit) -> bool: return not h.frames[0]["u"].has(u.id)), "%s：后来才到的部队，开战时不在" % b)
	print("1937年位置测试：", "全部通过" if ok else "有没通过的")
	quit(0 if ok else 1)
