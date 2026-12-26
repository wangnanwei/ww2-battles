class_name UnitLayer
extends Node2D
## The model counters standing on the map. They use the approved sample's piece.gd unchanged.
## Infantry is not a plate with three men: close up it is a company of small groups spread over its cell, men kneeling
## and standing behind sandbags; seen from far away it is a crowd under a large flag. Both thin out as the unit loses men.

const SCALE := 1.32          ## sample size -> map size, so that one base fits one cell
const STEP_TIME := 0.24


## How many men a unit of this strength shows up close, and in the crowd seen from afar.
static func near_men(strength: int) -> int:
	return clampi(strength * 5, 5, 50)


static func crowd_men(strength: int) -> int:
	return clampi(strength * 14, 16, 140)

var state: BattleState
var font: Font
var _pieces: Dictionary[String, Piece] = {}
var _ships: Array[Piece] = []
var army_of: Dictionary = {}         ## unit id -> army, where it is not the unit's own (tests lend units to other armies)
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
	_start_idle()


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
	match u.kind:
		"infantry":
			p.show_plate = false          # no base: the men stand on the ground itself
			p.move_child(p._flag_node, -1)          # the flag over the men, so that it is never hidden among them
			p.flag_at = Vector2(0, -42 / SCALE)         # in the middle of the cell, among the groups
			p.pole = 100
		"column":          # a division on the march: a file of men, rifles on the shoulder
			var r := RandomNumberGenerator.new()
			r.seed = hash(u.id) + 3
			for i in [3, 2, 1, 0]:        # the last man first, so that the leading ones stand in front
				var k := _variant(_kit(u), r)
				var m := p.add_art("units/%s_march" % k, 104, 66 - i * 40, -12 + (i % 2) * 14)
				m.set_meta("rest", "march")
				m.set_meta("kit", k)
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


## The men of a unit: how many, with what cover, by day or night. Drawn again only when one of these changes.
func _men_key(u: BattleUnit) -> String:
	return "%d|%s|%s" % [u.strength, not state.fort_for(u.cell, u.side).is_empty() or u.side != "CN", _night()]


func _night() -> bool:
	return state.phase != BattleState.Phase.DEPLOY and state.is_night()


# ---- each army its own look (docs/改动记录.md, "一眼认出各军") ----

## army (battles/armies.json) -> the set of pictures its men wear (tools/make_units.py)
const KITS := {"german": "de", "tax": "de", "central": "cn", "northeast": "db", "hunan": "xiang", "guangdong": "yue",
		"guangxi": "gx", "sichuan": "sc", "local": "bao", "japan_army": "jp", "japan_navy": "jpn"}
## kit -> a second set worn by some of its men, and how many of them: the Central Army's men in cloth caps (the German
## helmet was not issued to all of them), the Sichuan men with a broadsword on the back (【推定】 for the 20th Army)
const VARIANTS := {"cn": ["cnc", 0.4], "sc": ["scd", 0.35]}
static var _ratings: Dictionary = {}       ## army -> its numbers in battles/armies.json


## The army a unit belongs to: "german", "central", ... or "" when armies.json does not say.
func army(u: BattleUnit) -> String:
	return army_of.get(u.id, u.army)


func _kit(u: BattleUnit) -> String:
	return KITS.get(army(u), "cn" if u.side == "CN" else "jp")


## The kit one man wears: his army's, or its second set (VARIANTS). `r` gives each unit its own start; the men after
## that are spread evenly, so that the share of the second set is the same in every unit.
static func _variant(kit: String, r: RandomNumberGenerator) -> String:
	var v: Array = VARIANTS.get(kit, [kit, 0.0])
	if not r.has_meta("at"):
		r.set_meta("at", r.randf())
	var x: float = fposmod(float(r.get_meta("at")) + 0.6180339887, 1.0)
	r.set_meta("at", x)
	return v[0] if x < v[1] else kit


