class_name View3D
extends Node3D
## The 3D sample of the Luodian battle (docs/改动记录.md, "罗店3D样板"): the same game, seen as a sandbox model under a
## tilted camera that turns and zooms. It sits inside the battle screen (BattleScreen) and only changes how the battle
## is shown: the rules, the panel, the cards, the saves and the computer player are the 2D game's own, so the player can
## switch between 2D and 3D at any moment without losing anything. The 2D map stays the default; 3D is shown only when
## the player asks for it (the button on the battle screen, or "3D样板" on the Luodian page of the menu).
## Uses only what Godot's Compatibility renderer can draw (the project's renderer): sun and shadows, fog, sky.

const BATTLE := "luodian_1937"       ## the only battle with a 3D sample for now
const K := 520.0                     ## camera distance = K / zoom of the 2D map, to keep the two views at the same place
const NEAR := 140.0
const FAR := 8800.0
const PITCH := 52.0
const FOV := 38.0

static var wanted := false           ## open the next battle screen in 3D (the menu's button); the menu clears it

var screen: BattleScreen
var on := false
var built := false
var ground: Ground3D
var props: Props3D
var footing: Footing3D               ## where men and camps may stand: not in houses, on bridges or in the water
var camps: Camps3D
var troops: Troops3D
var marks: Marks3D
var fx: Fx3D
var shell: Shell3D                   ## shells and bombs: earth thrown up, the shock ring, the smoke column (shell_3d.gd)
var craters: Craters3D               ## the holes they leave, kept with the battle's record (craters_3d.gd)
var collapse: Collapse3D             ## houses blown down (collapse_3d.gd)
var cam := Camera3D.new()
var sun := DirectionalLight3D.new()
var env := WorldEnvironment.new()
var focus := Vector2.ZERO            ## the point of the map the camera looks at
var yaw := 0.0                       ## radians; 0 looks north, as the 2D map
var pitch := PITCH                   ## degrees above the ground
var dist := 1600.0
var _ui := CanvasLayer.new()
var _toggle: Button
var _reset: Button
var _help: Label
var _drag := -1                      ## the mouse button held, -1 none
var _rotating := false
var _moved := 0.0
var _last_mouse := Vector2.ZERO
var _pushed := Vector3(-1, -1, -1)   ## the 2D view as this view last set it: x, y, zoom
var _push_due := 0                   ## when to tell the 2D map where this view is (ms), 0 never
var _pushing := false
var _look_key := []                  ## the light: turn, phase, rain
var _was_night: Variant = null        ## the light last shown, to play a dusk or a dawn when it changes
var _shake := 0.0
var _env := Environment.new()
var _sky := ProceduralSkyMaterial.new()
var frame_ms := 0.0                  ## the last frame, for the tests
var _fires: Array[OmniLight3D] = []  ## the glow of the nearest fires at night
var _burn_t := 0.0
var _live: Dictionary = {}           ## cells whose shelling or fight is being shown: their holes and houses wait for the shells
var _record := 0                     ## the battle's record of shelling and fighting as last shown (a hash)
var _record_t := 0.0

# The push-in on a fight (docs/改动记录.md, "罗店3D：交战时镜头推近"): the same moments as the 2D map's close-ups
# (ActionShow: the player's own attacks, and in the enemy's turn the heaviest blows, two at most; the setting
# "交战时镜头推近"; never in the history film), but the 3D camera swings down to a low angle beside the two units, both in
# view, and goes back exactly to the player's view. ActionShow decides when, slows time while the men fall, and cuts it
# short on any key or click; this view only moves its own camera. The 2D map's camera is not moved.
const PUSH_IN := 0.6                 ## seconds to swing in (game time: faster at the faster animation speed)
const PUSH_OUT := 0.5
const LOW := 22.0                    ## degrees above the ground, close in
var closing := false                 ## pushed in, or on the way in or back
var _home3: Array = []               ## the player's view: focus, dist, yaw, pitch
var _close_tw: Tween


## Called by the battle screen when it opens. Only the Luodian battle has a 3D sample; the replay keeps to 2D.
static func attach(s: BattleScreen) -> View3D:
	if s.state.battle != BATTLE or s.replay != null:
		return null
	var v := View3D.new()
	v.screen = s
	s.add_child(v)
	if wanted:
		v.turn.call_deferred(true)
	return v


