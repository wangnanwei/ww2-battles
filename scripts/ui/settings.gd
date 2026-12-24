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
		for k: String in ["speed", "shake", "flashes", "sound", "music", "seen_opening"]:
			var v: Variant = c.get_value("show", k, get(k))
			if typeof(v) == typeof(get(k)):        # the file may have been changed by hand
				set(k, v)
		speed = clampi(speed, 0, 2)
		music = clampi(music, 0, 2)


func save() -> void:
	var c := ConfigFile.new()
	c.set_value("show", "speed", speed)
	c.set_value("show", "shake", shake)
	c.set_value("show", "flashes", flashes)
	c.set_value("show", "sound", sound)
	c.set_value("show", "music", music)
	c.set_value("show", "seen_opening", seen_opening)
	c.save(FILE)
