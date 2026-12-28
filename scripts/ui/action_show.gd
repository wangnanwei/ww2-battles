class_name ActionShow
extends Node2D
## Plays the events that the rules return: walking, firing, shells, mines. Uses the approved sample's fx.gd.
## No single action lasts more than three seconds.

const MARKS := 120             ## scorch marks kept on the map
const S := UnitLayer.SCALE     ## effects are drawn at the size they have in the sample
const ROOM := {"small": 10, "engine": 1, "heavy": 6, "far": 2}        ## sounds of each kind that are heard at the same time
const BACK_SLOW := 1.5         ## a unit falling back goes slower than one marching
const MORE_SOUNDS := ["volley", "mg_burst", "crump", "rumble", "debris"]     ## made by tools/make_feel_audio.py

signal started(e: Dictionary, follow: bool)      ## an event begins to be shown: the 3D sample shows it too (scripts/ui/view3d/view_3d.gd)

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
var _waves := BlastLayer.new() ## the dust ring of a heavy burst, under the smoke
var _hit_from: Dictionary[String, Vector2] = {}    ## unit id -> where the blow that last cost it men came from
var voices: BattleVoices       ## the men's shouts, the bugles, the din of a retreat (battle_voices.gd)

# Close-ups (docs/改动记录.md, "近景特写"): when shots are exchanged the view pushes in on the fight, time slows for a
# moment while the men fall, and the view goes back to where the player had it. For the player's own attacks and
# shelling, and in the enemy's turn only for the heaviest blows, two at most. A click, a key or a touch of the trackpad
# ends it at once. Times are scaled with the speed setting like everything else here.
const PUSH := 0.42             ## seconds to push in, and again to go back
const SLOW := 0.4              ## how fast time runs while the men fall
const HOLD := 0.55             ## for how long (real seconds)
const ENEMY_CLOSE := 2         ## close-ups in one enemy turn
const CLOSE_KINDS := ["attack", "guns", "ships", "battery", "air", "storm"]
var _close := false            ## the view is pushed in, or on its way in or back
var _home := Vector3.ZERO      ## where the player had the view: x, y, zoom
var _close_tw: Tween
var _close_turn := Vector2i(-1, 0)     ## an enemy turn, and how many close-ups it has had
var _slowed := 0               ## > 0 while time runs slow; counts the slow-downs, so that an old one does not undo a new one
var _slow_was := 1.0           ## Engine.time_scale before the slow moment
## The 3D sample while it is shown (scripts/ui/view3d/view_3d.gd): it pushes its own camera in and back, and the 2D map's
## camera stays where it is. Asked through lens_on(), close_in(e) and close_out() (seconds each takes) and close_cut().
var lens: Object
var _lensed := false