func _ready() -> void:
	visible = false
	add_child(cam)          # in the tree from the start, so that they are freed with the screen even if 3D is never shown
	add_child(sun)
	add_child(env)
	_ui.layer = 3
	add_child(_ui)
	var box := VBoxContainer.new()
	box.position = Vector2(18, 16)
	box.add_theme_constant_override("separation", 8)
	_ui.add_child(box)
	_toggle = Look.button("立体沙盘（3D样板）", 44, 19)
	_toggle.custom_minimum_size.x = 250
	_toggle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_toggle.tooltip_text = "同一局游戏换成立体的沙盘看，随时可以切回来"
	_toggle.pressed.connect(func() -> void: turn(not on))
	box.add_child(_toggle)
	_reset = Look.button("视角复原", 38, 17)
	_reset.custom_minimum_size.x = 250
	_reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_reset.visible = false
	_reset.pressed.connect(reset_view)
	box.add_child(_reset)
	_help = Look.text(Label.new(), "左键拖动：平移　右键拖动或Q/E：旋转　R/F：俯仰\n滚轮或双指捏合：远近　Shift加双指滑动：旋转", 15, Look.DIM)
	_help.visible = false
	var hb := Look.box(Color(Look.INK, 0.78), Color("5d5238"))
	hb.content_margin_left = 10
	hb.content_margin_right = 10
	hb.content_margin_top = 4
	hb.content_margin_bottom = 5
	_help.add_theme_stylebox_override("normal", hb)
	box.add_child(_help)
	tree_exiting.connect(func() -> void:
		wanted = on          # "again" opens the battle in the view it had
		Meshes3D.forget()
		Men3D.forget())


func _build() -> void:
	var t0 := Time.get_ticks_msec()
	var st := screen.state
	ground = Ground3D.new()
	add_child(ground)
	ground.setup(Session.folder(), st.map.size)
	props = Props3D.new()
	add_child(props)
	props.art = screen.ground.art
	props.setup(ground, Session.folder())
	fx = Fx3D.new()
	fx.cam = cam
	add_child(fx)
	fx.shake.connect(func(a: float) -> void:
		if screen.settings.shake:
			_shake = maxf(_shake, a))
	shell = Shell3D.new()
	shell.fx = fx
	shell.ground = ground
	add_child(shell)
	footing = Footing3D.new()
	footing.setup(ground, st.map, props.feet)
	props.ruins = screen.ruins
	craters = Craters3D.new()
	add_child(craters)
	craters.setup(st, ground, footing)
	collapse = Collapse3D.new()
	collapse.fx = fx
	collapse.shell = shell
	collapse.ground = ground
	add_child(collapse)
	screen.show_.lens = self
	camps = Camps3D.new()
	add_child(camps)
	camps.night = _night()
	camps.cam = cam
	camps.setup(st.map, ground, footing, screen.camps)
	troops = Troops3D.new()
	troops.footing = footing
	add_child(troops)
	troops.waiting = func() -> bool: return screen._busy
	troops.setup(st, screen.units, screen.over, ground, fx, screen.font)
	marks = Marks3D.new()
	add_child(marks)
	marks.troops = troops
	marks.font = screen.font
	marks.setup(st.map, screen.over, ground)
	cam.fov = FOV
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_blur = 1.4
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.light_angular_distance = 0.5
	sun.rotation = Vector3(deg_to_rad(-44.0), deg_to_rad(-40.0), 0)       # from the south-west, the shadows fall north-east
	_sky.sun_angle_max = 20.0
	_env.background_mode = Environment.BG_SKY
	_env.sky = Sky.new()
	_env.sky.sky_material = _sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR       # the painted map keeps its own colours
	_env.tonemap_exposure = 1.0
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.35
	env.environment = null
	screen.show_.started.connect(_on_event)
	screen.stepped.connect(func(_what: String) -> void:
		if on:
			_catch_up())             # houses burnt or wrecked by what was done with the animations off (never while a turn plays)
	screen.cam.view_changed.connect(_from_2d)
	built = true
	print("3D沙盘搭建用了 %d 毫秒：房子%d，树和竹%d，桑树%d，桥%d" % [Time.get_ticks_msec() - t0, props.house_count,
			props.count("tree") + props.count("willow") + props.count("bamboo") + props.count("cypress"), props.count("mulberry"), props.count("bridge")])


## Switches the battle screen between the 2D map and the 3D sample. The game itself is not touched.
func turn(to_3d: bool, refresh := true) -> void:
	if to_3d == on:
		return
	if to_3d and not built:
		screen.hud.toast("正在搭建立体沙盘……", 3.0)
		await get_tree().process_frame
		await get_tree().process_frame
		_build()
	on = to_3d
	visible = on
	cam.current = on
	env.environment = _env if on else null
	screen._world.visible = not on
	screen.over.get_parent().visible = not on         # the 2D marks, names and portrait badges
	screen.show_.visible = not on
	screen.cam.set_process(not on)
	screen.cam.set_process_unhandled_input(not on)
	_toggle.text = "回到2D地图" if on else "立体沙盘（3D样板）"
	_reset.visible = on
	_help.visible = on
	if on:
		_from_2d(true)
		camps.night = _night()
		camps.refresh(true)
		troops.sync(true)
		_catch_up(true)
		_look_key = []
		_light()
		screen.hud.toast("3D样板：同一局游戏，换成立体沙盘看。规则不变，随时可以切回2D。", 3.5)
	else:
		_to_2d()
		screen._on_view()
		if refresh:
			screen._refresh()


