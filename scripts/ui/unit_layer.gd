class_name UnitLayer
extends Node2D
## The model counters standing on the map. They use the approved sample's piece.gd unchanged.
## Infantry is not a plate with three men: close up it is a company of small groups spread over its cell, men kneeling
## and standing behind sandbags; seen from far away it is a crowd under a large flag. Both thin out as the unit loses men.

const SCALE := 1.32          ## sample size -> map size, so that one base fits one cell
const STEP_TIME := 0.24

var state: BattleState
var font: Font
var _pieces: Dictionary[String, Piece] = {}
var _ships: Array[Piece] = []
var _looks: Dictionary = {}
var _walls: Dictionary[Vector2i, Node2D] = {}
var _view := Rect2()
var models_on := true               ## close up: the models; far away: the crowds (and small signs for vehicles)
var _drawn: Dictionary[String, String] = {}       ## unit id -> what its men were last drawn for (strength, works)
var _crowds: Dictionary[String, Node2D] = {}


const FLAGS := {"CN": preload("res://assets/flag_cn.png"), "JP": preload("res://assets/flag_jp.png")}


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
			p.show_plate = false          # no base: the men stand on the ground itself
			p.flag_at = Vector2(0, -42 / SCALE)         # in the middle of the cell, among the groups
			p.pole = 100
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
	if u.kind in ["infantry", "column"]:
		var c := Node2D.new()          # the crowd seen from far away; drawn in refresh()
		c.visible = false
		p.add_child(c)
		_crowds[u.id] = c
	return p


## The men of a unit: how many and with what cover. Drawn again only when one of these changes.
func _men_key(u: BattleUnit) -> String:
	return "%d|%s" % [u.strength, not state.fort_for(u.cell, u.side).is_empty() or u.side != "CN"]


func _kit(u: BattleUnit) -> String:
	if u.side != "CN":
		return "jp"
	return {"south": "gx", "sichuan": "sc"}.get(_look(u), "cn")


## Close up: three men for each point of strength, in groups of three or four spread over the cell, kneeling and standing;
## behind sandbags where the unit has works (the Japanese always have some cover).
func _groups(p: Piece, u: BattleUnit) -> void:
	for c in p.art.get_children():
		c.queue_free()
	var R := state.map.radius / SCALE
	var o := Vector2(0, -42 / SCALE)               # the middle of the cell, in the piece's own measure
	var r := RandomNumberGenerator.new()
	r.seed = hash(u.id)
	var men := clampi(u.strength * 3, 3, 30)
	var groups := clampi(ceili(men / 3.5), 1, 9)
	var cover := not state.fort_for(u.cell, u.side).is_empty() or u.side != "CN"
	var spots: Array[Vector2] = []
	for g in groups:
		var a := TAU * g / groups + r.randf_range(-0.3, 0.3) + 0.4
		var far := (0.62 if g % 2 == 0 else 0.36) if groups > 2 else (0.5 if groups > 1 else 0.0)
		spots.append(o + Vector2(cos(a) * R * far, sin(a) * R * far * 0.62 + R * 0.08))
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)       # the far ones first
	var kit := _kit(u)
	var left := men
	for i in spots.size():
		var q := spots[i]
		var k := ceili(left / float(spots.size() - i))
		left -= k
		p.art.add_child(_ground(q + Vector2(0, R * 0.03), Vector2(R * 0.36, R * 0.15), u.side))
		for j in k:
			var at := q + Vector2((j - (k - 1) * 0.5) * R * 0.19, r.randf_range(-1, 1) * R * 0.05)
			p.add_art("units/%s_%s" % [kit, "rifle" if j % 3 == 0 else "kneel"], R * 0.5, at.x, at.y)
		if cover:
			p.add_art("sandbags", R * 0.17, q.x + R * 0.2, q.y + R * 0.06)


