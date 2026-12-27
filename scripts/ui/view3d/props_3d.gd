class_name Props3D
extends Node3D
## What stands on the ground in the 3D sample: the same houses, temples, yards, trees, bamboo, willows, mulberry, graves,
## haystacks and boats that the 2D map draws (map/objects.bin and map/houses.json, made by tools/map_art/paint.py), as
## small 3D models (scripts/ui/view3d/meshes_3d.gd), and stone bridges where the roads cross the creeks.
## Thousands of each, so each kind is drawn by the graphics card in one go for each square of the map
## (MultiMeshInstance3D). Houses burn and fall in as the 2D map's houses do: the same rule (scripts/ui/ruins.gd) from the
## same record of the battle, so 2D and 3D agree and a saved game shows the same ruins. While a shelling or a fight is
## shown, the houses it wrecks are blown down when the shells land (collapse_3d.gd); afterwards they stay ruined.
## Only a picture.

const CHUNK := 2048.0          ## squares of the map, so that what is behind the camera is skipped
const DETAIL := 3800.0         ## beyond this distance from the camera a square draws its models with fewer faces
## models that have a cheaper twin (Meshes3D: name + "_low"), drawn far away and used for the shadows near by
const LOW := ["house_tile", "house_red", "house_hall", "house_shop", "house_temple", "tree", "willow", "bamboo", "cypress", "mulberry"]
const HOUSE_HIGH := 15.0       ## a house's walls and roof, map pixels (its footprint comes from the map)
const BURNT := Color(0.42, 0.39, 0.37)
## each model's roof colour, eaves and rise of the roof (as meshes_3d.gd builds it): for the house blown down
const LOOKS := {"house_tile": [Color("3d3f42"), 0.62, 0.42], "house_red": [Color("7a4a36"), 0.62, 0.42], "house_hall": [Color("3a3b3d"), 0.75, 0.38],
		"house_shop": [Color("38393b"), 0.95, 0.40], "house_temple": [Color("33363a"), 0.72, 0.36]}
## sprite name -> 3D model, how high it is for its footprint, and from how far away it is still drawn (0: always)
const KINDS := {
	"tree": ["tree", 1.25, 0.0], "willow": ["willow", 1.15, 0.0], "bamboo": ["bamboo", 1.45, 0.0],
	"cypress": ["cypress", 2.0, 0.0], "mulberry": ["mulberry", 1.1, 4200.0], "grave": ["grave", 0.45, 3600.0],
	"hay": ["hay", 0.9, 3600.0], "boat": ["boat", 0.5, 4200.0], "yard": ["yard", 1.0, 4200.0],
}

var ground: Ground3D
var art: MapArt                     ## the 2D map's houses (used only when there is no `ruins`)
var ruins: Ruins                    ## the 2D map's rule for which houses are burnt (1) or wrecked (2), and its record
var house_count := 0
var _houses: Array = []             ## each house: [MultiMesh, its place there, transform, colour]
var _stage := PackedByteArray()
var _model := PackedStringArray()
var _ahead: Dictionary[int, int] = {}       ## houses shown hit before the battle's record has caught up (a fight is noted after it is shown)
var _rubble_wait: Dictionary[int, bool] = {}     ## wrecked houses still falling: their rubble shows when the dust hides the change
var _rubble: Dictionary[Vector2i, Array] = {}     ## square -> its rubble, one MultiMeshInstance3D for each shape
var _house_chunk := PackedInt32Array()     ## each house's square, packed
var _counts: Dictionary[String, int] = {}
var feet: Array = []                ## where nothing else may stand: [middle, half size, turn] of each house (with its eaves) and bridge


