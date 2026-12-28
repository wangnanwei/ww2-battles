extends SceneTree
## What reconnaissance shows of the Japanese intentions (BattleAI.intentions): godot --headless -s tests/test_intent.gd
## In all four battles: at most three thrusts, the biggest first, each aimed at a real place; working them out draws no
## chance and changes nothing, so a game in which they are looked at every turn ends exactly like one in which they are not.
## TRACE=1 prints what is seen each turn.

const BATTLES := ["shanghai_1937", "luodian_1937", "dachang_1937", "hangzhouwan_1937"]
const KINDS := ["attack", "night", "gather", "counterattack", "landing"]

var bad := 0
var n := 0


func _init() -> void:
	for b: String in BATTLES:
		_battle(b)
	print("日军意图：%d项，%s" % [n, "全部通过" if bad == 0 else "%d项没通过" % bad])
	quit(bad)


func _ok(good: bool, what: String) -> void:
	n += 1
	if not good:
		bad += 1
		if bad < 40:
			print("没通过  ", what)


func _battle(b: String) -> void:
	var seen := 0
	var kinds := {}
	var places := {}
	for lv in 3:
		for g in 2:
			var a := _game(b, lv, g + 1, true, kinds, places)
			var c := _game(b, lv, g + 1, false, {}, {})
			_ok(a[0] == c[0], "%s 难度%d 种子%d：每回合看日军意图，整局和不看完全一样" % [b, lv, g + 1])
			seen += a[1]
	_ok(seen > 0, "%s：至少看到过一次日军的进攻方向" % b)
	print("%s：看到%d次，种类 %s，目标 %s" % [b, seen, kinds, places.keys().slice(0, 8)])


## Plays one game, bot against computer; returns [what the game came to, thrusts seen].
func _game(b: String, lv: int, seed_: int, look: bool, kinds: Dictionary, places: Dictionary) -> Array:
	var s := BattleState.load_battle("res://battles/" + b, seed_)
	s.level = lv as BattleState.Level
	s.start()
	var bot: Variant = _bot(s)
	var ai := BattleAI.for_battle(s)
	var all := ""
	var seen := 0
	var guard := 0
	while s.phase != BattleState.Phase.OVER and guard < 60:
		guard += 1
		if look:
			seen += _look(s, kinds, places)
		bot.play()
		if s.phase == BattleState.Phase.OVER:
			break
		s.end_turn()
		ai.begin()
		var steps := 0
		while steps < 500:
			steps += 1
			var e := ai.next()
			if e.is_empty():
				break
			all = (all + str(e)).md5_text()
		s.finish_enemy()
		all = (all + _state(s)).md5_text()
	return [s.result + " " + str(s.turn) + " " + all, seen]


func _bot(s: BattleState) -> Variant:
	if s is RetreatState:
		return RetreatBot.new(s, "history")
	if s is CreekState:
		return CreekBot.new(s, "history")
	if s is FieldState:
		return FieldBot.new(s, "history")
	return TestBot.new(s, "history", "")


func _state(s: BattleState) -> String:
	var t := "%d %d %s %s %s %s %s" % [s.turn, s.phase, s.rng.state, s.owners, s.forts, s.mines, s.shelled]
	for u in s.units:
		t += " %s%s%d%d%s%s%s" % [u.id, u.cell, u.strength, u.left, u.moved, u.acted, u.tired]
	return t


## Looks at the intentions at the start of a turn of the player; returns how many thrusts were seen.
func _look(s: BattleState, kinds: Dictionary, places: Dictionary) -> int:
	var before := _state(s)
	var list := BattleAI.intentions(s)
	_ok(_state(s) == before, "%s %s：看日军意图不改变任何东西，也不抽随机数" % [s.battle, s.date_text()])
	_ok(list.size() <= BattleAI.INTENT_MAX, "%s %s：最多%d路" % [s.battle, s.date_text(), BattleAI.INTENT_MAX])
	var names := {}
	for p: Dictionary in s.map.places:
		names[p["name"]] = p["cell"]
	for i in list.size():
		var t := list[i]
		var w := "%s %s 第%d路（%s）" % [s.battle, s.date_text(), i + 1, t["place"]]
		_ok(t["main"] == (i == 0), w + "：只有第一路是主攻")
		var r := BattleAI.INTENT_ORDER.find(t["kind"])
		var r0 := BattleAI.INTENT_ORDER.find(list[i - 1]["kind"]) if i > 0 else -1
		_ok(i == 0 or r0 < r or (r0 == r and int(list[i - 1]["men"]) >= int(t["men"])), w + "：这回合就打的在前，同样的按兵力从大到小")
		_ok(t["kind"] in KINDS, w + "：种类认得：" + str(t["kind"]))
		_ok(s.map.has_cell(t["target"]) and s.map.has_cell(t["from"]), w + "：起点和目标在地图上")
		_ok(t["n"] == (t["cells"] as Array).size() and t["n"] == (t["ids"] as PackedStringArray).size() and (t["n"] >= 2 or t["men"] >= BattleAI.INTENT_ALONE), w + "：部队数对得上，一个弱的部队不算一路")
		var men := 0
		for id: String in t["ids"]:
			var u := s.unit(id)
			_ok(u != null and u.side == BattleState.ENEMY and u.on_map() and u.cell in t["cells"], w + "：都是地图上的日军：" + id)
			if u:
				men += u.strength
		_ok(men == t["men"], w + "：兵力对得上")
		var p: String = t["place"]
		var base := p.trim_suffix("一带")
		_ok(names.has(base) or p == "你的阵地", w + "：目标是地图上真有的地方")
		if names.has(base) and p == base:
			_ok(s.map.distance(names[base], t["target"]) <= 3, w + "：目标离这个地方不超过3格")
		# it goes against the player: a place the player holds, the player's unit, or a place with the player beside it
		var id := s.place_at(t["target"])
		var o := s.unit_at(t["target"])
		_ok((o != null and o.side == BattleState.PLAYER) or (id != "" and s.owners[id] == BattleState.PLAYER) or s.side_units(BattleState.PLAYER).any(func(u: BattleUnit) -> bool: return s.map.distance(u.cell, t["target"]) <= 1),
			w + "：冲着中国军队去")
		var held := 0
		for h: String in t["held"]:
			var u := s.unit(h)
			_ok(u.side == BattleState.PLAYER and s.map.distance(u.cell, t["target"]) <= 1, w + "：守在那里的是自己的部队")
			held += u.strength
		_ok(held == t["held_men"], w + "：守军兵力对得上")
		kinds[t["kind"]] = kinds.get(t["kind"], 0) + 1
		places[p] = true
		if OS.get_environment("TRACE") != "":
			print("%s %s %s %s %d股 %d人 %s→%s 守%d" % [s.battle, s.date_text(), t["kind"], p, t["n"], t["men"], t["from"], t["target"], t["held_men"]])
	return list.size()
