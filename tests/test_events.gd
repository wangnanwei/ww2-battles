extends SceneTree
## Battlefield choices (battles/<battle>/events.json, scripts/core/choices.gd): godot --headless -s tests/test_events.gd

const B := ["shanghai_1937", "luodian_1937", "dachang_1937", "hangzhouwan_1937"]

var bad := 0
var n := 0


func _init() -> void:
	_data()
	_default()
	_forced()
	_city()
	_luodian()
	_dachang()
	_retreat()
	_saving()
	print("战场抉择：%d项，%s" % [n, "全部通过" if bad == 0 else "%d项没通过" % bad])
	quit(bad)


func _ok(good: bool, what: String) -> void:
	n += 1
	if not good:
		bad += 1
		if bad < 40:
			print("没通过  ", what)


func _new(b: String, course := "history", ask := false) -> BattleState:
	var s := BattleState.load_battle("res://battles/" + b, 3, course)
	s.choices.ask = ask
	s.choices._force = -1          # whatever the environment says
	return s


## Turns go by without the computer moving: only the clock and the reinforcements.
func _to(s: BattleState, t: int) -> void:
	if s.phase == BattleState.Phase.DEPLOY:
		s.start()
	while s.turn < t and s.phase == BattleState.Phase.PLAY:
		if s.choices.pending != "" and s.choices.ask:
			return
		s.end_turn()
		s.finish_enemy()


func _put(s: BattleState, id: String, c: Vector2i) -> BattleUnit:
	var u := s.unit(id)
	s.put(u, c)
	u.arrived = true
	return u


## Every event can happen in its battle, has one historical option, a source and texts, and names things that exist.
func _data() -> void:
	var fonts := {}
	for b: String in B:
		var s := _new(b)
		_ok(s.choices.events.size() >= 2 and s.choices.events.size() <= 4, b + " 有二到四个抉择")
		var ids := {}
		for e in s.choices.events:
			_ok(not ids.has(e["id"]), "编号不重复 " + e["id"])
			ids[e["id"]] = true
			for k: String in ["title", "text", "source"]:
				_ok(e.get(k, "") is String and e[k] != "", "%s 有 %s" % [e["id"], k])
			var h: Dictionary = e["history"]
			_ok(h.get("text", "") != "" and h.get("source", "") != "" and h.get("tag", "") in ["史实", "推定", "待核实"], e["id"] + " 有1937年的经过、来源和标注")
			_ok((e["options"] as Array).filter(func(o: Dictionary) -> bool: return o.get("history", false)).size() == 1, e["id"] + " 恰好一个历史选项")
			_ok(e["options"].size() >= 2 and e["options"].size() <= 3, e["id"] + " 两到三个选项")
			var when := range(1, s.turns + 1).filter(func(t: int) -> bool:
				return s.date(t) >= int(e["date"]) and s.date(t) <= int(e.get("until", e["date"])) and (not e.has("night") or bool(e["night"]) == s.is_night(t)))
			_ok(not when.is_empty() and when[0] > 2, e["id"] + " 在这一场的日子里，而且不在头两个回合")
			for id: String in e.get("units", []) + e.get("need", []):
				_ok(s.unit(id) != null, "%s 的部队 %s 存在" % [e["id"], id])
			var oids := {}
			for o: Dictionary in e["options"]:
				_ok(not oids.has(o["id"]) and o.get("name", "") != "" and o.get("text", "") != "", e["id"] + " 选项有名字和说明 " + o["id"])
				oids[o["id"]] = true
				for x: Dictionary in o["effects"]:
					_ok(x.size() == 1 and x.keys()[0] in ["boost", "arrive", "strength", "guns", "set", "give_up"], "%s 效果认识 %s" % [o["id"], x])
					if x.has("boost"):
						for id: String in x["boost"].get("units", []):
							_ok(s.unit(id) != null, "加成的部队存在 " + id)
						for k: String in ["near", "area"]:
							if x["boost"].has(k):
								_ok(not s.map.place(x["boost"][k]["place"]).is_empty(), "地点存在 " + x["boost"][k]["place"])
					if x.has("arrive") or x.has("strength"):
						_ok(s.unit(x.values()[0]["unit"]) != null, "部队存在 %s" % x)
					if x.has("set"):
						for k: String in x["set"]:
							_ok(s.variant.has(k), "%s 改的是这一场有的 %s" % [o["id"], k])
				for t: String in [o["name"], o["text"]]:
					_ok(not "—" in t and not "--" in t, "不用破折号 " + o["id"])
			for t: String in [e["title"], e["text"], h["text"]]:
				_ok(not "—" in t and not "--" in t, "不用破折号 " + e["id"])
				for ch in t:
					fonts[ch] = true
	var f: FontFile = load("res://assets/font_full.otf")
	for ch: String in fonts:
		_ok(f.has_char(ch.unicode_at(0)), "字体里有这个字：" + ch)