## The kit a man was drawn with.
static func _kit_of(s: Sprite2D, kit: String) -> String:
	return s.get_meta("kit", kit)


## Firepower of a unit's army, 1 to 3, as battles/armies.json rates it (the Japanese 3, as the file rates them).
func fire_of(u: BattleUnit) -> int:
	if _ratings.is_empty():
		_ratings = (JSON.parse_string(FileAccess.get_file_as_string("res://battles/armies.json")) as Dictionary)["armies"]
	var a := army(u)
	if _ratings.has(a):
		return int(_ratings[a]["fire"])
	return 2 if u.side == "CN" else 3


## The weapon teams a company of `men` shows in front, by its army's firepower: light machine guns (with a loader),
## heavy machine guns (with a loader) and, for the Japanese, grenade dischargers in pairs. Sources: docs/改动记录.md.
func teams(u: BattleUnit, men: int) -> Array[String]:
	var out: Array[String] = []
	if men < 12:
		return out
	if u.side != "CN":
		out.append("mg")
		if men >= 10:
			out.append("mortar")
		if men >= 20:
			out.append("hmg")
		if men >= 24:
			out.append("mg")
		if men >= 36:
			out.append("mortar")
		return out
	match fire_of(u):
		3:
			out.append("mg")
			if men >= 20:
				out.append("hmg")
			for i in mini(2, (men - 12) / 12):
				out.append("mg")
		2:
			out.append("mg")
			if men >= 45:
				out.append("hmg")
		_:
			if men >= 30:
				out.append("mg")
	return out


## How the men of a company stand, by day in the open, at night, and behind cover (weights of the poses).
const STANCES := {
	"day": {"rifle": 0.15, "ready": 0.11, "kneel": 0.28, "crouch": 0.14, "prone": 0.32},
	"night": {"rifle": 0.03, "ready": 0.07, "kneel": 0.2, "crouch": 0.2, "prone": 0.5},
	"cover": {"rifle": 0.06, "ready": 0.04, "kneel": 0.36, "crouch": 0.16, "prone": 0.38},
	"cover_night": {"kneel": 0.3, "crouch": 0.2, "prone": 0.5},
}
const WIDE := {"prone": 480.0, "mg": 480.0, "hmg": 480.0, "advance": 400.0, "advance2": 400.0}       ## pictures wider than 360 (of 322 high)
const AIM := {"ready": "rifle", "crouch": "kneel"}       ## a man at rest raises his rifle to fire
const LOW := ["prone", "mg", "hmg", "mortar", "kneel", "crouch"]          ## the poses that keep low behind sandbags


func _pick(r: RandomNumberGenerator, w: Dictionary) -> String:
	var x := r.randf()
	for k: String in w:
		x -= w[k]
		if x <= 0.0:
			return k
	return w.keys()[-1]


func _tex(kit: String, pose: String) -> Texture2D:
	return load("res://assets/units/%s_%s.png" % [kit, pose])


## Gives a man another picture, keeping his size on the map: the pictures are not all drawn at the same resolution.
static func _dress(s: Sprite2D, t: Texture2D) -> void:
	if s.texture == t:
		return
	var k := float(s.texture.get_height()) / t.get_height()
	s.scale *= k
	s.offset *= 1.0 / k
	s.texture = t


## The pose a man's picture shows: "cn_prone.png" -> "prone".
static func pose_of(s: Sprite2D) -> String:
	var f := s.texture.resource_path.get_file().get_basename()
	return f.substr(f.find("_") + 1)


