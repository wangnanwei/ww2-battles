class_name Stories
extends RefCounted
## What each unit did in 1937 and what became of it, from stories.json beside the battle's data.
## {"units": {id: {"story", "end", "tag", "src"}}}; a unit without an entry tells nothing.


static func of(battle: String) -> Dictionary:
	var path := "%s/%s/stories.json" % [Session.BATTLES, battle]
	if not FileAccess.file_exists(path):
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d.get("units", {}) if d is Dictionary else {}


## The unit's story for the side panel, empty when there is none.
static func text(all: Dictionary, u: BattleUnit, fs := 17) -> String:
	if u == null or not all.has(u.id):
		return ""
	var s: Dictionary = all[u.id]
	var t := "\n\n[font_size=%d][color=#c9a24a]1937年的经过[/color]\n%s" % [fs, s["story"]]
	if s.get("end", "") != "":
		t += "\n[color=#c9a24a]结局[/color]　%s" % s["end"]
	return t + "[/font_size]\n[font_size=14][color=#8f866f]来源：%s【%s】[/color][/font_size]" % [s["src"], s["tag"]]


## The card that tells, when a unit leaves the field in a game, how the real one left it.
static func farewell(all: Dictionary, units: Array[BattleUnit]) -> String:
	var t := "[font_size=30]退出战场[/font_size]"
	for u in units:
		var s: Dictionary = all[u.id]
		var how := "这一局里被打散了" if u.strength <= 0 else "这一局里撤出了战场"
		t += "\n\n[color=#c9a24a]%s[/color]　%s　[color=#b8aa84]%s[/color]\n[color=#b8aa84]历史上[/color]　%s\n[font_size=14][color=#8f866f]来源：%s【%s】[/color][/font_size]" % [u.name, u.full, how, s["end"], s["src"], s["tag"]]
	return t