## Without a screen every event that comes is decided at once, the historical way.
func _default() -> void:
	for b: String in B:
		var s := _new(b)
		s.start()
		if b == "dachang_1937":
			s.owners["dunwusi"] = "JP"          # the condition of the first event there
		_to(s, s.turns)
		for e in s.choices.events:
			if e.has("need") and not (e["need"] as Array).any(func(id: String) -> bool: return s.unit(id).on_map()):
				continue
			_ok(s.choices.picked.get(e["id"], "") == Choices.historical(e)["id"], "%s 自动按历史选 %s" % [b, e["id"]])
			var t: int = s.choices.at.get(e["id"], 0)
			_ok(t > 0 and s.date(t) >= int(e["date"]), "%s 在它的日子决定 %s" % [b, e["id"]])
		_ok(s.choices.pending == "", b + " 没有悬着的抉择")


## WW2_CHOICE=1 takes the first option that is not the historical one, WW2_CHOICE=2 the second (or the last).
func _forced() -> void:
	for k in [1, 2]:
		var s := _new("luodian_1937")
		s.choices._force = k
		_to(s, s.turns)
		for e in s.choices.events:
			var other: Array = (e["options"] as Array).filter(func(o: Dictionary) -> bool: return not o.get("history", false))
			_ok(s.choices.picked.get(e["id"]) == other[mini(k, other.size()) - 1]["id"], "强制选第%d个别的做法 %s" % [k, e["id"]])


func _city() -> void:
	# the 36th Division at Zhabei instead
	var s := _new("shanghai_1937", "history", true)
	_to(s, 20)
	_ok(s.turn == 7 and s.choices.pending == "s36", "8月17日白天问第36师，得到 %d %s" % [s.turn, s.choices.pending])
	_ok(not s.choices.choose(s, "nothing") and s.choices.pending == "s36", "没有的选项不算")
	_ok(s.choices.choose(s, "west") and s.choices.pending == "", "选了")
	_to(s, 8)
	_ok(s.unit("c215").on_map() and s.map.distance(s.unit("c215").cell, Vector2i(4, 10)) <= 2, "第215团在闸北到达 %s" % s.unit("c215").cell)
	_ok(s.unit("c216").on_map() and s.map.distance(s.unit("c216").cell, Vector2i(3, 11)) <= 2, "第216团在闸北到达 %s" % s.unit("c216").cell)
	# the default leaves the 36th where the data has it
	var h := _new("shanghai_1937")
	_to(h, 8)
	_ok(s.unit("c215").cell != h.unit("c215").cell, "历史选项照原定到达")
	# waiting for the guns
	_to(s, 13)
	_ok(s.choices.pending == "s216", "20日白天问第216团")
	var guns := s.guns_left
	s.choices.choose(s, "guns")
	_ok(not s.can_attack(s.unit("c215")) and not s.can_attack(s.unit("c216")), "等重炮：今天不进攻")
	_to(s, 14)
	_ok(not s.can_attack(s.unit("c216")), "今夜也不进攻")
	_to(s, 15)
	_ok(s.can_attack(s.unit("c216")) or s.unit("c216").tired, "21日可以进攻了")
	_ok(s.guns_left == guns + 2, "21日白天重炮多2次：%d / %d" % [s.guns_left, guns])
	# a turn ended without an answer takes the historical option
	var q := _new("shanghai_1937", "history", true)
	_to(q, 20)
	q.end_turn()
	_ok(q.choices.picked.get("s36") == "east" and q.choices.pending == "", "没回答就结束回合，按历史")
	# the "what if" course starts a day earlier: the events keep their dates
	var e := _new("shanghai_1937", "early", true)
	_to(e, 30)
	_ok(e.choices.pending == "s36" and e.date() == 817 and not e.is_night(), "提前进攻时日期不变")