func reset_view() -> void:
	yaw = 0.0
	pitch = PITCH
	var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var d0 := dist
	t.tween_method(func(k: float) -> void:
		dist = lerpf(d0, 1600.0, k)
		_place(), 0.0, 1.0, 0.5)


# ---- keeping the 2D map and this view at the same place

## The 2D camera moved (the panel's list of places, the enemy's turn, a close-up): look at the same place.
func _from_2d(force := false) -> void:
	if not built or (not on and not force) or _pushing or closing:
		return
	var c2 := screen.cam
	var z := c2.zoom.x
	var c := c2.position - Vector2(Hud.WIDTH * 0.5 / z, 0)
	if not force and Vector3(c.x, c.y, z).is_equal_approx(_pushed):
		return
	focus = c
	dist = FAR if z <= c2.limits().x + 0.001 else clampf(K / z, NEAR, FAR)
	_place()


## Tells the 2D map where this view is, so that it opens at the same place and the enemy's turn knows what is in view.
func _to_2d() -> void:
	var c2 := screen.cam
	var lim := c2.limits()
	var z := clampf(K / dist, lim.x, lim.y)
	_pushing = true
	c2.set_view(focus + Vector2(Hud.WIDTH * 0.5 / z, 0), z)
	_pushing = false
	var c := c2.position - Vector2(Hud.WIDTH * 0.5 / c2.zoom.x, 0)
	_pushed = Vector3(c.x, c.y, c2.zoom.x)
	_push_due = 0


# ---- the camera

func _place() -> void:
	if not built:
		return
	var size := screen.map.size
	focus = focus.clamp(Vector2.ZERO, size)
	dist = clampf(dist, NEAR, FAR)
	pitch = clampf(pitch, (LOW - 6.0) if closing else 28.0, 82.0)
	var p := deg_to_rad(pitch)
	var dir := Vector3(sin(yaw) * cos(p), sin(p), cos(yaw) * cos(p))
	var f3 := ground.point(focus)
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * dist * 0.002
	cam.look_at_from_position(f3 + dir * dist + jolt, f3 + jolt)
	cam.near = clampf(dist * 0.02, 2.0, 60.0)
	cam.far = dist * 3.0 + 14000.0
	# the panel covers the right of the screen: the point looked at sits in the middle of what is left
	var v := get_viewport().get_visible_rect().size
	var share := Hud.WIDTH / maxf(1.0, v.x)
	cam.h_offset = share * dist * tan(deg_to_rad(FOV) * 0.5) * (v.x / maxf(1.0, v.y))
	sun.directional_shadow_max_distance = clampf(dist * 2.2, 900.0, 6000.0)
	sun.shadow_enabled = dist < 4800.0          # from high above the shadows are too small to see: not worth drawing
	sun.directional_shadow_split_1 = 0.25
	ground.show_near(focus, dist)
	troops.set_far(clampf(dist / 1000.0, 1.0, 6.0))
	_env.fog_density = _fog() * clampf(2600.0 / dist, 0.35, 1.0)
	if not closing:
		_push_due = Time.get_ticks_msec() + 350


## The point of the map under a point of the screen (the ground is followed, not a flat plane); INF if none.
func pick(at: Vector2) -> Vector2:
	var o := cam.project_ray_origin(at)
	var d := cam.project_ray_normal(at)
	if d.y > -0.01:
		return Vector2.INF
	var t := (0.0 - o.y) / d.y
	for i in 5:
		var p := o + d * t
		t = (ground.height_at(Vector2(p.x, p.z)) - o.y) / d.y
	var hit := o + d * t
	return Vector2(hit.x, hit.z)


func screen_of(at: Vector2, lift := 0.0) -> Vector2:
	return cam.unproject_position(ground.point(at, lift))


func _zoom(at: Vector2, factor: float) -> void:
	var before := pick(at)
	dist = clampf(dist / factor, NEAR, FAR)
	_place()
	var after := pick(at)
	if before != Vector2.INF and after != Vector2.INF:
		focus += before - after
		_place()


