class_name Footing3D
extends RefCounted
## Where something may stand in the 3D sample: not inside a house (its walls and the eaves of its roof), not on a
## bridge, not in the water of the creeks and the river, and not on what a camp has put up (tents, the fire, crates).
## The houses and bridges are the ones the props draw (Props3D.feet), kept in a grid of squares so that a question asks
## only the few near the point; the water is the map's own water picture (Ground3D.is_water).
## Used to lay out the men of a unit (Troops3D) and the camps (Camps3D). Deterministic: no random numbers at all.
## Only a picture: the rules never read it.

const BUCKET := 64.0           ## map pixels: the squares of the grid
const WALL_FAR := 16.0         ## a man this near a wall takes cover by it

var ground: Ground3D
var map: HexMap
var _r := PackedFloat32Array()             ## each block: x, y, half length, half depth, cos, sin
var _grid: Dictionary[Vector2i, PackedInt32Array] = {}
var _extra: Dictionary[Vector2i, Array] = {}   ## cell -> [[point, radius], ...]: what the camp there has put up
var _stamp: Dictionary[Vector2i, int] = {}      ## cell -> changes to its camp, so that the men there are laid out again


func setup(p_ground: Ground3D, p_map: HexMap, feet: Array) -> void:
	ground = p_ground
	map = p_map
	for f: Array in feet:
		_block(f[0], f[1], f[2])


## A rectangle that nothing may stand in: its middle, half its length and depth, its turn (radians, as on the map).
func _block(mid: Vector2, half: Vector2, angle: float) -> void:
	var k := _r.size() / 6
	_r.append_array([mid.x, mid.y, half.x, half.y, cos(angle), sin(angle)])
	var reach := half.length() + 8.0
	for gx in range(floori((mid.x - reach) / BUCKET), floori((mid.x + reach) / BUCKET) + 1):
		for gy in range(floori((mid.y - reach) / BUCKET), floori((mid.y + reach) / BUCKET) + 1):
			var g := Vector2i(gx, gy)
			if not _grid.has(g):
				_grid[g] = PackedInt32Array()
			_grid[g].append(k)


func count() -> int:
	return _r.size() / 6


## How far a point is outside the nearest block (below 0: inside it), looked for within `within`; INF if none near.
func gap(p: Vector2, within := 8.0) -> float:
	var best := INF
	var g := Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET))
	var list: PackedInt32Array = _grid.get(g, PackedInt32Array())
	for k in list:
		var j := k * 6
		var dx := p.x - _r[j]
		var dy := p.y - _r[j + 1]
		var lx := absf(dx * _r[j + 4] + dy * _r[j + 5]) - _r[j + 2]
		var ly := absf(-dx * _r[j + 5] + dy * _r[j + 4]) - _r[j + 3]
		var d: float
		if lx <= 0.0 and ly <= 0.0:
			d = maxf(lx, ly)
		else:
			d = Vector2(maxf(lx, 0.0), maxf(ly, 0.0)).length()
		if d < best:
			best = d
	return best if best < within else INF


## The way out of the nearest wall within `within` (pointing away from the house), and how far; ZERO if none.
func wall(p: Vector2, within := WALL_FAR) -> Vector2:
	var best := within
	var out := Vector2.ZERO
	var list: PackedInt32Array = _grid.get(Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET)), PackedInt32Array())
	for k in list:
		var j := k * 6
		var dx := p.x - _r[j]
		var dy := p.y - _r[j + 1]
		var c := _r[j + 4]
		var s := _r[j + 5]
		var lx := dx * c + dy * s
		var ly := -dx * s + dy * c
		var ex := absf(lx) - _r[j + 2]
		var ey := absf(ly) - _r[j + 3]
		var d := Vector2(maxf(ex, 0.0), maxf(ey, 0.0)).length()
		if d < best and (ex > 0.0 or ey > 0.0):
			best = d
			var v := Vector2(signf(lx) * maxf(ex, 0.0), signf(ly) * maxf(ey, 0.0))
			out = Vector2(v.x * c - v.y * s, v.x * s + v.y * c)
	return out


func is_water(p: Vector2) -> bool:
	return ground.is_water(p)


## Can a body of radius `r` stand at `p`? No house, bridge, water, or camp's tent or fire under it.
func open_at(p: Vector2, r: float, cell := HexMap.NONE) -> bool:
	if ground.is_water(p) or gap(p, r + 1.0) < r:
		return false
	if r > 0.0:
		for d: Vector2 in [Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
			if ground.is_water(p + d):
				return false
	if cell != HexMap.NONE:
		for e: Array in _extra.get(cell, []):
			if p.distance_to(e[0]) < float(e[1]) + r:
				return false
	return true


## Every point of `pts` (offsets from `p`) free: for a man lying down, his head, his middle and his feet.
func free_all(p: Vector2, pts: Array, r: float, cell := HexMap.NONE) -> bool:
	for q: Vector2 in pts:
		if not open_at(p + q, r, cell):
			return false
	return true


## The nearest point to `p` where `pts` fit, inside `cell` (not nearer its edge than `rim`) and at least `apart` from
## each point of `taken`. Searched ring by ring outwards, in a fixed order; `p` itself if nothing is found.
func nearest(p: Vector2, pts: Array, r: float, cell: Vector2i, rim: float, taken: Array[Vector2], apart: float) -> Vector2:
	var mid := map.center(cell)
	var reach := map.radius * 1.9
	var step := 3.0
	var ring := 0
	while ring * step < reach:
		var rad := ring * step
		var n := 1 if ring == 0 else maxi(8, int(TAU * rad / 3.5))
		for i in n:
			var a := TAU * (i + 0.5 * (ring % 2)) / n
			var q := p + Vector2(cos(a), sin(a)) * rad
			if not _inside(q, cell, mid, rim):
				continue
			if not free_all(q, pts, r, cell):
				continue
			var near := false
			for t in taken:
				if t.distance_squared_to(q) < apart * apart:
					near = true
					break
			if not near:
				return q
		ring += 1
	return p


func _inside(q: Vector2, cell: Vector2i, mid: Vector2, rim: float) -> bool:
	if map.cell_at(q) != cell:
		return false
	return q.distance_to(mid) < map.radius * 0.866 - rim or map.cell_at(q + (q - mid).normalized() * rim) == cell


## What a camp has put up in a cell (tents, the fire, crates), for the men to keep off; `list` of [point, radius].
func set_camp(cell: Vector2i, list: Array) -> void:
	var old: Array = _extra.get(cell, [])
	if JSON.stringify(old) == JSON.stringify(list):
		return
	if list.is_empty():
		_extra.erase(cell)
	else:
		_extra[cell] = list
	_stamp[cell] = _stamp.get(cell, 0) + 1


func stamp(cell: Vector2i) -> int:
	return _stamp.get(cell, 0)
