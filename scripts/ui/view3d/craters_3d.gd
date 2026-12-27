class_name Craters3D
extends Node3D
## The shell holes that stay on the ground of the 3D sample, as the 2D map keeps its craters (scripts/ui/traces.gd):
## each a dark bowl with a raised rim of thrown-up earth, clods lying round it and a soft scorched patch.
## They come from what the battle keeps anyway, BattleState.shelled (how often each cell was shelled), so a saved game
## brings back the same holes in the same places: four for each shelling of a cell, at most 28, each one's place and size
## worked out from the cell and its number alone, on open ground (not in a house, on a bridge or in the water).
## While a shelling is being shown, its new holes appear one by one as the shells land (hold / reveal).
## Each cell is one mesh (the holes and clods) and one see-through mesh (the scorch). Only a picture.

const PER := 4                 ## holes for each time a cell is shelled
const MOST := 28
const SEEN := 6500.0
const LIFT := 0.7              ## above the ground, so that the two do not flicker into each other

var state: BattleState
var ground: Ground3D
var footing: Footing3D
var _shown: Dictionary[Vector2i, int] = {}      ## cell -> holes drawn
var _nodes: Dictionary[Vector2i, Array] = {}    ## cell -> [solid MeshInstance3D, scorch MeshInstance3D]
var _held: Dictionary[Vector2i, int] = {}       ## cells being shelled on screen: holes drawn until the shells land
var _scorch_mat: StandardMaterial3D
var _cache: Dictionary[Vector2i, Array] = {}    ## cell -> the holes worked out so far, [point, radius]


func setup(p_state: BattleState, p_ground: Ground3D, p_footing: Footing3D) -> void:
	state = p_state
	ground = p_ground
	footing = p_footing
	_scorch_mat = StandardMaterial3D.new()
	_scorch_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_scorch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_scorch_mat.vertex_color_use_as_albedo = true
	_scorch_mat.vertex_color_is_srgb = true
	_scorch_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_scorch_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	refresh()


static func holes_for(shelled: int) -> int:
	return mini(shelled * PER, MOST)


## Hole `j` of cell `c`: [point on the map, radius]; radius 0 when no open ground was found for it.
func hole(c: Vector2i, j: int) -> Array:
	if not _cache.has(c):
		_cache[c] = []
	var list: Array = _cache[c]
	while list.size() <= j:
		list.append(_place(c, list.size()))
	return list[j]


func _place(c: Vector2i, j: int) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash([c.x, c.y, j, 1937])
	var mid := state.map.center(c)
	var big := state.map.radius
	var size := r.randf_range(9.0, 15.0) * (1.25 if j % 7 == 3 else 1.0)
	for tries in 14:
		var p := mid + Vector2.from_angle(r.randf() * TAU) * sqrt(r.randf()) * big * 0.62
		if footing.open_at(p, size * 0.9):
			return [p, size]
	return [mid, 0.0]


## Brings the holes up to date with the battle. Cells being shown keep what they have until their shells land.
func refresh() -> void:
	for c: Vector2i in _shown.keys():
		if not state.shelled.has(c) and not _held.has(c):
			_draw_cell(c, 0)
	for c: Vector2i in state.shelled:
		if _held.has(c):
			continue
		var n := holes_for(state.shelled[c])
		if _shown.get(c, 0) != n:
			_draw_cell(c, n)


## A shelling of `c` is about to be shown: the holes it makes are not drawn before its shells land. Returns the
## numbers of the new holes.
func hold(c: Vector2i) -> Array[int]:
	var before: int = _shown.get(c, 0)
	_held[c] = before
	var out: Array[int] = []
	for j in range(before, holes_for(state.shelled.get(c, 0))):
		out.append(j)
	return out


## A shell has landed: hole `j` of `c` shows (and those before it).
func reveal(c: Vector2i, j: int) -> void:
	if j + 1 > _shown.get(c, 0):
		_draw_cell(c, j + 1)


func let_go(c: Vector2i) -> void:
	_held.erase(c)


func count() -> int:
	var n := 0
	for c in _shown:
		n += _shown[c]
	return n


## [cell, holes] of every cell, sorted: the same after a saved game is read again.
func summary() -> Array:
	var out := []
	var cs := _shown.keys()
	cs.sort()
	for c: Vector2i in cs:
		if _shown[c] > 0:
			out.append([c, _shown[c]])
	return out


