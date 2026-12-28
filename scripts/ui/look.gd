class_name Look
extends RefCounted
## The common look of all panels, buttons and texts: a 1937 staff war map.
## Panels are sheets of aged paper with a double ink border like a map sheet, buttons are paper tabs,
## the button most people want next is printed in ink, a hovered button gets a red grease-pencil stroke,
## a chosen one is ringed in blue pencil, headings can be framed like a red rubber stamp.
## All drawn here in code (no image files): the paper grain comes from seamless noise.

# ---- inks for dark backgrounds: the film, the memorial, labels over the map
const PAPER := Color("ddd5c0")
const DIM := Color("b8aa84")
const GOLD := Color("c9a24a")
const FAINT := Color("8f866f")
const INK := Color("1a1815")
const EDGE := Color("8f7b45")

# ---- the map sheet and what is printed or drawn on it (each ink reads at least 4.5 : 1 on the paper)
const SHEET := Color("dccfad")      ## aged paper
const TEXT := Color("2a2318")       ## printed ink: the text
const SOFT := Color("4f412a")       ## a second ink: lesser lines (on a dark page this is DIM)
const MARK := Color("6b440c")       ## sepia: headings and marks (on a dark page this is GOLD)
const PALE := Color("5d4f37")       ## sources and notes (on a dark page this is FAINT)
const RED := Color("98281a")        ## red grease pencil and stamps; the Japanese side
const BLUE := Color("1b467a")       ## blue grease pencil; the Chinese side
const RULE := Color("3a3023")       ## ink lines of the sheet
const PRINT := Color("23303f")      ## the printed button: dark blue-black ink
const OFF := Color("8c7d60")        ## a button that cannot be used now
## The same inks for [color] tags in texts
const H_TEXT := "#2a2318"
const H_SOFT := "#4f412a"
const H_MARK := "#6b440c"
const H_PALE := "#5d4f37"
const H_RED := "#98281a"
const H_BLUE := "#1b467a"
const H_OFF := "#8c7d60"

const FONT: Font = preload("res://assets/font_full.otf")
const TILE := 192           ## the paper pattern repeats every this many pixels: too far apart to be seen
const SHADE := 12           ## a sheet casts a soft shadow this wide on what lies below it

static var _paper: Image
static var _styles: Dictionary = {}


## `dark` for the few pages that stay dark (the memorial): light ink and light scroll bars.
static func theme(dark := false) -> Theme:
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 18
	t.set_color("font_color", "Label", PAPER if dark else TEXT)
	t.set_color("default_color", "RichTextLabel", PAPER if dark else TEXT)
	t.set_stylebox("separator", "HSeparator", _rule(false))
	t.set_stylebox("separator", "VSeparator", _rule(true))
	t.set_constant("separation", "HSeparator", 10)
	t.set_stylebox("panel", "TooltipPanel", slip(10))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 16)
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(k, "CheckButton", PAPER if dark else TEXT)
	t.set_color("font_disabled_color", "CheckButton", OFF)
	for k: String in ["checked", "checked_mirrored", "checked_disabled", "checked_disabled_mirrored"]:
		t.set_icon(k, "CheckButton", _tick(true, k.contains("disabled")))
	for k: String in ["unchecked", "unchecked_mirrored", "unchecked_disabled", "unchecked_disabled_mirrored"]:
		t.set_icon(k, "CheckButton", _tick(false, k.contains("disabled")))
	for bar: String in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", bar, _flat(Color(RULE, 0.12), Color(0, 0, 0, 0), 0, 3))
		t.set_stylebox("grabber", bar, _flat(Color(PAPER if dark else RULE, 0.4 if dark else 0.55), Color(0, 0, 0, 0), 0, 3))
		t.set_stylebox("grabber_highlight", bar, _flat(Color(RED, 0.7), Color(0, 0, 0, 0), 0, 3))
		t.set_stylebox("grabber_pressed", bar, _flat(Color(RED, 0.85), Color(0, 0, 0, 0), 0, 3))
	return t


## A plain box, for the few things that are not on paper (the frame counter, the photos, the memorial).
static func box(bg: Color, edge: Color, margin := 0.0) -> StyleBoxFlat:
	return _flat(bg, edge, 1, margin)


