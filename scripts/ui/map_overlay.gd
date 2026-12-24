class_name MapOverlay
extends Control
## Grid, forbidden zone and names. Drawn in screen space so that lines and text stay sharp at every zoom.

const PAPER := Color("ddd5c0")
const DARK := Color(0.1, 0.095, 0.085, 0.92)
const KIND_COLOR := {"据点": Color("7a3328"), "军舰": Color("7a3328"), "江河": Color("a9c8cb")}

var map: HexMap
var cam: MapCamera
var font: Font
var show_grid := true
var show_names := true
var hover := HexMap.NONE
var picked := HexMap.NONE


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	if map == null:
		return
	var z := cam.zoom.x
	var view := cam.visible_rect()
	var xf := Transform2D(0, Vector2(z, z), 0, -view.position * z)
	_forbidden(xf, view, z)
	if show_grid:
		_grid(xf, view, z)
	if hover != HexMap.NONE:
		_outline(xf, hover, Color(0.95, 0.9, 0.75, 0.7), 2.0)
	if picked != HexMap.NONE:
		_outline(xf, picked, Color("f0d890"), 4.0)
	if show_names:
		_roads(xf, view, z)
		_places(xf, view, z)


func _outline(xf: Transform2D, c: Vector2i, col: Color, w: float) -> void:
	var p := xf * map.corners(c)
	p.append(p[0])
	draw_polyline(p, Color(0, 0, 0, col.a * 0.5), w + 3.0, true)
	draw_polyline(p, col, w, true)


func _grid(xf: Transform2D, view: Rect2, z: float) -> void:
	var lines := PackedVector2Array()
	var box := view.grow(map.radius)
	for y in map.rows:
		for x in map.cols:
			var c := Vector2i(x, y)
			if not box.has_point(map.center(c)):
				continue
			var k := map.corners(c)
			# three sides per cell are enough; the neighbours draw the others
			for i in 3:
				lines.append(xf * k[i])
				lines.append(xf * k[i + 1])
			if y == 0 or x == 0 or x == map.cols - 1:
				for i in range(3, 6):
					lines.append(xf * k[i])
					lines.append(xf * k[(i + 1) % 6])
	if not lines.is_empty():
		draw_multiline(lines, Color(0.16, 0.13, 0.07, 0.42 if z > 0.3 else 0.3), 1.6 if z > 0.3 else 1.0)


## Hatched, so that it does not depend on colour alone.
func _forbidden(xf: Transform2D, view: Rect2, z: float) -> void:
	var fill := PackedVector2Array()
	for y in map.rows:
		for x in map.cols:
			var c := Vector2i(x, y)
			if map.terrain_key(c) != "X" or not view.grow(map.radius).has_point(map.center(c)):
				continue
			draw_colored_polygon(xf * map.corners(c), Color(0.09, 0.09, 0.1, 0.42))
			var o := map.center(c)
			var h := map.hex * 0.5
			for i in range(-2, 3):
				var u := i * h * 0.4
				var half := (h - absf(u) * 0.62) * 0.98
				var mid := o + Vector2(u, u) * 0.7071
				fill.append(xf * (mid + Vector2(half, -half) * 0.7071))
				fill.append(xf * (mid - Vector2(half, -half) * 0.7071))
			var k := map.corners(c)
			var dirs: Array[Vector2i] = [Vector2i((y & 1), 1), Vector2i((y & 1) - 1, 1), Vector2i(-1, 0), Vector2i((y & 1) - 1, -1), Vector2i((y & 1), -1), Vector2i(1, 0)]
			for i in 6:
				var n := c + dirs[i]
				if map.has_cell(n) and map.terrain_key(n) != "X":
					draw_line(xf * k[i], xf * k[(i + 1) % 6], Color("c9a24a"), 3.5 if z > 0.3 else 2.5, true)
	if not fill.is_empty():
		draw_multiline(fill, Color(0.85, 0.8, 0.65, 0.13), 2.0)


