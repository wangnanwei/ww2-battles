extends SceneTree
## The 3D sample of Luodian (scripts/ui/view3d/): the men of every unit stand on free ground, never inside a house, on a
## roof or in the water (scripts/ui/view3d/footing_3d.gd), at deployment and after moves into a town and across a creek;
## and the camps that grow where a unit holds its ground (scripts/ui/view3d/camps_3d.gd, the same stages as the 2D
## camps of scripts/ui/camps.gd): foxholes, a trench with sandbags, crates and rifles, a tent and a cooking fire with
## smoke, a second trench and a flag; the fire glows at night; traces stay when the unit leaves; a saved game brings
## them back. Real turns are played with "end turn" and the Japanese move as in the game.
## The men are counted by this test on its own (houses.json and the water of the map), so it also runs on the code from
## before the change: BEFORE=1 takes the same pictures and counts and skips what is new.
## XDG_DATA_HOME=/tmp/xdg_c3 SHOTS=/tmp/c3 timeout 1800 xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/camps3d_flow.gd

const BUCKET := 64.0

var ok := true
var times := {}
var before := OS.get_environment("BEFORE") == "1"
var _houses: Array = []                 ## each: [middle, half size, cos, sin]
var _grid: Dictionary = {}              ## Vector2i -> house numbers


func _init() -> void:
	_run.call_deferred()


func _expect(good: bool, what: String) -> void:
	if before:
		print("（改之前）", what)
		return
	ok = ok and good
	print("通过  " if good else "没通过  ", what)


func _shot(n: String) -> void:
	for i in 6:
		await process_frame
	if OS.get_environment("SHOTS") != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + n + ".png")


func _scene(file: String) -> Node:
	for i in 400:
		await process_frame
		if current_scene and current_scene.scene_file_path == file and current_scene.is_node_ready():
			break
	for i in 10:
		await process_frame
	return current_scene


func _view(v: View3D, at: Vector2, dist: float, yaw_deg: float, pitch: float) -> void:
	v.focus = at
	v.dist = dist
	v.yaw = deg_to_rad(yaw_deg)
	v.pitch = pitch
	v._place()
	for i in 80:
		await process_frame
		if not v.ground.is_loading():
			break
	for i in 4:
		await process_frame


func _frames(name_: String, n := 12) -> void:
	await process_frame
	var all: Array[float] = []
	for i in n:
		var t := Time.get_ticks_usec()
		await process_frame
		all.append((Time.get_ticks_usec() - t) / 1000.0)
	var mean := 0.0
	for x in all:
		mean += x
	mean /= all.size()
	times[name_] = [snappedf(mean, 1.0), snappedf(all.max(), 1.0)]
	print("帧时间  %s：平均 %.0f 毫秒，最慢 %.0f 毫秒" % [name_, mean, all.max()])


func _close_cards(b: BattleScreen) -> void:
	for i in 60:
		await ChoiceAnswer.answer(b)
		if b.memorial:
			b.memorial.close()
		elif b.hud.card_shown():
			b._on_button("card_ok")
		else:
			break
		await process_frame


## One real turn: "end turn", the Japanese move, the next turn's cards closed.
func _end_turn(b: BattleScreen) -> void:
	while Time.get_ticks_msec() < b._calm:
		await process_frame
	var t := b.state.turn
	b._on_button("end")
	for i in 6000:
		await process_frame
		if not b._busy and b.state.phase != BattleState.Phase.ENEMY and (b.state.turn != t or b.state.phase == BattleState.Phase.OVER):
			break
	await _close_cards(b)
	for i in 6:
		await process_frame


# ---- the test's own count of men in houses and in the water

func _load_houses() -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(Session.folder() + "/map/houses.json"))
	for h: Array in d["houses"]:
		var mid := Vector2(h[0], h[1])
		var half := Vector2(h[2], h[3]) * 0.5
		var a := float(h[4]) / 1000.0
		var k := _houses.size()
		_houses.append([mid, half, cos(a), sin(a)])
		var r := half.length()
		for gx in range(floori((mid.x - r) / BUCKET), floori((mid.x + r) / BUCKET) + 1):
			for gy in range(floori((mid.y - r) / BUCKET), floori((mid.y + r) / BUCKET) + 1):
				var g := Vector2i(gx, gy)
				if not _grid.has(g):
					_grid[g] = []
				_grid[g].append(k)


