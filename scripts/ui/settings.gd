class_name GameSettings
extends RefCounted
## What the player likes; kept between sessions.

const FILE := "user://settings.cfg"
const SPEEDS := ["正常", "快速", "关闭"]
const MUSIC := ["关闭", "轻", "正常"]
const NARRATION := ["关闭", "轻", "正常"]

var speed := 0          ## index into SPEEDS
var shake := true
var flashes := true
var motion := true       ## the water glints and the rain falls; off, both stand still
var closeups := true     ## the view pushes in on a fight for a moment (scripts/ui/action_show.gd)
var sound := true
var music := 2          ## index into MUSIC
var narration := 2      ## index into NARRATION: the voice reading the history film
var shouts := true      ## the soldiers' shouts, the bugles and the din of a retreat
var seen_opening := false       ## the film of the first battle; its name is older than the choice of battles
var seen: PackedStringArray = []       ## battles whose film has been shown
var taught := false     ## the guided first turns have been played through or skipped
var auto_next := true   ## when a unit has done what it can, the next one is chosen: scripts/ui/turn_flow.gd
var intents := true     ## red arrows where reconnaissance sees the Japanese mean to strike: BattleAI.intentions


func _init() -> void:
	var c := ConfigFile.new()
	if c.load(FILE) == OK:
		for k: String in ["speed", "shake", "flashes", "motion", "closeups", "sound", "music", "narration", "shouts", "seen_opening", "taught", "auto_next", "intents"]:
			var v: Variant = c.get_value("show", k, get(k))
			if typeof(v) == typeof(get(k)):        # the file may have been changed by hand
				set(k, v)
		speed = clampi(speed, 0, 2)
		music = clampi(music, 0, 2)
		narration = clampi(narration, 0, 2)
		var list: Variant = c.get_value("show", "seen", seen)
		if list is PackedStringArray:
			seen = list
		if seen_opening and not BattleState.FIRST in seen:
			seen.append(BattleState.FIRST)


func save() -> void:
	var c := ConfigFile.new()
	c.set_value("show", "speed", speed)
	c.set_value("show", "shake", shake)
	c.set_value("show", "flashes", flashes)
	c.set_value("show", "motion", motion)
	c.set_value("show", "closeups", closeups)
	c.set_value("show", "sound", sound)
	c.set_value("show", "music", music)
	c.set_value("show", "narration", narration)
	c.set_value("show", "shouts", shouts)
	c.set_value("show", "seen_opening", BattleState.FIRST in seen)
	c.set_value("show", "seen", seen)
	c.set_value("show", "taught", taught)
	c.set_value("show", "auto_next", auto_next)
	c.set_value("show", "intents", intents)
	c.save(FILE)
