class_name Portraits
extends RefCounted
## The commanders of the units in the game, from battles/portraits.json: who led a unit on a given day, with a head
## for each. The heads are drawn pictures (tools/make_portraits.py, always labelled 示意像, never passed off as a
## likeness). When the player has put a checked photo of the person into assets/photos/ (docs/老照片下载.md, 将领照片),
## that photo is shown instead, in grey and framed like the other old photos, with its source and licence.
## {"people": [{"id", "name", "life", "rank", "line", "src", "tag", "hero", "photo": {"page", "file", "licence"},
##   "posts": [{"battle", "units", "level", "post", "from", "to", "badge", "tag"}]}]}; dates as MMDD (814 = 14 August).

const LEVEL := ["", "团长", "旅长", "师长", "军长", "集团军"]
const DRAWN := "示意像：本项目用代码画的，不是照片，也不是他的真实相貌。"
const BADGE := 128

static var _all: Array = []
static var _by_id: Dictionary = {}
static var _tex: Dictionary = {}          ## id -> Texture2D (photo or drawing)
static var _badge: Dictionary = {}        ## id -> Texture2D
static var _photo: Dictionary = {}        ## id -> bool: a photo file is in place and readable


static func all() -> Array:
	if _all.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(Session.BATTLES + "/portraits.json"))
		_all = (d as Dictionary).get("people", []) if d is Dictionary else []
		for p: Dictionary in _all:
			_by_id[p["id"]] = p
	return _all


static func one(id: String) -> Dictionary:
	all()
	return _by_id.get(id, {})


## The person who is this hero of battles/heroes.json, if there is a portrait of him.
static func of_hero(hero: String) -> Dictionary:
	for p: Dictionary in all():
		if p.get("hero", "") == hero:
			return p
	return {}


## How high a counter stands: 1 regiment, 2 brigade, 3 division, 4 army (by its name); 0 when it cannot be told.
static func echelon(unit_name: String) -> int:
	if unit_name.ends_with("守军"):
		return 0
	if unit_name.contains("军") and not unit_name.contains("军团"):
		return 4
	if unit_name.ends_with("团") and not unit_name.ends_with("总团"):
		return 1
	for k: Array in [["旅", 2], ["师", 3], ["税警", 3]]:
		if unit_name.contains(k[0]):
			return k[1]
	return 0


## Everyone who led this unit on this day, from the lowest level up: [{"who": person, "post": post}].
static func of_unit(battle: String, unit: String, date: int) -> Array:
	var out: Array = []
	for p: Dictionary in all():
		for q: Dictionary in p["posts"]:
			if q["battle"] != battle or date < int(q["from"]) or date > int(q["to"]):
				continue
			if unit in q["units"] or "*" in q["units"]:
				out.append({"who": p, "post": q})
				break
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["post"]["level"]) < int(b["post"]["level"]))
	return out


## The one to show for a counter: the lowest commander at or above the counter's own level; the higher ones follow.
## Returns {"lead": {"who", "post"}, "above": [...]} or {} when nobody is known.
static func for_unit(battle: String, unit: String, unit_name: String, date: int) -> Dictionary:
	var list := of_unit(battle, unit, date)
	if list.is_empty():
		return {}
	var own := echelon(unit_name)
	var i := 0
	while i < list.size() - 1 and int(list[i]["post"]["level"]) < own:
		i += 1
	return {"lead": list[i], "above": list.slice(i + 1)}


## The heads on the map on this day: unit id -> person id.
static func badges(battle: String, date: int) -> Dictionary:
	var out := {}
	for p: Dictionary in all():
		for q: Dictionary in p["posts"]:
			if q["battle"] == battle and q.has("badge") and date >= int(q["from"]) and date <= int(q["to"]):
				out[q["badge"]] = p["id"]
	return out


# ---- the pictures

## The player's photo of this person: its id with .jpg/.jpeg/.png/.webp, or the name of the file on Wikimedia Commons.
static func photo_file(id: String) -> String:
	var p := one(id)
	if p.is_empty():
		return ""
	var names: PackedStringArray = []
	for ext in [".jpg", ".jpeg", ".png", ".JPG", ".JPEG", ".PNG", ".webp"]:
		names.append(id + ext)
	var orig := String(p.get("photo", {}).get("file", ""))
	if orig != "":
		names.append_array([orig, orig.replace("_", " ")])
	for f in OldPhoto.folders:
		for n in names:
			if FileAccess.file_exists(f + n):
				return f + n
	return ""


static func has_photo(id: String) -> bool:
	texture(id)
	return _photo.get(id, false)


## The photo in grey and framed, or else the drawing. Kept after the first time.
static func texture(id: String) -> Texture2D:
	if _tex.has(id):
		return _tex[id]
	var t: Texture2D = null
	var path := photo_file(id)
	var im: Image = OldPhoto._read(path) if path != "" else null
	if im:
		t = ImageTexture.create_from_image(OldPhoto._framed(_upper(im)))
		_photo[id] = true
		_badge[id] = _round(im)
	else:
		_photo[id] = false
		var drawn := "res://assets/portraits/%s.png" % id
		t = load(drawn) if ResourceLoader.exists(drawn) else null
	if t and _photo[id]:
		t.take_over_path(img_path(id))     # so that a RichTextLabel's [img] finds it by this name
	_tex[id] = t
	return t


## The round head for the map.
static func badge(id: String) -> Texture2D:
	texture(id)
	if not _badge.has(id):
		var b := "res://assets/portraits/badge/%s.png" % id
		_badge[id] = load(b) if ResourceLoader.exists(b) else null
	return _badge[id]


## The name under which the picture can be put into BBCode with [img]: the photo once read, else the drawing.
static func img_path(id: String) -> String:
	return "res://assets/portraits/%s.photo.tres" % id if _photo.get(id, false) else "res://assets/portraits/%s.png" % id


