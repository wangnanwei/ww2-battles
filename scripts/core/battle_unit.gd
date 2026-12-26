class_name BattleUnit
extends RefCounted
## One counter as the rules see it.

## soft / armor / fort: basic damage against infantry, vehicles and works
const KINDS := {
	"infantry": {"name": "步兵", "move": 4, "vehicle": false, "soft": 3, "armor": 1, "fort": 0.15},
	"tank": {"name": "战车", "move": 5, "vehicle": true, "soft": 4, "armor": 3, "fort": 0.5},
	"column": {"name": "撤退纵队", "move": 3, "vehicle": false, "soft": 1, "armor": 0.5, "fort": 0},
	"car": {"name": "装甲车", "move": 5, "vehicle": true, "soft": 4, "armor": 3, "fort": 0.5},
}

var id := ""
var side := ""
var name := ""
var full := ""
var short := ""           ## name for the small label on the map
var kind := "infantry"
var note := ""
var tag := ""
var zone := "C"          ## letter of the cells in "zones" where the player may place it before the battle
var fresh := false        ## has just come ashore and is not in order yet
var need := ""            ## place that must still be held by its side for it to arrive
var turn := 1             ## turn of arrival
var home := HexMap.NONE   ## historical starting cell, or where it enters
var post := HexMap.NONE   ## cell the computer tries to keep it near
var full_strength := 10
var cell := HexMap.NONE   ## NONE while it is not on the map
var strength := 10
var left := 0             ## movement points left this turn
var acted := false        ## has attacked, built or laid a mine this turn
var moved := false
var tired := false        ## too weak to attack until it has rested
var arrived := false
var cancelled := false
## What kind of army it was and what that meant, from battles/armies.json: 1 weak, 2 ordinary, 3 strong.
var army := ""
var army_name := ""
var fire := 2             ## firepower: what its attacks and its answer do
var hold := 2             ## toughness: how much of what hits it it takes
var speed := 2            ## 3: one more move, 1: one less
var night := 2            ## fighting in the dark
var good := ""            ## what the player is told it is good at
var weak := ""
var why := ""


static func from_data(d: Dictionary) -> BattleUnit:
	var u := BattleUnit.new()
	for k: String in ["id", "side", "name", "full", "kind", "note", "tag"]:
		u.set(k, d[k])
	u.need = d.get("need", "")
	u.zone = d.get("zone", "C")
	u.short = d.get("short", u.name)
	u.turn = int(d["turn"])
	u.full_strength = int(d["strength"])
	u.strength = u.full_strength
	u.home = Vector2i(int(d["cell"][0]), int(d["cell"][1]))
	var p: Array = d.get("post", d["cell"])
	u.post = Vector2i(int(p[0]), int(p[1]))
	return u


func on_map() -> bool:
	return cell != HexMap.NONE


func dead() -> bool:
	return arrived and strength <= 0


func is_vehicle() -> bool:
	return KINDS[kind]["vehicle"]


func mover() -> HexMap.Mover:
	return HexMap.Mover.VEHICLE if is_vehicle() else HexMap.Mover.INFANTRY


func kind_name() -> String:
	return KINDS[kind]["name"]


## Basic damage against another unit.
func power_against(o: BattleUnit) -> float:
	return KINDS[kind]["armor" if o.is_vehicle() else "soft"]
