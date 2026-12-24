class_name Look
extends RefCounted
## The common look of all panels, buttons and texts.

const PAPER := Color("ddd5c0")
const DIM := Color("b8aa84")
const GOLD := Color("c9a24a")
const FAINT := Color("8f866f")
const INK := Color("1a1815")
const EDGE := Color("8f7b45")
const FONT: Font = preload("res://assets/font_full.otf")


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 18
	return t


static func box(bg: Color, edge: Color, margin := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(2)
	if margin > 0:
		s.set_content_margin_all(margin)
	return s


static func label(l: Label, fs: int, col: Color) -> Label:
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l


static func text(l: Label, s: String, fs: int, col := PAPER) -> Label:
	l.text = s
	return label(l, fs, col)


static func rich(r: RichTextLabel, fs: int, fit := true) -> RichTextLabel:
	r.bbcode_enabled = true
	r.fit_content = fit
	r.add_theme_color_override("default_color", PAPER)
	r.add_theme_font_size_override("normal_font_size", fs)
	return r


static func button(s: String, h := 36.0, fs := 17) -> Button:
	var b := Button.new()
	b.text = s
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = h
	b.add_theme_font_size_override("font_size", fs)
	for k: Array in [["normal", "2a261f", "5d5238"], ["hover", "3a3428", "a08a4e"], ["pressed", "4a4026", "c9a24a"], ["hover_pressed", "544a2e", "d8b45c"], ["disabled", "1d1a16", "3a3428"]]:
		b.add_theme_stylebox_override(k[0], box(Color(k[1]), Color(k[2])))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, PAPER)
	b.add_theme_color_override("font_disabled_color", Color("5d5644"))
	return b


## Marks the button that most people want next.
static func main(b: Button) -> Button:
	b.add_theme_font_size_override("font_size", 21)
	b.add_theme_stylebox_override("normal", box(Color("35526f"), Color("8fb7d6")))
	b.add_theme_stylebox_override("hover", box(Color("41658a"), Color("cfe0ec")))
	b.add_theme_stylebox_override("pressed", box(Color("2a415a"), Color("cfe0ec")))
	return b
