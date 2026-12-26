extends "res://tests/feel_flow.gd"
## A line-up of one unit of each army side by side on the third battle's map (the battle with the most armies), full
## strength, by day, out in the open, the Japanese to the east. Pictures of the whole screen at four distances, and of
## each army's own cell, go to the folder in SHOTS (lineup_<zoom>.png, army_<army>_<zoom>.png), for tests/kits_flow.gd
## and for the before/after comparison. Armies that do not fight in the third battle (东北军, 保安队, 海军陆战队) are
## lent a unit of that battle for the picture (`UnitLayer.army_of`).
## Run alone: XDG_DATA_HOME=/tmp/xdg_kt SHOTS=/tmp/kt xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/kits_lineup.gd

## army -> the unit that stands for it, strongest fire first (battles/armies.json)
const LINEUP := [["german", "c87"], ["tax", "ctax"], ["central", "c1"], ["northeast", "c3"], ["hunan", "c55"],
		["guangdong", "c66"], ["guangxi", "c517"], ["sichuan", "c133"], ["local", "c57"],
		["japan_army", "j7"], ["japan_navy", "j19"]]
const ZOOMS := [0.3, 0.6, 1.0, 1.6]
var cells := {}          ## army -> its cell
var lent := {"northeast": "c3", "local": "c57", "japan_navy": "j19"}


func _lineup() -> void:
	await _open("dachang_1937")
	var st: BattleState = s.state
	s.settings.speed = 0
	await _button("start")
	if s.hud.card_open():
		await _button("card_ok")
	while st.is_night():
		st.turn += 1
	# the lent units take on their army's look (only the new code knows this)
	if "army_of" in s.units:
		for a: String in lent:
			s.units.army_of[lent[a]] = a
	# a block of open ground: two rows of seven cells, with a free row between them and around them
	var at := HexMap.NONE
	for kind: Array in [["A"], ["A", "D"], ["A", "D", "V"]]:
		for y in range(2, st.map.rows - 5, 2):
			for x in range(1, st.map.cols - 8):
				if at != HexMap.NONE:
					break
				var ok := true
				for dy in range(-1, 4):
					for dx in range(-1, 8):
						var c := Vector2i(x + dx, y + dy)
						ok = ok and st.map.has_cell(c) and st.map.terrain_key(c) in (kind if dy in [0, 2] and dx in range(0, 7) else kind + ["V", "D", "T", "Q", "R", "C", "L"])
				if ok:
					at = Vector2i(x, y)
		if at != HexMap.NONE:
			break
	_check(at != HexMap.NONE, "找到摆一排部队的空地（%s）" % at)
	var spots: Array[Vector2i] = []
	for i in 7:
		spots.append(at + Vector2i(i, 0))
	spots.append_array([at + Vector2i(0, 2), at + Vector2i(1, 2), at + Vector2i(4, 2), at + Vector2i(5, 2)])
	var keep := {}
	for e: Array in LINEUP:
		keep[e[1]] = true
	for u in st.units:          # nobody else near the line-up
		if keep.has(u.id) or not u.on_map():
			continue
		for c in spots:
			if st.map.distance(u.cell, c) <= 2:
				st.put(u, HexMap.NONE)
				break
	for i in LINEUP.size():
		var u := st.unit(LINEUP[i][1])
		st.put(u, spots[i])
		u.strength = 10
		u.full_strength = maxi(u.full_strength, 10)
		u.tired = false
		cells[LINEUP[i][0]] = spots[i]
	for c in spots:
		st.forts.erase(c)
	s._refresh()
	s.units._idle_timer.paused = true
	await _wait(0.5)


## The view centred on the line-up, at `z`.
func _look_all(z: float) -> void:
	var a: Vector2 = s.map.center(cells["german"])
	var b: Vector2 = s.map.center(cells["japan_navy"])
	var mid := (a + b) * 0.5 + Vector2(0, s.map.radius * 0.4)
	for i in 2:
		s.cam.set_view(mid + Vector2(190.0 / z, 0), z)
		await _wait(0.4)


## The army's own cell, cut out of a picture of the screen.
func _cut(img: Image, army: String, z: float) -> Image:
	var r: float = s.map.radius
	var at := _on_screen(cells[army])
	var box := Rect2(at + Vector2(-1.05 * r, -1.75 * r) * z, Vector2(2.1 * r, 2.6 * r) * z)
	box = box.intersection(Rect2(Vector2.ZERO, Vector2(img.get_size())))
	return img.get_region(Rect2i(box))


func _pictures() -> void:
	for z: float in ZOOMS:
		await _look_all(z)
		await _shot("lineup_%s" % z)
		for e: Array in LINEUP:
			if z >= 1.0:          # close up: each army in the middle of the screen
				s.cam.set_view(s.map.center(cells[e[0]]) + Vector2(190.0 / z, 0), z)
				await _wait(0.4)
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			_cut(img, e[0], z).save_png(OS.get_environment("SHOTS") + "/army_%s_%s.png" % [e[0], z])


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	await _lineup()
	await _pictures()
	print("没通过的：", bad)
	quit()
