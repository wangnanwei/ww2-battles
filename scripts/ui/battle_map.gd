extends Node2D
## The battle screen: joins the rules (BattleState) to the map, the counters and the panel.

const BATTLE := "res://battles/shanghai_1937"
const MODELS_FROM := 0.30       ## below this zoom small signs replace the models
const NIGHT := Color(0.60, 0.67, 0.84)
const NIGHT_UNITS := Color(1.35, 1.28, 1.12)   ## counters stay readable in the dark

var state: BattleState
var map: HexMap
var ground := MapGround.new()
var units := UnitLayer.new()
var cam := MapCamera.new()
var over := MapOverlay.new()
var hud := Hud.new()
var font: Font = preload("res://assets/font_full.otf")
var _world := Node2D.new()
var _reach: Dictionary[Vector2i, Dictionary] = {}
var _busy := false


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("1d1a16"))
	state = BattleState.load_battle(BATTLE)
	map = state.map
	add_child(_world)
	ground.setup(BATTLE + "/map", map.size)
	_world.add_child(ground)
	var hq := Sprite2D.new()
	hq.texture = load("res://assets/hq.png")
	hq.scale = Vector2.ONE * 0.30
	hq.position = map.center(map.place("hq")["cell"]) + Vector2(20, -72)
	hq.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_world.add_child(hq)
	units.setup(state, font)
	_world.add_child(units)
	_grade()
	var ui := CanvasLayer.new()
	ui.layer = 2
	add_child(ui)
	over.map = map
	over.cam = cam
	over.font = font
	over.state = state
	over.layer = units
	ui.add_child(over)
	hud.layer = 3
	hud.setup(state, font)
	add_child(hud)
	hud.pressed.connect(_on_button)
	hud.place_chosen.connect(_go)
	cam.map_size = map.size
	cam.panel = Hud.WIDTH
	add_child(cam)
	cam.view_changed.connect(_on_view)
	cam.clicked.connect(_on_click)
	cam.cancelled.connect(func() -> void: select(null))
	get_viewport().size_changed.connect(func() -> void: cam.set_view(cam.position, cam.zoom.x))
	cam.set_view(Vector2(4700, 4300), 0.2)
	select(null)
	_refresh()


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


func _refresh() -> void:
	units.refresh()
	var night := state.phase != BattleState.Phase.DEPLOY and state.is_night()
	create_tween().tween_property(_world, "modulate", NIGHT if night else Color.WHITE, 0.5)
	units.modulate = NIGHT_UNITS if night else Color.WHITE
	hud.update(state.can_undo(), state.waiting().size() if state.phase == BattleState.Phase.PLAY else 0)
	over.queue_redraw()


func _on_view() -> void:
	ground.show_view(cam.visible_rect(), cam.zoom.x)
	units.set_models_visible(cam.zoom.x >= MODELS_FROM)
	over.queue_redraw()


# ---- choosing and moving

func select(u: BattleUnit) -> void:
	over.selected = u.id if u else ""
	over.picked = u.cell if u else HexMap.NONE
	over.marks.clear()
	over.route.clear()
	_reach = {}
	if u and u.side == BattleState.PLAYER:
		if state.phase == BattleState.Phase.DEPLOY:
			for c in state.deploy_cells(u):
				over.marks[c] = "place"
		else:
			_reach = state.reach(u)
			for c in _reach:
				if state.can_stop(_reach, c):
					over.marks[c] = "stop" if _reach[c]["stop"] else "go"
	hud.describe(_unit_text(u) if u else _hint())
	over.queue_redraw()


func _on_click(at: Vector2) -> void:
	if _busy or hud.card_open():
		return
	var c := map.cell_at(at)
	var sel := state.unit(over.selected) if over.selected != "" else null
	if sel and over.marks.has(c):
		if state.phase == BattleState.Phase.DEPLOY:
			state.deploy(sel, c)
			_refresh()
			select(sel)
		else:
			_move(sel, c)
		return
	var u := state.unit_at(c)
	if u:
		select(u)
		return
	select(null)
	over.picked = c
	if c != HexMap.NONE:
		hud.describe(_cell_text(c, {}))


func _move(u: BattleUnit, c: Vector2i) -> void:
	var held := state.owners.duplicate()
	var path := state.move(u, c)
	if path.is_empty():
		return
	_busy = true
	select(null)
	if units.visible or cam.zoom.x < MODELS_FROM:
		await units.walk(u, path, over.queue_redraw).finished
	_busy = false
	_refresh()
	select(u)
	for id in state.owners:
		if state.owners[id] != held[id]:
			hud.toast("%s 占领 %s" % [u.name, map.place(id)["name"]])


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var c := map.cell_at(cam.visible_rect().position + e.position / cam.zoom.x)
		if c != over.hover:
			over.hover = c
			over.route.clear()
			if not _reach.is_empty() and state.can_stop(_reach, c):
				over.route = state.path(state.unit(over.selected), _reach, c)
			over.queue_redraw()
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				select(null)
			KEY_N, KEY_TAB:
				_on_button("next")
			KEY_Z:
				_on_button("undo")


# ---- buttons

