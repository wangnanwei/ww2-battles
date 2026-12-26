class_name CommanderPage
extends CenterContainer
## 各部队的将领: everyone of battles/portraits.json, grouped by battle, with their heads; on the right the one chosen:
## the large head (示意像 or the player's photo with its source), his years, every post in the four battles with the
## days, the line about him and the sources. Opened from 将领与英烈 in the main menu.

signal back

var buttons: Dictionary[String, Button] = {}
var detail: RichTextLabel
var head := TextureRect.new()
var chosen := ""


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Look.theme()


func _ready() -> void:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(1760, 0)
	p.add_theme_stylebox_override("panel", Look.box(Color(Look.INK, 0.97), Look.EDGE, 30))
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	v.add_child(Look.text(Label.new(), "各部队的将领", 36))
	var why := Look.text(Label.new(), "游戏里每个中国部队在那几天由谁指挥，按日期对上。头像是用代码画的示意像，不是照片，也不是本人的相貌；你按“老照片下载”说明核对授权、放进照片以后，这里和战场上就改用照片。职务和日期都有来源，查不准的标【推定】。", 17, Look.DIM)
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.custom_minimum_size.x = 1690
	v.add_child(why)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	v.add_child(row)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(1040, 720)
	row.add_child(scroll)
	var cols := VBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(cols)
	var groups: Array = []
	for b: Dictionary in Session.battles():
		groups.append([b["id"], b["name"], b["date"]])
	groups.append(["", "四场地图以外", "宝山、月浦、四行仓库等"])
	for g: Array in groups:
		var people := _of(g[0])
		if people.is_empty():
			continue
		cols.add_child(Look.text(Label.new(), "%s　%s" % [g[1], g[2]], 22, Look.GOLD))
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		cols.add_child(grid)
		for e: Array in people:
			grid.add_child(_button(e[0], e[1], g[0]))
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	row.add_child(right)
	head.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	head.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.custom_minimum_size = Vector2(240, 300)
	head.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	right.add_child(head)
	detail = Look.rich(RichTextLabel.new(), 17, false)
	detail.custom_minimum_size = Vector2(600, 400)
	detail.fit_content = false
	detail.scroll_active = true
	right.add_child(detail)
	var b := Look.button("返回", 46, 19)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.custom_minimum_size.x = 180
	b.pressed.connect(func() -> void: back.emit())
	buttons["back"] = b
	v.add_child(b)
	if not Portraits.all().is_empty():
		show_person(Portraits.all()[0]["id"])


## The people of a battle, the highest post first: [[person, post]]; for "" those with no post on the maps.
func _of(battle: String) -> Array:
	var out: Array = []
	for p: Dictionary in Portraits.all():
		var best: Dictionary = {}
		for q: Dictionary in p["posts"]:
			if q["battle"] == battle and (best.is_empty() or int(q["level"]) > int(best["level"])):
				best = q
		if battle == "" and (p["posts"] as Array).is_empty():
			best = {"post": Heroes.one(p.get("hero", "")).get("rank", ""), "level": 0}
		if not best.is_empty():
			out.append([p, best])
	out.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]["level"]) > int(b[1]["level"]))
	return out


func _button(p: Dictionary, q: Dictionary, battle: String) -> Button:
	var b := Look.button("%s\n%s" % [p["name"], q["post"]], 70, 14)
	b.icon = Portraits.badge(p["id"])
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 54)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.x = 250
	b.clip_text = true
	b.pressed.connect(func() -> void: show_person(p["id"]))
	buttons["%s_%s" % [battle, p["id"]]] = b
	return b


func show_person(id: String) -> void:
	var p := Portraits.one(id)
	if p.is_empty():
		return
	chosen = id
	head.texture = Portraits.texture(id)
	var t := "[font_size=32]%s[/font_size]　[color=#b8aa84]%s[/color]" % [p["name"], p["life"]]
	t += "\n[font_size=13][color=#c9a24a]%s[/color][/font_size]" % Portraits.caption(id).replace("[", "[lb]")
	if not (p["posts"] as Array).is_empty():
		t += "\n\n[color=#c9a24a]在游戏里[/color]\n" + Portraits.posts_text(p)
	t += "\n\n" + String(p["line"]).replace("[", "[lb]")
	if p.get("hero", "") != "":
		t += "\n[color=#8f866f]他的事迹见“将领与英烈”。[/color]"
	t += "\n\n[font_size=14][color=#8f866f]来源：%s【%s】[/color][/font_size]" % [String(p["src"]).replace("[", "[lb]"), p["tag"]]
	detail.text = t