func _in_house(p: Vector2, margin := 0.0) -> bool:
	for k: int in _grid.get(Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET)), []):
		var h: Array = _houses[k]
		var d: Vector2 = p - h[0]
		var lx: float = d.x * h[2] + d.y * h[3]
		var ly: float = -d.x * h[3] + d.y * h[2]
		var half: Vector2 = h[1]
		if absf(lx) < half.x + margin and absf(ly) < half.y + margin:
			return true
	return false


## [men, in a house, touching a house wall, in the water, floating or sunk] for the units shown standing now.
func _count(v: View3D, only := "") -> Array:
	var out := [0, 0, 0, 0, 0]
	var bad := []
	for id: String in v.troops._squads:
		if only != "" and id != only:
			continue
		var s = v.troops._squads[id]
		if not s.root.visible or s.walking or s.gone:
			continue
		var o: Vector3 = s.root.position
		for m in s.men:
			if m.down:
				continue
			var p := Vector2(o.x + m.at.x, o.z + m.at.z)
			out[0] += 1
			if _in_house(p):
				out[1] += 1
				bad.append("%s房" % id)
			elif _in_house(p, 3.0):
				out[2] += 1
			if v.ground.is_water(p):
				out[3] += 1
				bad.append("%s水" % id)
			if absf(o.y + m.at.y - v.ground.height_at(p)) > 0.6:
				out[4] += 1
	if not bad.is_empty():
		var by := {}
		for x: String in bad:
			by[x] = by.get(x, 0) + 1
		print("    出问题的人：", by)
	return out


func _report(v: View3D, when: String, only := "") -> Array:
	var c := _count(v, only)
	print("人数检查 %s：%d人，在房子里%d，贴着墙（3像素内）%d，在水里%d，浮着或陷进地里%d" % [when, c[0], c[1], c[2], c[3], c[4]])
	return c


## How much of a cell is water: points over the inner part of the hex.
func _wet(b: BattleScreen, v: View3D, c: Vector2i) -> float:
	var mid := b.map.center(c)
	var R := b.map.radius * 0.7
	var n := 0
	var w := 0
	for i in range(-6, 7):
		for j in range(-6, 7):
			var p := mid + Vector2(i, j) * R / 6.0
			if p.distance_to(mid) <= R:
				n += 1
				w += 1 if v.ground.is_water(p) else 0
	return float(w) / maxi(1, n)


func _houses_in(b: BattleScreen, c: Vector2i) -> int:
	var mid := b.map.center(c)
	var n := 0
	for k in _houses.size():
		if (_houses[k][0] as Vector2).distance_to(mid) < b.map.radius * 0.8:
			n += 1
	return n


func _camps3d(v: View3D) -> Node:
	return v.get("camps") as Node


## Moves a unit to a cell with the player's order, and waits until it has walked there.
func _move(b: BattleScreen, v: View3D, u: BattleUnit, to: Vector2i) -> bool:
	b.select(u)
	for i in 3:
		await process_frame
	b._on_order(b.map.center(to))
	for i in 3:
		await process_frame
	while b._busy or v.troops.is_walking(u.id):
		await process_frame
	await _close_cards(b)
	for i in 8:
		await process_frame
	return u.cell == to


## A cell the unit can reach this turn, chosen by `score` (highest first; below 0 never).
func _pick(b: BattleScreen, u: BattleUnit, score: Callable) -> Vector2i:
	var r: Dictionary = b.state.reach(u)
	var best := HexMap.NONE
	var top := -1.0
	var cs := r.keys()
	cs.sort()
	for c: Vector2i in cs:
		if c == u.cell or not b.state.can_stop(r, c):
			continue
		var k: float = score.call(c)
		if k > top:
			top = k
			best = c
	return best


