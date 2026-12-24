class_name UnitLayer
extends Node2D
## The model counters standing on the map. They use the approved sample's piece.gd unchanged.

const SCALE := 1.32          ## sample size -> map size, so that one base fits one cell
const STEP_TIME := 0.24

var state: BattleState
var font: Font
var _pieces: Dictionary[String, Piece] = {}
var _ships: Array[Piece] = []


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
	match u.kind:
		"infantry":
			p.add_art("units/%s_rifle" % s, 118, 44 if cn else 38, -10)
			p.add_art("units/%s_rifle" % s, 118, -34 if cn else -38, 0)
			p.add_art("units/%s_kneel" % s, 118, 10 if cn else 2, 13)
			if not cn:
				p.add_art("sandbags", 44, 58, 24)
		"tank":
			p.add_gun("units/cn_tank_gun", 3, 0.63, Vector2(6, 8), Vector2(28, -65), 0.0)
			p.add_art("units/cn_tank", 100, 0, 10)
		"car":
			p.add_gun("units/jp_car_gun", 3, 0.6, Vector2(6, 7), Vector2(24.5, -69), 0.0)
			p.add_art("units/jp_car", 100, 0, 10)
	return p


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


## Puts every counter where the rules say it is.
func refresh() -> void:
	for u in state.units:
		var p := _pieces[u.id]
		p.visible = u.on_map()
		if u.on_map():
			p.position = spot(u.cell)


func set_models_visible(on: bool) -> void:
	visible = on


func piece(id: String) -> Piece:
	return _pieces[id]


func walk(u: BattleUnit, path: Array[Vector2i], each_step: Callable) -> Tween:
	var p := _pieces[u.id]
	var t := create_tween()
	for i in range(1, path.size()):
		t.tween_property(p, "position", spot(path[i]), STEP_TIME).set_trans(Tween.TRANS_SINE)
		t.parallel().tween_method(func(_v: float) -> void: each_step.call(), 0.0, 1.0, STEP_TIME)
	return t