## Close up: three men for each point of strength, in small teams spread over the cell. Each team is a short firing
## line across the view (the enemy is to the side), men not in step: some lying, some kneeling, a few standing; a light
## machine gun and its loader with the bigger companies, an officer by the flag. Men further back are a little smaller.
## With works (the Japanese always have some cover) most keep low behind sandbags; at night in the open more lie down.
func _groups(p: Piece, u: BattleUnit) -> void:
	for c in p.art.get_children():
		c.queue_free()
	p.remove_meta("busy")
	var R := state.map.radius / SCALE
	var o := Vector2(0, -42 / SCALE)               # the middle of the cell, in the piece's own measure
	var r := RandomNumberGenerator.new()
	r.seed = hash(u.id)
	var men := near_men(u.strength)
	var groups := clampi(ceili(men / 3.6), 1, 14)
	var cover := not state.fort_for(u.cell, u.side).is_empty() or u.side != "CN"
	var stance: Dictionary = STANCES[("cover" if cover else "day" if not _night() else "night") + ("_night" if cover and _night() else "")]
	var spots: Array[Vector2] = []
	for g in groups:
		var a := TAU * g / groups + r.randf_range(-0.3, 0.3) + 0.4
		var far: float = ([0.8, 0.52, 0.24][g % 3] if groups > 9 else (0.62 if g % 2 == 0 else 0.36)) if groups > 2 else (0.5 if groups > 1 else 0.0)
		spots.append(o + Vector2(cos(a) * R * far * r.randf_range(0.85, 1.1), sin(a) * R * far * (0.6 if groups > 9 else 0.55) + R * 0.06))
	var kit := _kit(u)
	var luck := RandomNumberGenerator.new()          # apart from `r`, so that the men stand where they always stood
	luck.seed = hash(u.id) + 13
	var put: Array[Dictionary] = []          # what to draw: picture, foot, height; sorted by depth at the end
	var officer := men >= 6
	var arms := teams(u, men)
	var order: Array[int] = []             # the groups furthest forward and nearest the eye get the weapon teams, alone
	for i in spots.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return spots[a].x + spots[a].y * 0.8 > spots[b].x + spots[b].y * 0.8)
	var team := {}
	for t in mini(arms.size(), order.size()):
		team[order[t]] = arms[t]
	var dress := RandomNumberGenerator.new()          # who wears the army's second set (VARIANTS)
	dress.seed = hash(u.id) + 29
	var left := men
	if officer:
		left -= 1
		put.append({"pose": "officer", "at": o + Vector2(-R * r.randf_range(0.1, 0.16), R * r.randf_range(0.03, 0.07))})
	left -= 2 * team.size()
	var others := spots.size() - team.size()
	for i in spots.size():
		var q := spots[i]
		var k := 2
		if not team.has(i):
			k = ceili(left / float(others))
			others -= 1
			left -= k
		put.append({"ground": q + Vector2(R * 0.02, R * 0.04), "size": Vector2(R * 0.38, R * (0.1 + 0.035 * k))})
		var step := R * r.randf_range(0.06, 0.08)          # between neighbours in the line, in depth
		var lean := r.randf_range(-0.35, 0.35)             # the line is not straight across the view
		for j in k:
			var d := (j - (k - 1) * 0.5)
			var at := q + Vector2(d * step * lean * 2.2 + r.randf_range(-1, 1) * R * 0.07, d * step + r.randf_range(-1, 1) * R * 0.018)
			var pose := _pick(r, stance)
			if team.has(i) and j < 2:
				var w: String = team[i]
				pose = w if j == 0 or w == "mortar" else "prone"
				at = q + Vector2(R * (0.08 if j == 0 else -0.06), d * step * 0.8)
			var half: float = R * 0.68 * WIDE.get(pose, 360.0) / 322.0 * 0.43        # half the length of the man, rifle and all
			at.x = clampf(at.x + (R * 0.05 if pose in ["prone", "mg", "hmg"] else 0.0), -R * 0.8 + half, R * 0.8 - half)       # all inside the cell
			put.append({"pose": pose, "at": at})
			if cover and pose in LOW:
				var low := pose in ["prone", "mg", "hmg"]
				put.append({"bags": at + Vector2(R * (0.34 if low else 0.17), R * 0.012), "h": R * (0.1 if low else 0.17)})
	put.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _depth(a) < _depth(b))
	for d in put:
		if d.has("ground"):
			p.art.add_child(_ground(d["ground"], d["size"], u.side))
		elif d.has("bags"):
			var b := p.add_art("sandbags", d["h"], d["bags"].x, d["bags"].y)
			b.self_modulate = Color(0.92, 0.9, 0.86)
		else:
			var at: Vector2 = d["at"]
			var h := R * 0.68 * (1.0 + (at.y - o.y) / R * 0.1) * r.randf_range(0.97, 1.03)       # nearer, a little larger
			var k := _variant(kit, dress)
			var s := p.add_art("units/%s_%s" % [k, d["pose"]], h, at.x, at.y)
			s.set_meta("rest", d["pose"])
			s.set_meta("kit", k)
			s.set_meta("luck", luck.randf())          # who among them is wounded or worn out first (_moods)
	_moods(p, u)


