class_name DayPicture
## The silhouette pictures of the key days, kept in battles/pictures.json: put on top of the card of that day or night.

static var _all: Dictionary = {}


## The picture of `key` (a battle's folder, or "sihang") for this date and time of day; empty if there is none.
static func find(key: String, date := 0, night := false) -> Dictionary:
	if _all.is_empty():
		_all = JSON.parse_string(FileAccess.get_file_as_string("res://battles/pictures.json"))
	for p: Dictionary in _all.get(key, []):
		if not p.has("date") or (int(p["date"]) == date and bool(p["night"]) == night):
			return p
	return {}


## The picture and its caption, as the start of a card `width` pixels wide.
static func bbcode(p: Dictionary, width: int) -> String:
	if p.is_empty():
		return ""
	return "[center][img=%dx%d]res://assets/pictures/%s.png[/img][/center]\n[font_size=15][color=#8f866f]%s[/color][/font_size]\n\n" % [width, roundi(width * 0.4), p["image"], p["caption"]]