func _luodian() -> void:
	var s := _new("luodian_1937", "history", true)
	_to(s, 30)
	_ok(s.turn == 11 and s.choices.pending == "l14", "8月28日问第14师")
	s.choices.choose(s, "night")
	_ok(s.unit("c79").turn == 12 and s.unit("c83").turn == 12, "强行军今夜到")
	_to(s, 12)
	var u := s.unit("c79")
	_ok(u.on_map() and is_equal_approx(s.choices.hold(s, u), 1.2) and is_equal_approx(s.choices.fire(s, u), 0.85), "强行军以后疲惫")
	_to(s, 15)
	_ok(is_equal_approx(s.choices.hold(s, u), 1.0), "两天以后恢复")
	var g := _new("luodian_1937", "history", true)
	_to(g, 11)
	g.choices.choose(g, "gather")
	_to(g, 14)
	_ok(not g.unit("c79").on_map(), "集结：29日还没到")
	_to(g, 15)
	_ok(g.unit("c79").on_map() and is_equal_approx(g.choices.fire(g, g.unit("c79")), 1.2), "9月2日到，火力多两成")
	# Chen Cheng's order
	_to(s, 19)
	_ok(s.choices.pending == "lorder" and s.date() == 904, "9月4日问陈诚的手令")
	s.choices.choose(s, "villages")
	var town: Vector2i = s.map.place("luodian")["cell"]
	var ring := HexMap.NONE
	for c in s.map.neighbors(town):
		if s.unit_at(c) == null and s.map.can_enter(c, HexMap.Mover.INFANTRY):
			ring = c
	var a := _put(s, "c172", ring)
	_ok(is_equal_approx(s.choices.hold(s, a), 0.85), "镇外小村的部队受伤少")
	if s.unit_at(town):
		s.put(s.unit_at(town), HexMap.NONE)
	s.put(a, town)
	_ok(is_equal_approx(s.choices.hold(s, a), 1.3), "镇里的部队受伤多")
	var t := _new("luodian_1937", "history", true)
	_to(t, 11)
	t.choices.choose(t, "rush")
	_to(t, 19)
	t.choices.choose(t, "town")
	if t.unit_at(town):
		t.put(t.unit_at(town), HexMap.NONE)
	var b := _put(t, "c172", town)
	b.left = 3
	_ok(t.reach(b).is_empty() and is_equal_approx(t.choices.hold(t, b), 0.8), "守镇：进了镇不能离开")
	_ok(t.choices.unit_note(t, b) != "", "面板上写着")