func _halo(at: Vector2, text: String, fs: int, col: Color, halo := Color(0.93, 0.89, 0.78, 0.85), hs := 6) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, hs, halo)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _roads(xf: Transform2D, view: Rect2, z: float) -> void:
	if z < 0.3:
		return
	var fs := 17 if z < 0.5 else 21
	for r in map.roads:
		var tw := font.get_string_size(r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		for a: Array in r["at"]:
			var p := Vector2(a[0], a[1])
			if view.grow(200).has_point(p):
				draw_set_transform(xf * p, a[2])
				_halo(Vector2(-tw * 0.5, fs * 0.36), r["name"], fs, Color("2b2418"))
	draw_set_transform(Vector2.ZERO)


func _places(xf: Transform2D, view: Rect2, z: float) -> void:
	var used: Array[Rect2] = []
	for level: int in [1, 0, 2]:
		if level == 2 and z < 0.27:
			continue
		for p in map.places:
			if p["level"] != level or not view.grow(300).has_point(p["pos"]):
				continue
			var at: Vector2 = xf * (p["pos"] as Vector2)
			if level == 0:
				var fs := 30 if z < 0.3 else 38
				var tw := font.get_string_size(p["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var water: bool = p["kind"] == "江河"
				_halo(at + Vector2(-tw * 0.5, fs * 0.36), p["name"], fs, Color("d5e4e4") if water else Color("efe6cd"), Color(0.08, 0.1, 0.11, 0.6), 8)
				continue
			_plate(p, at, z, used)


func _plate(p: Dictionary, at: Vector2, z: float, used: Array[Rect2]) -> void:
	var big: bool = p["level"] == 1
	var fs := (20 if z > 0.3 else 17) if big else 16
	var text: String = p["name"] + ("【待核实】" if p["tag"] == "待核实" else "")
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var hgt := fs + 11.0
	var box := Rect2()
	# try below, above, right, left, so that plates do not cover one another
	var gap := 14.0
	var wid := tw + hgt + 12.0
	for o: Vector2 in [Vector2(-wid * 0.5, gap), Vector2(-wid * 0.5, -gap - hgt), Vector2(gap, -hgt * 0.5), Vector2(-gap - wid, -hgt * 0.5), Vector2(-wid * 0.5, gap + hgt + 4), Vector2(-wid * 0.5, -gap - hgt * 2 - 4)]:
		box = Rect2(at + o, Vector2(wid, hgt))
		if not used.any(func(u: Rect2) -> bool: return u.intersects(box)):
			break
	used.append(box.grow(2))
	var edge: Color = KIND_COLOR.get(p["kind"], Color("8f7b45"))
	draw_circle(at, 6.5, DARK, true, -1, true)
	draw_circle(at, 4.0, Color("e8dcb8"), true, -1, true)
	draw_rect(box, DARK if big else Color(0.1, 0.095, 0.085, 0.75))
	draw_rect(box, edge.lightened(0.15), false, 2.0 if big else 1.0)
	draw_rect(Rect2(box.position, Vector2(hgt, hgt)), Color(edge, 0.9))
	_icon(p["kind"], box.position + Vector2(hgt, hgt) * 0.5, hgt * 0.30)
	draw_string(font, box.position + Vector2(hgt + 6, fs * 0.36 + hgt * 0.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, PAPER)


func _icon(kind: String, o: Vector2, r: float) -> void:
	var c := PAPER
	match kind:
		"据点":
			draw_rect(Rect2(o + Vector2(-r, -r * 0.3), Vector2(r * 2, r * 1.3)), c)
			for i in 3:
				draw_rect(Rect2(o + Vector2(-r + i * r * 0.76, -r), Vector2(r * 0.48, r * 0.8)), c)
		"码头", "军舰":
			draw_colored_polygon(PackedVector2Array([o + Vector2(-r * 1.2, 0), o + Vector2(r * 1.2, 0), o + Vector2(r * 0.7, r * 0.8), o + Vector2(-r * 0.8, r * 0.8)]), c)
			draw_line(o + Vector2(0, 0), o + Vector2(0, -r), c, 2.0)
			draw_rect(Rect2(o + Vector2(-r * 0.6, -r * 0.45), Vector2(r * 1.0, r * 0.45)), c)
		"桥":
			draw_arc(o + Vector2(0, r * 0.7), r * 1.05, PI, TAU, 14, c, 2.4, true)
			draw_line(o + Vector2(-r * 1.2, -r * 0.35), o + Vector2(r * 1.2, -r * 0.35), c, 2.4)
		"学校":
			draw_colored_polygon(PackedVector2Array([o + Vector2(0, -r), o + Vector2(r * 1.15, -r * 0.1), o + Vector2(-r * 1.15, -r * 0.1)]), c)
			draw_rect(Rect2(o + Vector2(-r * 0.8, 0), Vector2(r * 1.6, r * 0.9)), c)
		"工厂":
			draw_colored_polygon(PackedVector2Array([o + Vector2(-r, r * 0.9), o + Vector2(-r, -r), o + Vector2(-r * 0.5, -r), o + Vector2(-r * 0.5, 0), o + Vector2(r * 0.2, -r * 0.5), o + Vector2(r * 0.2, 0), o + Vector2(r, -r * 0.5), o + Vector2(r, r * 0.9)]), c)
		"车站":
			for s: float in [-0.45, 0.45]:
				draw_line(o + Vector2(s * r, -r), o + Vector2(s * r, r), c, 2.0)
			for i in 4:
				draw_line(o + Vector2(-r * 0.95, -r * 0.8 + i * r * 0.53), o + Vector2(r * 0.95, -r * 0.8 + i * r * 0.53), c, 1.8)
		"公园", "场地":
			draw_circle(o + Vector2(0, -r * 0.3), r * 0.7, c, true, -1, true)
			draw_line(o, o + Vector2(0, r), c, 2.4)
		_:
			draw_rect(Rect2(o - Vector2(r, r) * 0.7, Vector2(r, r) * 1.4), c)
