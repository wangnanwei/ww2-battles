extends Node2D
## Style sample: shows each weapon firing in turn, then all together.

var fx := Fx.new()
var cam := Camera2D.new()
var font: Font = preload("res://assets/font.otf")
var caption := Label.new()
var _shake := 0.0
var _ship_base := 0.0
var cn_inf: Piece
var jp_inf: Piece
var tank: Piece
var car: Piece
var how: Array[Piece] = []
var ship: Piece
var hq: Sprite2D


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("2c4148"))
	fx.set_meta("font", font)
	var bg := Sprite2D.new()
	bg.texture = load("res://assets/field.png")
	bg.centered = false
	bg.scale = Vector2(0.5, 0.5)
	add_child(bg)
	add_child(fx)   # _ready builds the layers
	add_child(fx.ground)
	hq = Sprite2D.new()
	hq.texture = load("res://assets/hq.png")
	hq.scale = Vector2.ONE * 0.355
	hq.position = Vector2(1668, 238)
	add_child(hq)

	cn_inf = _piece(Piece.CN, "527团", 215, 1, Vector2(560, 372))
	cn_inf.add_art("units/cn_rifle", 118, 44, -10)
	cn_inf.add_art("units/cn_rifle", 118, -34, 0)
	cn_inf.add_art("units/cn_kneel", 118, 10, 13)
	jp_inf = _piece(Piece.JP, "陆战第3大队", 215, -1, Vector2(1310, 372))
	jp_inf.add_art("units/jp_rifle", 118, 38, -10)
	jp_inf.add_art("units/jp_rifle", 118, -38, 0)
	jp_inf.add_art("units/jp_kneel", 118, 2, 13)
	jp_inf.add_art("sandbags", 44, 58, 24)
	tank = _piece(Piece.CN, "战车第1连", 250, 1, Vector2(470, 628))
	tank.add_gun("units/cn_tank_gun", 3, 0.7, Vector2(6, 8), Vector2(31, -73), 0.0)
	tank.add_art("units/cn_tank", 112, 0, 10)
	car = _piece(Piece.JP, "装甲车队", 240, -1, Vector2(1300, 628))
	car.add_gun("units/jp_car_gun", 3, 0.66, Vector2(6, 7), Vector2(27, -77), 0.0)
	car.add_art("units/jp_car", 110, 0, 10)
	for i in 2:
		var h := _piece(Piece.CN, "重炮10团" if i == 0 else "重炮8团", 230, 1, Vector2(200, 205 + i * 222))
		h.add_gun("units/cn_howitzer_gun", 3, 0.62, Vector2(44, 22), Vector2(34, -43), -0.6)
		h.add_art("units/cn_howitzer", 112, 6, 10)
		h.add_art("units/cn_crew", 100, -40, 14)
		how.append(h)
	ship = Piece.new()
	ship.show_plate = false
	ship.flag_at = Vector2(352, -58)
	ship.flag_size = 48
	ship.pole = 62
	ship.setup(Piece.JP, "出云号", 300, -1)
	ship.set_meta("font", font)
	ship.position = Vector2(1120, 968)
	add_child(ship)
	for x: float in [284.0, -275.0]:
		for j in 2:
			ship.add_gun("units/jp_naval_gun", 2, 0.86, Vector2(2, 6), Vector2(x - j * 7, -70 - j * 6), -0.5 if x > 0 else -0.72)
	ship.add_art("units/jp_izumo", 182, 0, 12)
	_ship_base = ship.position.y
	var hq_flag := Piece.new()
	hq_flag.show_plate = false
	hq_flag.set_meta("font", font)
	hq_flag.flag_at = Vector2.ZERO
	hq_flag.pole = 62
	hq_flag.flag_size = 52
	hq_flag.setup(Piece.JP, "", 0, 1)
	hq_flag.position = Vector2(1655, 128)
	hq_flag.set_meta("no_tag", true)
	add_child(hq_flag)

	fx.shake.connect(func(a: float) -> void: _shake = maxf(_shake, a * 0.6))
	move_child(fx, -1)
	cam.position = Vector2(960, 540)
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = 1920
	cam.limit_bottom = 1140
	add_child(cam)
	var ui := CanvasLayer.new()
	add_child(ui)
	var grade := ColorRect.new()   # overcast colour grade, vignette, fine grain
	grade.size = Vector2(1920, 1080)
	grade.material = ShaderMaterial.new()
	grade.material.shader = load("res://scripts/grade.gdshader")
	ui.add_child(grade)
	var bar := ColorRect.new()
	bar.color = Color(0.06, 0.055, 0.05, 0.92)
	bar.position = Vector2(0, 996)
	bar.size = Vector2(1920, 84)
	ui.add_child(bar)
	caption.add_theme_font_override("font", font)
	caption.add_theme_font_size_override("font_size", 34)
	caption.add_theme_color_override("font_color", Color("d9d1bd"))
	caption.position = Vector2(60, 1013)
	ui.add_child(caption)
	var note := Label.new()
	note.text = "效果样片，街道和位置为示意"
	note.add_theme_font_override("font", font)
	note.add_theme_font_size_override("font_size", 24)
	note.add_theme_color_override("font_color", Color("8d8573"))
	note.position = Vector2(1540, 1020)
	ui.add_child(note)
	_run()