func setup(p_state: BattleState, p_layer: UnitLayer, p_cam: MapCamera, p_settings: GameSettings, font: Font, under: Node2D) -> void:
	state = p_state
	layer = p_layer
	cam = p_cam
	settings = p_settings
	fx.set_meta("font", font)
	voices = BattleVoices.new(settings)
	add_child(voices)
	fx.child_entered_tree.connect(func(n: Node) -> void:
		if n is AudioStreamPlayer:
			n.bus = "Fx"
			_make_room(n))
	losses = LossText.new(over)
	_waves.scale = Vector2(S, S)
	add_child(_waves)
	fx.scale = Vector2(S, S)
	add_child(fx)
	for k: String in MORE_SOUNDS:
		fx._sounds[k] = load("res://assets/audio/%s.wav" % k)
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
	if s in ["rifle1", "rifle2", "mg", "ping", "volley", "mg_burst", "debris"]:
		return "small"
	return "engine" if s == "engine" else "far" if s == "rumble" else "heavy"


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
		started.emit(e, follow)
		layer.refresh()
		redraw.call()
		return
	_playing = true
	fx.set_process(true)
	_waves.modulate = BattleScreen.NIGHT if _night() else Color.WHITE
	_hold(e)
	Engine.time_scale = 2.5 if settings.speed == 1 else 1.0
	if follow:
		await _look((e["path"] as Array)[-1] if e["k"] == "move" else e["at"])
	var close := wants_close(e, follow)
	if close:
		await _close_in(e)
	started.emit(e, follow)        # after the push-in: the 3D sample starts the fight when its camera is there
	if e.has("tactic"):
		await _tactic(e)
	match e["k"]:
		"move":
			await _walk(e)
		"attack":
			SoundDesk.of(get_tree()).hush()
			var ua := state.unit(e["id"])
			voices.fight(ua.side, state.unit(e["target"]).side, ua.is_vehicle(), _night(), e.has("tactic"))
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
				_blast(layer.spot(e["at"]) / S + Vector2(i * 46 - 46, -14), 84, 2.0, i == 0)
				await _wait(0.16)
			await _wait(0.6)
		"repair":
			fx.puff(layer.spot(e["at"]) / S, Vector2(0, -20), 10, 46, 0.9, Color(0.5, 0.45, 0.36, 0.6))
			await _wait(0.35)
		"fall":
			SoundDesk.of(get_tree()).hush()
			voices.din(state.unit(e["id"]).side)
			await _fall_back(e)
		"regroup":
			layer.refresh()
			await _look(e["at"])
		"reserve":              # the reserve comes up: scripts/ui/plan_ui.gd
			layer.refresh()
			if e["at"] != HexMap.NONE:
				await _look(e["at"])
		"build", "lay", "sweep":
			fx.puff(layer.spot(e["at"]) / S, Vector2(0, -20), 10, 46, 0.9, Color(0.5, 0.45, 0.36, 0.6))
			await _wait(0.35)
	if close:
		await _close_out()
	_let_go()
	layer.refresh()
	_playing = false
	_slowed = 0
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


func _night() -> bool:
	return state.phase != BattleState.Phase.DEPLOY and state.is_night()


## A loss over a unit: in its side's colour, with a word when it is heavy. `before` is its strength before the blow.
func _number(at: Vector2, hit: int, fort := 0, side := "", before := 0, dead := false) -> void:
	var word := ""
	if dead and hit > 0:
		word = "全部牺牲" if side == "CN" else "被消灭"
	elif hit >= 4 or (hit >= 3 and hit * 2 >= before):
		word = "重创"
	if side == "":
		var t := "-%d" % hit if hit > 0 else ("" if fort > 0 else "无损失")
		losses.show_at(at, t + ("  工事 -%d" % fort if fort > 0 else ""))
	else:
		losses.show_loss(at, hit, side, word, "  工事 -%d" % fort if fort > 0 else "")


## The loss of the unit hit by event `e` (shells, bombs, a fight's target), with its side and strength.
func _target_number(e: Dictionary, at: Vector2) -> void:
	var id: String = e.get("target", "")
	if id == "":
		_number(at, e["hit"], e["fort"])
		return
	var u := state.unit(id)
	_number(at, e["hit"], e["fort"], u.side, u.strength + e["hit"], e["dead"])


func _gone(p: Piece) -> void:
	var t := create_tween()
	t.tween_property(p, "modulate:a", 0.0, 0.5)
	await t.finished
	p.visible = false
	p.modulate.a = 1.0


## A unit is destroyed: its men fall or scatter away from `from`, its flag goes down, then it is gone.
func _rout(id: String, from: Vector2) -> void:
	var p := layer.piece(id)
	if layer.is_vehicle(p):
		fx.burn(p.position / S + Vector2(0, -50), 1.0)
		await _wait(0.4)
	else:
		fx.sound("rifle%d" % (1 + fx.rng.randi() % 2), -14)
		voices.din(state.unit(id).side)
		await _wait(layer.scatter(id, p.position - from) - 0.3)
	var t := create_tween()
	t.tween_property(p, "modulate:a", 0.0, 0.3)
	await t.finished
	p.visible = false
	layer.stand_up(id)