func _pan(from: Vector2, to: Vector2) -> void:
	var a := pick(from)
	var b := pick(to)
	if a == Vector2.INF or b == Vector2.INF:
		var r := Vector2(to - from).rotated(-yaw) * dist * 0.0012
		focus -= r
	else:
		focus += a - b
	_place()


func _unhandled_input(e: InputEvent) -> void:
	if not on:
		return
	if screen.replay or screen.review:
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_zoom(e.position, 1.0 + 0.14 * (e.factor if e.factor > 0 else 1.0))
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_zoom(e.position, 1.0 / (1.0 + 0.14 * (e.factor if e.factor > 0 else 1.0)))
		elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if e.pressed:
				_drag = e.button_index
				_moved = 0.0
				_last_mouse = e.position
				_rotating = e.button_index != MOUSE_BUTTON_LEFT or e.alt_pressed
			else:
				if _drag == e.button_index and _moved < 6.0:
					var at := pick(e.position)
					if at != Vector2.INF:
						if e.button_index == MOUSE_BUTTON_RIGHT or (e.button_index == MOUSE_BUTTON_LEFT and e.ctrl_pressed):
							screen._on_order(at)
						elif e.button_index == MOUSE_BUTTON_LEFT:
							screen._on_click(at)
				_drag = -1
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion:
		if _drag >= 0:
			_moved += e.relative.length()
			if _moved >= 6.0:
				if _rotating:
					yaw -= e.relative.x * 0.006
					pitch += e.relative.y * 0.18
					_place()
				else:
					_pan(_last_mouse, e.position)
		_last_mouse = e.position
		_hover(e.position)
		get_viewport().set_input_as_handled()
	elif e is InputEventPanGesture:
		if e.shift_pressed:
			yaw -= e.delta.x * 0.04
			pitch += e.delta.y * 0.6
			_place()
		else:
			_pan(e.position, e.position - e.delta * 14.0)
		get_viewport().set_input_as_handled()
	elif e is InputEventMagnifyGesture:
		_zoom(e.position, e.factor)
		get_viewport().set_input_as_handled()
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_HOME:
		reset_view()
		get_viewport().set_input_as_handled()


## The cell under the pointer and, for the chosen unit, the route to it: as the 2D map does it.
func _hover(at: Vector2) -> void:
	var p := pick(at)
	var over := screen.over
	var c := screen.map.cell_at(p) if p != Vector2.INF else HexMap.NONE
	if c != over.hover:
		over.hover = c
		over.route.clear()
		if not screen._busy and not screen._reach.is_empty() and over.selected != "" and screen.state.can_stop(screen._reach, c):
			over.route = screen.state.path(screen._selected(), screen._reach, c)


func _process(dt: float) -> void:
	_toggle.disabled = screen.review != null      # the review after the battle is drawn on the 2D map
	if not on:
		return
	if screen.review:
		turn(false, false)
		return
	var t0 := Time.get_ticks_usec()
	if screen.cam.is_processing() or screen.cam.is_processing_unhandled_input():      # a page that closed switched it on again
		screen.cam.set_process(false)
		screen.cam.set_process_unhandled_input(false)
	var spin := 0.0
	var tilt := 0.0
	if not screen.hud.card_open():
		spin = float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q))
		tilt = float(Input.is_key_pressed(KEY_R)) - float(Input.is_key_pressed(KEY_F))
	var d := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if spin != 0.0 or tilt != 0.0 or d != Vector2.ZERO or _shake > 0.0:
		yaw += spin * dt * 1.6
		pitch += tilt * dt * 40.0
		focus += d.rotated(-yaw) * dt * dist * 0.9
		_shake = maxf(0.0, _shake - dt * maxf(6.0, _shake * 4.0))
		_place()
	if _push_due > 0 and Time.get_ticks_msec() > _push_due and _drag < 0:
		_to_2d()
	camps.night = _night()
	camps.refresh()                 # before the men: they keep off the tents and the fire
	camps.light(focus)
	troops.sync()
	troops.declutter(cam, screen.over.selected)
	troops.lod(cam)
	_record_t += dt
	if _record_t > 0.25:
		_record_t = 0.0
		_catch_up()
	_burn(dt)
	_light()
	if screen._asked_cell != HexMap.NONE:       # the forecast stays beside its target
		var c := screen._asked_cell
		var mid := screen_of(screen.map.center(c), 10.0)
		var r := 150.0 * clampf(1600.0 / dist, 0.3, 2.0)
		screen.hud.place_ask(Rect2(mid - Vector2(r, r * 0.6), Vector2(r * 2.0, r * 1.2)))
	frame_ms = (Time.get_ticks_usec() - t0) / 1000.0