func _depth(d: Dictionary) -> float:
	if d.has("ground"):
		return -INF
	if d.has("bags"):
		return d["bags"].y + 0.01
	return d["at"].y


## Far away: a crowd of men under a large flag, eight for each point of strength: men aiming, kneeling, stepping out
## and running forward, all turned towards the enemy. A division on the march: men stepping along, rifles slung.
func _crowd(c: Node2D, u: BattleUnit) -> void:
	for n in c.get_children():
		n.queue_free()
	var R := state.map.radius / SCALE
	var o := Vector2(0, -42 / SCALE)
	var r := RandomNumberGenerator.new()
	r.seed = hash(u.id) + 7
	c.add_child(_ground(o + Vector2(0, R * 0.12), Vector2(R * 1.2, R * 0.7), u.side))
	var men := crowd_men(u.strength)
	var pts: Array[Vector2] = []
	for i in men:
		pts.append(o + Vector2(clampf(r.randfn(0, R * 0.5), -R * 1.0, R * 1.0), clampf(r.randfn(0, R * 0.26), -R * 0.52, R * 0.52) + R * 0.12))
	pts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	var kit := _kit(u)
	var column := u.kind == "column"
	var dress := RandomNumberGenerator.new()
	dress.seed = hash(u.id) + 31
	var mix: Dictionary = {"march": 0.5, "walk1": 0.17, "walk2": 0.16, "walk3": 0.17} if column else \
			{"rifle": 0.28, "kneel": 0.18, "ready": 0.14, "walk1": 0.1, "walk3": 0.1, "advance": 0.1, "advance2": 0.1}
	var flip := _faces(u)
	for q in pts:
		var pose := _pick(r, mix)
		var dk := _variant(kit, dress)
		var t := _tex(dk, pose)
		var sp := Sprite2D.new()
		sp.texture = t
		var k := R * 1.1 / t.get_height() * (1.0 + (q.y - o.y) / R * 0.08)
		sp.scale = Vector2(k * flip, k)
		sp.position = q - Vector2(0, R * 0.55)
		sp.set_meta("rest", pose)
		sp.set_meta("kit", dk)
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


## Which way the men of a unit look: towards the nearest enemy on the map (+1 right, -1 left).
func _faces(u: BattleUnit) -> float:
	var me := state.map.center(u.cell)
	var best := INF
	var dir := 1.0 if u.side == "CN" else -1.0
	for v in state.units:
		if v.side != u.side and v.on_map() and v.strength > 0:
			var d := state.map.center(v.cell) - me
			if d.length_squared() < best and absf(d.x) > 1.0:
				best = d.length_squared()
				dir = signf(d.x)
	return dir


## Turns a counter's men towards the nearest enemy, close up and far away.
func _turn(p: Piece, u: BattleUnit) -> void:
	var dir := _faces(u)
	if dir == p.facing:
		return
	p.facing = dir
	p.art.scale.x = dir
	if _crowds.has(u.id):
		for n in _crowds[u.id].get_children():
			if n is Sprite2D and not n.has_meta("down"):
				n.scale.x = absf(n.scale.x) * dir


