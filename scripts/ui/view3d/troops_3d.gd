class_name Troops3D
extends Node3D
## The units of the 3D sample as groups of small soldier models (scripts/ui/view3d/meshes_3d.gd), each army in its own
## uniform and headgear (the same kits as the 2D men, UnitLayer.KITS), as many men as the 2D map shows close up
## (UnitLayer.near_men), the weapon teams in front (UnitLayer.teams), a flag on a pole and a plate with the name and
## strength. They walk along their path, fire at each other (Fx3D), and men fall when the unit loses strength.
## Only a picture: everything it shows comes from BattleState; the numbers wait for the shots (MapOverlay.held).

const FIG := 1.9               ## size of the men against Meshes3D.HEIGHT; larger than life, like sandbox figures
const STEP_TIME := UnitLayer.STEP_TIME
const FALL := 0.45             ## seconds a man takes to fall
const LIE := 2.6               ## seconds he lies there before the model is taken away
const FLAG_HIGH := 62.0

var state: BattleState
var layer: UnitLayer
var over: MapOverlay
var ground: Ground3D
var fx: Fx3D
var font: Font
var far := 1.0                 ## how much larger the men, flags and plates are drawn when the camera is far away
var waiting := func() -> bool: return false     ## true while the battle screen plays a turn: units move only when shown moving
var _squads: Dictionary[String, Squad] = {}
var _flag_mats: Dictionary[String, ShaderMaterial] = {}


class Man:
	var at := Vector3.ZERO     ## place in the unit (map pixels from its middle), on the ground
	var yaw := 0.0
	var pose := "stand"
	var kit := "cn"
	var team := false          ## a machine gun or grenade-discharger team: they fall last
	var down := false          ## hit: falling, lying, then taken away
	var fall := 0.0            ## seconds since he was hit; below 0 while he waits a moment before falling
	var roll := 1.0            ## which way he falls
	var bob := 0.0


class Squad:
	var id := ""
	var root := Node3D.new()
	var men: Array[Man] = []
	var mms: Dictionary[String, MultiMeshInstance3D] = {}
	var bags: MultiMeshInstance3D
	var flag := Node3D.new()
	var cloth: MeshInstance3D
	var label := Label3D.new()
	var key := ""              ## what the men were laid out for: cell, strength, night, cover
	var shown := 0             ## men standing
	var walking := false
	var moving := 0.0          ## seconds into the walk
	var cell := HexMap.NONE
	var dirty := true
	var gone := false


func setup(p_state: BattleState, p_layer: UnitLayer, p_over: MapOverlay, p_ground: Ground3D, p_fx: Fx3D, p_font: Font) -> void:
	state = p_state
	layer = p_layer
	over = p_over
	ground = p_ground
	fx = p_fx
	font = p_font
	for side in ["CN", "JP"]:
		var m := ShaderMaterial.new()
		m.shader = preload("res://scripts/ui/view3d/flag3d.gdshader")
		m.set_shader_parameter("tex", UnitLayer.FLAGS[side])
		_flag_mats[side] = m
	for u in state.units:
		if u.kind in ["infantry", "column"]:
			_squads[u.id] = _make(u)
	sync(true)


func _make(u: BattleUnit) -> Squad:
	var s := Squad.new()
	s.id = u.id
	add_child(s.root)
	s.root.add_child(s.flag)
	var pole := MeshInstance3D.new()
	pole.mesh = Meshes3D.thing("pole")
	pole.material_override = Meshes3D.painted()
	pole.scale = Vector3(FLAG_HIGH * 1.2, FLAG_HIGH, FLAG_HIGH * 1.2)
	s.flag.add_child(pole)
	s.cloth = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(30, 20)
	q.subdivide_width = 8
	q.center_offset = Vector3(15, 0, 0)
	s.cloth.mesh = q
	s.cloth.material_override = _flag_mats["CN" if u.side == "CN" else "JP"]
	s.cloth.position = Vector3(0.6, FLAG_HIGH - 10.5, 0)
	s.cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	s.flag.add_child(s.cloth)
	s.label.font = font
	s.label.font_size = 40
	s.label.outline_size = 12
	s.label.pixel_size = 0.00034
	s.label.fixed_size = true
	s.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.label.no_depth_test = true
	s.label.render_priority = 10
	s.label.outline_render_priority = 9
	s.label.double_sided = true
	s.label.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	s.root.add_child(s.label)
	return s