func setup(p_ground: Ground3D, folder: String) -> void:
	ground = p_ground
	var raw := _read(folder + "/map/objects.bin")
	if raw.is_empty():
		return
	var names: Array = raw["names"]
	var atlas := MapArt.atlas()
	var houses_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "/map/houses.json"))
	var houses: Array = houses_data.get("houses", []) if houses_data is Dictionary else []
	# ---- houses: their footprint from houses.json, their kind from the sprite the 2D map draws
	var hd: PackedFloat32Array = raw["layers"][2] if raw["layers"].size() > 2 else PackedFloat32Array()
	var by_chunk := {}       # [chunk, model] -> list of [house number, transform, colour]
	house_count = houses.size()
	_houses.resize(house_count)
	_stage.resize(house_count)
	_model.resize(house_count)
	_house_chunk.resize(house_count)
	for i in house_count:
		var h: Array = houses[i]
		var sprite: String = names[int(hd[i * 16 + 12])] if (i + 1) * 16 <= hd.size() else "house"
		var model := "house_tile"
		var tall := 1.0
		if sprite.begins_with("red"):
			model = "house_red"
		elif sprite.begins_with("hall") or int(h[5]) == 2:
			model = "house_hall"
			tall = 1.6
		elif sprite.begins_with("shop") or sprite.begins_with("two"):
			model = "house_shop"
			tall = 1.35
		elif sprite == "temple":
			model = "house_temple"
			tall = 1.9
		_model[i] = model
		var at := Vector2(h[0], h[1])
		var length := float(h[2])
		var depth := float(h[3])
		if sprite == "temple":
			length = maxf(length, 46.0)
			depth = maxf(depth, 40.0)
		var high := HOUSE_HIGH * tall * clampf(depth / 19.0, 0.85, 1.25)
		var eaves := Vector2(1.14, 1.3 if model == "house_shop" else 1.16)       # the roof and a shop's awning reach past the walls
		feet.append([at, Vector2(length, depth) * 0.5 * eaves + Vector2(0.5, 0.5), float(h[4]) / 1000.0])
		var b := Basis(Vector3.UP, -float(h[4]) / 1000.0) * Basis.from_scale(Vector3(length, high, depth))
		var xf := Transform3D(b, ground.point(at, -0.5))
		var r := hash(i) % 1000 / 1000.0
		var col := Color(1, 1, 1).darkened(r * 0.12)
		var ch := Vector2i(floori(at.x / CHUNK), floori(at.y / CHUNK))
		_house_chunk[i] = ch.x * 1000 + ch.y
		var key := [ch, model]
		if not by_chunk.has(key):
			by_chunk[key] = []
		by_chunk[key].append([i, xf, col])
	for key: Array in by_chunk:
		var list: Array = by_chunk[key]
		var xfs: Array[Transform3D] = []
		var cols: Array[Color] = []
		for m in list.size():
			xfs.append(list[m][1])
			cols.append(list[m][2])
		var mms := _place(key[1], xfs, cols, 0.0, true)
		for m in list.size():
			_houses[list[m][0]] = [mms, m, list[m][1], list[m][2]]
		_counts[key[1]] = _counts.get(key[1], 0) + list.size()
	# ---- trees, bamboo, mulberry, graves, haystacks, boats, yards
	var things := {}         # [chunk, kind] -> list of transforms
	for layer in [1, 3]:
		if layer >= raw["layers"].size():
			continue
		var d: PackedFloat32Array = raw["layers"][layer]
		for i in d.size() / 16:
			var j := i * 16
			var sprite: String = names[clampi(int(d[j + 12]), 0, names.size() - 1)]
			var kind := sprite.get_slice("_", 0)
			if not KINDS.has(kind):
				continue
			var meta: Dictionary = atlas.get(sprite, {})
			var s: Array = meta.get("s", [20, 20])
			var c: Array = meta.get("c", [s[0] * 0.5, s[1] * 0.5])
			var f: Array = meta.get("f", [16, 16])
			var bx := Vector2(d[j], d[j + 4])
			var by := Vector2(d[j + 1], d[j + 5])
			var k := bx.length() / float(s[0])        # the sprite's size on the map against its own size
			var angle := bx.angle()
			# where it stands: the sprite's middle moved to the point it stands on
			var at := Vector2(d[j + 3], d[j + 7]) + (bx.normalized() * (float(c[0]) - float(s[0]) * 0.5) + by.normalized() * (float(c[1]) - float(s[1]) * 0.5)) * k
			var foot := Vector2(float(f[0]), float(f[1])) * k
			var size: Vector3
			if kind == "yard":
				size = Vector3(foot.x, 9.0, foot.y)
			elif kind == "boat":
				size = Vector3(foot.x, foot.x, foot.y * 0.7)
				angle = by.angle() - PI * 0.5
			else:
				var wide := maxf(foot.x, foot.y) * (1.5 if kind in ["tree", "willow", "bamboo", "cypress"] else 1.0)
				size = Vector3(wide, wide * float(KINDS[kind][1]), wide)
				angle = float(hash(i * 31 + layer)) * 0.0001
			var lift := -0.4
			if kind == "boat":
				lift = 1.5
			var xf := Transform3D(Basis(Vector3.UP, -angle) * Basis.from_scale(size), ground.point(at, lift))
			var ch := Vector2i(floori(at.x / CHUNK), floori(at.y / CHUNK))
			var key := [ch, kind]
			if not things.has(key):
				things[key] = []
			things[key].append(xf)
	for key: Array in things:
		var list: Array = things[key]
		var info: Array = KINDS[key[1]]
		var r := RandomNumberGenerator.new()
		r.seed = hash(key)
		var xfs: Array[Transform3D] = []
		var cols: Array[Color] = []
		for m in list.size():
			xfs.append(list[m])
			cols.append(Color(1, 1, 1).darkened(r.randf() * 0.22).lerp(Color(0.95, 1.0, 0.8), r.randf() * 0.2))
		_place(info[0], xfs, cols, float(info[2]), key[1] in ["tree", "willow", "bamboo", "cypress"])      # the small things cast no shadow: cheaper
		_counts[key[1]] = _counts.get(key[1], 0) + list.size()
	_bridges(folder)


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "MAP2":
		return {}
	var names: Variant = JSON.parse_string(f.get_buffer(f.get_32()).get_string_from_utf8())
	var n := f.get_32()
	var layers := []
	for k in n:
		var count := f.get_32()
		layers.append(f.get_buffer(count * 16 * 4).to_float32_array())
	return {"names": names if names is Array else [], "layers": layers}


