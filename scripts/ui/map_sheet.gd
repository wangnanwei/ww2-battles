class_name MapSheet
extends Control
## The frame of the title screen: the map below is a staff map sheet with a paper margin, a double neat line,
## a grid whose squares are numbered along the margin and move with the map, and a small legend.
## Only a picture over the menu's backdrop (scripts/staff_map.gdshader).

const MARGIN := 34.0          ## the paper strip round the sheet
const STEP := 1100.0          ## a grid square, in map pixels
const FIRST := 31             ## the number of the first square, as on a printed sheet

var _paper: Texture2D
var _view := Rect2()          ## the part of the map on the screen, in map pixels
var _zoom := 1.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper = ImageTexture.create_from_image(Look.paper())


## Where the camera looks: `center` in map pixels and the zoom.
func follow(center: Vector2, zoom: float) -> void:
	_zoom = zoom
	_view = Rect2(center - size * 0.5 / zoom, size / zoom)
	queue_redraw()


func _draw() -> void:
	var s := size
	var f := Look.FONT
	var ink := Look.RULE
	# the grid over the map
	if _zoom > 0.0:
		var x0 := ceilf(_view.position.x / STEP)
		var y0 := ceilf(_view.position.y / STEP)
		var gx := x0
		while (gx * STEP - _view.position.x) * _zoom < s.x:
			var x := (gx * STEP - _view.position.x) * _zoom
			draw_line(Vector2(x, 0), Vector2(x, s.y), Color(ink, 0.28), 1.0)
			gx += 1.0
		var gy := y0
		while (gy * STEP - _view.position.y) * _zoom < s.y:
			var y := (gy * STEP - _view.position.y) * _zoom
			draw_line(Vector2(0, y), Vector2(s.x, y), Color(ink, 0.28), 1.0)
			gy += 1.0
	# the paper margin and its neat lines
	for r: Rect2 in [Rect2(0, 0, s.x, MARGIN), Rect2(0, s.y - MARGIN, s.x, MARGIN), Rect2(0, MARGIN, MARGIN, s.y - 2 * MARGIN), Rect2(s.x - MARGIN, MARGIN, MARGIN, s.y - 2 * MARGIN)]:
		draw_texture_rect(_paper, r, true)
	var inner := Rect2(Vector2(MARGIN, MARGIN), s - Vector2(MARGIN, MARGIN) * 2.0)
	draw_rect(inner.grow(-1.5), Color(ink, 0.95), false, 3.0)
	draw_rect(inner.grow(5.0), Color(ink, 0.7), false, 1.0)
	# the numbers of the squares in the margin, and the ticks where the grid meets it
	if _zoom > 0.0:
		var gx := ceilf(_view.position.x / STEP)
		while (gx * STEP - _view.position.x) * _zoom < s.x:
			var x := (gx * STEP - _view.position.x) * _zoom
			if x > MARGIN + 20 and x < s.x - MARGIN - 20:
				var n := str(FIRST + int(posmod(int(gx), 60)))
				for y: float in [MARGIN * 0.5 + 6.0, s.y - MARGIN * 0.5 + 6.0]:
					_number(f, Vector2(x, y), n)
				draw_line(Vector2(x, MARGIN - 6), Vector2(x, MARGIN), ink, 1.5)
				draw_line(Vector2(x, s.y - MARGIN), Vector2(x, s.y - MARGIN + 6), ink, 1.5)
			gx += 1.0
		var gy := ceilf(_view.position.y / STEP)
		while (gy * STEP - _view.position.y) * _zoom < s.y:
			var y := (gy * STEP - _view.position.y) * _zoom
			if y > MARGIN + 20 and y < s.y - MARGIN - 20:
				var n := str(FIRST + 20 + int(posmod(int(gy), 60)))
				for x: float in [MARGIN * 0.5, s.x - MARGIN * 0.5]:
					_number(f, Vector2(x, y + 6.0), n)
				draw_line(Vector2(MARGIN - 6, y), Vector2(MARGIN, y), ink, 1.5)
				draw_line(Vector2(s.x - MARGIN, y), Vector2(s.x - MARGIN + 6, y), ink, 1.5)
			gy += 1.0
	_legend(f, Vector2(s.x - MARGIN - 300, s.y - MARGIN - 150))


func _number(f: Font, at: Vector2, n: String) -> void:
	var w := f.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_string(f, at - Vector2(w * 0.5, 0), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Look.TEXT)


## A small legend in the corner, as on every staff map: which colour is which side.
func _legend(f: Font, o: Vector2) -> void:
	var r := Rect2(o, Vector2(276, 126))
	draw_texture_rect(_paper, r, true)
	draw_rect(r, Look.RULE, false, 2.0)
	draw_rect(r.grow(-4), Color(Look.RULE, 0.6), false, 1.0)
	draw_string(f, o + Vector2(18, 34), "图　例", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Look.TEXT)
	draw_string(f, o + Vector2(150, 33), "淞沪　1937", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Look.PALE)
	draw_line(o + Vector2(14, 46), o + Vector2(262, 46), Color(Look.RULE, 0.5), 1.0)
	var rows := [[Look.BLUE, "中国军队"], [Look.RED, "日军"]]
	for i in rows.size():
		var y := o.y + 72 + i * 32
		var box := Rect2(o.x + 20, y - 15, 46, 20)
		draw_rect(box, Color(rows[i][0], 0.85), true)
		draw_rect(box, Look.RULE, false, 1.0)
		draw_string(f, Vector2(o.x + 80, y + 2), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Look.TEXT)

