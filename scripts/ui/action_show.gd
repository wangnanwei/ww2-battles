class_name ActionShow
extends Node2D
## Plays the events that the rules return: walking, firing, shells, mines. Uses the approved sample's fx.gd.
## No single action lasts more than three seconds.

const MARKS := 120             ## scorch marks kept on the map
const S := UnitLayer.SCALE     ## effects are drawn at the size they have in the sample
const ROOM := {"small": 8, "engine": 1, "heavy": 4}        ## sounds of each kind that are heard at the same time

var state: BattleState
var layer: UnitLayer
var cam: MapCamera
var settings: GameSettings
var fx := Fx.new()
var redraw: Callable
var over: MapOverlay
var losses: LossText
var skip := false              ## leave out the rest of the enemy's turn
var _shake := 0.0
var _playing := false
var _burnt := Node2D.new()     ## scorch marks of earlier actions


func setup(p_state: BattleState, p_layer: UnitLayer, p_cam: MapCamera, p_settings: GameSettings, font: Font, under: Node2D) -> void:
	state = p_state
	layer = p_layer
	cam = p_cam
	settings = p_settings
	fx.set_meta("font", font)
	fx.child_entered_tree.connect(func(n: Node) -> void:
		if n is AudioStreamPlayer:
			n.bus = "Fx"
			_make_room(n))
	losses = LossText.new(over)
	fx.scale = Vector2(S, S)
	add_child(fx)
	_burnt.scale = Vector2(S, S)
	under.add_child(_burnt)
	fx.ground.scale = Vector2(S, S)
	under.add_child(fx.ground)
	fx.shake.connect(func(a: float) -> void:
		if settings.shake:
			_shake = maxf(_shake, a * 0.45))
	apply_settings()


func apply_settings() -> void:
	fx._layers[2].modulate.a = 1.0 if settings.flashes else 0.3
	SoundDesk.apply(settings)


func _process(dt: float) -> void:
	_shake = maxf(0.0, _shake - dt * maxf(14.0, _shake * 5.0))
	cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake / cam.zoom.x
	if fx.is_processing() and not _playing and fx._solid.is_empty() and fx._light.is_empty() and fx._shots.is_empty():
		_rest()


## Nothing moves any more: the effects stop being painted in every frame. Each scorch mark gets a node of its own,
## so that it is painted once and the engine leaves it out when it is not in view.
func _rest() -> void:
	fx.set_process(false)
	for m in fx._marks:
		var n := Node2D.new()
		n.draw.connect(_paint_mark.bind(n, m))
		_burnt.add_child(n)
	fx._marks.clear()
	fx.ground.queue_redraw()
	for i in _burnt.get_child_count() - MARKS:
		_burnt.get_child(i).queue_free()


func _paint_mark(n: Node2D, m: Dictionary) -> void:
	var all := fx._marks
	fx._marks = [m]
	fx._paint_marks(n)
	fx._marks = all


func off() -> bool:
	return skip or settings.speed == 2


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## Keeps the sounds from piling up, above all when the fights are shown faster: the oldest ones, by then only
## an echo, are faded out.
func _make_room(p: AudioStreamPlayer) -> void:
	var kind := _kind(p)
	var most: int = ROOM[kind]
	var others: Array[AudioStreamPlayer] = []
	for c in fx.get_children():
		if c is AudioStreamPlayer and c != p and not c.has_meta("leaving") and _kind(c) == kind:
			others.append(c)
	while others.size() >= most:
		var old: AudioStreamPlayer = others.pop_front()
		old.set_meta("leaving", true)
		var t := old.create_tween().set_ignore_time_scale()
		t.tween_property(old, "volume_db", old.volume_db - 40.0, 0.12)
		t.tween_callback(old.queue_free)


func _kind(p: AudioStreamPlayer) -> String:
	var s := p.stream.resource_path.get_file().get_basename()
	return "small" if s in ["rifle1", "rifle2", "mg", "ping"] else "engine" if s == "engine" else "heavy"


## Brings the place into view during the enemy's turn.
func _look(c: Vector2i) -> void:
	var at := state.map.center(c)
	var v := cam.visible_rect()
	var free := Rect2(v.position, v.size - Vector2(cam.panel / cam.zoom.x, 0)).grow(-260.0)
	if cam.zoom.x < 0.4 or not free.has_point(at):
		cam.fly_to(at, maxf(cam.zoom.x, 0.45))
		await _wait(0.75)


