class_name Weather
extends Node2D
## Rain over the battlefield, only on days whose weather the history gives as rain or a typhoon
## (units.json "days"[].weather, with its source): streaks slanting in the wind and a grey veil (scripts/rain.gdshader).
## It lies over the units and under the panel. Only a picture: the rules never read it.

var motion := true       ## the player's setting; without it the streaks stand still
var flash := 0.0         ## a distant flash lights the rain for a moment (scripts/ui/day_light.gd)
var _veil := ColorRect.new()
var _rain := 0.0
var _goal := 0.0
var _night := 0.0
var _night_goal := 0.0
var _clock := 0.0


func _init() -> void:
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/rain.gdshader")
	_veil.material = m
	_veil.visible = false
	add_child(_veil)


## How much rain the weather of a day brings: 0 none, 1 a typhoon. Only what the history says; no rain is made up.
static func amount(weather: String) -> float:
	if weather.contains("台风"):
		return 1.0
	if weather.contains("暴雨") or weather.contains("大雨"):
		return 0.85
	if weather.contains("雨"):
		return 0.55
	return 0.0


func set_weather(rain: float, night: bool, slant: float) -> void:
	_goal = rain
	_night_goal = 1.0 if night else 0.0
	(_veil.material as ShaderMaterial).set_shader_parameter("slant", slant)


func raining() -> bool:
	return _rain > 0.0


## The rain covers what is on the screen; `view` is the visible part of the map.
func show_view(view: Rect2) -> void:
	_veil.position = view.position - Vector2(8, 8)
	_veil.size = view.size + Vector2(16, 16)


func _process(delta: float) -> void:
	if motion:
		_clock += delta
	_rain = move_toward(_rain, _goal, delta * 0.6)
	_night = move_toward(_night, _night_goal, delta)
	_veil.visible = _rain > 0.0
	if _veil.visible:
		var m := _veil.material as ShaderMaterial
		m.set_shader_parameter("rain", _rain)
		m.set_shader_parameter("clock", _clock)
		m.set_shader_parameter("night", _night)
		m.set_shader_parameter("flash", flash)