## Places shelled again and again keep smoking, as on the 2D map (Traces): a leaning column of smoke, and at night the
## fire under it glows and lights the houses round it.
func _burn(dt: float) -> void:
	var st := screen.state
	if _fires.is_empty():
		for i in 6:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.55, 0.22)
			l.omni_range = 340.0
			l.omni_attenuation = 1.4
			l.visible = false
			add_child(l)
			_fires.append(l)
	_burn_t += dt
	var night := _night()
	var burning: Array = []
	for c: Vector2i in st.shelled:
		var n: int = st.shelled[c]
		if n >= Traces.SMOKE_FROM:
			var mid := st.map.center(c) + Vector2(fmod(c.x * 37.0, 60.0) - 30.0, fmod(c.y * 53.0, 50.0) - 25.0)
			if mid.distance_to(focus) < dist * 2.5 + 1500.0:
				burning.append([mid, clampf((n - 1) / 4.0, 0.25, 1.0) if not st.is_ruin(c) else 1.0])
	burning.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector2).distance_squared_to(focus) < (b[0] as Vector2).distance_squared_to(focus))
	if _burn_t >= 0.12:
		_burn_t = 0.0
		for b: Array in burning:
			var k: float = b[1]
			var at := ground.point(b[0], 6.0)
			fx.puff(at, Vector3(18, 26 + 18 * k, -30) * (0.7 + 0.5 * fx.rng.randf()), 22.0 * (0.6 + 0.4 * k), 90.0 * k, 5.0,
					Color(0.2, 0.19, 0.17, 0.5 * k) if not night else Color(0.32, 0.17, 0.09, 0.5 * k), 0.08)
			if night:
				fx.flash(at + Vector3(fx.rng.randf_range(-12, 12), 4, fx.rng.randf_range(-12, 12)), 80.0 * k, 0.32, Color(1.0, 0.5, 0.18, 0.9))
				fx.flash(at + Vector3(fx.rng.randf_range(-8, 8), 10, fx.rng.randf_range(-8, 8)), 34.0 * k, 0.2, Color(1.0, 0.8, 0.4, 1.0))
	for i in _fires.size():
		var l := _fires[i]
		l.visible = night and i < burning.size()
		if l.visible:
			var k: float = burning[i][1]
			l.position = ground.point(burning[i][0], 30.0)
			l.light_energy = (3.0 + 0.9 * sin(Time.get_ticks_msec() * 0.011 + i) * sin(Time.get_ticks_msec() * 0.007 + i * 2.0)) * k


# ---- light, sky, day and night

func _fog() -> float:
	var rain := screen.rain_now()
	return 0.000035 * (1.0 + rain * 2.5) * (1.5 if _night() else 1.0)


func _night() -> bool:
	return screen.state.phase != BattleState.Phase.DEPLOY and screen.state.is_night()