## Far away: a crowd of men under a large flag, eight for each point of strength.
func _crowd(c: Node2D, u: BattleUnit) -> void:
	for n in c.get_children():
		n.queue_free()
	var R := state.map.radius / SCALE
	var o := Vector2(0, -42 / SCALE)
	var r := RandomNumberGenerator.new()
	r.seed = hash(u.id) + 7
	c.add_child(_ground(o + Vector2(0, R * 0.12), Vector2(R * 1.2, R * 0.7), u.side))
	var men := clampi(u.strength * 8, 10, 80)
	var pts: Array[Vector2] = []
	for i in men:
		pts.append(o + Vector2(clampf(r.randfn(0, R * 0.5), -R * 1.0, R * 1.0), clampf(r.randfn(0, R * 0.26), -R * 0.52, R * 0.52) + R * 0.12))
	pts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	var kit := _kit(u)
	var flip := -1.0 if u.side != "CN" else 1.0
	for q in pts:
		var t: Texture2D = load("res://assets/units/%s_%s.png" % [kit if u.kind != "column" else ("gx" if kit == "gx" else "cn"), "march" if u.kind == "column" else "rifle"])
		var sp := Sprite2D.new()
		sp.texture = t
		var k := R * 0.85 / t.get_height()
		sp.scale = Vector2(k * flip, k)
		sp.position = q - Vector2(0, R * 0.42)
		c.add_child(sp)
	var flag := Node2D.new()             # a large flag in the middle: what the eye finds first from far away
	var tex: Texture2D = FLAGS[u.side]
	flag.draw.connect(func() -> void:
		var foot := o + Vector2(0, R * 0.05)
		var top := foot - Vector2(0, R * 1.6)
		flag.draw_line(foot, top, Color("1d1a16"), 9.0, true)
		var w := R * 1.05
		flag.draw_texture_rect(tex, Rect2(top + Vector2(0 if flip > 0 else -w, 0), Vector2(w, w * tex.get_height() / tex.get_width())), false))
	c.add_child(flag)


## A soft shadow under a group, tinted blue for the Chinese and red for the Japanese, so the sides tell apart.
func _ground(at: Vector2, size: Vector2, side: String) -> Node2D:
	var n := Node2D.new()
	var tint := (Piece.CN if side == "CN" else Piece.JP).darkened(0.35)
	n.draw.connect(func() -> void:
		n.draw_set_transform(at, 0, Vector2(1.0, size.y / size.x))
		for i in 6:
			n.draw_circle(Vector2.ZERO, size.x * (1.0 - i * 0.09), Color(tint, 0.09)))
	return n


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
		if u.on_map():
			p.position = spot(u.cell)
			var key := _men_key(u)
			if _drawn.get(u.id, "") != key and u.strength > 0:
				_drawn[u.id] = key
				if u.kind == "infantry":
					_groups(p, u)
				if _crowds.has(u.id):
					_crowd(_crowds[u.id], u)
	_show_models()


## Close up the models, far away the crowds; vehicles and ships have no crowd and leave their place to the small signs.
func set_models_visible(on: bool) -> void:
	if on == models_on:
		return
	models_on = on
	_show_models()


func _show_models() -> void:
	for u in state.units:
		var p := _pieces[u.id]
		var crowd := _crowds.has(u.id)
		p.visible = u.on_map() and (models_on or crowd)
		p.art.visible = models_on
		if crowd:
			_crowds[u.id].visible = not models_on
	for p in _ships:
		p.visible = models_on
	for w in _walls.values():
		w.visible = models_on
	_rest_flags()


## Call when the view changes. `view` is the visible part of the map.
func show_view(view: Rect2) -> void:
	_view = view.grow(300.0)       # larger than any model, and than the shaking of the view
	_rest_flags()


## A waving flag is painted anew in every frame; those outside the view need not be.
func _rest_flags() -> void:
	for id in _pieces:
		_pieces[id]._flag_node.visible = models_on and _view.has_point(_pieces[id].position)
	for p in _ships:
		p._flag_node.visible = models_on and _view.has_point(p.position)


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
