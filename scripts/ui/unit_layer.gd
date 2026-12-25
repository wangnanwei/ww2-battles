class_name UnitLayer
extends Node2D
## The model counters standing on the map. They use the approved sample's piece.gd unchanged.

const SCALE := 1.32          ## sample size -> map size, so that one base fits one cell
const STEP_TIME := 0.24

var state: BattleState
var font: Font
var _pieces: Dictionary[String, Piece] = {}
var _ships: Array[Piece] = []
var _looks: Dictionary = {}
var _walls: Dictionary[Vector2i, Node2D] = {}
var _view := Rect2()


func setup(p_state: BattleState, p_font: Font) -> void:
	state = p_state
	font = p_font
	y_sort_enabled = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for u in state.units:
		var p := _make(u)
		add_child(p)
		_pieces[u.id] = p
	for s in state.ships:
		_ships.append(_ship(s))
		add_child(_ships[-1])
	refresh()


## Where the feet of a counter stand inside its cell.
func spot(c: Vector2i) -> Vector2:
	return state.map.center(c) + Vector2(0, 42)


func _make(u: BattleUnit) -> Piece:
	var cn := u.side == "CN"
	var p := Piece.new()
	p.setup(Piece.CN if cn else Piece.JP, u.name, 215 if u.kind == "infantry" else 225, 1 if cn else -1)
	p.set_meta("font", font)
	p.set_meta("no_tag", true)
	p.scale = Vector2.ONE * SCALE
	var s := "cn" if cn else "jp"
	var look := _look(u)
	match u.kind:
		"infantry":
			var k := {"south": "gx", "sichuan": "sc"}.get(look, s) as String
			p.add_art("units/%s_rifle" % k, 118, 44 if cn else 38, -10)
			p.add_art("units/%s_rifle" % k, 118, -34 if cn else -38, 0)
			p.add_art("units/%s_kneel" % k, 118, 10 if cn else 2, 13)
			if not cn:
				p.add_art("sandbags", 44, 58, 24)
		"column":          # a division on the march: a file of men, rifles on the shoulder
			var k := "gx" if look == "south" else "cn"
			for i in [3, 2, 1, 0]:        # the last man first, so that the leading ones stand in front
				p.add_art("units/%s_march" % k, 104, 66 - i * 40, -12 + (i % 2) * 14)
		"tank":
			p.add_gun("units/cn_tank_gun", 3, 0.63, Vector2(6, 8), Vector2(28, -65), 0.0)
			p.add_art("units/cn_tank", 100, 0, 10)
		"car":
			p.add_gun("units/jp_car_gun", 3, 0.6, Vector2(6, 7), Vector2(24.5, -69), 0.0)
			p.add_art("units/jp_car", 100, 0, 10)
	return p


## Which army a Chinese counter comes from, as battles/looks.json says: "south", "sichuan" or "" (the Central Army).
func _look(u: BattleUnit) -> String:
	if _looks.is_empty():
		_looks = JSON.parse_string(FileAccess.get_file_as_string("res://battles/looks.json"))
	var b: Dictionary = _looks.get(state.battle, {})
	for k: String in b:
		if u.id in b[k]:
			return k
	return ""


func _ship(d: Dictionary) -> Piece:
	var p := Piece.new()
	p.show_plate = false
	p.flag_at = Vector2(352, -58)
	p.flag_size = 48
	p.pole = 62
	p.setup(Piece.JP, d["name"], 300, -1)
	p.set_meta("font", font)
	p.set_meta("no_tag", true)
	for x: float in [284.0, -275.0]:
		for j in 2:
			p.add_gun("units/jp_naval_gun", 2, 0.86, Vector2(2, 6), Vector2(x - j * 7, -70 - j * 6), -0.5 if x > 0 else -0.72)
	p.add_art("units/jp_izumo", 182, 0, 12)
	p.scale = Vector2.ONE * 0.62
	p.position = (state.map.place(d["place"])["pos"] as Vector2) + Vector2(150, 60)
	d["at"] = p.position
	return p


## Sandbags across the lower edge of the cell.
func _wall(c: Vector2i) -> Node2D:
	var n := Node2D.new()
	n.position = state.map.center(c) + Vector2(0, 88)
	for x: float in [-82.0, 0.0, 82.0]:
		var s := Sprite2D.new()
		s.texture = preload("res://assets/sandbags.png")
		s.scale = Vector2.ONE * 50.0 / s.texture.get_height()
		s.position = Vector2(x, -22.0 - (6.0 if x == 0.0 else 0.0))
		n.add_child(s)
	add_child(n)
	return n


## Puts every counter where the rules say it is.
func refresh() -> void:
	for c in _walls.keys():
		if not state.forts.has(c) or state.forts[c]["hp"] <= 0 or state.forts[c]["kind"] != "barricade":
			_walls[c].queue_free()
			_walls.erase(c)
	for c in state.forts:
		if state.forts[c]["kind"] == "barricade" and state.forts[c]["hp"] > 0 and not _walls.has(c):
			_walls[c] = _wall(c)
	for u in state.units:
		var p := _pieces[u.id]
		p.modulate.a = 1.0
		p.visible = u.on_map()
		if u.on_map():
			p.position = spot(u.cell)
	_rest_flags()


func set_models_visible(on: bool) -> void:
	visible = on


## Call when the view changes. `view` is the visible part of the map.
func show_view(view: Rect2) -> void:
	_view = view.grow(300.0)       # larger than any model, and than the shaking of the view
	_rest_flags()


## A waving flag is painted anew in every frame; those outside the view need not be.
func _rest_flags() -> void:
	if not visible:
		return
	for id in _pieces:
		_pieces[id]._flag_node.visible = _view.has_point(_pieces[id].position)
	for p in _ships:
		p._flag_node.visible = _view.has_point(p.position)


func piece(id: String) -> Piece:
	return _pieces[id]


func ship() -> Piece:
	return _ships[0]         # only for battles with ships on the map


func is_vehicle(p: Piece) -> bool:
	return not p.guns.is_empty()


func walk(id: String, path: Array[Vector2i], each_step: Callable) -> Tween:
	var p := _pieces[id]
	var t := create_tween()
	for i in range(1, path.size()):
		t.tween_property(p, "position", spot(path[i]), STEP_TIME).set_trans(Tween.TRANS_SINE)
		t.parallel().tween_method(func(_v: float) -> void: _rest_flags(); each_step.call(), 0.0, 1.0, STEP_TIME)
	return t
