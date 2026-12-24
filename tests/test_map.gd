extends SceneTree
## Run without a window: godot --headless -s tests/test_map.gd

var _bad := 0
var _n := 0


func check(ok: bool, what: String) -> void:
	_n += 1
	if not ok:
		_bad += 1
		print("没通过：", what)


func _init() -> void:
	var m := HexMap.load_file("res://battles/shanghai_1937/map.json")
	check(m.cols == 31 and m.rows == 29, "地图是31列29行")
	for y in m.rows:
		check(m._terrain[y].length() == m.cols, "第%d行长度" % y)
		for x in m.cols:
			var c := Vector2i(x, y)
			check(m.cell_at(m.center(c)) == c, "格子中心 %s" % c)
			for k in m.corners(c):
				check(m.cell_at(m.center(c).lerp(k, 0.95)) == c, "格子边角 %s" % c)
			for n in m.neighbors(c):
				check(m.distance(c, n) == 1 and m.neighbors(n).has(c), "相邻 %s %s" % [c, n])
				check(absf(m.center(c).distance_to(m.center(n)) - m.hex) < 0.1, "间距 %s" % c)
	# every place the design document asks for
	var cells := {}
	for id in ["huangpu", "suzhou", "north", "bazi", "chizhi", "aiguo", "hq", "park", "huishan", "gongda", "hujiang", "jiangwan", "british", "french", "izumo"]:
		var p := m.place(id)
		check(not p.is_empty(), "缺地点 " + id)
		check(m.cell_at(p["pos"]) == p["cell"], "地点格子不对 " + id)
		if p["level"] == 1:
			check(not cells.has(p["cell"]), "两个地点挤在一格 " + id)
			cells[p["cell"]] = id
	# infantry can fight its way to every objective, and cannot cross the river or enter the foreign zone
	var reach := m.connected(m.place("north")["cell"], HexMap.Mover.INFANTRY)
	for id in ["bazi", "chizhi", "aiguo", "hq", "park", "huishan", "gongda", "hujiang", "jiangwan"]:
		check(reach.has(m.place(id)["cell"]), "步兵走不到 " + id)
	for id in ["pudong", "british", "french", "izumo", "huangpu"]:
		check(not reach.has(m.place(id)["cell"]), "步兵不该走到 " + id)
	for id in ["british", "french"]:
		check(not m.can_shell(m.place(id)["cell"]), "不该能炮击 " + id)
	check(not m.can_enter(m.place("hq")["cell"], HexMap.Mover.VEHICLE), "战车不能进大楼")
	# files
	for f in ["a_0_0", "a_9_7", "b_0_0", "b_4_3"]:
		check(ResourceLoader.exists("res://battles/shanghai_1937/map/%s.webp" % f), "缺图 " + f)
	# every character shown must exist in the font
	var font: Font = load("res://assets/font_full.otf")
	for ch in FileAccess.get_file_as_string("res://battles/shanghai_1937/map.json"):
		check(ch.unicode_at(0) < 32 or font.has_char(ch.unicode_at(0)), "字体缺字 " + ch)
	print("地图测试：%d 项，%d 项没通过" % [_n, _bad])
	quit(1 if _bad else 0)
