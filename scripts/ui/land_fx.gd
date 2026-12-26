class_name LandFx
extends Sprite2D
## The life of the map itself: water that glints and moves (scripts/water.gdshader), silver under the moon,
## and in the rain wet ground, puddles and rings on the water. Lies right over the painted map, below all else.
## Only a picture: the rules never read it.

var motion := true       ## the player's setting; without it the water stands still
var _rain := 0.0
var _rain_goal := 0.0
var _night := 0.0
var _night_goal := 0.0
var _clock := 0.0


## `folder` holds water.png, made by tools/map_land/land.py. Without it there is nothing to show.
func setup(folder: String, map_size: Vector2) -> bool:
	var path := folder + "/water.png"
	if not ResourceLoader.exists(path):
		visible = false
		return false
	texture = load(path)
	centered = false
	scale = map_size / Vector2(texture.get_size())
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/water.gdshader")
	m.set_shader_parameter("map_size", map_size)
	material = m
	return true


## How wet the day is (0 dry .. 1 a typhoon) and whether it is night; the change is eased over a second or two.
func set_weather(rain: float, night: bool) -> void:
	_rain_goal = rain
	_night_goal = 1.0 if night else 0.0


func rain() -> float:
	return _rain


func _process(delta: float) -> void:
	if not visible or material == null:
		return
	if motion:
		_clock += delta
	_rain = move_toward(_rain, _rain_goal, delta * 0.6)
	_night = move_toward(_night, _night_goal, delta)
	var m := material as ShaderMaterial
	m.set_shader_parameter("clock", _clock)
	m.set_shader_parameter("rain", _rain)
	m.set_shader_parameter("night", _night)