## Sun by day, moonlight by night, a grey sky in the rain: as the 2D map tints its turns.
func _light() -> void:
	var st := screen.state
	var rain := screen.rain_now()
	var key := [st.turn, st.phase, rain, screen.settings.motion]
	if key == _look_key:
		return
	_look_key = key
	var night := _night()
	fx.night = night
	shell.night = night
	ground.set_weather(rain, screen.settings.motion)
	_catch_up()
	var top := Color(0.36, 0.52, 0.72)
	var horizon := Color(0.76, 0.78, 0.74)
	var light := Color(1.0, 0.95, 0.86)
	var energy := 0.78
	var ambient := Color(0.62, 0.66, 0.7)
	if night:
		top = Color(0.02, 0.035, 0.08)
		horizon = Color(0.1, 0.13, 0.2)
		light = Color(0.6, 0.7, 1.0)
		energy = 0.38
		ambient = Color(0.2, 0.25, 0.4)
		if rain > 0.0:            # a rainy night: darker and bluer, as on the 2D map
			horizon = horizon.lerp(Color(0.07, 0.1, 0.17), rain)
			energy = lerpf(energy, 0.26, rain)
			ambient = ambient.lerp(Color(0.15, 0.19, 0.32), rain)
	elif rain > 0.0:
		top = top.lerp(Color(0.42, 0.45, 0.48), rain)
		horizon = horizon.lerp(Color(0.6, 0.62, 0.62), rain)
		energy = lerpf(energy, 0.42, rain)
		ambient = ambient.lerp(Color(0.6, 0.62, 0.64), rain)
	_sky.sun_curve = 0.1
	_env.ambient_light_energy = 1.0
	_env.fog_density = _fog()
	var first: bool = _was_night == null
	var turn: bool = on and screen.settings.motion and not first and _was_night != night
	_was_night = night
	var aim := Vector3(deg_to_rad(-30.0 if night else -44.0), deg_to_rad(40.0 if night else -40.0), 0)      # the moon from the south-east
	if first:
		sun.rotation = aim
	var t := create_tween()
	var d := 0.0 if first else 0.5
	if turn:                  # dusk or dawn first, as the 2D map plays it (scripts/ui/day_light.gd)
		var a := DayLight.TURN_TIME * 0.35
		d = DayLight.TURN_TIME - a
		var low := Color(1.0, 0.58, 0.32) if night else Color(1.0, 0.88, 0.66)
		var glow := Color(0.86, 0.5, 0.32) if night else Color(0.86, 0.78, 0.6)
		t.tween_property(sun, "light_color", low, a)
		t.parallel().tween_property(sun, "light_energy", 0.62, a)
		t.parallel().tween_property(sun, "rotation", Vector3(deg_to_rad(-9.0), deg_to_rad(-80.0 if night else 80.0), 0), a)      # low in the west, or in the east
		t.parallel().tween_property(_sky, "sky_horizon_color", glow, a)
		t.parallel().tween_property(_sky, "ground_horizon_color", glow, a)
		t.parallel().tween_property(_env, "fog_light_color", glow, a)
		t.parallel().tween_property(_env, "ambient_light_color", ambient.lerp(glow, 0.4), a)
	t.tween_property(sun, "light_color", light, d)
	t.parallel().tween_property(sun, "light_energy", energy, d)
	t.parallel().tween_property(sun, "rotation", aim, d)
	t.parallel().tween_property(_sky, "sky_top_color", top, d)
	t.parallel().tween_property(_sky, "sky_horizon_color", horizon, d)
	t.parallel().tween_property(_sky, "ground_horizon_color", horizon, d)
	t.parallel().tween_property(_sky, "ground_bottom_color", horizon.darkened(0.5), d)
	t.parallel().tween_property(_env, "fog_light_color", horizon, d)
	t.parallel().tween_property(_env, "ambient_light_color", ambient, d)


# ---- what the battle does: the same events the 2D map plays (ActionShow), shown in 3D at the same time

func _on_event(e: Dictionary, _follow: bool) -> void:
	if not on or not built:
		return
	if screen.show_.off():
		troops.sync(true)
		return
	var st := screen.state
	match e["k"]:
		"move":
			troops.walk(e["id"], e["path"])
		"attack", "storm":
			_fight(e)
		"guns", "ships", "battery", "air":
			_shells(e)
		"build", "lay", "sweep", "repair", "blow":
			fx.dust(ground.point(st.map.center(e["at"])))
		"regroup", "reserve":
			troops.sync(true)


func _fight(e: Dictionary) -> void:
	var a: String = e["id"]
	var b: String = e["target"]
	troops.face(a, troops.middle(b))
	troops.face(b, troops.middle(a))
	_volley(a, b, 1.0, 0.0)
	_volley(b, a, 0.7, 0.35)
	var st := screen.state
	var ua := st.unit(a)
	var ub := st.unit(b)
	var c: Vector2i = e["at"]
	var hits := props.stages_planned(c, 1) if e["k"] == "attack" else []      # the record notes the fight after it is shown
	if not hits.is_empty():
		_live[c] = true
		var k := 0
		for hc: Array in hits:          # grenades and close fighting bring the houses down as the men fall
			var xf: Transform3D = props.house(hc[0])[0]
			var t := 0.8 + 0.18 * k
			shell.burst(Vector2(xf.origin.x, xf.origin.z), "grenade", t)
			get_tree().create_timer(t).timeout.connect(_hit_house.bind(hc, 1, k < 6))
			k += 1
		get_tree().create_timer(0.8 + 0.18 * k + 0.3).timeout.connect(func() -> void: _live.erase(c))
	get_tree().create_timer(0.95).timeout.connect(func() -> void:
		if not on:
			return
		fx.loss(troops.middle(b) + Vector3(0, 90 * troops.far, 0), int(e["hit"]), ub.side, screen.font, "被消灭" if e.get("dead", false) else "")
		fx.loss(troops.middle(a) + Vector3(0, 90 * troops.far, 0), int(e["back"]), ua.side, screen.font, "被消灭" if e.get("lost", false) else "")
		if e.get("fort", 0) > 0:
			fx.blast(troops.middle(b) + Vector3(0, 4, 0), 22.0))


