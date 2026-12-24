class_name GameSettings
extends RefCounted
## What the player likes; kept between sessions.

const FILE := "user://settings.cfg"
const SPEEDS := ["正常", "快速", "关闭"]

var speed := 0          ## index into SPEEDS
var shake := true
var flashes := true
var sound := true


func _init() -> void:
	var c := ConfigFile.new()
	if c.load(FILE) == OK:
		speed = clampi(c.get_value("show", "speed", 0), 0, 2)
		shake = c.get_value("show", "shake", true)
		flashes = c.get_value("show", "flashes", true)
		sound = c.get_value("show", "sound", true)


func save() -> void:
	var c := ConfigFile.new()
	c.set_value("show", "speed", speed)
	c.set_value("show", "shake", shake)
	c.set_value("show", "flashes", flashes)
	c.set_value("show", "sound", sound)
	c.save(FILE)