static func _flat(bg: Color, edge: Color, line: int, margin: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(line)
	s.set_corner_radius_all(2)
	if margin > 0:
		s.set_content_margin_all(margin)
	return s


## A map sheet: aged paper with a heavy outer and a fine inner ink border.
static func sheet(margin := 24.0) -> StyleBoxTexture:
	return _style("sheet", margin + 8.0, margin + 8.0)


## A small slip of the same paper with one thin ink line: messages, forecasts, cards inside a sheet.
static func slip(margin := 12.0, edge := RULE) -> StyleBoxTexture:
	return _style("slip_" + edge.to_html(false), margin, margin)


## A slip whose border is drawn in red grease pencil: an attack to confirm, a choice that matters.
static func marked(margin := 14.0) -> StyleBoxTexture:
	return _style("marked", margin + 4.0, margin + 4.0)


static func label(l: Label, fs: int, col: Color) -> Label:
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l


static func text(l: Label, s: String, fs: int, col := TEXT) -> Label:
	l.text = s
	return label(l, fs, col)


static func rich(r: RichTextLabel, fs: int, fit := true, col := TEXT) -> RichTextLabel:
	r.bbcode_enabled = true
	r.fit_content = fit
	r.add_theme_color_override("default_color", col)
	r.add_theme_font_size_override("normal_font_size", fs)
	return r


## A heading framed like a red rubber stamp on the sheet.
static func stamp(l: Label, s: String, fs: int) -> Label:
	text(l, s, fs, RED)
	l.add_theme_stylebox_override("normal", _style("stamp", roundf(10.0 + fs * 0.18), roundf(2.0 + fs * 0.08)))
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


static func button(s: String, h := 36.0, fs := 17) -> Button:
	var b := Button.new()
	b.text = s
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = h
	b.add_theme_font_size_override("font_size", fs)
	for k: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(k, _style("tab_" + k, 10.0, 3.0))
	for k in ["font_color", "font_hover_color", "font_focus_color"]:
		b.add_theme_color_override(k, TEXT)
	b.add_theme_color_override("font_pressed_color", BLUE)
	b.add_theme_color_override("font_hover_pressed_color", BLUE)
	b.add_theme_color_override("font_disabled_color", OFF)
	return b


## Marks the button that most people want next: printed in dark ink, the words in paper colour.
static func main(b: Button) -> Button:
	b.add_theme_font_size_override("font_size", 21)
	for k: String in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(k, _style("print_" + k, 12.0, 3.0))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, SHEET)
	return b


# ---- drawing the paper

## The box of a setting that is on or off: an ink square, ticked in blue pencil when on.
static func _tick(on: bool, off: bool) -> Texture2D:
	var key := "tick_%s_%s" % [on, off]
	if _styles.has(key):
		return _styles[key]
	var n := 30
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(SHEET.lightened(0.1), 0.9))
	var ink := Color(RULE, 0.35 if off else 0.9)
	for y in n:
		for x in n:
			if x < 2 or y < 2 or x >= n - 2 or y >= n - 2:
				img.set_pixel(x, y, ink)
	if on:
		var pen := Color(BLUE, 0.4 if off else 1.0)
		var a := Vector2(7, 15)
		var b := Vector2(12.5, 22)
		var c := Vector2(24, 6)
		for y in n:
			for x in n:
				var p := Vector2(x + 0.5, y + 0.5)
				var d := minf(Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p), Geometry2D.get_closest_point_to_segment(p, b, c).distance_to(p))
				if d < 2.6:
					img.set_pixel(x, y, img.get_pixel(x, y).lerp(pen, clampf(2.6 - d, 0.0, 1.0)))
	var tex := ImageTexture.create_from_image(img)
	_styles[key] = tex
	return tex


## A thin ink rule for separators.
static func _rule(vertical: bool) -> StyleBoxLine:
	var s := StyleBoxLine.new()
	s.color = Color(RULE, 0.5)
	s.thickness = 1
	s.vertical = vertical
	return s


## Each kind is drawn once and shared: the pictures are small, the styles only point to them.
static func _style(kind: String, mx: float, my: float) -> StyleBoxTexture:
	var key := "%s/%d/%d" % [kind, mx, my]
	if _styles.has(key):
		return _styles[key]
	var tex: Texture2D = _styles.get(kind)
	if tex == null:
		tex = ImageTexture.create_from_image(_draw(kind))
		_styles[kind] = tex
	var s := StyleBoxTexture.new()
	s.texture = tex
	var m := _margin(kind) + _shade(kind)
	s.texture_margin_left = m
	s.texture_margin_right = m
	s.texture_margin_top = m
	s.texture_margin_bottom = m
	s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	if kind == "stamp":
		s.draw_center = false
	var sh := _shade(kind)
	s.expand_margin_left = sh
	s.expand_margin_right = sh
	s.expand_margin_top = sh
	s.expand_margin_bottom = sh
	_styles[key] = s
	return s


## How wide the drawn border of each kind is, in pixels of its picture.
static func _margin(kind: String) -> int:
	if kind == "sheet":
		return 14
	if kind == "stamp":
		return 9
	return 8


