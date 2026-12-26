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
		p.art.add_child(_ground(q + Vector2(0, R * 0.03), Vector2(R * 0.46, R * 0.19), u.side))
		for j in k:
			var at := q + Vector2((j - (k - 1) * 0.5) * R * 0.24, r.randf_range(-1, 1) * R * 0.06)
			p.add_art("units/%s_%s" % [kit, "rifle" if j % 3 == 0 else "kneel"], R * 0.68, at.x, at.y)
		if cover:
			p.add_art("sandbags", R * 0.22, q.x + R * 0.26, q.y + R * 0.08)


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
		var k := R * 1.1 / t.get_height()
		sp.scale = Vector2(k * flip, k)
		sp.position = q - Vector2(0, R * 0.55)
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


# ---- the men in a fight: who fires, who falls, who runs (used by ActionShow) ----

const TIP_X := {"cn": 935.0, "gx": 935.0, "sc": 905.0, "jp": 1013.0}    ## where the rifle ends in each picture, in its pixels


## The men now drawn for a unit: the small groups close up, the crowd far away. Men already falling are left out.
func men(id: String) -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	var crowd := not models_on and _crowds.has(id)
	var from: Node = _crowds[id] if crowd else _pieces[id].art
	for c in from.get_children():
		if not c is Sprite2D or c.has_meta("down") or c.is_queued_for_deletion() or not c.visible:
			continue
		var f: String = c.texture.resource_path
		if crowd or ("units/" in f and not "_march" in f):
			out.append(c)
	return out


## The end of a man's rifle, in the layer's measure.
func tip(s: Sprite2D) -> Vector2:
	var f := s.texture.resource_path.get_file()
	var x: float = TIP_X.get(f.get_slice("_", 0), 935.0)
	var o := Vector2(x, 350.0 if "kneel" in f else 245.0) - s.texture.get_size() * 0.5 + s.offset
	return to_local(s.to_global(o))


## Where a man's chest is, in the layer's measure: what the other side aims at.
func chest(s: Sprite2D) -> Vector2:
	return to_local(s.to_global(Vector2(0, -s.texture.get_height() * 0.12) + s.offset))


## The kick of a rifle on the man who fired it.
func recoil(s: Sprite2D) -> void:
	if not s.has_meta("x0"):
		s.set_meta("x0", s.position.x)
	var x0: float = s.get_meta("x0")
	var t := s.create_tween()
	t.tween_property(s, "position:x", x0 - signf(s.scale.x) * s.texture.get_width() * absf(s.scale.x) * 0.05, 0.03)
	t.tween_property(s, "position:x", x0, 0.14).set_trans(Tween.TRANS_SINE)


## The men a unit has just lost fall where they stand, most of them backwards, and fade into the ground;
## afterwards exactly as many are drawn as its strength calls for, without drawing the others anew.
func thin(id: String) -> void:
	var u := state.unit(id)
	if u.strength <= 0 or not _drawn.has(id):
		return
	var p := _pieces[id]
	var r := RandomNumberGenerator.new()
	r.seed = hash(id) + u.strength
	if u.kind == "infantry":
		var list: Array[Sprite2D] = []
		for c in p.art.get_children():
			if c is Sprite2D and not c.has_meta("down") and not c.is_queued_for_deletion() and "units/" in c.texture.resource_path:
				list.append(c)
		var lose := list.size() - clampi(u.strength * 3, 3, 30)
		for i in lose:
			var k := r.randi_range(i, list.size() - 1)        # chosen at random, all over the company
			var s := list[k]
			list[k] = list[i]
			list[i] = s
			_fall(s, r, i * 0.035 + r.randf_range(0.0, 0.12))
	var old: String = _drawn[id]
	var key := _men_key(u)
	if old.get_slice("|", 1) != key.get_slice("|", 1):
		return          # the cover has changed too: refresh() draws the men anew
	_drawn[id] = key
	if _crowds.has(id):
		var c := _crowds[id]
		if not c.visible:
			_crowd(c, u)
			return
		var crowd: Array[Sprite2D] = []
		for n in c.get_children():
			if n is Sprite2D:
				crowd.append(n)
		var lose := crowd.size() - clampi(u.strength * 8, 10, 80)
		for i in lose:
			var s := crowd[r.randi() % crowd.size()]
			if not s.has_meta("down"):
				s.set_meta("down", true)
				var t := s.create_tween()
				t.tween_interval(r.randf_range(0.0, 0.3))
				t.tween_property(s, "modulate:a", 0.0, 0.6)
		var redraw := create_tween()
		redraw.tween_interval(1.0)
		redraw.tween_callback(func() -> void:
			if u.strength > 0 and _drawn.get(id, "") == key:
				_crowd(c, u))


