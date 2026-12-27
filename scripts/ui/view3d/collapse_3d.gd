class_name Collapse3D
extends Node3D
## A house blown down in the 3D sample (docs/改动记录.md, "罗店3D：房子被打塌"): the roof caves in at the ridge, the
## upper walls break into blocks that topple and tumble out, tiles and plaster are flung, a cloud of dust rolls out and
## hides the moment when the heap of rubble with its broken wall stumps and charred beams takes the house's place.
## A house that was already burning keeps burning on its rubble for a while, under a column of smoke; a roof that only
## catches fire burns for a few seconds. Which houses fall is not chosen here: the same rule as the 2D map's ruins
## (scripts/ui/ruins.gd) decides it, so 2D and 3D always agree and a saved game shows the same ruins (props_3d.gd).
## Only a picture.

const G := 520.0
const WALL := Color(0.9, 0.88, 0.82)
const DOWN_AT := 0.75          ## seconds after the hit when the rubble replaces the falling house, under the dust

var fx: Fx3D
var shell: Shell3D
var ground: Ground3D
var played := 0                ## houses blown down so far, for the tests
var roofs := 0                 ## roofs set on fire so far, for the tests
var _pieces: Array[Dictionary] = []    ## {node, vel, turn, age, rest, life, hinge...}
var _fires: Array[Dictionary] = []     ## {at, size, left, t, smoke}
var _mat: StandardMaterial3D


func _ready() -> void:
	_mat = Meshes3D.painted()


## Blows down the house at `xf` (its transform on the map: turned, and scaled to its length, height and depth; the model
## is 1 by 1). `roof` is its roof colour; `burning` keeps fire on the rubble; `down` is called when the rubble is to show.
func play(xf: Transform3D, roof: Color, eave: float, rise: float, burning: bool, down: Callable) -> void:
	played += 1
	var r := fx.rng
	var size := xf.basis.get_scale()          # length, height, depth
	var turn := Basis(Vector3.UP, atan2(-xf.basis.x.z, xf.basis.x.x))
	var o := xf.origin
	var local := func(v: Vector3) -> Vector3: return o + turn * Vector3(v.x * size.x, v.y * size.y, v.z * size.z)
	var mid: Vector3 = local.call(Vector3(0, eave * 0.5, 0))
	# the upper walls, broken into blocks that topple outwards (some fall in)
	for e: float in [-0.5, 0.5]:
		for k in 3:                                  # the long walls
			var x := -0.5 + (k + 0.5) / 3.0
			var lo := r.randf_range(0.08, 0.25)
			_block(local.call(Vector3(x, (lo + eave) * 0.5, e)), turn, Vector3(size.x / 3.0 - 0.4, (eave - lo) * size.y, 1.3), WALL.darkened(r.randf() * 0.1),
					turn * Vector3(0, 0, e * 2.0) * r.randf_range(25, 70) * (1.0 if r.randf() > 0.2 else -0.4), r.randf_range(0.05, 0.3))
		for k in 2:                                  # the gable ends, with the triangle of the gable
			var z := -0.5 + (k + 0.5) / 2.0
			var lo := r.randf_range(0.1, 0.3)
			_block(local.call(Vector3(e, (lo + eave + rise * 0.5) * 0.5, z)), turn, Vector3(1.3, (eave + rise * 0.5 - lo) * size.y, size.z / 2.0 - 0.4), WALL.darkened(r.randf() * 0.12),
					turn * Vector3(e * 2.0, 0, 0) * r.randf_range(25, 70), r.randf_range(0.15, 0.4))
	# the roof: two slopes that fold in at the ridge, sink with the walls and break up on the heap
	var hd := 0.5 + 0.07
	var slope := Vector2(hd * size.z, rise * size.y).length()
	for e: float in [-1.0, 1.0]:
		var hinge: Vector3 = local.call(Vector3(0, eave, e * hd))
		var n := MeshInstance3D.new()
		var b := Meshes3D.new()
		b.box(Vector3(-size.x * 0.5 - 0.07 * size.x, -0.6, 0), Vector3(size.x * 0.5 + 0.07 * size.x, 0.6, slope), roof)        # along +z from the hinge
		b.box(Vector3(-size.x * 0.5 - 0.07 * size.x, -0.9, 0), Vector3(size.x * 0.5 + 0.07 * size.x, -0.6, slope), roof.darkened(0.45))
		n.mesh = b.commit()
		n.material_override = _mat
		add_child(n)
		var a0 := atan2(rise * size.y, hd * size.z)          # the slope rises from the eave to the ridge
		_pieces.append({"node": n, "roof": true, "hinge": hinge, "turn": turn, "side": e, "a0": a0, "age": 0.0, "life": DOWN_AT + 0.5, "drop": eave * size.y * 0.75})
		_roof_at(_pieces[-1], 0.0)
	# what flies: tiles, plaster, bricks; and the dust that rolls out and hides the change to rubble
	shell.debris(local.call(Vector3(0, eave, 0)), 34, maxf(size.x, size.z) * 0.35)
	var reach := maxf(size.x, size.z)
	for i in 26:
		var a := r.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		fx.puff(o + out * r.randf_range(0.2, 0.6) * reach + Vector3(0, r.randf_range(2, 14), 0), out * r.randf_range(25, 70) + Vector3(0, r.randf_range(6, 24), 0),
				reach * r.randf_range(0.35, 0.5), reach * r.randf_range(0.9, 1.4), r.randf_range(2.6, 4.2), Color(0.8, 0.77, 0.7, 0.8).lerp(Color(0.6, 0.55, 0.47, 0.75), r.randf()),
				1.4, Vector3(4, 2, -2), r.randf_range(0.15, 0.45))
	for i in 8:            # a puff from inside as the roof falls in
		fx.puff(mid + Vector3(r.randf_range(-4, 4), 6, r.randf_range(-4, 4)), Vector3(r.randf_range(-10, 10), r.randf_range(40, 70), r.randf_range(-10, 10)),
				reach * 0.3, reach * 0.9, r.randf_range(1.8, 2.8), Color(0.7, 0.67, 0.6, 0.7), 1.2, Vector3.ZERO, 0.1 + i * 0.03)
	get_tree().create_timer(DOWN_AT).timeout.connect(down)
	if burning:
		_fires.append({"at": o + Vector3(0, 3, 0), "size": reach, "left": 7.0, "t": 0.0, "wait": 0.3})


