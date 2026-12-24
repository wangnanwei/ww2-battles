class_name GameSettings
extends RefCounted
## What the player likes; kept between sessions.

const FILE := "user://settings.cfg"
const SPEEDS := ["正常", "快速", "关闭"]
const MUSIC := ["关闭", "轻", "正常"]

var speed := 0          ## index into SPEEDS
var shake := true
var flashes := true
var sound := true
var music := 2          ## index into MUSIC
var seen_opening := false


func _init() -> void:
	var c := ConfigFile.new()
	if c.load(FILE) == OK:
		speed = clampi(c.get_value("show", "speed", 0), 0, 2)
		shake = c.get_value("show", "shake", true)
		flashes = c.get_value("show", "flashes", true)
		sound = c.get_value("show", "sound", true)
		music = clampi(c.get_value("show", "music", 2), 0, 2)
		seen_opening = c.get_value("show", "seen_opening", false)


func save() -> void:
	var c := ConfigFile.new()
	c.set_value("show", "speed", speed)
	c.set_value("show", "shake", shake)
	c.set_value("show", "flashes", flashes)
	c.set_value("show", "sound", sound)
	c.set_value("show", "music", music)
	c.set_value("show", "seen_opening", seen_opening)
	c.save(FILE)