## One man falls: he sags, goes over (backwards more often than not) and fades. No blood, nothing more.
func _fall(s: Sprite2D, r: RandomNumberGenerator, delay: float) -> void:
	s.set_meta("down", true)
	var h := s.texture.get_height()
	s.offset.y = -h * 0.5                  # turn about the feet
	s.position.y += h * 0.5 * s.scale.y
	var way := (-1.0 if r.randf() < 0.7 else 1.0)
	var t := s.create_tween()
	t.tween_interval(delay)
	t.tween_property(s, "rotation", way * 0.22, 0.09).set_trans(Tween.TRANS_SINE)
	t.tween_property(s, "rotation", way * r.randf_range(1.25, 1.52), 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(s, "position:y", s.position.y + h * s.scale.y * 0.04, 0.32)
	t.tween_property(s, "self_modulate", Color(0.42, 0.4, 0.37), 0.35)
	t.tween_interval(0.3)
	t.tween_property(s, "modulate:a", 0.0, 0.6)
	t.tween_callback(s.queue_free)


## A unit is destroyed: some fall where they stand, the others scatter away from the enemy and are lost from sight,
## and the flag goes down. `away` is a direction on the map. Returns how long it takes.
func scatter(id: String, away: Vector2) -> float:
	var p := _pieces[id]
	var r := RandomNumberGenerator.new()
	r.seed = hash(id) + 99
	away = away.normalized() if away.length() > 0.01 else Vector2(-p.facing, 0)
	var R := state.map.radius / SCALE
	var crowd := not models_on and _crowds.has(id)
	var local := Vector2(away.x * (1.0 if crowd else p.art.scale.x), away.y)
	for s in men(id):
		if r.randf() < 0.35:
			_fall(s, r, r.randf_range(0.0, 0.35))
			continue
		s.set_meta("down", true)
		s.scale.x = absf(s.scale.x) * (signf(local.x) if absf(local.x) > 0.2 else signf(s.scale.x))
		var to := s.position + local * R * r.randf_range(0.7, 1.4) + Vector2(0, r.randf_range(-0.25, 0.25) * R)
		var t := s.create_tween()
		t.tween_interval(r.randf_range(0.0, 0.25))
		t.tween_property(s, "position", to, r.randf_range(0.9, 1.25)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(s, "modulate:a", 0.0, 0.7).set_delay(0.45)
	_drop_flag(p._flag_node, p.flag_at if p.flag_at != Vector2.INF else Vector2(-p.facing * p.width * 0.4, -4), away.x)
	if crowd:
		var c := _crowds[id]
		var flag := c.get_child(c.get_child_count() - 1)
		_drop_flag(flag, Vector2(0, -42 / SCALE) + Vector2(0, R * 0.05), away.x)
	_drawn.erase(id)            # drawn anew if the unit ever comes back (the history film can go back in time)
	return 1.25


## The flag goes over about the foot of its pole, towards `side`.
func _drop_flag(n: Node2D, foot: Vector2, side: float) -> void:
	var way := 1.0 if side >= 0.0 else -1.0
	var t := n.create_tween()
	t.tween_interval(0.25)
	t.tween_method(func(a: float) -> void:
		n.rotation = a
		n.position = foot - foot.rotated(a), 0.0, way * 1.5, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## After a unit has gone from the field: its flag stands up again, for when it comes back.
func stand_up(id: String) -> void:
	var p := _pieces[id]
	p._flag_node.rotation = 0.0
	p._flag_node.position = Vector2.ZERO
	p.modulate.a = 1.0


## A unit falling back: the men turn their backs, hurry and straggle, and close up again at the end.
func hurry(id: String, secs: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(id) + 5
	var R := state.map.radius / SCALE
	for s in men(id):
		var home := s.position
		var t := s.create_tween()
		var hop := r.randf_range(0.16, 0.22)
		var lag := -R * r.randf_range(0.0, 0.3) if r.randf() < 0.4 else 0.0
		t.tween_property(s, "position", home + Vector2(lag, 0), secs * 0.3)
		for i in maxi(1, int(secs * 0.5 / hop)):
			t.tween_property(s, "position:y", home.y - R * 0.035, hop * 0.5).set_trans(Tween.TRANS_SINE)
			t.tween_property(s, "position:y", home.y, hop * 0.5).set_trans(Tween.TRANS_SINE)
		t.tween_property(s, "position", home, secs * 0.2)