## How far the shadow of a kind reaches past its paper: only whole sheets lie on the map with a shadow.
static func _shade(kind: String) -> int:
	return SHADE if kind == "sheet" else 0


## The paper: fine fibres and soft blotches, seamless so that it can be laid edge to edge.
static func paper() -> Image:
	if _paper:
		return _paper
	var fine := FastNoiseLite.new()
	fine.seed = 1937
	fine.noise_type = FastNoiseLite.TYPE_SIMPLEX
	fine.frequency = 0.21
	fine.fractal_octaves = 2
	var soft := FastNoiseLite.new()
	soft.seed = 813
	soft.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	soft.frequency = 0.018
	soft.fractal_octaves = 3
	var fibre := FastNoiseLite.new()        # long thin fibres along the sheet
	fibre.seed = 4
	fibre.noise_type = FastNoiseLite.TYPE_SIMPLEX
	fibre.frequency = 0.09
	fibre.fractal_octaves = 1
	var a := fine.get_seamless_image(TILE, TILE, false, false, 0.2)
	var b := soft.get_seamless_image(TILE, TILE, false, false, 0.2)
	var c := fibre.get_seamless_image(TILE, TILE / 4, false, false, 0.2)       # stretched four times along x
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	for y in TILE:
		for x in TILE:
			var g := a.get_pixel(x, y).r - 0.5
			var s := b.get_pixel(x, y).r - 0.5
			var f := absf(c.get_pixel(x, y / 4).r - 0.5)
			var k := 1.0 + g * 0.045 + s * 0.05 - (0.06 - minf(f, 0.06)) * 0.35
			img.set_pixel(x, y, Color(SHEET.r * k, SHEET.g * k, SHEET.b * (k - s * 0.05)))
	_paper = img
	return img


## One picture of a kind: the paper with its border.
static func _draw(kind: String) -> Image:
	var sh := _shade(kind)
	var m := _margin(kind) + sh
	var n := TILE + 2 * m           # the middle, which is repeated, is exactly one seamless piece of paper
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for oy: int in [-TILE, 0, TILE]:
		for ox: int in [-TILE, 0, TILE]:
			img.blit_rect(paper(), Rect2i(0, 0, TILE, TILE), Vector2i(m + ox, m + oy))
	if sh > 0:
		var sheet := _draw_sheet(img.get_region(Rect2i(sh, sh, n - 2 * sh, n - 2 * sh)))
		img.fill(Color(0, 0, 0, 0))
		_shadow(img, sh)
		img.blend_rect(sheet, Rect2i(Vector2i.ZERO, sheet.get_size()), Vector2i(sh, sh))
		return img
	match kind:
		"marked":
			_edge_wear(img, 6, 0.08)
			_pencil(img, 2, 3, RED, 0.85)
		"stamp":
			img = Image.create(n, n, false, Image.FORMAT_RGBA8)
			img.fill(Color(RED, 0.0))
			_frame(img, 1, 3, RED, 1.0)
			_frame(img, 6, 1, RED, 1.0)
			_stamp_wear(img)
		"tab_normal":
			_frame(img, 1, 1, RULE, 0.65)
		"tab_hover":
			_tint(img, Color(1.045, 1.04, 1.02))
			_frame(img, 1, 1, RULE, 0.85)
			_stroke(img, n - 7, 4, RED, 0.95)
		"tab_pressed", "tab_hover_pressed":
			_tint(img, Color(0.91, 0.91, 0.92) if kind == "tab_pressed" else Color(0.95, 0.95, 0.96))
			_pencil(img, 1, 3, BLUE, 0.9)
		"tab_disabled":
			_tint(img, Color(1.0, 1.0, 1.0), 0.4)
			_frame(img, 1, 1, RULE, 0.3)
		_:
			if kind.begins_with("print_"):
				var ink := PRINT
				if kind == "print_hover":
					ink = PRINT.lightened(0.16)
				elif kind == "print_pressed":
					ink = PRINT.darkened(0.25)
				elif kind == "print_hover_pressed":
					ink = PRINT.lightened(0.08)
				_print(img, ink)
				_frame(img, 4, 1, SHEET, 0.5)
			elif kind.begins_with("slip_"):
				_edge_wear(img, 5, 0.06)
				_frame(img, 1, 1, Color(kind.trim_prefix("slip_")), 0.85)
	return img


## A map sheet: worn edges, a heavy neat line and a fine line inside it.
static func _draw_sheet(img: Image) -> Image:
	_edge_wear(img, 12, 0.12)
	_frame(img, 2, 3, RULE, 0.92)
	_frame(img, 9, 1, RULE, 0.75)
	return img


