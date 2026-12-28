class_name DayLight
extends Node2D
## The light over the battle map: day, night, rain, and between them dusk and dawn.
## When a day turn ends, the map glows orange-red from the west and darkens into moonlit blue (dusk);
## when a night ends, pale gold comes up from the east before the full day (dawn). A rainy night is darker and
## bluer, and now and then a faint flash lights the sky far off. "Reduce motion" (settings.motion) or
## "strong flashes" off (settings.flashes): a plain fade and no flashes.
## The unit counters keep the same light at night as before, so they stay as readable (see NIGHT_UNITS).
## Only a picture: the rules never read it.

const NIGHT := Color(0.50, 0.57, 0.80)        ## moonlit blue, darker than the day
const NIGHT_UNITS := Color(0.81, 0.855, 0.944)   ## what the counters look like at night: the old NIGHT × (1.62, 1.5, 1.18)
const WET := Color(0.86, 0.88, 0.91)           ## a rainy day: the ground is darker and the light softer
const WET_NIGHT := Color(0.82, 0.87, 0.98)     ## a rainy night: darker still, and bluer
const DUSK := Color(1.0, 0.76, 0.56)           ## the last sun, low in the west
const DAWN := Color(1.0, 0.87, 0.62)          ## the first light, pale gold from the east
const TURN_TIME := 1.7                         ## seconds from day to night or back

var world: CanvasItem            ## the whole map; its modulate is the light
var units: CanvasItem            ## the counters; their own modulate keeps them readable
var weather: Weather             ## the rain, lit by the flashes
var hud: Hud                     ## the panel lies under a lamp at night
var motion := true               ## the player's settings
var flashes := true
var dark := 0.0                  ## 0 day .. 1 night
var rain := 0.0                  ## 0 dry .. 1 a typhoon
var warm := 0.0                  ## how strong the low sun is: 0 none .. 1 full dusk or dawn
var dawn := false                ## the low sun is the morning's, from the east
var flash := 0.0                 ## a distant flash now, 0 .. 1
var _night_now := false
var _known := false              ## the first light is set without a change
var _tween: Tween
var _sky := ColorRect.new()
var _next_flash := 6.0
var _last := Vector4(-1, -1, -1, -1)
var _rng := RandomNumberGenerator.new()      ## only for when the flashes come; nothing of the game reads it


func _init() -> void:
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/sky.gdshader")
	_sky.material = m
	_sky.visible = false
	add_child(_sky)
	_rng.randomize()


## Day or night and how much it rains in the turn on the screen. A change from day to night plays a dusk,
## from night to day a dawn; the first call only sets the light.
func set_time(night: bool, p_rain: float) -> void:
	rain = p_rain
	if _known and night == _night_now:        # the same turn drawn again: a dusk under way goes on
		if _tween == null or not _tween.is_running():
			dark = 1.0 if night else 0.0
			warm = 0.0
		_apply()
		return
	if not _known:
		_known = true
		_night_now = night
		dark = 1.0 if night else 0.0
		warm = 0.0
		_apply()
		return
	_night_now = night
	dawn = not night
	if _tween:
		_tween.kill()
	_tween = create_tween()
	if not motion:            # a plain fade, as before
		_tween.tween_property(self, "dark", 1.0 if night else 0.0, 0.5)
		return
	var a := TURN_TIME * 0.35
	var b := TURN_TIME - a
	if night:                 # the sun goes down: first the glow, then the dark
		_tween.tween_property(self, "warm", 1.0, a).set_trans(Tween.TRANS_SINE)
		_tween.parallel().tween_property(self, "dark", 0.15, a)
		_tween.tween_property(self, "dark", 1.0, b).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_tween.parallel().tween_property(self, "warm", 0.0, b).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	else:                     # first light: grey-gold on the east, then the full day
		_tween.tween_property(self, "dark", 0.35, a).set_trans(Tween.TRANS_SINE)
		_tween.parallel().tween_property(self, "warm", 1.0, a)
		_tween.tween_property(self, "dark", 0.0, b).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_tween.parallel().tween_property(self, "warm", 0.0, b).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


## Day or night as it is on the screen now, also in the middle of a dusk or a dawn.
func night_now() -> bool:
	return _night_now


## The light covers what is on the screen; `view` is the visible part of the map.
func show_view(view: Rect2) -> void:
	_sky.position = view.position - Vector2(8, 8)
	_sky.size = view.size + Vector2(16, 16)


func _process(delta: float) -> void:
	if rain >= 0.5 and dark > 0.9 and motion and flashes:      # a stormy night: lightning far off, now and then
		_next_flash -= delta
		if _next_flash <= 0.0:
			_next_flash = _rng.randf_range(7.0, 16.0)
			_flash()
	elif flash > 0.0 and not (motion and flashes):
		flash = 0.0
	_apply()


func _flash() -> void:
	(_sky.material as ShaderMaterial).set_shader_parameter("flash_at", Vector2(_rng.randf_range(0.0, 1.0), _rng.randf_range(-0.2, 0.25)))
	var t := create_tween()
	t.tween_property(self, "flash", 1.0, 0.06)
	t.tween_property(self, "flash", 0.25, 0.12)
	t.tween_property(self, "flash", 0.8, 0.05)
	t.tween_property(self, "flash", 0.0, 0.7).set_ease(Tween.EASE_OUT)


func _apply() -> void:
	var key := Vector4(dark, rain, warm if not dawn else -warm, flash)
	if key == _last:          # nothing changes most of the time: nothing to redraw
		return
	_last = key
	var low := DAWN if dawn else DUSK
	var wet := WET.lerp(WET_NIGHT, dark)
	var light := Color.WHITE.lerp(NIGHT, dark) * Color.WHITE.lerp(wet, rain) * Color.WHITE.lerp(low, warm)
	if world:
		world.modulate = light
	if units:
		# the counters: as by day, or as the old night, whatever the rain; a little of the low sun on them too
		var want := Color.WHITE.lerp(NIGHT_UNITS, dark) * Color.WHITE.lerp(WET, rain * (1.0 - dark)) * Color.WHITE.lerp(low, warm * 0.45)
		units.modulate = Color(want.r / light.r, want.g / light.g, want.b / light.b)
	if hud:
		hud.lamp(dark)
	if weather:
		weather.flash = flash
	_sky.visible = warm > 0.01 or flash > 0.01
	if _sky.visible:
		var m := _sky.material as ShaderMaterial
		m.set_shader_parameter("warm", warm)
		m.set_shader_parameter("dawn", 1.0 if dawn else 0.0)
		m.set_shader_parameter("flash", flash)