func squad(id: String) -> Squad:
	return _squads.get(id)


## The strength the unit shows now: the old one until the shots have landed (MapOverlay.held).
func _strength(u: BattleUnit) -> int:
	return over.held.get(u.id, u.strength)


func _night() -> bool:
	return state.phase != BattleState.Phase.DEPLOY and state.is_night()


## Brings the models up to the state of the battle: who is where, how many men stand. `snap` puts everyone in place at once.
func sync(snap := false) -> void:
	for u in state.units:
		var s: Squad = _squads.get(u.id)
		if s == null:
			continue
		var held := over.held.has(u.id)
		var there := (u.on_map() or held) and (_strength(u) > 0 or held)
		if not there:
			if not s.gone and s.shown > 0 and not snap and u.strength <= 0:
				_fell(s, s.shown)          # the last of them fall where they stood
			s.gone = true
			s.shown = 0
			if snap or not _any_falling(s):
				s.root.visible = false
			continue
		if s.walking:
			continue
		var n := UnitLayer.near_men(_strength(u))
		var cell := u.cell if u.on_map() else s.cell
		if not snap and not s.gone and cell != s.cell and s.cell != HexMap.NONE and waiting.call():
			continue          # it will be shown walking there, or put there when the turn has been played
		var key := "%s|%s|%s" % [cell, _night(), _cover(u)]
		if s.gone or key != s.key or n > s.shown or snap:
			s.gone = false
			s.root.visible = true
			s.cell = cell
			s.root.position = ground.point(state.map.center(cell))
			_lay_out(s, u, n)
			s.key = key
		elif n < s.shown:
			_fell(s, s.shown - n)
		_plate(s, u)


func _cover(u: BattleUnit) -> bool:
	return u.on_map() and (not state.fort_for(u.cell, u.side).is_empty() or u.side != "CN")


func _any_falling(s: Squad) -> bool:
	for m in s.men:
		if m.down:
			return true
	return false


## The name, the army and the strength over the unit; gold when chosen, faded when it has acted this turn.
func _plate(s: Squad, u: BattleUnit) -> void:
	var b: Array = MapOverlay.BADGES.get(layer.army(u), [])
	var t := "%s　%d" % [u.name, _strength(u)]
	if not b.is_empty() and far < 3.0:          # from far away the army's name would only crowd the plates
		t += "\n" + str(b[0])
	s.label.text = t
	var cn := u.side == "CN"
	var col := Color(0.94, 0.93, 0.87) if cn else Color(0.98, 0.86, 0.82)
	if over.selected == u.id:
		col = Color(1.0, 0.85, 0.42)
	if cn and u.acted and state.phase == BattleState.Phase.PLAY:
		col.a = 0.62
	s.label.modulate = col
	s.label.outline_modulate = Color(0.08, 0.15, 0.24, col.a) if cn else Color(0.32, 0.07, 0.05, col.a)


## Where the men of a unit face: the nearest enemy, or the way their side looks on this field.
func _facing(u: BattleUnit, cell: Vector2i) -> float:
	var best := 1e9
	var to := Vector2(1, -1) if u.side == "CN" else Vector2(-1, 1)
	var c := state.map.center(cell)
	for v in state.units:
		if v.side != u.side and v.on_map() and v.strength > 0:
			var d := state.map.distance(v.cell, cell)
			if d < best and d <= 8:
				best = d
				to = state.map.center(v.cell) - c
	return _yaw_of(to)


## The turn about the up axis that makes a man (looking along -z) look along `d` on the map.
static func _yaw_of(d: Vector2) -> float:
	return atan2(-d.x, -d.y)