func _on_button(what: String) -> void:
	if _busy:
		return
	if hud.card_open() and what != "card_ok":
		return
	match what:
		"card_ok":
			hud.hide_card()
		"restore":
			state.restore_deployment()
			select(null)
			_refresh()
			hud.toast("已恢复历史部署")
		"start":
			state.start()
			select(null)
			_refresh()
			_autosave()
			_show_day([])
		"next":
			_next()
		"undo":
			var u := state.undo()
			if u:
				_refresh()
				select(u)
		"end":
			_end_turn()
		"save":
			hud.toast("已保存" if SaveFile.write("manual", state.to_dict()) else "保存失败，磁盘可能写不进去")
		"load":
			_load("manual", "还没有保存过")
		"load_auto":
			_load("auto", "还没有自动存档")
		"grid":
			over.show_grid = not over.show_grid
			over.queue_redraw()
		"names":
			over.show_names = not over.show_names
			over.queue_redraw()
		"all":
			cam.fly_to(map.size * 0.5, cam.limits().x)


func _next() -> void:
	var w := state.waiting()
	if state.phase != BattleState.Phase.PLAY or w.is_empty():
		return
	var i := 0
	for k in w.size():
		if w[k].id == over.selected:
			i = (k + 1) % w.size()
	select(w[i])
	cam.fly_to(map.center(w[i].cell), maxf(cam.zoom.x, 0.42))


func _end_turn() -> void:
	if state.phase != BattleState.Phase.PLAY:
		return
	var last := state.turn
	var come := state.end_turn()
	select(null)
	_refresh()
	if state.phase == BattleState.Phase.OVER:
		hud.show_card("[font_size=30]本章结束[/font_size]\n\n8月23日，日军第3、第11师团在吴淞、川沙一带登陆，战局改变。\n\n[color=#b8aa84]胜负和结算画面还没有做，会在后面的步骤加入。[/color]")
		return
	_autosave()
	if state.day() != state.day(last):
		_show_day(come)
	else:
		hud.toast(state.date_text() + "　" + ("移动力减1" if state.is_night() else ""))
		if not come.is_empty():
			_show_day(come)


func _show_day(come: Array[BattleUnit]) -> void:
	var d := state.day_info()
	var t := "[font_size=30]%s[/font_size]" % state.date_text()
	if d.get("weather", "") != "":
		t += "　[color=#b8aa84]天气：%s[/color]" % d["weather"]
	t += "\n\n[color=#b8aa84]历史上的这一天[/color]\n%s\n[font_size=15][color=#8f866f]来源：%s[/color][/font_size]" % [d["text"], d["source"]]
	if not come.is_empty():
		t += "\n\n[color=#c9a24a]到达战场[/color]"
		for u in come:
			t += "\n%s　%s" % ["中国军队" if u.side == "CN" else "日军", u.full]
	hud.show_card(t)


func _autosave() -> void:
	if not SaveFile.write("auto", state.to_dict()):
		hud.toast("自动保存失败，磁盘可能写不进去")


func _load(slot: String, none: String) -> void:
	var d := SaveFile.read(slot)
	if d.is_empty():
		hud.toast(none)
	elif state.from_dict(d):
		select(null)
		_refresh()
		hud.toast("已读取：" + ("战前部署" if state.phase == BattleState.Phase.DEPLOY else state.date_text()))
	else:
		hud.toast("这个存档和现在的版本不匹配")


func _go(p: Dictionary) -> void:
	var area: bool = p["level"] == 0
	select(null)
	cam.fly_to(p["pos"], 0.26 if area else minf(0.62, cam.limits().y))
	over.picked = HexMap.NONE if area else p["cell"]
	hud.describe(_cell_text(p["cell"], p))


# ---- texts for the panel

func _hint() -> String:
	if state.phase == BattleState.Phase.DEPLOY:
		return "[color=#b8aa84]现在是历史上的位置。可以直接开始，也可以先调整。[/color]"
	return "[color=#b8aa84]点一个中国部队：圆点是能走到的格子，方块是走到后必须停下的格子。[/color]"


func _unit_text(u: BattleUnit) -> String:
	var t := "[font_size=23]%s[/font_size]\n[color=#b8aa84]%s[/color]\n" % [u.name, u.full]
	t += "%s　兵力 %d" % [u.kind_name(), u.strength]
	if u.side == BattleState.PLAYER and state.phase == BattleState.Phase.PLAY:
		t += "　移动 %d / %d" % [u.left, state.full_move(u)]
	else:
		t += "　移动 %d" % BattleUnit.KINDS[u.kind]["move"]
	t += "\n%s\n[color=#c9a24a]【%s】[/color]\n" % [u.note, u.tag]
	var d := map.terrain(u.cell)
	t += "[color=#b8aa84]所在地形[/color]　%s，减伤 %d%%" % [d["name"], d["cover"]]
	return t


func _cell_text(c: Vector2i, p: Dictionary) -> String:
	if p.is_empty():
		p = map.place_in(c)
	var t := ""
	if not p.is_empty():
		t += "[font_size=23]%s[/font_size]\n%s\n[color=#c9a24a]【%s】[/color]\n" % [p["name"], p["note"], p["tag"]]
		if p["level"] == 0:
			return t
	var d := map.terrain(c)
	t += "[color=#b8aa84]地形[/color]　%s\n" % d["name"]
	if d["infantry"] == 0:
		return t + "部队不能进入" + ("" if d["shell"] else "，也不能炮击")
	t += "[color=#b8aa84]步兵移动[/color] %d　[color=#b8aa84]战车移动[/color] %s　[color=#b8aa84]减伤[/color] %d%%" % [d["infantry"], str(d["vehicle"]) if d["vehicle"] > 0 else "不能进入", d["cover"]]
	return t