func _piece(side: Color, label: String, w: float, facing: float, pos: Vector2) -> Piece:
	var p := Piece.new()
	p.set_meta("font", font)
	p.setup(side, label, w, facing)
	p.position = pos
	add_child(p)
	return p


func _process(dt: float) -> void:
	_shake = maxf(0.0, _shake - dt * maxf(14.0, _shake * 5.0))
	cam.offset = Vector2(fx.rng.randf_range(-1, 1), fx.rng.randf_range(-1, 1)) * _shake
	ship.position.y = _ship_base + sin(Time.get_ticks_msec() * 0.0013) * 2.0


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func look(pos: Vector2, zoom: float, time := 0.9) -> void:
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(cam, "position", pos, time)
	t.tween_property(cam, "zoom", Vector2.ONE * zoom, time)


func rifles(p: Piece, foe: Piece, shots: int, gap: float) -> void:
	# muzzle points of the three figures, mirrored by facing
	var m := [Vector2(14, -88), Vector2(92, -98), Vector2(58, -62)] if p == cn_inf else [Vector2(20, -88), Vector2(96, -98), Vector2(60, -62)]
	for i in shots:
		var a: Vector2 = p.position + m[i % 3] * Vector2(p.facing, 1)
		var b := foe.position + Vector2(fx.rng.randf_range(-70, 70), fx.rng.randf_range(-70, 22))
		fx.muzzle(a, (b - a).normalized(), 24, 2)
		fx.tracer(a, b)
		fx.sound("rifle1" if i % 2 == 0 else "rifle2", -9)
		p.kick(-1, 0, 2.5)
		await wait(gap * fx.rng.randf_range(0.7, 1.3))


func burst(p: Piece, foe: Vector2, shots: int, armor := false) -> void:
	for i in shots:
		var a := p.muzzle()
		var b := foe + Vector2(fx.rng.randf_range(-26, 26), fx.rng.randf_range(-24, 24))
		fx.muzzle(a, (b - a).normalized(), 24, 1)
		fx.tracer(a, b, 1.0, armor)
		fx.sound("mg", -10)
		p.kick(0, 4, 1)
		await wait(0.085)


func tank_shot(target: Piece, dmg: int) -> void:
	var a := tank.muzzle()
	fx.muzzle(a, Vector2.RIGHT, 78, 8)
	fx.sound("tank", -3)
	fx.shake.emit(6.0)
	tank.kick(0, 15, 11)
	var b := target.position + Vector2(-58, -48)
	fx.shell(a, b, 0.2, 0.0, 6, func() -> void:
		fx.explosion(b, 52, Color(0.36, 0.33, 0.26), false)
		fx.sound("explosion", -7, 1.3)
		target.kick(-1, 0, -9)
		target.hit(dmg)
		fx.number(target.position + Vector2(0, -130), "-%d" % dmg))


func howitzer_shot(i: int, to: Vector2, done := Callable()) -> void:
	var h := how[i]
	var a := h.muzzle()
	fx.muzzle(a, h.gun_dir(), 118, 11)
	fx.sound("howitzer", -1)
	fx.shake.emit(9.0)
	h.kick(0, 30, 13)
	fx.shell(a, to, 1.45, 330, 9, func() -> void:
		fx.explosion(to, 92)
		fx.sound("explosion", -1)
		if done.is_valid(): done.call())


