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
	_shanghai(_grid("shanghai_1937", 31, 29))
	_luodian(_grid("luodian_1937", 31, 30))
	_dachang(_grid("dachang_1937", 31, 36))
	print("地图测试：%d 项，%d 项没通过" % [_n, _bad])
	quit(1 if _bad else 0)


## What holds for the map of every battle.
func _grid(battle: String, cols: int, rows: int) -> HexMap:
	var folder := "res://battles/" + battle
	var m := HexMap.load_file(folder + "/map.json")
	check(m.cols == cols and m.rows == rows and m._terrain.size() == rows, "%s：%d列%d行" % [battle, cols, rows])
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
	var cells := {}
	for p in m.places:
		check(m.cell_at(p["pos"]) == p["cell"], "地点格子不对 " + p["name"])
		check(p["note"] != "" and p["tag"] in ["史实", "推定", "玩法", "待核实"], "地点说明和标注 " + p["name"])
		if p["level"] == 1:
			check(not cells.has(p["cell"]), "两个地点挤在一格 " + p["name"])
			cells[p["cell"]] = true
	# the pictures cover the whole map
	for tag: String in ["a", "b"]:
		var k := 1024.0 if tag == "a" else 2048.0
		for j in ceili(m.size.y / k):
			for i in ceili(m.size.x / k):
				check(ResourceLoader.exists("%s/map/%s_%d_%d.webp" % [folder, tag, i, j]), "缺图 %s_%d_%d" % [tag, i, j])
	# every character shown must exist in the font
	var font: Font = load("res://assets/font_full.otf")
	for f in DirAccess.get_files_at(folder):
		if f.ends_with(".json"):
			for ch in FileAccess.get_file_as_string(folder + "/" + f):
				check(ch.unicode_at(0) < 32 or ch == "　" or font.has_char(ch.unicode_at(0)), "字体缺字 %s（%s）" % [ch, f])
	return m


func _shanghai(m: HexMap) -> void:
	# every place the design document asks for
	for id in ["huangpu", "suzhou", "north", "bazi", "chizhi", "aiguo", "hq", "park", "huishan", "gongda", "hujiang", "jiangwan", "british", "french", "izumo"]:
		var p := m.place(id)
		check(not p.is_empty(), "缺地点 " + id)
		check(m.cell_at(p["pos"]) == p["cell"], "地点格子不对 " + id)
	# infantry can fight its way to every objective, and cannot cross the river or enter the foreign zone
	var reach := m.connected(m.place("north")["cell"], HexMap.Mover.INFANTRY)
	for id in ["bazi", "chizhi", "aiguo", "hq", "park", "huishan", "gongda", "hujiang", "jiangwan"]:
		check(reach.has(m.place(id)["cell"]), "步兵走不到 " + id)
	for id in ["pudong", "british", "french", "izumo", "huangpu"]:
		check(not reach.has(m.place(id)["cell"]), "步兵不该走到 " + id)
	for id in ["british", "french"]:
		check(not m.can_shell(m.place(id)["cell"]), "不该能炮击 " + id)
	check(not m.can_enter(m.place("hq")["cell"], HexMap.Mover.VEHICLE), "战车不能进大楼")


