class_name BattleUnit
extends RefCounted
## One counter as the rules see it.

const KINDS := {
	"infantry": {"name": "步兵", "move": 3, "vehicle": false},
	"tank": {"name": "战车", "move": 5, "vehicle": true},
	"car": {"name": "装甲车", "move": 5, "vehicle": true},
}

var id := ""
var side := ""
var name := ""
var full := ""
var kind := "infantry"
var note := ""
var tag := ""
var need := ""            ## place that must still be held by its side for it to arrive
var turn := 1             ## turn of arrival
var home := HexMap.NONE   ## historical starting cell, or where it enters
var cell := HexMap.NONE   ## NONE while it is not on the map
var strength := 10
var left := 0             ## movement points left this turn
var cancelled := false


static func from_data(d: Dictionary) -> BattleUnit:
	var u := BattleUnit.new()
	for k: String in ["id", "side", "name", "full", "kind", "note", "tag"]:
		u.set(k, d[k])
	u.need = d.get("need", "")
	u.turn = int(d["turn"])
	u.strength = int(d["strength"])
	u.home = Vector2i(int(d["cell"][0]), int(d["cell"][1]))
	return u


func on_map() -> bool:
	return cell != HexMap.NONE


func mover() -> HexMap.Mover:
	return HexMap.Mover.VEHICLE if KINDS[kind]["vehicle"] else HexMap.Mover.INFANTRY


func kind_name() -> String:
	return KINDS[kind]["name"]