func _multimesh(mesh: Mesh, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	return mm


## One square's models of one kind: the detailed models near the camera, their cheap twins far away and for the shadows.
## Returns every MultiMesh made, so that a house can be changed in all of them.
func _place(model: String, xfs: Array[Transform3D], cols: Array[Color], far: float, shadow: bool) -> Array[MultiMesh]:
	var out: Array[MultiMesh] = []
	var parts: Array = [[model, 0.0, far, shadow and not LOW.has(model)]]
	if LOW.has(model):
		var low := model + "_low"
		if far <= 0.0 or far > DETAIL:
			parts[0][2] = DETAIL
			parts.append([low, DETAIL, far, false])
		if shadow:
			parts.append([low, 0.0, minf(DETAIL, far) if far > 0.0 else DETAIL, true, true])
	for p: Array in parts:
		var mm := _multimesh(Meshes3D.thing(p[0]), xfs.size())
		for m in xfs.size():
			mm.set_instance_transform(m, xfs[m])
			mm.set_instance_color(m, cols[m])
		var n := _add(mm, p[2], p[3], p[1])
		if p.size() > 4:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		out.append(mm)
	return out


func _add(mm: MultiMesh, far: float, shadow: bool, near := 0.0) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = Meshes3D.painted()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if far > 0.0:
		node.visibility_range_end = far
	if near > 0.0:
		node.visibility_range_begin = near
	add_child(node)
	return node


func count(kind: String) -> int:
	return _counts.get(kind, 0)


## The stage of every house in cell `c` by the 2D map's rule (scripts/ui/ruins.gd), with `extra` more damage (a fight
## being shown, not yet in the record): [[house, stage], ...].
func stages_in(c: Vector2i, extra := 0) -> Array:
	var out := []
	var hs: PackedInt32Array = ruins._houses.get(c, PackedInt32Array())
	if hs.is_empty():
		return out
	var s := Ruins.shares(ruins.damage(c) + extra)
	for i in range(0, hs.size(), Ruins.N):
		out.append([hs[i + 6], ruins._stage(hs, i, s)])
	return out


## Houses that the fighting burnt or wrecked, as the battle's record has them now; no falling, they are just shown so
## (the view opens, a turn begins, a saved game is read). `keep`: cells being shown that are left as they are.
func refresh(keep: Dictionary = {}) -> void:
	var changed := {}
	if ruins:
		for c: Vector2i in ruins._houses:
			if keep.has(c):
				continue
			for hs: Array in stages_in(c):
				var i: int = hs[0]
				var s: int = maxi(hs[1], _ahead.get(i, 0))
				if _ahead.has(i) and hs[1] >= _ahead[i]:
					_ahead.erase(i)
				if _rubble_wait.has(i):
					continue
				if _set_stage(i, s):
					changed[_house_chunk[i]] = true
	elif art:
		for i in house_count:
			if _set_stage(i, art.stage_of(i)):
				changed[_house_chunk[i]] = true
	for k: int in changed:
		_rubble_of(Vector2i(k / 1000, k % 1000))


## What was shown ahead of the record is forgotten: the record has caught up (or a saved game was read).
func forget_ahead() -> void:
	_ahead.clear()


## Cell `c` is hit while it is shown: the houses whose stage goes up, [[house, before, after], ...]. Nothing changes
## yet: each is changed by apply() when its shell lands.
func stages_planned(c: Vector2i, extra := 0) -> Array:
	var out := []
	for hs: Array in stages_in(c, extra):
		var i: int = hs[0]
		if _houses[i] != null and hs[1] > _stage[i] and not _rubble_wait.has(i):
			out.append([i, _stage[i], hs[1]])
	return out


## House `i` is hit now: burnt (1) or wrecked (2). A wrecked house is taken away and its rubble waits for show_rubble()
## (the falling is played by collapse_3d.gd). `ahead`: the record will only have it after the fight is shown.
func apply(i: int, s: int, ahead: bool) -> void:
	if ahead:
		_ahead[i] = s
	if s == 2:
		_rubble_wait[i] = true
	if _set_stage(i, s) and s == 2:
		_rubble_of(Vector2i(_house_chunk[i] / 1000, _house_chunk[i] % 1000))


## The rubble of a house that has finished falling.
func show_rubble(i: int) -> void:
	if _rubble_wait.erase(i):
		_rubble_of(Vector2i(_house_chunk[i] / 1000, _house_chunk[i] % 1000))


func stage(i: int) -> int:
	return _stage[i]


## House `i` as it stands: [transform, model].
func house(i: int) -> Array:
	return [_houses[i][2], _model[i]]


func _set_stage(i: int, s: int) -> bool:
	if s == _stage[i] or _houses[i] == null:
		return false
	_stage[i] = s
	var h: Array = _houses[i]
	for mm: MultiMesh in h[0]:
		if s == 2:
			mm.set_instance_transform(h[1], Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), (h[2] as Transform3D).origin))
		else:
			mm.set_instance_transform(h[1], h[2])
			mm.set_instance_color(h[1], (h[3] as Color) * (BURNT if s == 1 else Color.WHITE))
	return true