func _walk(e: Dictionary) -> void:
	var u := state.unit(e["id"])
	var p := layer.piece(u.id)
	var path: Array[Vector2i] = e["path"]
	if path.size() > 1:
		_face(p, layer.spot(path[-1]))
		if u.is_vehicle():
			fx.sound("engine", 1)
		var foe: Variant = _hit_from.get(u.id)
		if foe != null and (foe as Vector2).distance_to(layer.spot(path[-1])) > (foe as Vector2).distance_to(layer.spot(path[0])) + 1.0 \
				and not u.is_vehicle():
			var secs := (path.size() - 1) * UnitLayer.STEP_TIME * BACK_SLOW       # hit, and now moving away: falling back
			voices.din(u.side)
			_dust_trail(p, secs)
			layer.hurry(u.id, secs)
			var w := layer.walk(u.id, path, redraw)
			w.set_speed_scale(1.0 / BACK_SLOW)
			await w.finished
		else:
			await layer.walk(u.id, path, redraw).finished
	_hit_from.erase(u.id)
	if e["mine"]:
		SoundDesk.of(get_tree()).hush()
		var at := p.position / S
		_blast(at + Vector2(0, -6), 78, e["hit"])
		p.kick(-1, 0, -14)
		_let_go()
		losses.show_loss(p.position, e["hit"], u.side, "地雷" if not e["dead"] else ("全部牺牲" if u.side == "CN" else "被消灭"))
		if not e["dead"]:
			layer.thin(u.id)
		if u.is_vehicle():
			fx.burn(at + Vector2(0, -56), 1.6)
		await _wait(1.0)
		if e["dead"]:
			await _rout(u.id, p.position + Vector2(0, -60))


## Dust kicked up by men hurrying away.
func _dust_trail(p: Piece, secs: float) -> void:
	var t := 0.0
	while t < secs and is_inside_tree():
		fx.puff(p.position / S + Vector2(fx.rng.randf_range(-50, 50), fx.rng.randf_range(-30, 10)), Vector2(fx.rng.randf_range(-20, 20), -12),
				10, 36, 0.9, Color(0.5, 0.44, 0.35, 0.5))
		await _wait(0.09)
		t += 0.09


## A fight: the attackers open fire, the defenders answer, the shots land among the men; some fall, and the numbers rise.
func _fight(e: Dictionary) -> void:
	var a := layer.piece(e["id"])
	var b := layer.piece(e["target"])
	var ua := state.unit(e["id"])
	var ub := state.unit(e["target"])
	_face(a, b.position)
	_face(b, a.position)
	_fire(ua, a, b, 1.0, true)
	await _wait(0.35)
	_fire(ub, b, a, 0.7)
	await _wait(0.55)
	_strike(b, e["hit"], ub.strength + e["hit"])
	_strike(a, e["back"], ua.strength + e["back"])
	await _wait(0.3)
	_let_go()
	b.kick(-1, 0, -5)
	_number(b.position, e["hit"], e["fort"], ub.side, ub.strength + e["hit"], e["dead"])
	_number(a.position, e["back"], 0, ua.side, ua.strength + e["back"], e["lost"])
	for x: Array in [[ub, e["hit"], a], [ua, e["back"], b]]:
		var u: BattleUnit = x[0]
		if x[1] > 0:
			_hit_from[u.id] = (x[2] as Piece).position
			layer.thin(u.id)
	if e["hit"] + e["back"] > 0:
		_beat()
	if e["fort"] > 0:
		fx.explosion(b.position / S + Vector2(-20, -60), 34, Color(0.36, 0.33, 0.28), false)
	for u: BattleUnit in [ua, ub]:
		if not u.is_vehicle():
			layer.at_ease(u.id, 0.8)
	await _wait(0.45)
	if e["dead"]:
		await _rout(ub.id, a.position)
	if e["lost"]:
		await _rout(ua.id, b.position)