func play(e: Dictionary, follow := false) -> void:
	if e.is_empty():
		return
	if off():
		layer.refresh()
		redraw.call()
		return
	_playing = true
	fx.set_process(true)
	_hold(e)
	Engine.time_scale = 2.5 if settings.speed == 1 else 1.0
	if follow:
		await _look((e["path"] as Array)[-1] if e["k"] == "move" else e["at"])
	if e.has("tactic"):
		await _tactic(e)
	match e["k"]:
		"move":
			await _walk(e)
		"attack":
			SoundDesk.of(get_tree()).hush()
			await _fight(e)
		"guns", "ships", "battery":
			SoundDesk.of(get_tree()).hush()
			await _shells(e)
		"air":
			SoundDesk.of(get_tree()).hush()
			await _bombs(e)
		"push":
			SoundDesk.of(get_tree()).hush()
			for i in 5:
				fx.sound("howitzer", -5 - i, 1.0)
				fx.shake.emit(5.0)
				await _wait(0.28)
		"blow":
			SoundDesk.of(get_tree()).hush()
			for i in 3:
				fx.explosion(layer.spot(e["at"]) / S + Vector2(i * 46 - 46, -14), 84)
				fx.sound("explosion", -2, 0.85)
				await _wait(0.16)
			await _wait(0.6)
		"repair":
			fx.puff(layer.spot(e["at"]) / S, Vector2(0, -20), 10, 46, 0.9, Color(0.5, 0.45, 0.36, 0.6))
			await _wait(0.35)
		"fall":
			SoundDesk.of(get_tree()).hush()
			for i in 6:
				fx.sound("rifle%d" % (1 + i % 2), -6)
				await _wait(0.07)
			var way: Array[Vector2i] = [e["from"], e["at"]]
			await layer.walk(e["id"], way, redraw).finished
		"regroup":
			layer.refresh()
			await _look(e["at"])
		"build", "lay", "sweep":
			fx.puff(layer.spot(e["at"]) / S, Vector2(0, -20), 10, 46, 0.9, Color(0.5, 0.45, 0.36, 0.6))
			await _wait(0.35)
	_let_go()
	layer.refresh()
	_playing = false
	Engine.time_scale = 1.0


## The numbers on the counters change when the shots land, not before.
func _hold(e: Dictionary) -> void:
	if e.get("hit", 0) > 0:
		var id: String = e["id"] if e["k"] == "move" else e["target"]
		over.held[id] = state.unit(id).strength + e["hit"]
	if e.get("back", 0) > 0:
		over.held[e["id"]] = state.unit(e["id"]).strength + e["back"]
	if e.get("fort", 0) > 0 and e["k"] != "move":
		over.held_works[e["at"]] = state.forts[e["at"]]["hp"] + e["fort"]
	redraw.call()


func _let_go() -> void:
	over.held.clear()
	over.held_works.clear()
	redraw.call()


func _face(p: Piece, to: Vector2) -> void:
	if absf(to.x - p.position.x) > 20.0:
		p.facing = signf(to.x - p.position.x)
		p.art.scale.x = p.facing


func _number(at: Vector2, hit: int, fort := 0) -> void:
	var t := "-%d" % hit if hit > 0 else ("" if fort > 0 else "无损失")
	losses.show_at(at, t + ("  工事 -%d" % fort if fort > 0 else ""))


func _gone(p: Piece) -> void:
	var t := create_tween()
	t.tween_property(p, "modulate:a", 0.0, 0.5)
	await t.finished
	p.visible = false
	p.modulate.a = 1.0


func _walk(e: Dictionary) -> void:
	var u := state.unit(e["id"])
	var p := layer.piece(u.id)
	var path: Array[Vector2i] = e["path"]
	if path.size() > 1:
		_face(p, layer.spot(path[-1]))
		if u.is_vehicle():
			fx.sound("engine", 1)
		await layer.walk(u.id, path, redraw).finished
	if e["mine"]:
		SoundDesk.of(get_tree()).hush()
		var at := p.position / S
		fx.explosion(at + Vector2(0, -6), 78)
		fx.sound("explosion", 0)
		p.kick(-1, 0, -14)
		_let_go()
		losses.show_at(p.position, "地雷  -%d" % e["hit"])
		if u.is_vehicle():
			fx.burn(at + Vector2(0, -56), 1.6)
		await _wait(1.0)
		if e["dead"]:
			await _gone(p)


