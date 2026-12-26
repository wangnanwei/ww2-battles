class_name Session
extends RefCounted
## What one screen tells the next.

const BATTLES := "res://battles"
const MENU := "res://scenes/main_menu.tscn"
const OPENING := "res://scenes/opening.tscn"
const LAST := "res://scenes/warehouse.tscn"        ## the short fight that follows the third battle
const LAST_DATA := "res://battles/dachang_1937/sihang/sihang.json"
const LAST_AFTER := "dachang_1937"
const FIGHT := "res://scenes/battle_map.tscn"

static var battle := BattleState.FIRST    ## folder of the battle that all screens deal with
static var course := "history"      ## the course of events for a new battle
static var level := 1                ## difficulty for a new battle
static var slot := ""               ## saved game to open, "" for a new battle
static var film := "opening.json"    ## which film the opening scene plays
static var page := ""               ## page that the main menu opens with
static var campaign := false         ## the new battle is part of the four battles played one after another
static var teach := false            ## lead the player through the first turns of the new battle
static var watch := false            ## show the battle as it went in 1937, from replay.json, instead of playing it
static var review := ""              ## open the review of a finished battle kept in this saved game (Session.slot too)
static var solo := ""                ## the player commands only this division (a key of battles/solo.json); "" for all


static func folder() -> String:
	return BATTLES + "/" + battle


## All battles in the order of the menu, from battles/index.json.
static func battles() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(BATTLES + "/index.json"))


static func about(id := battle) -> Dictionary:
	for b: Dictionary in battles():
		if b["id"] == id:
			return b
	return {}


## Name of the file for one kind of saved game, "auto" or "manual": every battle has its own pair.
static func save_name(kind: String, id := battle) -> String:
	return about(id)["saves"] + kind


static func json(file: String) -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder() + "/" + file))
	if not d is Dictionary:
		push_error("读不到数据：" + file)
		return {}
	return d