## A soft shadow under a group, tinted blue for the Chinese and red for the Japanese, so the sides tell apart.
func _ground(at: Vector2, size: Vector2, side: String) -> Node2D:
	var n := Node2D.new()
	var tint := (Piece.CN if side == "CN" else Piece.JP).darkened(0.35)
	n.draw.connect(func() -> void:
		n.draw_set_transform(at, 0, Vector2(1.0, size.y / size.x))
		for i in 6:
			n.draw_circle(Vector2.ZERO, size.x * (1.0 - i * 0.09), Color(tint, 0.09)))
	return n


## The old grouping of looks (before every army had its own): "south" (桂军, 粤军), "sichuan" or "".
func _look(u: BattleUnit) -> String:
	return {"guangxi": "south", "guangdong": "south", "sichuan": "sichuan"}.get(army(u), "")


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
			if u.kind == "infantry" and not p.has_meta("busy"):
				_turn(p, u)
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
	var gait := _gait(id, path)
	p.set_meta("busy", true)
	if gait == "advance":
		_act(id, "shout")
	for i in range(1, path.size()):
		t.tween_property(p, "position", spot(path[i]), STEP_TIME).set_trans(Tween.TRANS_SINE)
		t.parallel().tween_method(func(v: float) -> void:
			_rest_flags()
			_step(id, gait, (i - 1 + v) * STEP_TIME)
			each_step.call(), 0.0, 1.0, STEP_TIME)
	t.tween_callback(settle.bind(id))
	return t


## How the men of a unit move: stepping out ("walk"), or running bent low with the rifle forward ("advance") when the
## enemy is close to where they come from or go to.
func _gait(id: String, path: Array[Vector2i]) -> String:
	var u := state.unit(id)
	for v in state.units:
		if v.side != u.side and v.on_map() and v.strength > 0:
			for c in [path[0], path[-1]]:
				if state.map.distance(c, v.cell) <= 2:
					return "advance"
	return "walk"


const WALK := ["walk1", "walk2", "walk3", "walk2"]       ## a simple step cycle
const FRAME := 0.12                                       ## seconds a step picture is shown


## The men of a moving unit step: each man on his own foot, not all in step. `time`: seconds since the start.
func _step(id: String, gait: String, time: float) -> void:
	var u := state.unit(id)
	var kit := _kit(u)
	var close := models_on or not _crowds.has(id)
	var from: Node = _pieces[id].art if close else _crowds[id]
	var i := 0
	for s in from.get_children():
		if not s is Sprite2D or not s.has_meta("rest") or s.has_meta("down"):
			continue
		i += 1
		var f := int(time / FRAME + (i * 7) % 5 * 0.45)
		var pose: String = ("advance" if f % 2 == 0 else "advance2") if gait == "advance" else WALK[f % 4]
		_dress(s, _tex(_kit_of(s, kit), pose))


## Back to how the men stood before they moved or fired.
func settle(id: String) -> void:
	var u := state.unit(id)
	var p := _pieces[id]
	p.remove_meta("busy")
	var kit := _kit(u)
	for from: Node in ([p.art, _crowds[id]] if _crowds.has(id) else [p.art]):
		for s in from.get_children():
			if s is Sprite2D and s.has_meta("rest") and not s.has_meta("down"):
				_dress(s, _tex(_kit_of(s, kit), s.get_meta("rest")))
	_act(id, "")


# ---- the men in a fight: who fires, who falls, who runs (used by ActionShow) ----

static var _info: Dictionary = {}       ## picture -> where its muzzle and its chest are (tools/make_units.py)


static func _where(s: Sprite2D, what: String, fallback: Vector2) -> Vector2:
	if _info.is_empty():
		_info = JSON.parse_string(FileAccess.get_file_as_string("res://assets/units/men.json"))
	var d: Dictionary = _info.get(s.texture.resource_path.get_file().get_basename(), {})
	var n: Array = d.get(what, [fallback.x, fallback.y])
	return Vector2(n[0], n[1]) * s.texture.get_size() - s.texture.get_size() * 0.5 + s.offset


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
	return to_local(s.to_global(_where(s, "tip", Vector2(0.86, 0.26))))


