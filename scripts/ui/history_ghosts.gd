class_name HistoryGhosts
extends Control
## In the review after a battle, the map laid over with 1937 (战后复盘，“叠起来对照”): for each of the player's units a
## pale ring where the real unit stood at the same time, a dashed line from where it stands in this game, and over
## the places held otherwise in 1937 a small tag. Drawn in screen space like the names (map_overlay.gd), so it stays
## sharp at every zoom. Only shows what the review hands it; it knows nothing of the rules.

const RING := Color("e6cf8a")
const LINE := Color(0.9, 0.81, 0.54, 0.85)
const HALO := Color(0.08, 0.07, 0.06, 0.85)
const JP_TAG := Color("d98a7a")
const CN_TAG := Color("8fb7d6")

var map: HexMap
var cam: MapCamera
var font: Font
var marks: Array[Dictionary] = []    ## {"q": map point in 1937, "p": map point in this game or null, "name": String}
var tags: Array[Dictionary] = []     ## {"at": map point, "text": String, "side": "CN" or "JP"}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func show_marks(p_marks: Array[Dictionary], p_tags: Array[Dictionary]) -> void:
	marks = p_marks
	tags = p_tags
	queue_redraw()


func _draw() -> void:
	if map == null or cam == null:
		return
	var z := cam.zoom.x
	var view := cam.visible_rect().grow(map.hex * 2.0)
	var xf := Transform2D(0, Vector2(z, z), 0, -cam.visible_rect().position * z)
	var r := clampf(map.radius * z * 0.8, 18.0, 70.0)
	var fs := int(clampf(15.0 * sqrt(z / 0.4), 12.0, 20.0))
	for m in marks:
		var q: Vector2 = m["q"]
		var p: Variant = m.get("p")
		if not view.has_point(q) and not (p is Vector2 and view.has_point(p)):
			continue
		var sq := xf * q
		if p is Vector2 and (p as Vector2).distance_to(q) > map.hex * 0.5:
			_dashes(xf * (p as Vector2), sq, r)
	for m in marks:
		var sq: Vector2 = xf * (m["q"] as Vector2)
		if not get_viewport_rect().grow(r * 3.0).has_point(sq):
			continue
		draw_circle(sq, r, Color(0.9, 0.81, 0.54, 0.22))
		draw_arc(sq, r, 0, TAU, 40, HALO, maxf(2.0, r * 0.09) + 3.0, true)
		_dashed_ring(sq, r, RING, maxf(2.5, r * 0.1))
		draw_circle(sq, maxf(3.0, r * 0.12), RING)
		var t := "1937　%s" % m["name"]
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := sq + Vector2(-w * 0.5, r + fs + 2)
		draw_string_outline(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, HALO)
		draw_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, RING)
	for g in tags:
		var s: Vector2 = xf * (g["at"] as Vector2)
		if not get_viewport_rect().grow(200).has_point(s):
			continue
		var t: String = g["text"]
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 16
		var box := Rect2(s + Vector2(-w * 0.5, -r - fs - 24), Vector2(w, fs + 10))
		draw_rect(box, HALO)
		draw_rect(box, JP_TAG if g["side"] == "JP" else CN_TAG, false, 2.0)
		draw_string(font, box.position + Vector2(8, fs + 3), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, JP_TAG if g["side"] == "JP" else CN_TAG)


## A dashed line from where the unit is in this game to the ring of 1937, with a small arrow head at the ring.
func _dashes(a: Vector2, b: Vector2, r: float) -> void:
	var d := b - a
	var n := d.length()
	if n < r * 1.5:
		return
	var u := d / n
	var end := b - u * r
	var len := (end - a).length()
	var dash := clampf(r * 0.45, 6.0, 18.0)
	var w := maxf(2.0, r * 0.08)
	var s := 0.0
	while s < len:
		var e := minf(s + dash, len)
		draw_line(a + u * s, a + u * e, HALO, w + 2.0)
		draw_line(a + u * s, a + u * e, LINE, w)
		s += dash * 1.8
	var side := u.orthogonal() * dash * 0.55
	draw_colored_polygon(PackedVector2Array([end, end - u * dash + side, end - u * dash - side]), LINE)


func _dashed_ring(c: Vector2, r: float, col: Color, w: float) -> void:
	var n := 16
	for i in n:
		var a0 := TAU * i / n
		draw_arc(c, r, a0, a0 + TAU / n * 0.6, 6, col, w, true)