func _lay_out(s: Squad, u: BattleUnit, n: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(u.id) + hash(s.cell)
	var dress := RandomNumberGenerator.new()
	dress.seed = hash(u.id) + 29
	var kit := layer._kit(u)
	var face := _facing(u, s.cell)
	var fwd := Vector2(-sin(face), -cos(face))          # on the map
	var side_ := Vector2(-fwd.y, fwd.x)
	var cover := _cover(u)
	var night := _night()
	var stance: Dictionary = UnitLayer.STANCES[("cover" if cover else "day" if not night else "night") + ("_night" if cover and night else "")]
	var R := state.map.radius * 0.62
	var arms := layer.teams(u, n)
	var groups := clampi(ceili(n / 5.0), 1, 9)
	var spots: Array[Vector2] = []
	for g in groups:
		var a := TAU * g / groups + r.randf_range(-0.35, 0.35)
		var d := 0.0 if groups == 1 else R * (0.45 + 0.45 * float(g % 2)) * r.randf_range(0.8, 1.05)
		spots.append(Vector2(cos(a), sin(a)) * d)
	# the groups furthest forward take the weapon teams
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.dot(fwd) > b.dot(fwd))
	s.men.clear()
	var left := n
	var per := maxf(1.0, float(n) / groups)
	for g in groups:
		var q := spots[g]
		var k := ceili(per) if g < groups - 1 else left
		k = mini(k, left)
		for j in k:
			var m := Man.new()
			m.kit = UnitLayer._variant(kit, dress)
			var off := side_ * (j - (k - 1) * 0.5) * r.randf_range(9.0, 13.0) + fwd * r.randf_range(-7.0, 7.0)
			var p := q + off + Vector2(r.randf_range(-3, 3), r.randf_range(-3, 3))
			if g < arms.size() and j < 2:
				m.team = true
				m.pose = arms[g] if j == 0 or arms[g] == "mortar" else "prone"
				p = q + side_ * (j * 13.0 - 6.0)
			else:
				m.pose = _pick(r, stance)
			# keep out of the water
			for tries in 6:
				if not ground.is_water(state.map.center(s.cell) + p):
					break
				p *= 0.7
			m.at = Vector3(p.x, 0, p.y)
			m.yaw = face + r.randf_range(-0.3, 0.3)
			m.roll = 1.0 if r.randf() < 0.5 else -1.0
			m.bob = r.randf() * TAU
			s.men.append(m)
		left -= k
	s.shown = s.men.size()
	_ground_heights(s)
	_bags(s, cover, fwd)
	s.dirty = true


func _pick(r: RandomNumberGenerator, w: Dictionary) -> String:
	var x := r.randf()
	for k: String in w:
		x -= w[k]
		if x <= 0.0:
			return {"rifle": "stand", "ready": "stand", "crouch": "kneel"}.get(k, k)
	return "prone"


func _ground_heights(s: Squad) -> void:
	var o := s.root.position
	for m in s.men:
		m.at.y = ground.height_at(Vector2(o.x + m.at.x, o.z + m.at.z)) - o.y


## Sandbags in front of the men who keep low, where the unit has works or holds its ground.
func _bags(s: Squad, cover: bool, fwd: Vector2) -> void:
	if s.bags:
		s.bags.queue_free()
		s.bags = null
	if not cover:
		return
	var list: Array[Transform3D] = []
	for m in s.men:
		if m.pose in ["prone", "mg", "hmg", "kneel", "mortar"] and list.size() < 18:
			var p := Vector2(m.at.x, m.at.z) + fwd * (17.0 if m.pose in ["prone", "mg", "hmg"] else 9.0) * FIG
			var b := Basis(Vector3.UP, _yaw_of(fwd) + PI * 0.5) * Basis.from_scale(Vector3(14, 7, 6) * FIG)
			var o := s.root.position
			list.append(Transform3D(b, Vector3(p.x, ground.height_at(Vector2(o.x + p.x, o.z + p.y)) - o.y, p.y)))
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Meshes3D.thing("sandbags")
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
		mm.set_instance_color(i, Color.WHITE)
	s.bags = MultiMeshInstance3D.new()
	s.bags.multimesh = mm
	s.bags.material_override = Meshes3D.painted()
	s.root.add_child(s.bags)


## `k` men of the unit are hit: the riflemen first, the weapon teams last; each falls a moment after the other.
func _fell(s: Squad, k: int) -> void:
	var standing: Array[Man] = []
	for m in s.men:
		if not m.down:
			standing.append(m)
	standing.sort_custom(func(a: Man, b: Man) -> bool: return int(a.team) < int(b.team))
	var r := RandomNumberGenerator.new()
	r.seed = hash(s.id) + s.shown
	for m in standing.slice(0, k):
		m.down = true
		m.fall = -r.randf_range(0.0, 0.35)       # not all at the same moment
		_hit.append(m)
	s.shown = maxi(0, s.shown - k)
	s.dirty = true


var _hit: Array[Man] = []          ## men hit, until their models are taken away