## Where a man's chest is, in the layer's measure: what the other side aims at.
func chest(s: Sprite2D) -> Vector2:
	return to_local(s.to_global(_where(s, "chest", Vector2(0.5, 0.38))))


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
		var lose := list.size() - near_men(u.strength)
		for i in lose:
			var k := r.randi_range(i, list.size() - 1)        # chosen at random, all over the company
			var s := list[k]
			list[k] = list[i]
			list[i] = s
			_fall(s, r, i * 0.035 + r.randf_range(0.0, 0.12))
		_fought[id] = state.turn
		_moods(p, u)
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
		var lose := crowd.size() - crowd_men(u.strength)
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
	var over := r.randf_range(1.25, 1.52)
	if pose_of(s) in ["prone", "mg", "hmg"]:          # a man already lying only slumps, his head going down
		way = 1.0
		over = r.randf_range(0.08, 0.13)
	var t := s.create_tween()
	t.tween_interval(delay)
	t.tween_property(s, "rotation", way * minf(0.22, over * 0.5), 0.09).set_trans(Tween.TRANS_SINE)
	t.tween_property(s, "rotation", way * over, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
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
	var kit := _kit(state.unit(id))
	for s in men(id):
		if r.randf() < 0.35:
			_fall(s, r, r.randf_range(0.0, 0.35))
			continue
		s.set_meta("down", true)
		if s.has_meta("rest"):
			_dress(s, _tex(_kit_of(s, kit), "advance" if r.randf() < 0.5 else "advance2"))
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
	p.remove_meta("busy")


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


# ---- the men at rest and under fire: poses change now and then (docs/改动记录.md, "兵活起来") ----

## A unit opens fire: the men standing or kneeling at rest raise their rifles; now and then one throws a grenade.
## The unit is busy (nobody shuffles about) until `settle()`. `shout`: they attack, and shout as they fire; otherwise
## they hold and answer, tense.
func aim(id: String, shout := false) -> void:
	var p := _pieces[id]
	p.set_meta("busy", true)
	_fought[id] = state.turn
	_act(id, "shout" if shout else "tense")
	var u := state.unit(id)
	var kit := _kit(u)
	var r := RandomNumberGenerator.new()
	r.seed = hash(id) + u.strength * 31 + state.turn
	var standing: Array[Sprite2D] = []
	for s in men(id):
		if not s.has_meta("rest"):
			continue
		var rest: String = s.get_meta("rest")
		if AIM.has(rest):
			_dress(s, _tex(_kit_of(s, kit), AIM[rest]))
		elif rest.begins_with("walk") or rest.begins_with("advance") or rest == "ready":
			_dress(s, _tex(_kit_of(s, kit), "rifle"))          # the crowd far away
		if pose_of(s) == "rifle":
			standing.append(s)
	# grenades: more throwers where the army had more of them (fire 3: two, 2: one, 1: one now and then)
	var fire := fire_of(u)
	var throwers := 2 if fire >= 3 else 1
	if models_on and standing.size() > 0 and men(id).size() >= 6 and r.randf() < [0.0, 0.35, 0.6, 0.85][fire]:
		for n in mini(throwers, standing.size()):
			var k := r.randi() % standing.size()
			var s := standing[k]
			standing.remove_at(k)
			_dress(s, _tex(_kit_of(s, kit), "throw"))
			_look_of(s, "shout")
			var t := s.create_tween()
			t.tween_interval(r.randf_range(0.5, 0.8) + n * 0.25)
			t.tween_callback(func() -> void:
				if not s.has_meta("down") and p.has_meta("busy"):
					_dress(s, _tex(_kit_of(s, kit), "rifle")))


## The men who can fire: not the one throwing, nor an officer who has only a sword.
func shooters(id: String) -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	var jp := state.unit(id).side != "CN"
	for s in men(id):
		var pose := pose_of(s)
		if pose != "throw" and not (pose == "officer" and jp) and not pose.begins_with("walk"):
			out.append(s)
	return out if not out.is_empty() else men(id)


## The machine gunners (light and heavy) of a unit in view, the light ones first.
func gunners(id: String) -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	for w: String in ["mg", "hmg"]:
		for s in men(id):
			if pose_of(s) == w:
				out.append(s)
	return out


## The machine gunner of a unit, if it has one in view.
func gunner(id: String) -> Sprite2D:
	for s in men(id):
		if pose_of(s) == "mg":
			return s
	return null


## After a fight: the men lower their rifles a moment later, unless they have gone.
func at_ease(id: String, after := 1.0) -> void:
	var t := create_tween()
	t.tween_interval(after)
	t.tween_callback(func() -> void:
		if state.unit(id).strength > 0 and _pieces[id].has_meta("busy"):
			settle(id))


var _idle_timer: Timer
var _idle_rng := RandomNumberGenerator.new()


## Men at rest are not statues: every half second or so a few men somewhere in view shift on their feet, or raise their
## rifle for a while and lower it again. One shared timer, a handful of short tweens: nothing is done in every frame.
func _start_idle() -> void:
	_idle_rng.seed = 1937
	_idle_timer = Timer.new()
	_idle_timer.wait_time = 0.45
	_idle_timer.autostart = true
	_idle_timer.timeout.connect(_idle)
	add_child(_idle_timer)


func _idle() -> void:
	if not models_on or not is_visible_in_tree():
		return
	var near: Array[String] = []
	for u in state.units:
		if u.kind == "infantry" and u.on_map() and u.strength > 0 and _view.has_point(_pieces[u.id].position) \
				and not _pieces[u.id].has_meta("busy") and _pieces[u.id].visible:
			near.append(u.id)
	if near.is_empty():
		return
	for n in mini(3, near.size()):
		var id := near[_idle_rng.randi() % near.size()]
		var list := men(id)
		if list.is_empty():
			continue
		var s := list[_idle_rng.randi() % list.size()]
		var rest: String = s.get_meta("rest", "")
		var kit := _kit(state.unit(id))
		if AIM.has(rest) and _idle_rng.randf() < 0.45:          # raises his rifle, watches, lowers it
			_dress(s, _tex(_kit_of(s, kit), AIM[rest]))
			var t := s.create_tween()
			t.tween_interval(_idle_rng.randf_range(1.2, 3.0))
			t.tween_callback(func() -> void:
				if not s.has_meta("down") and not _pieces[id].has_meta("busy"):
					_dress(s, _tex(_kit_of(s, kit), rest)))
		elif rest != "" and not rest in ["mg", "hmg"]:          # shifts a little on his feet, or edges along the ground
			var w := s.texture.get_width() * _idle_rng.randf_range(0.012, 0.03) * (1.0 if _idle_rng.randf() < 0.5 else -1.0)
			var t := s.create_tween()
			t.tween_property(s, "offset:x", w, _idle_rng.randf_range(0.35, 0.6)).set_trans(Tween.TRANS_SINE)
			t.tween_interval(_idle_rng.randf_range(0.6, 2.0))
			t.tween_property(s, "offset:x", 0.0, _idle_rng.randf_range(0.4, 0.7)).set_trans(Tween.TRANS_SINE)


# ---- faces (docs/改动记录.md, "近景特写") ----
# Every man's picture has a tense face painted in. Over it, the man himself draws another face when it fits: shouting
# when his unit attacks or charges, wounded (a dressing round the jaw) more often as the unit loses men, worn out at
# night after a day's fighting or when the unit is spent. The faces are parts of tools/make_units.py's pictures, kept
# per army in assets/units/faces_<kit>.png; men.json says where each part goes on which picture.

static var _atlas: Dictionary = {}       ## kit -> its sheet of faces
var _fought: Dictionary[String, int] = {}          ## unit id -> the last turn it fired or lost men


## The face a man shows now: "" or "tense" (the one painted in), "shout", "hurt" or "tired".
static func face_of(s: Sprite2D) -> String:
	var mood: String = s.get_meta("mood", "")
	if mood == "hurt":
		return mood            # a wounded man stays wounded, whatever he does
	var act: String = s.get_meta("act", "")
	return act if act != "" else mood


## How many of a unit's men are wounded and how many worn out, by its losses, the night and whether it has fought.
func _moods(p: Piece, u: BattleUnit) -> void:
	var lost := 1.0 - float(u.strength) / maxf(1.0, float(u.full_strength))
	var hurt := clampf(lost * 0.55, 0.0, 0.4)
	var tired := clampf(lost * 0.3, 0.0, 0.25)
	if _night():
		var fought := state.turn - int(_fought.get(u.id, -99)) <= 2 or u.strength < u.full_strength or u.tired
		tired = maxf(tired, 0.55 if fought else 0.2)
	elif u.tired:
		tired = maxf(tired, 0.35)
	for s in p.art.get_children():
		if s is Sprite2D and s.has_meta("luck") and not s.has_meta("down"):
			var k: float = s.get_meta("luck")
			_mood_of(s, "hurt" if k < hurt else "tired" if k > 1.0 - tired else "")


func _mood_of(s: Sprite2D, mood: String) -> void:
	if s.get_meta("mood", "-") == mood:
		return
	s.set_meta("mood", mood)
	_wear(s)


## What all the men of a unit do at this moment: "shout", "tense", or "" to go back to how each of them is.
func _act(id: String, what: String) -> void:
	if not models_on and what != "":
		return
	for s in _pieces[id].art.get_children():
		if s is Sprite2D and s.has_meta("luck") and s.get_meta("act", "") != what:
			_look_of(s, what)


static func _look_of(s: Sprite2D, what: String) -> void:
	s.set_meta("act", what)
	_wear(s)


## The man draws his face himself, right after his picture, so that it turns, darkens and fades with him.
static func _wear(s: Sprite2D) -> void:
	if not s.has_meta("face_on") and face_of(s) in ["shout", "hurt", "tired"]:
		s.set_meta("face_on", true)
		s.draw.connect(_paint_face.bind(s))
	if s.has_meta("face_on"):
		s.queue_redraw()


## Shells or bullets come in: the men of a unit tense up for a while, the worn out ones too.
func brace(id: String) -> void:
	if not _pieces.has(id) or not models_on:
		return
	_act(id, "tense")
	var t := create_tween()
	t.tween_interval(2.5)
	t.tween_callback(func() -> void:
		if not _pieces[id].has_meta("busy"):
			for s in _pieces[id].art.get_children():
				if s is Sprite2D and s.get_meta("act", "") == "tense":
					_look_of(s, "")
	)


static func _paint_face(s: Sprite2D) -> void:
	var look := face_of(s)
	if not look in ["shout", "hurt", "tired"] or s.texture == null:
		return
	var pic := s.texture.resource_path.get_file().get_basename()
	if _info.is_empty():
		_info = JSON.parse_string(FileAccess.get_file_as_string("res://assets/units/men.json"))
	var d: Dictionary = (_info.get(pic, {}) as Dictionary).get("face", {})
	if not d.has(look):
		return
	var kit := pic.get_slice("_", 0)
	if not _atlas.has(kit):
		_atlas[kit] = load("res://assets/units/faces_%s.png" % kit)
	var q: Array = d[look]          # where on the man, how large, where in the sheet (tools/make_units.py)
	var size := Vector2(q[2], q[3])
	var corner := Vector2(q[0], q[1]) - s.texture.get_size() * 0.5 + s.offset
	s.draw_texture_rect_region(_atlas[kit], Rect2(corner, size), Rect2(Vector2(q[4], q[5]), size))
