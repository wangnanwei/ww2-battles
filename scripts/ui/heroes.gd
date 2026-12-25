class_name Heroes
extends RefCounted
## The commanders and the fallen of the battle, from battles/heroes.json:
## {"heroes": [{"id", "name", "rank", "army", "battle", "units", "date", "fate", "story", "words", "words_note", "tag", "src"}]}.
## `units` are unit ids of that battle; a person whose `battle` is empty belongs to no unit on the maps.

const FELL := ["阵亡", "殉国", "牺牲", "遇刺"]     ## 自戕 is not here: some sources say Zhu Yaohua was saved

static var _all: Array = []


static func all() -> Array:
	if _all.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(Session.BATTLES + "/heroes.json"))
		_all = d.get("heroes", []) if d is Dictionary else []
	return _all


static func one(id: String) -> Dictionary:
	for h: Dictionary in all():
		if h["id"] == id:
			return h
	return {}


## The people who served in this unit in this battle, in the order of the file.
static func of_unit(battle: String, unit: String) -> Array:
	return all().filter(func(h: Dictionary) -> bool: return h["battle"] == battle and unit in h["units"])


## True when the person did not live through the battle (killed, or a fate that ends a life).
static func fell(h: Dictionary) -> bool:
	return FELL.any(func(w: String) -> bool: return String(h["fate"]).contains(w))


static func _safe(s: String) -> String:
	return s.replace("[", "[lb]")


## Name, rank, the day and the fate, the story, the quote with its note, and the source.
static func bbcode(h: Dictionary) -> String:
	var t := "[font_size=40]%s[/font_size]　[color=#b8aa84]%s　%s[/color]" % [h["name"], _safe(h["rank"]), h["army"]]
	t += "\n[color=#c9a24a]%s　%s[/color]" % [h["date"], _safe(h["fate"])]
	t += "\n\n%s" % _safe(h["story"])
	if String(h["words"]) != "":
		t += "\n\n[indent][font_size=27][color=#efe6cf]“%s”[/color][/font_size]" % _safe(String(h["words"]).trim_prefix("“").trim_suffix("”"))
		if String(h["words_note"]) != "":
			t += "\n[font_size=16][color=#9c927a]%s[/color][/font_size]" % _safe(h["words_note"])
		t += "[/indent]"
	elif String(h["words_note"]) != "":
		t += "\n[font_size=16][color=#9c927a]%s[/color][/font_size]" % _safe(h["words_note"])
	t += "\n\n[font_size=15][color=#8f866f]来源：%s[/color][/font_size]　[font_size=15][color=#c9a24a]【%s】[/color][/font_size]" % [_safe(h["src"]), h["tag"]]
	return t