func _rubble_of(ch: Vector2i) -> void:
	var lists := {"rubble": [] as Array[Transform3D], "rubble_b": [] as Array[Transform3D], "rubble_hall": [] as Array[Transform3D]}
	for i in house_count:
		if _stage[i] == 2 and _house_chunk[i] == ch.x * 1000 + ch.y and not _rubble_wait.has(i):
			var xf: Transform3D = _houses[i][2]
			var kind := "rubble_hall" if _model[i] == "house_hall" else ("rubble" if hash(i) % 2 == 0 else "rubble_b")
			lists[kind].append(Transform3D(xf.basis * Basis.from_scale(Vector3(1.04, 1.0, 1.04)), xf.origin))
	if _rubble.has(ch):
		for n: Node in _rubble[ch]:
			n.queue_free()
		_rubble.erase(ch)
	var made: Array = []
	for kind: String in lists:
		var list: Array[Transform3D] = lists[kind]
		if list.is_empty():
			continue
		var mm := _multimesh(Meshes3D.thing(kind), list.size())
		for m in list.size():
			mm.set_instance_transform(m, list[m])
			mm.set_instance_color(m, Color.WHITE)
		made.append(_add(mm, 0.0, true))
	if not made.is_empty():
		_rubble[ch] = made


func wrecked() -> int:
	var n := 0
	for s in _stage:
		n += 1 if s == 2 else 0
	return n


## Stone bridges where a road crosses water: the roads of map.json, followed point by point.
func _bridges(folder: String) -> void:
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "/map.json"))
	if not m is Dictionary:
		return
	var list: Array[Transform3D] = []
	for road: Dictionary in m.get("roads", []):
		var pts: Array = road.get("at", [])
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var n := int(a.distance_to(b) / 4.0)
			var run := -1
			for k in n + 1:
				var p := a.lerp(b, float(k) / maxi(1, n))
				var wet := ground.is_water(p)
				if wet and run < 0:
					run = k
				elif not wet and run >= 0:
					var p0 := a.lerp(b, float(run) / maxi(1, n))
					var len_ := p0.distance_to(p)
					if len_ < 70.0:           # longer than that is a road beside the water, not across it
						var mid := (p0 + p) * 0.5
						var dir := (p - p0).normalized()
						var span := len_ + 22.0
						var y := maxf(ground.height_at(p0 - dir * 11.0), ground.height_at(p + dir * 11.0))
						list.append(Transform3D(Basis(Vector3.UP, -dir.angle()) * Basis.from_scale(Vector3(span, 9.0, 16.0)), Vector3(mid.x, y - 2.0, mid.y)))
						feet.append([mid, Vector2(span * 0.5 + 1.0, 10.0), dir.angle()])
					run = -1
	_counts["bridge"] = list.size()
	if list.is_empty():
		return
	var mm := _multimesh(Meshes3D.thing("bridge"), list.size())
	for k in list.size():
		mm.set_instance_transform(k, list[k])
		mm.set_instance_color(k, Color.WHITE)
	_add(mm, 0.0, true)