func _run() -> void:
	for f in ["saves/luodian_manual.json", "saves/luodian_auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	Session.battle = "luodian_1937"
	change_scene_to_file(Session.MENU)
	var m := await _scene(Session.MENU)
	m._open(m._choice_page())
	m._buttons["three_d"].pressed.emit()
	var b: BattleScreen = await _scene(Session.FIGHT)
	var v: View3D = null
	for c in b.get_children():
		if c is View3D:
			v = c
	for i in 600:
		await process_frame
		if v.on and v.built:
			break
	_load_houses()
	var st := b.state
	st.rng.seed = 1937          # the same Japanese moves in the run before and after the change
	b.settings.speed = 2
	var town: Vector2i = b.map.place("luodian")["cell"]
	# ---- deployment: every unit's men
	var c0 := _report(v, "部署时")
	if not before:
		_expect(c0[1] == 0 and c0[3] == 0, "部署时：没有人站在房子里或水里（%d人里，房子%d，水%d）" % [c0[0], c0[1], c0[3]])
		_expect(c0[4] == 0, "部署时：每个人都踩在地上（浮着或陷进地里的%d）" % c0[4])
	# the views: a squad in Luodian among the houses, a squad by a creek
	var in_town: BattleUnit = st.unit_at(town)
	print("罗店镇里的部队：", in_town.name if in_town else "无", "，这格房子%d座" % _houses_in(b, town))
	var wet_u: BattleUnit = null
	var wet := 0.0
	for u in st.units:
		if u.on_map() and u.kind == "infantry" and u.side == "CN":
			var w := _wet(b, v, u.cell)
			if w > wet and w < 0.6:
				wet = w
				wet_u = u
	print("河浜边的部队：%s（格子里%.0f%%是水）" % [wet_u.name if wet_u else "无", wet * 100.0])
	var tm := b.map.center(town)
	await _view(v, tm, 1600, 0, 52)
	await _frames("中（几个格子），部署")
	await _view(v, tm + Vector2(20, 30), 430, 25, 38)
	await _frames("近（看清人），部署")
	await _shot("c3_a_town_close")
	await _view(v, tm + Vector2(-40, 10), 380, -60, 30)
	await _shot("c3_b_town_low")
	if wet_u:
		await _view(v, b.map.center(wet_u.cell), 450, 15, 38)
		await _shot("c3_c_creek_close")
	# ---- real turns: nobody moves; the units hold their ground
	await _close_cards(b)
	b._on_button("start")
	for i in 10:
		await process_frame
	await _close_cards(b)
	_expect(st.phase == BattleState.Phase.PLAY, "开始战役")
	var start_cells := {}
	for u in st.units:
		if u.on_map():
			start_cells[u.id] = u.cell
	var held_u: BattleUnit = null
	var cam3: Node = null
	for turn in 6:
		await _end_turn(b)
		var c := _report(v, "第%d回合（%s）" % [st.turn, "夜" if st.is_night() else "昼"])
		if not before:
			_expect(c[1] == 0 and c[3] == 0, "第%d回合：没有人在房子里或水里" % st.turn)
		# the unit that has held longest, furthest from the Japanese: the camp to look at
		if held_u == null or held_u.cell != start_cells.get(held_u.id, HexMap.NONE) or held_u.strength <= 0:
			held_u = null
			var far := -1
			for u in st.side_units("CN"):
				if u.on_map() and u.strength > 0 and start_cells.get(u.id, HexMap.NONE) == u.cell and u.cell != town:
					var dmin := 99
					for e in st.side_units("JP"):
						if e.on_map():
							dmin = mini(dmin, b.map.distance(e.cell, u.cell))
					if dmin > far and dmin < 99:
						far = dmin
						held_u = u
		if held_u == null:
			continue
		var hm := b.map.center(held_u.cell)
		cam3 = _camps3d(v)
		if cam3:
			var lv: int = cam3.level_at(held_u.cell)
			var want: int = [1, 2, 3, 3, 4, 4][turn]
			_expect(lv == _level2d(b, held_u.cell) and lv >= want, "第%d回合：“%s”守了%d个回合，3D营地是第%d级（至少%d，2D是%d）" % [st.turn, held_u.name, turn + 1, lv, want, _level2d(b, held_u.cell)])
		if turn == 1:
			# the unit with the most water in its cell, and the one with the most houses: close views of both
			var wu: BattleUnit = null
			var hu: BattleUnit = null
			var bw := 0.0
			var bh := 0
			for u in st.side_units("CN"):
				if u.on_map() and u.strength > 0:
					var w := _wet(b, v, u.cell)
					if w > bw and w < 0.6:
						bw = w
						wu = u
					var hh := _houses_in(b, u.cell)
					if hh > bh and u.cell != town:
						bh = hh
						hu = u
			if wu:
				print("第%d回合 河浜边：%s（%.0f%%是水）" % [st.turn, wu.name, bw * 100.0])
				_report(v, "  " + wu.name, wu.id)
				await _view(v, b.map.center(wu.cell), 450, 15, 38)
				await _shot("c3_c2_creek_t3")
			if hu:
				print("第%d回合 房子多的格子：%s（%d座）" % [st.turn, hu.name, bh])
				_report(v, "  " + hu.name, hu.id)
				await _view(v, b.map.center(hu.cell), 450, -15, 38)
				await _shot("c3_c3_houses_t3")
		if turn == 2:
			await _view(v, hm, 520, 20, 40)
			await _shot("c3_d_held3_night")
		elif turn == 3:
			await _view(v, hm, 520, 20, 40)
			await _shot("c3_e_held4_day")
			if cam3:
				_expect(cam3.smokes() > 0, "白天炊烟在冒（%d股）" % cam3.smokes())
		elif turn == 4:
			await _view(v, hm, 520, 20, 40)
			await _shot("c3_f_held5_night")
			if cam3:
				_expect(cam3.glows() > 0, "夜里营火发光（%d处）" % cam3.glows())
			await _view(v, hm, 300, 35, 30)
			await _shot("c3_g_night_fire_close")
		elif turn == 5:
			await _view(v, hm, 520, 20, 40)
			await _frames("近，营地")
			await _shot("c3_h_held6_day")
			await _view(v, hm, 1600, 0, 52)
			await _frames("中，营地")
			await _view(v, hm, 340, 200, 32)
			await _shot("c3_i_camp_rear")
	if cam3:
		print("3D营地：", cam3.summary())
		_expect(cam3.summary()["camps"] == b.camps.camps().size(), "3D营地和2D营地一样多（%d）" % b.camps.camps().size())
	# ---- moves: into a town cell, and onto / across a creek
	var mover: BattleUnit = null
	var to := HexMap.NONE
	for u in st.side_units("CN"):
		if mover == null and u.on_map() and not u.acted and u != held_u:
			var c := _pick(b, u, func(c: Vector2i) -> float: return (100.0 if b.map.terrain_key(c) == "T" else 0.0) + _houses_in(b, c) if _houses_in(b, c) >= 6 else -1.0)
			if c != HexMap.NONE:
				mover = u
				to = c
	if mover:
		var moved := await _move(b, v, mover, to)
		print("走进集镇或村子：%s → %s，%s，这格房子%d座" % [mover.name, to, "到了" if moved else "没走成", _houses_in(b, to)])
		var c := _report(v, "走进房子多的格子以后", mover.id)
		_expect(moved and c[1] == 0 and c[3] == 0 and c[0] > 0, "“%s”走进房子多的格子（%s）：%d人，房子里%d，水里%d" % [mover.name, b.map.terrain_key(to), c[0], c[1], c[3]])
		await _view(v, b.map.center(mover.cell) + Vector2(10, 20), 430, 30, 36)
		await _shot("c3_j_moved_town")
	else:
		print("这一回合没有能走进集镇的部队")
	var swimmer: BattleUnit = null
	var to2 := HexMap.NONE
	for u in st.side_units("CN"):
		if swimmer == null and u.on_map() and not u.acted and u != held_u and u != mover:
			var c := _pick(b, u, func(c: Vector2i) -> float: return _wet(b, v, c) if _wet(b, v, c) < 0.6 else -1.0)
			if c != HexMap.NONE and _wet(b, v, c) > 0.04:
				swimmer = u
				to2 = c
	if swimmer:
		var moved := await _move(b, v, swimmer, to2)
		print("过河浜：%s → %s，%s，格子里%.0f%%是水" % [swimmer.name, to2, "到了" if moved else "没走成", _wet(b, v, to2) * 100.0])
		var c := _report(v, "过河浜以后", swimmer.id)
		_expect(moved and c[1] == 0 and c[3] == 0 and c[0] > 0, "“%s”走到河浜边：%d人，房子里%d，水里%d" % [swimmer.name, c[0], c[1], c[3]])
		await _view(v, b.map.center(swimmer.cell), 450, -20, 36)
		await _shot("c3_k_moved_creek")
	var call := _report(v, "走完以后，全部部队")
	_expect(call[1] == 0 and call[3] == 0 and call[4] == 0, "走完以后：全部%d人，房子里%d，水里%d，浮着陷着%d" % [call[0], call[1], call[3], call[4]])
	# ---- the held unit leaves: what was dug stays
	if held_u and held_u.on_map() and not held_u.acted:
		var was := held_u.cell
		var away := _pick(b, held_u, func(c: Vector2i) -> float: return 1.0 if b.state.unit_at(c) == null and b.map.distance(c, was) == 1 else -1.0)
		if away != HexMap.NONE:
			await _move(b, v, held_u, away)
			await _end_turn(b)
			await _view(v, b.map.center(was), 480, 20, 40)
			await _shot("c3_l_left_traces")
			if cam3:
				var k: Dictionary = cam3.camp_at(was)
				_expect(not k.is_empty() and k["left"], "部队走了，留下痕迹：%s" % [k])
				var k2: Dictionary = cam3.camp_at(held_u.cell) if held_u.on_map() else {}
				print("走了以后：“%s”在%s（走到的是%s），兵力%d，2D营地%d级" % [held_u.name, held_u.cell, away, held_u.strength, _level2d(b, held_u.cell)])
				if held_u.on_map() and held_u.cell == away:
					_expect(k2.get("level", 0) == _level2d(b, away) and k2.get("level", 0) >= 1, "新位置上守了一个回合，就有营地（和2D一样）：%s" % [k2])
				else:
					_expect(k2.get("level", 0) == _level2d(b, held_u.cell), "部队又被打退了：3D营地和2D一样（%d级）" % k2.get("level", 0))
	# ---- saved and read again: the same camps
	if cam3:
		var was_sum: Dictionary = cam3.summary()
		_expect(b._save("manual"), "存档")
		b._load(Session.save_name("manual"), "")
		for i in 20:
			await process_frame
		_expect(JSON.stringify(cam3.summary()) == JSON.stringify(was_sum), "读档以后3D营地一样：%s" % [cam3.summary()])
		var cr := _report(v, "读档以后")
		_expect(cr[1] == 0 and cr[3] == 0, "读档以后也没有人在房子里或水里")
	# ---- a work of the rules: dug in at once
	if cam3:
		var fu: BattleUnit = null
		for u in st.side_units("CN"):
			if fu == null and u.on_map() and u.strength > 0 and cam3.level_at(u.cell) < 2 and st.fort_for(u.cell, "CN").is_empty():
				fu = u
		if fu:
			st.forts[fu.cell] = {"hp": 6, "max": 6, "side": "CN", "kind": "barricade", "name": "战壕"}
			b._refresh()
			for i in 6:
				await process_frame
			_expect(cam3.level_at(fu.cell) >= 2, "修了工事的格子马上有战壕和沙袋（%d级）" % cam3.level_at(fu.cell))
			await _view(v, b.map.center(fu.cell), 480, 20, 40)
			await _shot("c3_m_works")
			st.forts.erase(fu.cell)
			b._refresh()
	print("帧时间（软件绘图，只能互相比较）：", times)
	for f in ["saves/luodian_manual.json", "saves/luodian_auto.json", "settings.cfg"]:
		DirAccess.remove_absolute("user://" + f)
	print("3D营地和站位测试：", "改之前的样子拍完了" if before else ("全部通过" if ok else "有没通过的"))
	SoundDesk.of(self).quit()


func _level2d(b: BattleScreen, c: Vector2i) -> int:
	for k: Dictionary in b.camps.camps():
		if Vector2i(k["cell"][0], k["cell"][1]) == c:
			return k["level"]
	return 0