## A unit fires at another for about a second: rifles, machine-gun bursts, grenade dischargers lobbing.
func _volley(from: String, at: String, share: float, delay: float) -> void:
	var guns := troops.shooters(from)
	var aims := troops.marks(at)
	if guns.is_empty() or aims.is_empty():
		return
	var r := fx.rng
	for g: Dictionary in guns:
		if r.randf() > 0.75 * share and not g["burst"]:
			continue
		if g["lob"]:
			var land := delay + r.randf_range(0.3, 0.8)
			troops.fire(from, g["man"], maxf(0.0, land - 0.45), 1, 0.5)          # the round goes in, the tube jumps
			fx.blast(aims[r.randi() % aims.size()] + Vector3(r.randf_range(-20, 20), -4, r.randf_range(-20, 20)), 12.0, land)
			continue
		var shots := 5 if g["burst"] else r.randi_range(1, 2)
		var start := delay + r.randf_range(0.0, 0.5)
		troops.fire(from, g["man"], start, shots, 0.07 if g["burst"] else 0.3)     # he raises his rifle, each shot kicks
		for k in shots:
			var to: Vector3 = aims[r.randi() % aims.size()] + Vector3(r.randf_range(-5, 5), r.randf_range(-3, 3), r.randf_range(-5, 5))
			fx.shot(g["muzzle"], to, g["burst"], start + k * (0.07 if g["burst"] else 0.3))


## Houses and holes as the battle's record has them, without anything falling (the view opens, a turn begins, a game is
## read, an action was shown with the animations off). Cells being shown are left to their shells. Only when the
## record has changed, unless `now`; never while an action or the enemy's turn is being played (unless `now`): the
## rules have already changed the record then, and the shells are still to land on screen.
func _catch_up(now := false) -> void:
	if not built or (screen._busy and not now):
		return
	var st := screen.state
	var rec := hash([st.shelled, screen.traces.fought, st.turn, st.phase])
	if not now and rec == _record:
		return
	_record = rec
	if not screen._busy and _live.is_empty():
		props.forget_ahead()          # every fight shown is in the record now (or a saved game was read)
	props.refresh(_live)
	craters.refresh()


## Shells or bombs on a cell: each lands with earth thrown up and leaves its hole; houses the shelling wrecks are
## blown down as shells land on them, burnt roofs catch fire. The holes and the houses follow the battle's record (the
## same as the 2D map's craters and ruins), so the picture after a saved game is read is the same.
func _shells(e: Dictionary) -> void:
	var st := screen.state
	var c: Vector2i = e["at"]
	var kind: String = e["k"]
	var mid := st.map.center(c)
	var air := kind == "air"
	_live[c] = true
	var news := craters.hold(c)
	var hits := props.stages_planned(c)
	var r := fx.rng
	var t0 := 0.5 if air else 0.35
	var gap := 0.11 if air else 0.21
	var way := Vector2(-0.5, 0.86)
	if air:
		shell.planes(mid, way, 3.2)
	var shots: Array = []          # [point, hole number or -1, house change or []]
	for j in news:
		var h := craters.hole(c, j)
		shots.append([h[0] if h[1] > 0.0 else mid + Vector2(r.randf_range(-90, 90), r.randf_range(-70, 70)), j, []])
	var houses := 0
	for hc: Array in hits:
		if houses < 7:
			var xf: Transform3D = props.house(hc[0])[0]
			shots.insert(mini(shots.size(), 1 + houses * 2), [Vector2(xf.origin.x, xf.origin.z), -1, hc])
		else:
			shots.append([Vector2.INF, -1, hc])           # the rest of a town falling in: no shell of their own
		houses += 1
	var n := 6 if air else 5
	while shots.size() < n:        # shells that fall where others fell before, or in the open
		var old: int = news[0] if not news.is_empty() else Craters3D.holes_for(st.shelled.get(c, 0))
		var p: Vector2 = craters.hole(c, r.randi() % old)[0] if old > 0 else mid + Vector2(r.randf_range(-100, 100), r.randf_range(-80, 80))
		shots.append([p + Vector2(r.randf_range(-12, 12), r.randf_range(-12, 12)), -1, []])
	var t := t0
	for sh: Array in shots:
		var p: Vector2 = sh[0]
		if p != Vector2.INF:
			if air:
				shell.bomb(p, way, t)
			else:
				shell.burst(p, "house" if not (sh[2] as Array).is_empty() and (sh[2] as Array)[2] == 2 else kind, t)
		var hole_no: int = sh[1]
		var change: Array = sh[2]
		get_tree().create_timer(t + (0.0 if p != Vector2.INF else 0.05)).timeout.connect(func() -> void:
			if hole_no >= 0:
				craters.reveal(c, hole_no)
			if not change.is_empty():
				_hit_house(change, 0, p != Vector2.INF))
		t += gap if p != Vector2.INF else 0.06
	get_tree().create_timer(t + 0.3).timeout.connect(func() -> void:
		craters.let_go(c)
		_live.erase(c))
	if e.get("target", "") != "":
		var u := st.unit(e["target"])
		get_tree().create_timer(t + 0.2).timeout.connect(func() -> void:
			if on and u:
				fx.loss(ground.point(mid, 90.0 * troops.far), int(e["hit"]), u.side, screen.font, "被消灭" if e.get("dead", false) else ""))