## Where the shots of `p` go: the chests of the other side's men, or the vehicle itself.
func _marks(foe: Piece) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if layer.is_vehicle(foe):
		var c := foe.position / S + Vector2(-20 * foe.facing, -48)
		for i in 6:
			out.append(c + Vector2(fx.rng.randf_range(-30, 30), fx.rng.randf_range(-26, 30)))
		return out
	for m in layer.men(_id(foe)):
		out.append(layer.chest(m) / S)
	if out.is_empty():
		out.append(foe.position / S + Vector2(0, -50))
	return out


func _id(p: Piece) -> String:
	for u in state.units:
		if layer.piece(u.id) == p:
			return u.id
	return ""


## A unit opens fire. Infantry: the men themselves fire, one after another along the line, each with his flash, his smoke
## and the kick of the rifle; a machine gun in the bigger companies fires its bursts. `share`: how much of the unit fires.
func _fire(u: BattleUnit, p: Piece, foe: Piece, share := 1.0, attack := false) -> void:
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
			fx.sound("mg_burst", -7)
			for i in 11:
				m = p.muzzle() / S
				var b := hit + Vector2(fx.rng.randf_range(-30, 30), fx.rng.randf_range(-26, 30))
				fx.muzzle(m, (b - m).normalized(), 24, 1)
				fx.tracer(m, b)
				p.kick(0, 4, 1)
				await _wait(0.085)
		return
	layer.aim(u.id, attack)     # the men at rest raise their rifles (unit_layer.gd); they lower them after the fight
	var men := layer.shooters(u.id)
	var marks := _marks(foe)
	var armor := layer.is_vehicle(foe)
	if men.is_empty():
		return
	fx.sound("volley", -4 - (1.0 - share) * 6.0, fx.rng.randf_range(0.94, 1.04))
	var guns := layer.gunners(u.id)       # every machine gun the company shows fires: the better armed, the more bursts
	for k in guns.size():
		_burst(guns[k], marks, armor, 0.12 + k * 0.22 + fx.rng.randf_range(0.0, 0.15))
	var shots := clampi(int(men.size() * share * 0.8), 3, 16)
	for i in shots:
		var s: Sprite2D = men[(i * 7 + 3) % men.size()]       # along the line, not one man after his neighbour
		if not is_instance_valid(s) or s.has_meta("down"):
			continue
		var m := layer.tip(s) / S
		var b: Vector2 = marks[fx.rng.randi() % marks.size()] + Vector2(fx.rng.randf_range(-14, 14), fx.rng.randf_range(-10, 18))
		fx.muzzle(m, (b - m).normalized(), fx.rng.randf_range(24, 30), 1)
		fx.tracer(m, b, 1.0 if i % 2 == 0 else 0.6, armor)
		layer.recoil(s)
		if i % 4 == 1:          # the powder smoke hangs over the line
			fx.puff(m + Vector2(0, 6), Vector2(fx.rng.randf_range(-8, 8), -10), 14, fx.rng.randf_range(44, 64), fx.rng.randf_range(1.8, 2.6),
					Color(0.72, 0.71, 0.67, 0.42))
		if i % 3 == 0:
			fx.sound("rifle1" if i % 2 == 0 else "rifle2", -11)
		await _wait(fx.rng.randf_range(0.04, 0.1) / maxf(share, 0.5))


## A machine gun's burst from one man's place: tracers walking over the other side.
func _burst(s: Sprite2D, marks: Array[Vector2], armor: bool, delay: float) -> void:
	await _wait(delay)
	fx.sound("mg_burst", -6)
	var aim: Vector2 = marks[fx.rng.randi() % marks.size()]
	for i in 8:
		if not is_instance_valid(s) or not is_inside_tree():
			return
		var m := layer.tip(s) / S
		var b := aim + Vector2((i - 4) * 9.0, fx.rng.randf_range(-12, 16))
		fx.muzzle(m, (b - m).normalized(), 30, 2)
		fx.tracer(m, b, 1.0, armor)
		layer.recoil(s)
		await _wait(0.118)