func _luodian(m: HexMap) -> void:
	for id in ["luodian", "chuanshazhen", "chuanshakou", "xiaochuansha", "shidongkou", "yuepu", "xinzhen", "shixianggong", "zhujiazhai", "panzhai", "mengzhai", "lujiazhai", "nantangkou", "yangtze"]:
		check(not m.place(id).is_empty(), "缺地点 " + id)
	check(m.center(m.place("luodian")["cell"]).distance_to(m.place("luodian")["pos"]) < 20.0, "罗店在一格的正中")
	var town: Vector2i = m.place("luodian")["cell"]
	var reach := m.connected(town, HexMap.Mover.INFANTRY)
	var land := 0
	var count := {}
	for y in m.rows:
		for x in m.cols:
			var k := m.terrain_key(Vector2i(x, y))
			count[k] = count.get(k, 0) + 1
			if k != "W":
				land += 1
				check(reach.has(Vector2i(x, y)), "步兵走不到 %s" % Vector2i(x, y))
	check(count.keys().all(func(k: String) -> bool: return k in "RDACVTBW"), "没有别的地形 %s" % [count.keys()])
	check(count["V"] * 100 / land in range(15, 26), "村庄占陆地 %d%%" % (count["V"] * 100 / land))
	# roads lead without a gap from every way in to the town, and the country road from the landing place
	for id in ["to_liuhe", "to_jiading", "to_liuhang"]:
		check(_joined(m, m.place(id)["cell"], town, "RT"), "公路接到罗店：" + m.place(id)["name"])
	for id in ["chuanshazhen", "yuepu"]:
		check(_joined(m, m.place(id)["cell"], town, "RDTV"), "大路接到罗店：" + m.place(id)["name"])
	check(m.water_distance(town) > 8 and m.water_distance(m.place("chuanshakou")["cell"]) == 1, "舰炮只从长江算距离，内河不算")
	check(m.types["U"]["cover"] == 40 and HexMap.TERRAIN["A"]["vehicle"] == 3 and m.types["A"]["vehicle"] == 0, "罗店的地形数值不影响第一版")


func _dachang(m: HexMap) -> void:
	for id in ["dachang", "tangqiao", "jijiaqiao", "chenjiahang", "dunwusi", "gejiapailou", "miaohang", "jiangwan", "zhenru", "beixinjing", "beixinjingqiao", "zhongshanqiao", "beizhan", "zhabei", "sihang", "british"]:
		check(not m.place(id).is_empty(), "缺地点 " + id)
	var count := {}
	for y in m.rows:
		for x in m.cols:
			var k := m.terrain_key(Vector2i(x, y))
			count[k] = count.get(k, 0) + 1
	check(count.keys().all(func(k: String) -> bool: return k in "RDQACVTLWX"), "没有别的地形 %s" % [count.keys()])
	var town: Vector2i = m.place("dachang")["cell"]
	# roads, over the bridges, lead from the north to the town and on across the Suzhou Creek
	for id in ["to_liuhang", "to_nanxiang", "zhenru", "jiangwan", "beixinjing", "zhongshanqiao"]:
		check(_joined(m, m.place(id)["cell"], town, "RQT"), "公路接到大场：" + m.place(id)["name"])
	# the only ways over the Suzhou Creek are its bridges
	check(_joined(m, town, m.place("beixinjing")["cell"], "RDQACVTL"), "过桥能到苏州河南岸")
	check(not _joined(m, town, m.place("beixinjing")["cell"], "RDACVTL"), "不过桥到不了苏州河南岸")
	check(_joined(m, town, m.place("to_liuhang")["cell"], "RDACVTL"), "蕰藻浜上游可以慢慢蹚过去")
	for id in ["beizhan", "zhabei", "sihang"]:
		check(m.terrain_key(m.place(id)["cell"]) == "L", "在街区里：" + m.place(id)["name"])
	check(not m.can_shell(m.place("british")["cell"]) and not m.can_enter(m.place("british")["cell"], HexMap.Mover.INFANTRY), "租界不能进，也不能炮击")
	check(not m.can_enter(m.place("gejiapailou")["cell"], HexMap.Mover.VEHICLE), "战车离不开公路和大路")


## Is there a way from a to b over these kinds of terrain only?
func _joined(m: HexMap, a: Vector2i, b: Vector2i, kinds: String) -> bool:
	var seen := {a: true}
	var queue: Array[Vector2i] = [a]
	while not queue.is_empty():
		for n in m.neighbors(queue.pop_back()):
			if not seen.has(n) and m.terrain_key(n) in kinds:
				seen[n] = true
				queue.append(n)
	return seen.has(b)
