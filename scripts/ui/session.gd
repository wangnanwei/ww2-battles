class_name Session
extends RefCounted
## What one screen tells the next.

const BATTLE := "res://battles/shanghai_1937"
const MENU := "res://scenes/main_menu.tscn"
const OPENING := "res://scenes/opening.tscn"
const FIGHT := "res://scenes/battle_map.tscn"

static var course := "history"      ## the course of events for a new battle
static var level := 1                ## difficulty for a new battle
static var slot := ""               ## saved game to open, "" for a new battle
static var page := ""               ## page that the main menu opens with


static func json(file: String) -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(BATTLE + "/" + file))
	if not d is Dictionary:
		push_error("读不到数据：" + file)
		return {}
	return d