func _fight(e: Dictionary) -> void:
	var a := layer.piece(e["id"])
	var b := layer.piece(e["target"])
	_face(a, b.position)
	_face(b, a.position)
	_fire(state.unit(e["id"]), a, b)
	await _wait(0.35)
	_fire(state.unit(e["target"]), b, a)
	await _wait(1.15)
	_let_go()
	b.kick(-1, 0, -5)
	_number(b.position, e["hit"], e["fort"])
	_number(a.position, e["back"])
	if e["fort"] > 0:
		fx.explosion(b.position / S + Vector2(-20, -60), 34, Color(0.36, 0.33, 0.28), false)
	await _wait(0.6)
	if e["dead"]:
		await _gone(b)
	if e["lost"]:
		await _gone(a)


func _fire(u: BattleUnit, p: Piece, foe: Piece) -> void:
	var to := foe.position / S
	if u.is_vehicle():
		var m := p.muzzle() / S
		var hit := to + Vector2(-20 * p.facing, -48)
		if u.kind == "tank":
			fx.muzzle(m, (hit - m).normalized(), 78, 8)
			fx.sound("tank", -2)
			fx.shake.emit(6.0)
			p.kick(0, 15, 11)
			fx.shell(m, hit, 0.2, 0.0, 6, func() -> void:
				fx.explosion(hit, 52, Color(0.36, 0.33, 0.26), false)
				fx.sound("explosion", -7, 1.3))
		else:
			for i in 11:
				m = p.muzzle() / S
				var b := hit + Vector2(fx.rng.randf_range(-30, 30), fx.rng.randf_range(-26, 30))
				fx.muzzle(m, (b - m).normalized(), 24, 1)
				fx.tracer(m, b)
				fx.sound("mg", -8)
				p.kick(0, 4, 1)
				await _wait(0.085)
		return
	var from := [Vector2(14, -88), Vector2(92, -98), Vector2(58, -62)]
	var armor := layer.is_vehicle(foe)
	for i in 9:
		var s: Vector2 = p.position / S + from[i % 3] * Vector2(p.facing, 1)
		var b := to + Vector2(fx.rng.randf_range(-60, 60), fx.rng.randf_range(-70, 12))
		fx.muzzle(s, (b - s).normalized(), 24, 2)
		fx.tracer(s, b, 1.0, armor)
		fx.sound("rifle1" if i % 2 == 0 else "rifle2", -7)
		p.kick(-1, 0, 2.5)
		await _wait(0.12 * fx.rng.randf_range(0.7, 1.3))


## Three aircraft come over; only their shadows are seen on the ground, then the bombs fall.
func _bombs(e: Dictionary) -> void:
	var to := layer.spot(e["at"])
	var way := Vector2(-0.5, 0.86)
	var flight := Node2D.new()
	flight.position = to - way * 1500.0
	flight.rotation = way.angle() + PI / 2
	flight.draw.connect(_paint_flight.bind(flight))
	layer.add_sibling(flight)
	flight.modulate = layer.get_parent().modulate
	var t := flight.create_tween()
	t.tween_property(flight, "position", to + way * 2300.0, 1.75)
	t.tween_callback(flight.queue_free)
	fx.sound("engine", -2, 1.5)
	await _wait(0.45)
	fx.sound("whistle", -6, 1.15)
	await _wait(0.35)
	for i in 4:
		var hit := to / S + way * (i - 1.5) * 34.0 + Vector2(fx.rng.randf_range(-46, 46), fx.rng.randf_range(-40, 14))
		fx.explosion(hit, 86)
		fx.sound("explosion", -4, 0.9)
		await _wait(0.11)
	_let_go()
	_number(to, e["hit"], e["fort"])
	await _wait(0.75)
	if e["dead"]:
		await _gone(layer.piece(e["target"]))