## A soft shadow falling a little down and to the right of the paper.
static func _shadow(img: Image, sh: int) -> void:
	var n := img.get_width()
	var paper_rect := Rect2(sh + 2, sh + 4, n - 2 * sh, n - 2 * sh)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := Vector2(maxf(maxf(paper_rect.position.x - p.x, p.x - paper_rect.end.x), 0.0), maxf(maxf(paper_rect.position.y - p.y, p.y - paper_rect.end.y), 0.0)).length()
			var a := 0.42 * pow(clampf(1.0 - d / sh, 0.0, 1.0), 2.0)
			img.set_pixel(x, y, Color(0.03, 0.025, 0.02, a))


## Lines along all four sides, `at` pixels in from the edge.
static func _frame(img: Image, at: int, width: int, col: Color, alpha: float) -> void:
	var n := img.get_width()
	for r: Rect2i in [Rect2i(at, at, n - 2 * at, width), Rect2i(at, n - at - width, n - 2 * at, width), Rect2i(at, at + width, width, n - 2 * at - 2 * width), Rect2i(n - at - width, at + width, width, n - 2 * at - 2 * width)]:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var under := img.get_pixel(x, y)
				if under.a == 0.0:
					img.set_pixel(x, y, Color(col, alpha))
				else:
					img.set_pixel(x, y, Color(under.lerp(col, alpha), under.a))


## The paper darkens and yellows a little towards its edges, as old sheets do.
static func _edge_wear(img: Image, depth: int, amount: float) -> void:
	var n := img.get_width()
	for y in n:
		for x in n:
			var d := mini(mini(x, y), mini(n - 1 - x, n - 1 - y))
			if d >= depth:
				continue
			var k := amount * (1.0 - float(d) / depth)
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.r * (1.0 - k), c.g * (1.0 - k * 1.1), c.b * (1.0 - k * 1.5), c.a))


static func _tint(img: Image, k: Color, fade := 0.0) -> void:
	var light := SHEET.lightened(0.12)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.r * k.r, c.g * k.g, c.b * k.b).lerp(light, fade))


## How much the paper's tooth makes a waxy pencil skip at this point, 0 .. about 1.
static func _tooth(x: int, y: int) -> float:
	var n := TILE
	x = posmod(x, n)
	y = posmod(y, n)
	return maxf((paper().get_pixel((x * 3 + 11) % n, (y * 5 + 7) % n).r / SHEET.r - 0.985) * 14.0, 0.0)


## A grease-pencil line round the sheet: waxy, a little uneven, the paper shows through.
static func _pencil(img: Image, at: int, width: int, col: Color, alpha: float) -> void:
	var n := img.get_width()
	for y in n:
		for x in n:
			var d := mini(mini(x, y), mini(n - 1 - x, n - 1 - y))
			if d < at or d >= at + width:
				continue
			var a := clampf(alpha - _tooth(x, y) * 0.5, 0.3, 1.0)
			img.set_pixel(x, y, img.get_pixel(x, y).lerp(col, a))


## A pencil stroke across the bottom: the underline of a hovered tab.
static func _stroke(img: Image, y0: int, width: int, col: Color, alpha: float) -> void:
	for y in range(y0, y0 + width):
		for x in img.get_width():
			var a := clampf(alpha - _tooth(x * 2, y) * 0.6, 0.25, 1.0) * (0.7 if y == y0 or y == y0 + width - 1 else 1.0)
			img.set_pixel(x, y, img.get_pixel(x, y).lerp(col, a))


## Ink printed solid, with the paper's grain still in it.
static func _print(img: Image, ink: Color) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var k := img.get_pixel(x, y).r / SHEET.r
			img.set_pixel(x, y, Color(ink.r * (0.75 + 0.25 * k), ink.g * (0.75 + 0.25 * k), ink.b * (0.75 + 0.25 * k)))


## A rubber stamp never inks evenly.
static func _stamp_wear(img: Image) -> void:
	var n := img.get_width()
	for y in n:
		for x in n:
			var c := img.get_pixel(x, y)
			if c.a == 0.0:
				continue
			c.a *= clampf(1.0 - _tooth(x + 40, y * 2) * 0.55, 0.45, 1.0)
			img.set_pixel(x, y, c)


## Whether a battle uses the calmer look (paler map, unit plates, less text): the battles listed in battles/look.json.
static func clean(battle: String) -> bool:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://battles/look.json")) if FileAccess.file_exists("res://battles/look.json") else null
	return d is Dictionary and battle in (d.get("clean_battles", []) as Array)