## A house of the cell being shown is hit: [house, stage before, stage after]. Wrecked: it is blown down; burnt: its roof
## catches fire. `extra`: the fight's own damage, not yet in the record.
func _hit_house(change: Array, extra: int, whole := true) -> void:
	var i: int = change[0]
	var to: int = change[2]
	if props.stage(i) >= to:
		return
	var h := props.house(i)
	var xf: Transform3D = h[0]
	var look: Array = Props3D.LOOKS.get(h[1], Props3D.LOOKS["house_tile"])
	props.apply(i, to, extra > 0)
	if to == 2 and not whole:          # one of many in a town falling at once: only its dust
		props.show_rubble(i)
		fx.dust(xf.origin)
	elif to == 2:
		var burning: bool = change[1] == 1 or hash(i) % 3 == 0
		collapse.play(xf, look[0], look[1], look[2], burning, props.show_rubble.bind(i))
	else:
		collapse.burn_roof(xf, look[1])


# ---- the push-in on a fight (ActionShow decides when; see the constants above)

func lens_on() -> bool:
	return on and built


## Swings the camera in on the fight of event `e`; returns how long it takes.
func close_in(e: Dictionary) -> float:
	_home3 = [focus, dist, yaw, pitch]
	closing = true
	_push_due = 0
	_swing(_aim(e), PUSH_IN)
	return PUSH_IN


func close_out() -> float:
	_swing(_home3, PUSH_OUT)
	return PUSH_OUT


## Back where the player had it, exactly.
func close_done() -> void:
	if _close_tw:
		_close_tw.kill()
	if not _home3.is_empty():
		focus = _home3[0]
		dist = _home3[1]
		yaw = _home3[2]
		pitch = _home3[3]
	closing = false
	_place()


func close_cut() -> void:
	close_done()


## Where to look from, close in: beside the two units with both in view, low, the attacker a little nearer the camera;
## for shells, low over the cell that is hit. Never further out than the player had it.
func _aim(e: Dictionary) -> Array:
	var st := screen.state
	var at := st.map.center(e["at"]) if e.get("at") is Vector2i else focus
	var to_yaw := yaw + 0.35
	var to_dist := minf(dist, 470.0)
	var to_pitch := LOW + 4.0
	if e["k"] in ["attack", "storm"] and troops.squad(e["id"]) and troops.squad(e["target"]):
		var a3 := troops.middle(e["id"])
		var b3 := troops.middle(e["target"])
		var a := Vector2(a3.x, a3.z)
		var b := Vector2(b3.x, b3.z)
		at = (a + b) * 0.5
		var d := (b - a)
		var span := d.length()
		var n := d.orthogonal().normalized() if span > 1.0 else Vector2(sin(yaw), cos(yaw))
		if n.dot(Vector2(sin(yaw), cos(yaw))) < 0.0:
			n = -n
		if span > 1.0:
			var lean := 0.28                     # a little behind the attacker's shoulder
			n = (n * cos(lean) - d.normalized() * sin(lean)).normalized()
		to_yaw = atan2(n.x, n.y)
		at = a.lerp(b, 0.44) - n * 50.0          # the attacker's men fully in, less empty ground in front
		to_dist = clampf(span * 0.7 + 180.0, 240.0, 600.0)
		to_dist = minf(to_dist, maxf(dist, 260.0))
		to_pitch = LOW
	elif e.get("target", "") != "" and troops.squad(e["target"]):
		var t3 := troops.middle(e["target"])
		at = Vector2(t3.x, t3.z)
	to_yaw = yaw + wrapf(to_yaw - yaw, -PI, PI)
	return [at, to_dist, to_yaw, to_pitch]


func _swing(to: Array, secs: float) -> void:
	if _close_tw:
		_close_tw.kill()
	var from := [focus, dist, yaw, pitch]
	var ty: float = yaw + wrapf(float(to[2]) - yaw, -PI, PI)
	_close_tw = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_close_tw.tween_method(func(k: float) -> void:
		focus = (from[0] as Vector2).lerp(to[0], k)
		dist = lerpf(from[1], to[1], k)
		yaw = lerpf(from[2], ty, k)
		pitch = lerpf(from[3], to[3], k)
		_place(), 0.0, 1.0, secs)
