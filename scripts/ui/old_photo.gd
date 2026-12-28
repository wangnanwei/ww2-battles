class_name OldPhoto
## Photographs of 1937, listed in battles/photos.json. The files are not in the repository: the player downloads them
## into assets/photos/ (docs/老照片下载.md). A photo is shown only when its file is there, in grey with a thin frame
## and a line saying what, where, when, source and licence; otherwise the silhouette picture stands in for it.
## The file is read as bytes, so it shows even when Godot has not imported it.

const MAX_W := 1400          ## wider photos are scaled down
const FRAME := Color(0.74, 0.70, 0.60)     ## the thin light frame
const GAP := Color(0.06, 0.055, 0.05)      ## the dark mat between frame and picture

## Where to look for the files, in order. Tests put a folder of their own in front.
static var folders: PackedStringArray = ["res://assets/photos/", "user://photos/"]      # the second for the exported game, whose own files are sealed
static var _all: Dictionary = {}
static var _tex: Dictionary = {}           ## id -> ImageTexture, or null when the file is missing or unreadable


static func info(id: String) -> Dictionary:
	if _all.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://battles/photos.json"))
		for p: Dictionary in ((d as Dictionary).get("photos", []) if d is Dictionary else []):
			_all[p["id"]] = p
	return _all.get(id, {})


## The file of this photo if the player has put it in place: its id with .jpg/.jpeg/.png, or the name it has on
## Wikimedia Commons (with underscores or spaces). Empty when there is none.
static func file(id: String) -> String:
	var p := info(id)
	if p.is_empty():
		return ""
	var names: PackedStringArray = []
	for ext in [".jpg", ".jpeg", ".png", ".JPG", ".JPEG", ".PNG", ".webp"]:
		names.append(id + ext)
	var orig := String(p.get("file", ""))
	if orig != "":
		names.append_array([orig, orig.replace("_", " ")])
	for f in folders:
		for n in names:
			if FileAccess.file_exists(f + n):
				return f + n
	return ""


static func has(id: String) -> bool:
	return texture(id) != null


## The photo in grey, framed; null if the file is missing or cannot be read. Kept after the first time.
static func texture(id: String) -> Texture2D:
	if _tex.has(id):
		return _tex[id]
	var t: ImageTexture = null
	var path := file(id)
	if path != "":
		var im := _read(path)
		if im:
			t = ImageTexture.create_from_image(_framed(im))
			t.take_over_path(img_path(id))      # so that a RichTextLabel's [img] finds it by this name
	_tex[id] = t
	return t


## The name under which the photo can be put into BBCode with [img].
static func img_path(id: String) -> String:
	return "res://assets/photos/%s.photo.tres" % id


## Forget what was read: after the player adds files, or in tests.
static func reset() -> void:
	_tex.clear()


static func _read(path: String) -> Image:
	var b := FileAccess.get_file_as_bytes(path)
	if b.size() < 16:
		return null
	var im := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if b[0] == 0xFF and b[1] == 0xD8:
		err = im.load_jpg_from_buffer(b)
	elif b[0] == 0x89 and b[1] == 0x50:
		err = im.load_png_from_buffer(b)
	elif b[0] == 0x52 and b[1] == 0x49 and b[8] == 0x57:
		err = im.load_webp_from_buffer(b)
	if err != OK or im.is_empty():
		push_warning("老照片读不出来：" + path)
		return null
	return im


## Grey, a dark mat and a thin light frame around it.
static func _framed(src: Image) -> Image:
	var im := src.duplicate() as Image
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_L8)
	im.convert(Image.FORMAT_RGB8)
	if im.get_width() > MAX_W:
		im.resize(MAX_W, maxi(1, roundi(im.get_height() * float(MAX_W) / im.get_width())), Image.INTERPOLATE_LANCZOS)
	var w := im.get_width()
	var h := im.get_height()
	var e := 3        # frame
	var g := 7        # mat
	var out := Image.create_empty(w + 2 * (e + g), h + 2 * (e + g), false, Image.FORMAT_RGB8)
	out.fill(FRAME)
	out.fill_rect(Rect2i(e, e, w + 2 * g, h + 2 * g), GAP)
	out.blit_rect(im, Rect2i(0, 0, w, h), Vector2i(e + g, e + g))
	return out


## One line under the photo: what, where, when, source, licence.
static func caption(id: String) -> String:
	var p := info(id)
	if p.is_empty():
		return ""
	var by := String(p.get("author", ""))
	return "老照片：%s。%s，%s。%s来源：维基共享资源（%s）。授权：%s" % [p["what"], p["place"], p["date"],
			"拍摄者：%s。" % by if by != "" and by != "不详" else "拍摄者不详。", String(p["file"]).get_basename(), p["licence"]]


## The photo with its caption, as the start of a card `width` pixels wide; empty if the file is not there.
static func bbcode(id: String, width: int) -> String:
	var t := texture(id)
	if t == null:
		return ""
	var h := roundi(width * float(t.get_height()) / t.get_width())
	var most := roundi(width * 0.62)        # a tall photo is shown narrower, not taller than this
	var w := width
	if h > most:
		w = roundi(width * float(most) / h)
		h = most
	return "[center][img=%dx%d]%s[/img][/center]\n[font_size=15][color=#5d4f37]%s[/color][/font_size]\n\n" % [w, h, img_path(id), caption(id)]