## The shots land among the men of `p`: dust everywhere, and when men are lost, small bursts (grenades, mortar rounds);
## heavy losses shake the view.
func _strike(p: Piece, hit: int, before: int) -> void:
	var marks := _marks(p)
	for i in 5 + hit * 2:
		var c: Vector2 = marks[fx.rng.randi() % marks.size()] + Vector2(fx.rng.randf_range(-24, 24), fx.rng.randf_range(10, 34))
		fx.puff(c, Vector2(fx.rng.randf_range(-20, 20), fx.rng.randf_range(-70, -30)), 5, fx.rng.randf_range(20, 34), 0.9,
				Color(0.5, 0.44, 0.34, 0.8), i * 0.03)
	if hit <= 0 or layer.is_vehicle(p):
		return
	for i in clampi(hit, 1, 3):          # one burst in full, the others lighter: a fight must not cost more than a salvo
		var c: Vector2 = marks[fx.rng.randi() % marks.size()] + Vector2(fx.rng.randf_range(-30, 30), fx.rng.randf_range(18, 36))
		if i == 0:
			fx.explosion(c, fx.rng.randf_range(24, 30) + hit * 2.5, Color(0.42, 0.35, 0.25), false)
			fx.sound("explosion", -12, 1.25)
		else:
			fx.flash(c, 46, 0.1, Color(1.0, 0.7, 0.35) * 0.8)
			fx.debris(c, 6, 260, Color(0.32, 0.27, 0.2), 2.6)
			for k in 3:
				fx.puff(c, Vector2(fx.rng.randf_range(-30, 30), fx.rng.randf_range(-90, -40)), 6, fx.rng.randf_range(26, 38), 1.1,
						Color(0.2, 0.18, 0.16, 0.75), k * 0.03)
		await _wait(0.09)
	if hit >= 3 or hit * 2 >= before:
		fx.shake.emit(5.0 + hit * 2.0)


## A heavy burst on the ground: the explosion of the sample, with a flash lighting the ground round it (more at night),
## the dust ring of the shock, more earth thrown up, and a layered sound: the burst, a deep blow, earth falling back,
## and the echo rolling back from far away. `power`: how many men it cost, for the shaking of the view.
func _blast(at: Vector2, size: float, power := 0.0, loud := true) -> void:
	fx.explosion(at, size)
	var night := _night()
	fx.flash(at + Vector2(0, size * 0.15), size * (5.4 if night else 3.6), 0.34 if night else 0.24,
			Color(1.0, 0.6, 0.3) * (0.7 if night else 0.45))
	_waves.ring(at + Vector2(0, size * 0.12), size * 2.6, 0.5 + power * 0.12)
	fx.debris(at, int(size * 0.12), size * 3.2, Color(0.3, 0.26, 0.2), 3.0 + size * 0.03)
	for i in 3:          # a column of dark smoke that stays over the place a little longer
		fx.puff(at + Vector2(fx.rng.randf_range(-0.2, 0.2) * size, -size * 0.2 * i), Vector2(fx.rng.randf_range(-10, 10), -size * fx.rng.randf_range(0.5, 0.9)),
				size * 0.3, size * fx.rng.randf_range(0.9, 1.3), fx.rng.randf_range(2.6, 3.6), Color(0.13, 0.12, 0.11, 0.7), 0.05 + i * 0.06)
	fx.sound("explosion", -3, 0.95)
	if loud:
		fx.sound("crump", -5 + minf(power, 4.0), fx.rng.randf_range(0.9, 1.05))
		_later("debris", 0.45, -9)
		_later("rumble", 0.35, -11)
	fx.shake.emit(6.0 + minf(power, 6.0) * 2.6)