func _paint_flight(n: Node2D) -> void:
	for at: Vector2 in [Vector2(0, 0), Vector2(-250, 170), Vector2(250, 170)]:
		var c := Color(0.05, 0.05, 0.04, 0.42)
		var p := func(list: Array) -> PackedVector2Array: return PackedVector2Array(list.map(func(v: Vector2) -> Vector2: return at + v))
		n.draw_colored_polygon(p.call([Vector2(-8, -62), Vector2(8, -62), Vector2(11, -20), Vector2(5, 66), Vector2(-5, 66), Vector2(-11, -20)]), c)
		n.draw_colored_polygon(p.call([Vector2(-104, -26), Vector2(-96, -38), Vector2(-11, -40), Vector2(-11, -8), Vector2(-92, -8), Vector2(-104, -16)]), c)
		n.draw_colored_polygon(p.call([Vector2(104, -26), Vector2(96, -38), Vector2(11, -40), Vector2(11, -8), Vector2(92, -8), Vector2(104, -16)]), c)
		n.draw_colored_polygon(p.call([Vector2(-34, 50), Vector2(34, 50), Vector2(30, 64), Vector2(-30, 64)]), c)


func _shells(e: Dictionary) -> void:
	var ships: bool = e["k"] == "ships" and not state.ships.is_empty()
	var to := layer.spot(e["at"]) / S
	var n := 4 if ships else 3
	for i in n:
		var from := to + Vector2(-950, -420)       # the heavy guns stand off the map, to the north-west
		if e["k"] == "ships":
			from = to + Vector2(900, -620)         # ships out on the river that are not on the map
		elif e["k"] == "battery":
			from = to + Vector2(320, -760)
		if ships:
			var sh := layer.ship()
			from = sh.muzzle(i) / S
			fx.muzzle(from, sh.gun_dir(i), 150, 9)
			sh.kick(i, 22, 7)
			if i % 2 == 0:
				fx.sound("naval", -4)
		elif i == 0:
			fx.sound("naval" if e["k"] == "ships" else "howitzer", -8)
			fx.sound("whistle", -4)
		var hit := to + Vector2(fx.rng.randf_range(-60, 60), fx.rng.randf_range(-70, 20))
		fx.shell(from, hit, 1.1, 300, 10, func() -> void:
			fx.explosion(hit, 92)
			fx.sound("explosion", -3, 0.95))
		await _wait(0.14)
	await _wait(1.05)
	_let_go()
	if e["target"] != "" or e["fort"] > 0:
		_number(layer.spot(e["at"]), e["hit"], e["fort"])
	await _wait(0.6)
	if e["dead"]:
		await _gone(layer.piece(e["target"]))


## The player's special actions (battles/skills.json). A night raid gets a flare and a rush first and then goes on as
## an ordinary fight; bundled grenades against a tank and holding to the death are shown here whole.
func _tactic(e: Dictionary) -> void:
	SoundDesk.of(get_tree()).hush()
	var p := layer.piece(e["id"])
	match e["tactic"]:
		"raid":
			var b := layer.piece(e["target"])
			var sky := (p.position + b.position) / (2.0 * S) + Vector2(0, -260)
			fx.sound("ping", -10, 0.6)
			fx.flash(sky, 220, 1.6, Color(1.0, 0.93, 0.75))
			fx.puff(sky, Vector2(0, 14), 6, 30, 1.6, Color(0.9, 0.86, 0.7, 0.35))
			await _wait(0.45)
			_face(p, b.position)
			var home := p.position
			var rush := create_tween()
			rush.tween_property(p, "position", home.lerp(b.position, 0.3), 0.35).set_trans(Tween.TRANS_SINE)
			rush.tween_property(p, "position", home, 0.35).set_delay(0.5)
			await _wait(0.4)
		"storm":
			var b := layer.piece(e["target"])
			_face(p, b.position)
			for i in 4:
				fx.sound("rifle%d" % (1 + i % 2), -9)
				await _wait(0.09)
			await _wait(0.25)
			var at := b.position / S
			for i in 3:
				fx.explosion(at + Vector2(i * 34 - 34, -20 - i * 8), 80 + i * 10, Color(0.36, 0.33, 0.26), i == 0)
				fx.sound("explosion", -3 - i, 1.1 - i * 0.08)
				fx.shake.emit(4.0)
				b.kick(-1, 0, -8)
				await _wait(0.17)
			fx.burn(at + Vector2(0, -56), 1.8)
			_let_go()
			_number(b.position, e["hit"])
			_number(p.position, e["back"])
			await _wait(0.9)
			if e["dead"]:
				await _gone(b)
		"stand":
			var at := p.position / S
			for i in 5:
				fx.puff(at + Vector2(i * 22 - 44, 10), Vector2(0, -16), 8, 34, 0.9, Color(0.5, 0.45, 0.36, 0.6), i * 0.08)
			fx.sound("ping", -12, 0.8)
			losses.show_at(p.position, "死守")
			await _wait(0.8)