## A roof catching fire: flames on it for a few seconds, then smoke.
func burn_roof(xf: Transform3D, eave: float) -> void:
	roofs += 1
	var size := xf.basis.get_scale()
	_fires.append({"at": xf.origin + Vector3(0, (eave + 0.25) * size.y, 0), "size": maxf(size.x, size.z) * 0.7, "left": 3.5, "t": 0.0, "wait": 0.0})


func _block(at: Vector3, turn: Basis, size: Vector3, col: Color, push: Vector3, wait: float) -> void:
	var n := MeshInstance3D.new()
	var b := Meshes3D.new()
	b.box(-size * 0.5, size * 0.5, col, col.darkened(0.15))
	n.mesh = b.commit()
	n.material_override = _mat
	n.transform = Transform3D(turn, at)
	add_child(n)
	var r := fx.rng
	var axis := push.cross(Vector3.UP).normalized() * -1.0
	if axis == Vector3.ZERO:
		axis = Vector3.RIGHT
	_pieces.append({"node": n, "roof": false, "vel": push + Vector3(0, r.randf_range(10, 40), 0), "spin": axis * r.randf_range(2.5, 5.5) + Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)),
			"age": -wait, "rest": -1.0, "life": DOWN_AT + 0.6, "half": size.y * 0.5})


## The roof slope at time `t`: first it folds in at the ridge (the ridge drops below the eaves), then the eaves sink.
func _roof_at(p: Dictionary, t: float) -> void:
	var fold := clampf(t / 0.35, 0.0, 1.0)
	fold = fold * fold
	var sink := clampf((t - 0.25) / 0.45, 0.0, 1.0)
	var e: float = p["side"]
	var a: float = lerpf(p["a0"], -0.35, fold)
	var hinge: Vector3 = p["hinge"] - Vector3(0, float(p["drop"]) * sink, 0)
	var turn: Basis = p["turn"]
	# the slope points from its eave (the hinge) inwards: towards -e along the house's depth, tilted up by `a`
	var b := turn * Basis(Vector3.RIGHT, e * a) * (Basis.IDENTITY if e < 0.0 else Basis(Vector3.UP, PI))
	(p["node"] as MeshInstance3D).transform = Transform3D(b, hinge)


func busy() -> bool:
	return not _pieces.is_empty() or not _fires.is_empty()


func _process(dt: float) -> void:
	var keep: Array[Dictionary] = []
	for p in _pieces:
		p["age"] += dt
		var n: MeshInstance3D = p["node"]
		if p["age"] >= p["life"]:
			n.queue_free()
			continue
		keep.append(p)
		var left: float = p["life"] - p["age"]
		if p["roof"]:
			_roof_at(p, p["age"])
		elif p["age"] >= 0.0 and p["rest"] < 0.0:
			var v: Vector3 = p["vel"]
			v.y -= G * dt
			var at := n.position + v * dt
			var spin: Vector3 = p["spin"]
			n.basis = n.basis.rotated(spin.normalized(), spin.length() * dt).orthonormalized()
			var floor_ := ground.height_at(Vector2(at.x, at.z)) + float(p["half"]) * 0.35
			if at.y < floor_:
				at.y = floor_
				p["rest"] = p["age"]
				v = Vector3.ZERO
			p["vel"] = v
			n.position = at
		if left < 0.4:           # sinking into the heap as the rubble takes over
			n.scale = Vector3.ONE * maxf(0.01, left / 0.4)
	_pieces = keep
	var burning: Array[Dictionary] = []
	for f in _fires:
		if f["wait"] > 0.0:
			f["wait"] -= dt
			burning.append(f)
			continue
		f["left"] -= dt
		f["t"] += dt
		if f["left"] <= 0.0:
			continue
		burning.append(f)
		if f["t"] < 0.09:
			continue
		f["t"] = 0.0
		var r := fx.rng
		var s: float = f["size"]
		var at: Vector3 = f["at"] + Vector3(r.randf_range(-0.35, 0.35) * s, 0, r.randf_range(-0.3, 0.3) * s)
		var strong := clampf(f["left"] / 2.0, 0.2, 1.0)
		fx.flash(at + Vector3(0, r.randf_range(2, 10), 0), s * r.randf_range(0.35, 0.6) * strong, r.randf_range(0.25, 0.45), Color(1.0, 0.45, 0.12, 0.85))
		fx.flash(at + Vector3(0, r.randf_range(6, 16), 0), s * r.randf_range(0.15, 0.3) * strong, r.randf_range(0.15, 0.3), Color(1.0, 0.78, 0.35, 1.0))
		fx.puff(at + Vector3(0, 14, 0), Vector3(r.randf_range(-5, 5), r.randf_range(30, 55), r.randf_range(-5, 5)), s * 0.25, s * 1.2, r.randf_range(3.0, 4.5),
				Color(0.08, 0.07, 0.06, 0.7), 0.4, Shell3D.WIND)
	_fires = burning