func naval_salvo(targets: Array[Vector2]) -> void:
	for i in 4:
		var a := ship.muzzle(i)
		var to := targets[i % targets.size()] + Vector2(fx.rng.randf_range(-26, 26), fx.rng.randf_range(-14, 14))
		fx.muzzle(a, ship.gun_dir(i), 150, 9)
		ship.kick(i, 22, 7)
		if i % 2 == 0: fx.sound("naval", -1)
		fx.shake.emit(12.0)
		var water := to.y > 790
		fx.shell(a, to, 1.25, 300, 10, func() -> void:
			if water:
				fx.splash(to, 74)
				fx.sound("splash", -3)
			else:
				fx.explosion(to, 98)
				fx.sound("explosion", 0, 0.9))
		await wait(0.13)


func say(text: String) -> void:
	caption.text = text


func _run() -> void:
	say("中国军队与日军部队")
	await wait(2.0)
	say("步兵：步枪和机枪")
	look(Vector2(935, 330), 1.7)
	await wait(1.0)
	rifles(cn_inf, jp_inf, 15, 0.17)
	await wait(0.6)
	rifles(jp_inf, cn_inf, 12, 0.18)
	await wait(2.3)
	jp_inf.hit(2)
	fx.number(jp_inf.position + Vector2(0, -135), "-2")
	cn_inf.hit(1)
	fx.number(cn_inf.position + Vector2(0, -135), "-1")
	await wait(0.9)

	say("战车：前进、停下、开炮")
	look(Vector2(820, 560), 1.55)
	fx.sound("engine", -9)
	var mv := create_tween().set_trans(Tween.TRANS_SINE)
	mv.tween_property(tank, "position:x", 640.0, 1.6)
	for i in 14:
		fx.puff(tank.position + Vector2(-95, 6), Vector2(-26, -10), 6, 28, 0.8, Color(0.5, 0.45, 0.36, 0.5))
		await wait(0.115)
	burst(car, tank.position + Vector2(60, -55), 12, true)
	await wait(1.1)
	tank_shot(car, 3)
	await wait(1.25)
	tank_shot(car, 3)
	await wait(1.6)

	say("150毫米重炮：弧线弹道，轰击钢筋水泥据点")
	look(Vector2(470, 300), 1.55, 0.8)
	await wait(1.0)
	howitzer_shot(0, Vector2(1590, 262))
	await wait(0.42)
	howitzer_shot(1, Vector2(1690, 200), func() -> void: hq.texture = load("res://assets/hq_hit.png"))
	fx.sound("whistle", -7)
	await wait(0.12)
	look(Vector2(1500, 300), 1.5, 0.85)
	await wait(1.25)
	fx.number(Vector2(1520, 112), "工事 -4")
	fx.burn(Vector2(1610, 200), 9.0)
	await wait(1.7)

	say("军舰：出云号舰炮齐射")
	look(Vector2(1090, 880), 1.45, 0.9)
	await wait(1.2)
	naval_salvo([Vector2(520, 560), Vector2(640, 690), Vector2(560, 860), Vector2(700, 600)])
	await wait(0.62)
	look(Vector2(690, 640), 1.35, 0.7)
	await wait(1.1)
	tank.hit(3)
	fx.number(tank.position + Vector2(0, -140), "-3")
	await wait(1.7)

	say("地雷：装甲车触雷后起火")
	look(Vector2(1190, 560), 1.6, 0.8)
	fx.sound("engine", -9, 1.2)
	var cv := create_tween()
	cv.tween_property(car, "position:x", 1130.0, 1.15)
	await wait(1.15)
	fx.explosion(car.position + Vector2(-60, 4), 78)
	fx.sound("explosion", 0)
	car.kick(-1, 0, -16)
	car.hit(3)
	fx.number(car.position + Vector2(0, -140), "-3")
	fx.burn(car.position + Vector2(20, -62), 9.0)
	await wait(2.3)

	say("综合效果")
	look(Vector2(960, 540), 1.0, 1.0)
	await wait(0.8)
	rifles(cn_inf, jp_inf, 26, 0.14)
	rifles(jp_inf, cn_inf, 24, 0.15)
	howitzer_shot(0, Vector2(1420, 420))
	await wait(0.5)
	naval_salvo([Vector2(300, 560), Vector2(420, 700), Vector2(250, 850), Vector2(760, 640)])
	await wait(0.5)
	howitzer_shot(1, Vector2(1600, 330))
	await wait(0.7)
	tank_shot(jp_inf, 2)
	await wait(3.4)
	get_tree().quit()