## Forget what was read: after the player adds photos, or in tests.
static func reset() -> void:
	_tex.clear()
	_badge.clear()
	_photo.clear()


## A tall photo is cut to its upper part, where a portrait has the face; never wider than 4 : 5.
static func _upper(src: Image) -> Image:
	var im := src.duplicate() as Image
	if im.is_compressed():
		im.decompress()
	var w := im.get_width()
	var h := im.get_height()
	if h > w * 1.4:
		im = im.get_region(Rect2i(0, 0, w, roundi(w * 1.25)))
	return im


## A round grey head from a photo: the top middle square, with the dark ring and gold edge of the drawn badges.
static func _round(src: Image) -> Texture2D:
	var im := src.duplicate() as Image
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_L8)
	im.convert(Image.FORMAT_RGBA8)
	var w := im.get_width()
	var h := im.get_height()
	var s := mini(w, h)
	im = im.get_region(Rect2i((w - s) / 2, roundi(minf(h - s, s * 0.05)) if h > s else 0, s, s))
	var inner := BADGE - 12
	im.resize(inner, inner, Image.INTERPOLATE_LANCZOS)
	var out := Image.create_empty(BADGE, BADGE, false, Image.FORMAT_RGBA8)
	var c := Vector2(BADGE, BADGE) * 0.5 - Vector2(0.5, 0.5)
	var gold := Color("c9a24a")
	var dark := Color(0.094, 0.078, 0.063)
	for y in BADGE:
		for x in BADGE:
			var d := Vector2(x, y).distance_to(c)
			var col := Color(0, 0, 0, 0)
			if d <= BADGE * 0.5 - 0.5:
				col = dark
				if d >= BADGE * 0.5 - 4.5:
					col = gold
				elif d <= inner * 0.5 - 1.0:
					col = im.get_pixel(x - 6, y - 6)
					col.a = 1.0
			out.set_pixel(x, y, col)
	return ImageTexture.create_from_image(out)


## The line under a picture: that it is a drawing, or where the photo comes from and its licence.
static func caption(id: String) -> String:
	if not has_photo(id):
		return DRAWN
	var p := one(id)
	var ph: Dictionary = p.get("photo", {})
	var f := String(ph.get("file", ""))
	return "照片：%s。来源：维基共享资源（%s）。授权：%s" % [p["name"], f.get_basename() if f != "" else ph.get("page", ""),
			String(ph.get("licence", "")).get_slice("。", 0)]


static func _safe(s: String) -> String:
	return s.replace("[", "[lb]")


static func _date(d: int) -> String:
	return "%d月%d日" % [d / 100, d % 100]


## The days of a post: "8月23日至9月5日", or one day.
static func days(q: Dictionary) -> String:
	var a := int(q["from"])
	var b := int(q["to"])
	return _date(a) if a == b else "%s至%s" % [_date(a), _date(b)]


## The head with name, post on that day, the line about him, the label or photo source and his sources.
static func card(who: Dictionary, post: Dictionary, size := Vector2(92, 115), fs := 16) -> String:
	var id: String = who["id"]
	var tex := texture(id)
	var t := "[table=2][cell padding=0,4,14,0]"
	if tex:
		t += "[img=%dx%d]%s[/img]" % [size.x, size.y, img_path(id)]
	t += "[/cell][cell expand=1]"
	t += "[font_size=%d][color=#efe6cf]%s[/color][/font_size]\n[color=#b8aa84]%s[/color]" % [fs + 4, who["name"], _safe(post["post"])]
	t += "\n[font_size=%d]%s[/font_size]" % [fs - 1, _safe(who["line"])]
	t += "\n[font_size=%d][color=#c9a24a]%s[/color][/font_size]" % [fs - 4, _safe(caption(id))]
	t += "\n[font_size=%d][color=#8f866f]来源：%s【%s】[/color][/font_size]" % [fs - 4, _safe(who["src"]), post.get("tag", who["tag"])]
	return t + "[/cell][/table]"


## What the unit panel adds about a Chinese counter: its commander on this day, and who stood above him.
static func unit_text(battle: String, unit: String, unit_name: String, date: int) -> String:
	var f := for_unit(battle, unit, unit_name, date)
	if f.is_empty():
		return ""
	var t := "\n" + card(f["lead"]["who"], f["lead"]["post"])
	var above: Array = []
	for a: Dictionary in f["above"]:
		above.append("%s%s" % [a["post"]["post"], a["who"]["name"]])
	if not above.is_empty():
		t += "\n[font_size=14][color=#b8aa84]上级：%s[/color][/font_size]" % _safe("；".join(above))
	return t


## Every post of a person, in words: "淞沪会战·罗店：第51师师长（8月23日至9月5日）".
static func posts_text(who: Dictionary) -> String:
	var lines: Array = []
	for q: Dictionary in who["posts"]:
		lines.append("%s：%s（%s）%s" % [Session.about(q["battle"])["name"], _safe(q["post"]), days(q), "【推定】" if q.get("tag", "史实") == "推定" else ""])
	return "\n".join(lines)


## The commanders of a division through the battles, for the single-division page: [[person, [posts]]] in the order
## of the battles; `units` is battle -> unit ids of the division (battles/solo.json). Division commanders only.
static func of_division(units: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for b: String in units:
		for p: Dictionary in all():
			for q: Dictionary in p["posts"]:
				if q["battle"] != b or int(q["level"]) != 3 or not (q["units"] as Array).any(func(x: String) -> bool: return x in units[b]):
					continue
				if not seen.has(p["id"]):
					seen[p["id"]] = out.size()
					out.append([p, []])
				out[seen[p["id"]]][1].append(q)
	return out