func _later(sound_name: String, sec: float, db: float) -> void:
	await _wait(sec)
	if is_inside_tree():
		fx.sound(sound_name, db)


## In the retreat: the rear guard fires a last few shots, then the unit turns its back and falls back, hurrying and straggling.
func _fall_back(e: Dictionary) -> void:
	var p := layer.piece(e["id"])
	layer.aim(e["id"])
	var men := layer.shooters(e["id"])
	var back := layer.spot(e["from"]) + (layer.spot(e["from"]) - layer.spot(e["at"]))       # where the enemy presses from
	_face(p, back)
	fx.sound("volley", -9)
	for i in mini(6, men.size()):
		var s := men[(i * 5) % men.size()]
		var m := layer.tip(s) / S
		var b := back / S + Vector2(fx.rng.randf_range(-70, 70), fx.rng.randf_range(-70, 10))
		fx.muzzle(m, (b - m).normalized(), 17, 1)
		fx.tracer(m, b, 0.7)
		layer.recoil(s)
		await _wait(0.08)
	await _wait(0.2)
	var way: Array[Vector2i] = [e["from"], e["at"]]
	_face(p, layer.spot(e["at"]))
	_dust_trail(p, UnitLayer.STEP_TIME * BACK_SLOW)
	layer.hurry(e["id"], UnitLayer.STEP_TIME * BACK_SLOW)
	var t := layer.walk(e["id"], way, redraw)
	t.set_speed_scale(1.0 / BACK_SLOW)
	await t.finished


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
		_blast(hit, 86, e["hit"] * (1.0 if i == 1 else 0.4), i % 2 == 1)
		await _wait(0.11)
	_let_go()
	_target_number(e, to)
	_thin_target(e, to)
	await _wait(0.75)
	if e["dead"]:
		await _rout(e["target"], to + Vector2(0, -400))


## Men lost to shells or bombs fall; the unit will remember that it was hit from there.
func _thin_target(e: Dictionary, from: Vector2) -> void:
	if e.get("target", "") != "":
		layer.brace(e["target"])
	if e.get("target", "") != "" and e["hit"] > 0 and not e["dead"]:
		_hit_from[e["target"]] = from
		layer.thin(e["target"])
		_beat()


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
	var from := to + Vector2(-950, -420)       # the heavy guns stand off the map, to the north-west
	for i in n:
		from = to + Vector2(-950, -420)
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
		var first := i == 0
		var power: float = e["hit"] * (1.0 if first else 0.5)
		fx.shell(from, hit, 1.1, 300, 10, func() -> void:
			_blast(hit, 104 if first else 92, power, first or i == n - 1))
		await _wait(0.14)
	await _wait(1.05)
	_let_go()
	if e["target"] != "" or e["fort"] > 0:
		_target_number(e, layer.spot(e["at"]))
	_thin_target(e, from * S)
	await _wait(0.6)
	if e["dead"]:
		await _rout(e["target"], from * S)


## The player's special actions (battles/skills.json). A night raid gets a flare and a rush first and then goes on as
## an ordinary fight; bundled grenades against a tank and holding to the death are shown here whole.
func _tactic(e: Dictionary) -> void:
	SoundDesk.of(get_tree()).hush()
	var p := layer.piece(e["id"])
	if e["tactic"] in ["raid", "storm"]:
		voices.charge(state.unit(e["id"]).side)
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


# ---- close-ups ----

## Whether event `e` is shown close up. `follow`: it is not the player's own (the enemy's turn, the friends' turn).
func wants_close(e: Dictionary, follow: bool) -> bool:
	if not settings.closeups or off() or not e.get("k", "") in CLOSE_KINDS or get_parent().get("replay") != null:
		return false
	if not follow:
		return true            # the player's own attack or shelling
	if not (e.get("dead", false) or e.get("lost", false) or int(e.get("hit", 0)) >= 3):
		return false
	if _close_turn.x != state.turn:
		_close_turn = Vector2i(state.turn, 0)
	if _close_turn.y >= ENEMY_CLOSE:
		return false
	_close_turn.y += 1
	return true


