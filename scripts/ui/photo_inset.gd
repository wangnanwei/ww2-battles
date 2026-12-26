class_name PhotoInset
extends PanelContainer
## A photograph of 1937 laid over the map in the history film, as a documentary cuts to an archive picture:
## top left, grey, framed, with a caption. When the photo has not been downloaded, the silhouette picture named
## as its stand-in is shown with its own caption; when there is neither, nothing is shown.

const WIDE := 540.0          ## the picture's width on screen
const TALL := 390.0          ## and its greatest height

var showing := ""            ## the photo id of the step being shown, or ""
var is_photo := false        ## true when the real photograph is up, false for the silhouette
var _pic := TextureRect.new()
var _cap := Label.new()
var _tw: Tween


func _init() -> void:
	theme = Look.theme()
	add_theme_stylebox_override("panel", Look.box(Color(0.07, 0.065, 0.06, 0.9), Color(0, 0, 0, 0), 12))
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2(24, 84)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	modulate.a = 0.0
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_pic)
	Look.text(_cap, "", 15, Look.DIM)
	_cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cap.custom_minimum_size.x = WIDE
	v.add_child(_cap)


## Shows the photo `id` (or its stand-in); an empty id hides the inset.
func show_photo(id: String) -> void:
	if id == showing and visible:
		return
	showing = id
	var t: Texture2D = null
	var cap := ""
	is_photo = id != "" and OldPhoto.has(id)
	if is_photo:
		t = OldPhoto.texture(id)
		cap = OldPhoto.caption(id)
	elif id != "":
		var stand: String = OldPhoto.info(id).get("fallback", "")
		if stand != "" and ResourceLoader.exists("res://assets/pictures/%s.png" % stand):
			t = load("res://assets/pictures/%s.png" % stand)
			cap = OldPhoto.info(id).get("fallback_caption", _picture_caption(stand))
	if t == null:
		hide_now()
		return
	_pic.texture = t
	var w := WIDE
	var h := w * t.get_height() / t.get_width()
	if h > TALL:
		w *= TALL / h
		h = TALL
	_pic.custom_minimum_size = Vector2(w, h)
	_cap.text = cap
	reset_size()
	visible = true
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 1.0, 0.6)


func hide_now() -> void:
	showing = ""
	if _tw:
		_tw.kill()
	if not visible:
		return
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 0.0, 0.4)
	_tw.tween_callback(hide)


static func _picture_caption(image: String) -> String:
	var all: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://battles/pictures.json"))
	for k: String in all:
		if k.begins_with("_"):
			continue
		for p: Dictionary in all[k]:
			if p["image"] == image:
				return p["caption"]
	return "示意图"