## Walks the unit along `path`, one cell every STEP_TIME seconds (as the 2D map does).
func walk(id: String, path: Array) -> void:
	var s: Squad = _squads.get(id)
	if s == null or path.size() < 2:
		return
	var u := state.unit(id)
	s.walking = true
	s.root.visible = true
	s.gone = false
	var start: Vector2i = path[0]
	s.cell = start
	s.root.position = ground.point(state.map.center(start))
	var dir := state.map.center(path[-1]) - state.map.center(start)
	for m in s.men:
		if not m.down:
			m.pose = "walk"
			m.yaw = _yaw_of(dir)
	# a tighter column on the march
	for m in s.men:
		m.at.x *= 0.7
		m.at.z *= 0.7
	s.dirty = true
	var t := create_tween()
	for i in range(1, path.size()):
		var to := ground.point(state.map.center(path[i]))
		var d := state.map.center(path[i]) - state.map.center(path[i - 1])
		t.tween_callback(func() -> void:
			for m in s.men:
				if not m.down:
					m.yaw = _yaw_of(d)
			s.dirty = true)
		t.tween_property(s.root, "position", to, STEP_TIME).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func() -> void:
		s.walking = false
		s.key = ""
		if u:
			s.cell = u.cell if u.on_map() else path[-1]
		sync())


func is_walking(id: String) -> bool:
	var s: Squad = _squads.get(id)
	return s != null and s.walking


## Everyone turns to face where the fire comes from.
func face(id: String, to: Vector3) -> void:
	var s: Squad = _squads.get(id)
	if s == null:
		return
	for m in s.men:
		if not m.down:
			var w := s.root.position + m.at
			m.yaw = _yaw_of(Vector2(to.x - w.x, to.z - w.z)) + randf_range(-0.12, 0.12)
	s.dirty = true


## The men of a unit who can fire now, with where their muzzles are and whether they fire bursts.
func shooters(id: String) -> Array[Dictionary]:
	var s: Squad = _squads.get(id)
	var out: Array[Dictionary] = []
	if s == null or not s.root.visible:
		return out
	for m in s.men:
		if m.down or m.pose == "walk":
			continue
		var xf := _man_xf(s, m)
		out.append({"muzzle": s.root.global_transform * (xf * (Meshes3D.MUZZLE[m.pose] as Vector3)), "burst": m.pose in ["mg", "hmg"], "lob": m.pose == "mortar"})
	return out


## Points on the men of a unit for shots to land on.
func marks(id: String) -> Array[Vector3]:
	var s: Squad = _squads.get(id)
	var out: Array[Vector3] = []
	if s == null:
		return out
	for m in s.men:
		if not m.down:
			out.append(s.root.global_position + m.at + Vector3(0, float(Meshes3D.CHEST[m.pose]) * FIG * far, 0))
	if out.is_empty():
		out.append(s.root.global_position + Vector3(0, 6, 0))
	return out


func middle(id: String) -> Vector3:
	var s: Squad = _squads.get(id)
	return s.root.global_position if s else Vector3.ZERO


func _man_xf(s: Squad, m: Man) -> Transform3D:
	var b := Basis(Vector3.UP, m.yaw).scaled(Vector3.ONE * FIG * far)
	var p := m.at
	if s.walking and not m.down:
		p.y = ground.height_at(Vector2(s.root.position.x + m.at.x, s.root.position.z + m.at.z)) - s.root.position.y
		p.y += absf(sin(s.moving * 11.0 + m.bob)) * 1.3 * FIG
	if m.down and m.fall > 0.0:
		var k := clampf(m.fall / FALL, 0.0, 1.0)
		k = k * k
		var lying := m.pose in ["prone", "mg", "hmg"]
		var tilt := Basis(Vector3.RIGHT, k * 1.45) if not lying else Basis(Vector3.FORWARD, k * 1.3 * m.roll)
		b = Basis(Vector3.UP, m.yaw) * tilt * Basis.from_scale(Vector3.ONE * FIG * far)
		var sink := clampf((m.fall - FALL - LIE) / 0.8, 0.0, 1.0)
		p.y -= sink * 6.0 * FIG
	return Transform3D(b, p)