func _draw_cell(c: Vector2i, n: int) -> void:
	if _nodes.has(c):
		for m: MeshInstance3D in _nodes[c]:
			m.queue_free()
		_nodes.erase(c)
	_shown[c] = n
	if n <= 0:
		_shown.erase(c)
		return
	var solid := Meshes3D.new()
	var soot := SurfaceTool.new()
	soot.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n:
		var h := hole(c, j)
		if h[1] > 0.0:
			_hole(solid, soot, h[0], h[1], hash([c.x, c.y, j]))
	var a := MeshInstance3D.new()
	a.mesh = solid.commit("craters")
	a.material_override = Meshes3D.painted()
	a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	a.visibility_range_end = SEEN
	var b := MeshInstance3D.new()
	b.mesh = soot.commit()
	b.material_override = _scorch_mat
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.visibility_range_end = SEEN
	add_child(b)
	add_child(a)
	_nodes[c] = [a, b]


func _y(p: Vector2, lift: float) -> Vector3:
	return ground.point(p, LIFT + lift)


## One hole: the scorch (soft, see-through), the dark bowl, the rim of earth thrown up, clods lying round.
func _hole(m: Meshes3D, soot: SurfaceTool, p: Vector2, size: float, seed_: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var n := 18
	var off := r.randf() * TAU
	var wob := PackedFloat32Array()
	for i in n:
		wob.append(r.randf_range(0.8, 1.2))
	for i in n:              # smooth it a little: a lumpy ring, not a star
		wob[i] = (wob[i] * 2.0 + wob[(i + 1) % n] + wob[(i + n - 1) % n]) * 0.25
	var at := func(i: int, k: float) -> Vector2:
		var a := off + TAU * float(i % n) / n
		return p + Vector2(cos(a), sin(a)) * size * k * wob[i % n]
	# the scorch: a dark, soft patch twice as wide, blown a little downwind
	var drift := Vector2(0.22, -0.12) * size
	for i in n:
		var c0 := Color(0.06, 0.05, 0.04, 0.55)
		var c1 := Color(0.08, 0.07, 0.05, 0.0)
		var q0: Vector2 = at.call(i, 2.3) + drift
		var q1: Vector2 = at.call(i + 1, 2.3) + drift
		var mid := p + drift * 0.5
		soot.set_color(c0)
		soot.add_vertex(_y(mid, -0.3))
		soot.set_color(c1)
		soot.add_vertex(_y(q1, -0.3))
		soot.add_vertex(_y(q0, -0.3))
	# the bowl: darkest in the middle, sunk a little into the rim
	var deep := Color(0.075, 0.06, 0.045)
	var side := Color(0.2, 0.15, 0.11)
	for i in n:
		m.tri(_y(p, 0.05), _y(at.call(i + 1, 0.45), 0.25), _y(at.call(i, 0.45), 0.25), deep)
		m.quad(_y(at.call(i, 0.45), 0.25), _y(at.call(i + 1, 0.45), 0.25), _y(at.call(i + 1, 0.8), size * 0.1), _y(at.call(i, 0.8), size * 0.1), side)
	# the rim: earth thrown up and out, highest just outside the bowl, darker and lumpier on the side the shell came from
	var crests := PackedFloat32Array()
	for i in n:
		crests.append(size * r.randf_range(0.1, 0.22))
	for i in n:
		var col := Color(0.3, 0.23, 0.16).lerp(Color(0.44, 0.36, 0.26), r.randf())
		var crest := (crests[i] + crests[(i + 1) % n]) * 0.5
		m.quad(_y(at.call(i, 0.8), size * 0.1), _y(at.call(i + 1, 0.8), size * 0.1), _y(at.call(i + 1, 1.0), crest), _y(at.call(i, 1.0), crest), col.darkened(0.12))
		m.quad(_y(at.call(i, 1.0), crest), _y(at.call(i + 1, 1.0), crest), _y(at.call(i + 1, 1.45), 0.0), _y(at.call(i, 1.45), 0.0), col)
	# rays of thrown earth on the scorch
	for i in r.randi_range(3, 6):
		var a := r.randf() * TAU
		var d := Vector2(cos(a), sin(a))
		var q0 := p + d * size * 1.3
		var q1 := p + d * size * r.randf_range(1.7, 2.3)
		var w := d.orthogonal() * size * r.randf_range(0.1, 0.18)
		var col := Color(0.3, 0.24, 0.17)
		m.tri(_y(q0 - w, 0.12), _y(q0 + w, 0.12), _y(q1, 0.06), col)
	# clods and stones thrown out round it
	for i in r.randi_range(12, 18):
		var q := p + Vector2.from_angle(r.randf() * TAU) * size * r.randf_range(1.2, 2.8)
		var s := r.randf_range(1.0, 2.4)
		var col := Color(0.3, 0.24, 0.17).lerp(Color(0.5, 0.44, 0.36), r.randf())
		m.block(_y(q, s * 0.3), Vector3(s * r.randf_range(0.8, 1.4), s * 0.7, s), col, Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3.RIGHT, r.randf_range(-0.5, 0.5)))