func _dachang() -> void:
	# Dunwu temple: only asked when it has been lost
	var q := _new("dachang_1937", "history", true)
	_to(q, 9)
	_ok(q.choices.pending != "dunwu" and not q.choices.picked.has("dunwu"), "顿悟寺没丢就不问")
	var s := _new("dachang_1937", "history", true)
	s.start()
	s.owners["dunwusi"] = "JP"
	_to(s, 9)
	_ok(s.choices.at.get("dunwu", 0) == 0 and s.choices.pending == "dunwu" and s.turn == 4, "顿悟寺丢了，15日夜问")
	s.choices.choose(s, "hold")
	_ok(not s.can_attack(s.unit("c134")) and is_equal_approx(s.choices.hold(s, s.unit("c134")), 0.8), "守住陈家行：不进攻，受伤少")
	_to(s, 6)
	_ok(is_equal_approx(s.choices.hold(s, s.unit("c134")), 1.0), "两回合以后结束")
	_to(s, 9)
	_ok(s.choices.pending == "push" and s.date() == 1020, "20日问总反攻")
	var cs := s as CreekState
	var was := s.unit("c176").strength
	s.choices.choose(s, "now")
	_ok(cs.can_push() and s.unit("c176").strength == was - 1, "今天就反攻：现在可以下令，刚到的部队损失1点")
	_to(s, 11)
	_ok(not cs.can_push(), "21日就不能再下令")
	var w := _new("dachang_1937", "history", true)
	_to(w, 9)
	w.choices.choose(w, "wait")
	_ok(not (w as CreekState).can_push(), "等到21日：今天不能下令")
	_to(w, 11)
	_ok((w as CreekState).can_push(), "21日可以下令")
	var none := _new("dachang_1937", "history", true)
	_to(none, 9)
	none.choices.choose(none, "none")
	_ok(is_equal_approx(none.choices.hold(none, none.unit("c3")), 0.9), "不反攻：全军受伤少一成")
	_to(none, 13)
	_ok(not (none as CreekState).can_push(), "不反攻就不能下令")
	var g := _new("dachang_1937", "gather", true)
	_to(g, 12)
	_ok(not g.choices.picked.has("push") and g.choices.pending != "push", "集中反攻的历史假设里不问反攻日子")
	# who stays at Zhabei
	_to(w, 21)
	_ok(w.choices.pending == "zhabei", "26日问闸北留多少人")
	var jp: Array[BattleUnit] = []
	var zb: Vector2i = w.map.place("zhabei")["cell"]
	for u in w.side_units("JP"):
		if w.map.distance(u.cell, zb) <= 4:
			jp.append(u)
	if jp.is_empty():           # nobody is there in a game without the computer: put one there
		var j := w.unit("j6")
		for c in w.map.neighbors(zb + Vector2i(0, -2)):
			if w.unit_at(c) == null and w.map.can_enter(c, HexMap.Mover.INFANTRY):
				w.put(j, c)
				break
		jp.append(j)
	var kept := (w as CreekState).staying()
	w.choices.choose(w, "division")
	var d := w.unit("c88")
	d.left = 3
	_ok(w.reach(d).is_empty() and w.choices.gave_up("c88") and (w as CreekState).staying() == kept - 1, "全师留守：不动，不算保住")
	w.end_turn()
	jp[0].left = 3
	_ok(w.reach(jp[0]).is_empty(), "闸北附近的日军被拖住")
	w.finish_enemy()
	w.end_turn()
	w.finish_enemy()
	w.end_turn()
	jp[0].left = 3
	_ok(not w.reach(jp[0]).is_empty() or w.phase == BattleState.Phase.OVER, "两回合以后日军能动了")


