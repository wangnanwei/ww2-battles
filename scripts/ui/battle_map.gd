extends Node2D
## First step of the game: the battlefield to look at. Puts the parts together and fills the side panel.

const BATTLE := "res://battles/shanghai_1937"
const PANEL := 380.0
const PAPER := Color("ddd5c0")

var map: HexMap
var ground := MapGround.new()
var cam := MapCamera.new()
var over := MapOverlay.new()
var font: Font = preload("res://assets/font_full.otf")
var _info := RichTextLabel.new()


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("1d1a16"))
	map = HexMap.load_file(BATTLE + "/map.json")
	ground.setup(BATTLE + "/map", map.size)
	add_child(ground)
	var hq := Sprite2D.new()
	hq.texture = load("res://assets/hq.png")
	hq.scale = Vector2.ONE * 0.30
	hq.position = (map.place("hq")["pos"] as Vector2) + Vector2(45, -60)
	hq.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(hq)
	_grade()
	var ui := CanvasLayer.new()
	ui.layer = 2
	add_child(ui)
	over.map = map
	over.cam = cam
	over.font = font
	ui.add_child(over)
	_panel(ui)
	cam.map_size = map.size
	cam.panel = PANEL
	add_child(cam)
	cam.view_changed.connect(_on_view)
	cam.clicked.connect(_on_click)
	get_viewport().size_changed.connect(func() -> void: cam.set_view(cam.position, cam.zoom.x))
	cam.set_view(Vector2(5200, 4700), 0.165)
	_describe(HexMap.NONE)


## The same film grading that the approved sample uses.
func _grade() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/grade.gdshader")
	r.material = m
	layer.add_child(r)


func _panel(ui: CanvasLayer) -> void:
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 19
	var bg := PanelContainer.new()
	bg.theme = th
	bg.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	bg.offset_left = -PANEL
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.1, 0.095, 0.085, 0.97)
	st.border_color = Color("8f7b45")
	st.border_width_left = 2
	st.set_content_margin_all(20)
	bg.add_theme_stylebox_override("panel", st)
	ui.add_child(bg)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	bg.add_child(box)
	_text(box, "淞沪会战", 34)
	_text(box, "市区攻坚　1937年8月", 20, Color("b8aa84"))
	box.add_child(HSeparator.new())
	_text(box, "地点（点一下就过去）", 18, Color("b8aa84"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	var short := {"hq": "陆战队司令部"}
	for p in map.places:
		if p["level"] == 1 or p["id"] in ["huangpu", "suzhou", "british", "french"]:
			var b := _button(short.get(p["id"], p["name"]))
			b.pressed.connect(_go.bind(p))
			grid.add_child(b)
	box.add_child(HSeparator.new())
	_info.bbcode_enabled = true
	_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info.add_theme_color_override("default_color", PAPER)
	_info.add_theme_font_size_override("normal_font_size", 19)
	box.add_child(_info)
	var row := GridContainer.new()
	row.columns = 3
	row.add_theme_constant_override("h_separation", 8)
	box.add_child(row)
	var g := _button("六角格")
	g.toggle_mode = true
	g.button_pressed = true
	g.toggled.connect(func(on: bool) -> void: over.show_grid = on; over.queue_redraw())
	row.add_child(g)
	var n := _button("地名")
	n.toggle_mode = true
	n.button_pressed = true
	n.toggled.connect(func(on: bool) -> void: over.show_names = on; over.queue_redraw())
	row.add_child(n)
	var w := _button("看全图")
	w.pressed.connect(func() -> void: cam.fly_to(map.size * 0.5, cam.limits().x))
	row.add_child(w)
	_text(box, "拖动：移动地图　滚轮或双指开合：缩放", 15, Color("8f866f"))


func _text(to: Control, s: String, fs: int, col := PAPER) -> void:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	to.add_child(l)


func _button(s: String) -> Button:
	var b := Button.new()
	b.text = s
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 38)
	b.add_theme_font_size_override("font_size", 18)
	for k: Array in [["normal", "2a261f", "5d5238"], ["hover", "3a3428", "a08a4e"], ["pressed", "4a4026", "c9a24a"], ["hover_pressed", "544a2e", "d8b45c"]]:
		var s2 := StyleBoxFlat.new()
		s2.bg_color = Color(k[1])
		s2.border_color = Color(k[2])
		s2.set_border_width_all(1)
		s2.set_corner_radius_all(2)
		b.add_theme_stylebox_override(k[0], s2)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, PAPER)
	return b


func _go(p: Dictionary) -> void:
	var area: bool = p["level"] == 0
	cam.fly_to(p["pos"], 0.26 if area else minf(0.62, cam.limits().y))
	over.picked = HexMap.NONE if area else p["cell"]
	_describe(p["cell"], p)


func _on_view() -> void:
	ground.show_view(cam.visible_rect(), cam.zoom.x)
	over.queue_redraw()


func _on_click(at: Vector2) -> void:
	over.picked = map.cell_at(at)
	over.queue_redraw()
	_describe(over.picked)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var c := map.cell_at(cam.visible_rect().position + e.position / cam.zoom.x)
		if c != over.hover:
			over.hover = c
			over.queue_redraw()


func _describe(c: Vector2i, p := {}) -> void:
	if c == HexMap.NONE:
		_info.text = "[color=#b8aa84]点地图上的一格，可以看地形和说明。[/color]"
		return
	if p.is_empty():
		p = map.place_in(c)
	var t := ""
	if not p.is_empty():
		t += "[font_size=25]%s[/font_size]\n%s\n[color=#c9a24a]【%s】[/color]\n\n" % [p["name"], p["note"], p["tag"]]
		if p["level"] == 0:
			_info.text = t
			return
	var d := map.terrain(c)
	t += "[color=#b8aa84]地形[/color]　%s\n" % d["name"]
	if d["infantry"] == 0:
		t += "部队不能进入"
		if not d["shell"]:
			t += "，也不能炮击"
	else:
		t += "[color=#b8aa84]步兵移动[/color]　%d\n" % d["infantry"]
		t += "[color=#b8aa84]战车移动[/color]　%s\n" % (str(d["vehicle"]) if d["vehicle"] > 0 else "不能进入")
		t += "[color=#b8aa84]防守减伤[/color]　%d%%" % d["cover"]
	_info.text = t