func _process(dt: float) -> void:
	var live: Array[Man] = []
	for m in _hit:
		m.fall += dt
		if m.fall < FALL + LIE + 0.8:
			live.append(m)
		else:
			m.fall = 999.0          # done: the model is taken away below
	var changed := _hit.size() != live.size()
	_hit = live
	for id in _squads:
		var s := _squads[id]
		if not s.root.visible:
			continue
		if s.walking:
			s.moving += dt
			s.dirty = true
		elif _has_hit(s):
			s.dirty = true
		if changed:
			var keep: Array[Man] = []
			for m in s.men:
				if m.fall < 999.0:
					keep.append(m)
			if keep.size() != s.men.size():
				s.men = keep
				s.dirty = true
			if s.gone and not _any_falling(s):
				s.root.visible = false
		if s.dirty:
			_draw_men(s)


func _has_hit(s: Squad) -> bool:
	for m in s.men:
		if m.down and m.fall < 999.0:
			return true
	return false


func _draw_men(s: Squad) -> void:
	s.dirty = false
	var groups: Dictionary[String, Array] = {}
	for m in s.men:
		var k := m.kit + "/" + m.pose
		if not groups.has(k):
			groups[k] = []
		groups[k].append(m)
	for k: String in s.mms.keys():
		if not groups.has(k):
			s.mms[k].queue_free()
			s.mms.erase(k)
	for k: String in groups:
		var list: Array = groups[k]
		var mmi: MultiMeshInstance3D = s.mms.get(k)
		if mmi == null:
			mmi = MultiMeshInstance3D.new()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = Meshes3D.man(k.get_slice("/", 0), k.get_slice("/", 1))
			mmi.multimesh = mm
			mmi.material_override = Meshes3D.painted()
			s.root.add_child(mmi)
			s.mms[k] = mmi
		var mm2 := mmi.multimesh
		if mm2.instance_count != list.size():
			mm2.instance_count = list.size()
		for i in list.size():
			var m: Man = list[i]
			mm2.set_instance_transform(i, _man_xf(s, m))
			var c := Color.WHITE.darkened(fposmod(m.bob, 1.0) * 0.12)
			if m.down and m.fall > FALL:
				c = c.darkened(0.25)
			mm2.set_instance_color(i, c)
	s.flag.scale = Vector3.ONE * far
	s.label.position = Vector3(0, (FLAG_HIGH + 16.0) * far, 0)
	s.flag.position = Vector3(0, 0, 0)


## The camera's distance makes the men, flags and plates larger, so that from far away a unit is still a crowd under a flag.
func set_far(f: float) -> void:
	f = snappedf(f, 0.25)
	if is_equal_approx(f, far):
		return
	far = f
	for id in _squads:
		_squads[id].dirty = true
		if _squads[id].bags:
			_squads[id].bags.visible = far < 1.6


## Plates that would cover each other are hidden, the chosen unit's and the player's own first; `cam` is the camera.
func declutter(cam: Camera3D, sel: String) -> void:
	var order: Array[Squad] = []
	for id in _squads:
		if _squads[id].root.visible:
			order.append(_squads[id])
	order.sort_custom(func(a: Squad, b: Squad) -> bool:
		var ka := 0 if a.id == sel else 1 if state.unit(a.id).side == "CN" else 2
		var kb := 0 if b.id == sel else 1 if state.unit(b.id).side == "CN" else 2
		return ka < kb if ka != kb else a.id < b.id)
	var taken: Array[Rect2] = []
	for s in order:
		var at := s.root.global_position + s.label.position
		if cam.is_position_behind(at):
			s.label.visible = false
			continue
		var p := cam.unproject_position(at)
		var lines := s.label.text.count("\n") + 1
		var r := Rect2(p - Vector2(62, 13 * lines), Vector2(124, 26 * lines))
		var free := true
		for q in taken:
			if q.intersects(r):
				free = false
				break
		s.label.visible = free
		if free:
			taken.append(r)


## cell -> side of each unit shown standing on the map now.
func cells() -> Dictionary:
	var out := {}
	for id in _squads:
		var s := _squads[id]
		if s.root.visible and not s.gone and not s.walking and s.cell != HexMap.NONE:
			out[s.cell] = state.unit(id).side
	return out


func count_men() -> int:
	var n := 0
	for id in _squads:
		if _squads[id].root.visible:
			n += _squads[id].men.size()
	return n


func standing(id: String) -> int:
	var s: Squad = _squads.get(id)
	return s.shown if s else 0