func _retreat() -> void:
	var s := _new("hangzhouwan_1937", "history", true)
	_to(s, 4)
	_ok(s.choices.pending == "songjiang" and s.date() == 1106 and s.is_night(), "6日夜问松江")
	var near: Array[BattleUnit] = []
	var sj: Vector2i = s.map.place("songjiang")["cell"]
	for u in s.side_units("CN"):
		if s.map.distance(u.cell, sj) <= 2:
			near.append(u)
	s.choices.choose(s, "three")
	_ok(not near.is_empty() and near.all(func(u: BattleUnit) -> bool: u.left = 3; return s.reach(u).is_empty()), "死守松江：不能离开")
	_to(s, 5)
	_ok(s.choices.pending == "order", "7日问撤退命令")
	s.choices.choose(s, "now")
	var rs := s as RetreatState
	_ok(rs.go_turn(s.unit("m88")) == 7 or rs.go_turn(s.unit("m88")) == 10, "今天就下令：动身提前")
	_ok(int(s.variant["go"]["S"]) == 7 and int(s.variant["wake"]["d9"]) == 7, "日军也提前追来")
	var h := _new("hangzhouwan_1937")
	_ok(int(h.variant["go"]["S"]) == 9, "改的是这一局，数据不变")
	_to(s, 9)
	_ok(near.all(func(u: BattleUnit) -> bool: u.left = 3; return not u.on_map() or not s.reach(u).is_empty() or u.acted), "9日以后可以撤")
	# Baihe: only if the 174th Brigade is there
	var b := _new("hangzhouwan_1937")
	_to(b, 12)
	b.put(b.unit("c174"), HexMap.NONE)
	_to(b, 14)
	_ok(not b.choices.picked.has("baihe") and b.choices.pending != "baihe", "第174旅不在就不问白鹤港")
	var c := _new("hangzhouwan_1937")
	_to(c, 12)
	c.choices.ask = true
	_to(c, 13)
	_ok(c.choices.pending == "baihe", "11日问白鹤港")
	c.choices.choose(c, "hold")
	var u := c.unit("c174")
	u.left = 3
	_ok(c.reach(u).is_empty() and is_equal_approx(c.toughness(u), (1.0 - BattleState.SKILL * (u.hold - float(c._mean["hold"]))) * 0.6), "第174旅守白鹤港")


## Choices and what they still do survive saving; old games without choices still load.
func _saving() -> void:
	var s := _new("hangzhouwan_1937", "history", true)
	_to(s, 4)
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var t := _new("hangzhouwan_1937", "history", true)
	_ok(t.from_dict(d) and t.choices.pending == "songjiang", "悬着的抉择存进去，读出来还问")
	s.choices.choose(s, "three")
	_to(s, 5)
	s.choices.choose(s, "now")
	d = JSON.parse_string(JSON.stringify(s.to_dict()))
	t = _new("hangzhouwan_1937", "history", true)
	_ok(t.from_dict(d), "读档")
	_ok(JSON.stringify(t.to_dict()) == JSON.stringify(s.to_dict()), "存读以后一样")
	_ok(int(t.variant["go"]["S"]) == 7, "读档以后撤退命令仍提前")
	var stuck := s.side_units("CN").filter(func(u: BattleUnit) -> bool: return s.choices.stays(s, u))
	_ok(not stuck.is_empty() and stuck.all(func(u: BattleUnit) -> bool: return t.choices.stays(t, t.unit(u.id))), "读档以后死守的部队仍不能动")
	# an arrival elsewhere that has not happened yet
	var c := _new("shanghai_1937", "history", true)
	_to(c, 7)
	c.choices.choose(c, "west")
	var e := _new("shanghai_1937", "history", true)
	_ok(e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))) and e.unit("c215").home == Vector2i(4, 10), "读档以后第36师仍在闸北到达")
	var f := _new("shanghai_1937", "history", true)
	_ok(f.unit("c215").home != Vector2i(4, 10), "新开一局照原定")
	_to(e, 8)
	_ok(e.map.distance(e.unit("c215").cell, Vector2i(4, 10)) <= 2, "读档以后到达的地方对")
	# old saves
	var old: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	old.erase("choices")
	var o := _new("shanghai_1937", "history", true)
	_ok(o.from_dict(old) and o.choices.picked.is_empty(), "没有抉择的旧存档能读")
	old["choices"] = {"picked": {"s36": "nowhere"}, "at": {"s36": 7}, "who": {}, "pending": ""}
	_ok(not o.from_dict(old), "坏的抉择要拒绝")
	# a field battle saves the turns of arrival
	var l := _new("luodian_1937", "history", true)
	_to(l, 11)
	l.choices.choose(l, "gather")
	var m := _new("luodian_1937", "history", true)
	_ok(m.from_dict(JSON.parse_string(JSON.stringify(l.to_dict()))) and m.unit("c79").turn == 15, "读档以后第14师仍晚到")