## Pushes the view in on the fight: both sides in view, the men large. Never further out than the player had it.
func _close_in(e: Dictionary) -> void:
	if lens and lens.call("lens_on"):
		_close = true
		_lensed = true
		await _wait(lens.call("close_in", e))
		return
	var at := layer.spot(e["at"]) if e.has("at") and e["at"] is Vector2i else Vector2.ZERO
	var span := Vector2.ZERO
	if e.has("target") and e.get("id", "") != "" and e["target"] != "" and e["k"] in ["attack", "storm"]:
		var a := layer.piece(e["id"]).position
		var b := layer.piece(e["target"]).position
		at = (a + b) * 0.5
		span = (a - b).abs()
	at.y -= 70.0               # the men stand above the point of their feet
	_home = Vector3(cam.position.x, cam.position.y, cam.zoom.x)
	var room := cam.get_viewport_rect().size - Vector2(cam.panel, 0)
	var z0 := cam.zoom.x
	var z := minf(maxf(z0 * 2.0, 1.1), 1.35)
	z = minf(z, minf(room.x / (span.x + 760.0), room.y / (span.y + 560.0)))         # both sides in view
	z = minf(maxf(z, z0 * 1.12), cam.limits().y)
	_close = true
	cam._stop()
	var from := cam.position
	var to := at + Vector2(cam.panel * 0.5 / z, 0)
	_close_tw = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_close_tw.tween_method(func(t: float) -> void: cam.set_view(from.lerp(to, t), lerpf(z0, z, t)), 0.0, 1.0, PUSH)
	await _wait(PUSH)


## The view goes back to where the player had it.
func _close_out() -> void:
	if not _close:
		return
	if _lensed:
		await _wait(lens.call("close_out"))
		if _close and _lensed:
			lens.call("close_done")
		_close = false
		_lensed = false
		return
	var from := cam.position
	var z0 := cam.zoom.x
	var to := Vector2(_home.x, _home.y)
	_close_tw = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_close_tw.tween_method(func(t: float) -> void: cam.set_view(from.lerp(to, t), lerpf(z0, _home.z, t)), 0.0, 1.0, PUSH)
	await _wait(PUSH)
	if _close:
		cam.set_view(to, _home.z)          # exactly where it was
	_close = false


## Men are falling: time runs slow for a moment, while the view is close.
func _beat() -> void:
	if not _close:
		return
	if _slowed == 0:
		_slow_was = Engine.time_scale
	_slowed += 1
	var mine := _slowed
	Engine.time_scale = _slow_was * SLOW
	await get_tree().create_timer(HOLD, true, false, true).timeout
	if _slowed == mine:
		_back_in_time()


## Time runs as before the slow moment, unless something else has set it since.
func _back_in_time() -> void:
	if _slowed > 0 and is_equal_approx(Engine.time_scale, _slow_was * SLOW):
		Engine.time_scale = _slow_was
	_slowed = 0


## The player wants the view back now: no more pushing in, no slow time.
func cut_close() -> void:
	if not _close:
		return
	if _lensed:
		lens.call("close_cut")
		_close = false
		_lensed = false
		_back_in_time()
		return
	if _close_tw:
		_close_tw.kill()
	cam.set_view(Vector2(_home.x, _home.y), _home.z)
	_close = false
	_back_in_time()


func is_close() -> bool:
	return _close


func _input(e: InputEvent) -> void:
	if not _close:
		return
	if (e is InputEventMouseButton and e.pressed) or (e is InputEventKey and e.pressed and not e.echo) \
			or e is InputEventMagnifyGesture or e is InputEventPanGesture or e is InputEventScreenTouch:
		cut_close()
