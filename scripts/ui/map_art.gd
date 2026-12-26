class_name MapArt
extends Node2D
## The houses, temples, yards, trees, bamboo, willows, mulberry, grave mounds, haystacks and boats that stand on a
## battle map. tools/map_art/paint.py chose where each stands and wrote them into map/objects.bin; the pictures are in
## assets/map_art/atlas.png (tools/map_art/atlas.py), three picture pixels to a map pixel, so they stay sharp when the
## camera comes close. Four layers, each drawn at once by the graphics card: cast shadows of the houses, low things
## (yards, graves, haystacks, mulberry, boats), the houses, the trees. Only a picture: the rules never read it.

const LAYERS: Array[String] = ["shadow", "low", "houses", "trees"]
const FLOATS := 16                  ## one instance: 8 for the turn and place, 4 colour, 4 the part of the atlas
const BURNT := Color(0.62, 0.58, 0.55)
const CHUNK := 1536.0               ## each layer is cut into squares of this side, so that what is off the screen is skipped

var _layers: Dictionary[String, Node2D] = {}
var _counts: Dictionary[String, int] = {}
var _where: Dictionary[String, Array] = {}     ## houses and shadows: for each, [its square's MultiMesh, its place there]
var _house_colors := PackedColorArray()   ## each house's own colour, to come back to
var _stage := PackedByteArray()           ## what the fighting did to each house: 0 whole, 1 burnt, 2 wrecked


## Reads map/objects.bin of a battle; false (and nothing shown) when the map has none.
func setup(folder: String) -> bool:
	var path := folder + "/objects.bin"
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "MAP2":
		return false
	var names: Variant = JSON.parse_string(f.get_buffer(f.get_32()).get_string_from_utf8())
	var n := f.get_32()
	var tex: Texture2D = load("res://assets/map_art/atlas.png")
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/map_art.gdshader")
	var where := regions(names if names is Array else [], tex.get_size())
	var quad := _quad()
	for k in n:
		var name_: String = LAYERS[k] if k < LAYERS.size() else "layer%d" % k
		var count := f.get_32()
		var data := f.get_buffer(count * FLOATS * 4).to_float32_array()
		var layer := Node2D.new()
		layer.name = name_
		add_child(layer)
		_layers[name_] = layer
		_counts[name_] = count
		# the instances of each square, in the order of the file (from the top of the map down)
		var squares: Dictionary[Vector2i, PackedInt32Array] = {}
		for i in count:
			var j := i * FLOATS + 12
			var r := where[clampi(int(data[j]), 0, where.size() - 1)]       # the number of the sprite becomes its part of the atlas
			data[j] = r.x
			data[j + 1] = r.y
			data[j + 2] = r.z
			data[j + 3] = r.w
			var sq := Vector2i(floori(data[i * FLOATS + 3] / CHUNK), floori(data[i * FLOATS + 7] / CHUNK))
			if not squares.has(sq):
				squares[sq] = PackedInt32Array()
			squares[sq].append(i)
		var keys: Array[Vector2i] = squares.keys()
		keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
		var map_of := []
		if name_ in ["houses", "shadow"]:
			map_of.resize(count)
		for sq in keys:
			var ids := squares[sq]
			var buf := PackedFloat32Array()
			buf.resize(ids.size() * FLOATS)
			for m in ids.size():
				var a := ids[m] * FLOATS
				for q in FLOATS:
					buf[m * FLOATS + q] = data[a + q]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_2D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = quad
			mm.instance_count = ids.size()
			mm.buffer = buf
			var node := MultiMeshInstance2D.new()
			node.multimesh = mm
			node.texture = tex
			node.material = mat
			node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			layer.add_child(node)
			if not map_of.is_empty():
				for m in ids.size():
					map_of[ids[m]] = [mm, m]
		if name_ in ["houses", "shadow"]:
			_where[name_] = map_of
		if name_ == "houses":
			_house_colors.resize(count)
			for i in count:
				_house_colors[i] = Color(data[i * FLOATS + 8], data[i * FLOATS + 9], data[i * FLOATS + 10], data[i * FLOATS + 11])
			_stage.resize(count)
	return true


## Where each sprite a map uses lies in the atlas (0..1): its number in the map's list is its place in this list.
static func regions(names: Array, size: Vector2) -> PackedVector4Array:
	var meta: Dictionary = atlas()
	var out := PackedVector4Array()
	out.resize(maxi(1, names.size()))
	for i in names.size():
		var r: Array = meta.get(str(names[i]), {}).get("r", [0, 0, 0, 0])
		out[i] = Vector4(r[0] / size.x, r[1] / size.y, r[2] / size.x, r[3] / size.y)
	return out


static var _atlas: Dictionary = {}


## The parts of assets/map_art/atlas.png by name (tools/map_art/atlas.py): r is x, y, width, height in the atlas,
## s the sprite's size and c the middle of what it stands on, in map pixels.
static func atlas() -> Dictionary:
	if _atlas.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map_art/atlas.json"))
		_atlas = raw.get("sprites", {}) if raw is Dictionary else {}
	return _atlas


## A square of one map pixel's side around the origin, whose corners take the four corners of the atlas part.
static func _quad() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func count(layer: String) -> int:
	return _counts.get(layer, 0)


## What the fighting did to house `i` (its place in map/houses.json): 0 whole, 1 the roof burnt (darker; the ruins
## draw the holes), 2 wrecked (the house and its shadow are gone; the ruins draw the rubble and the broken walls).
func house_stage(i: int, stage: int) -> void:
	if i < 0 or i >= _stage.size() or _stage[i] == stage:
		return
	_stage[i] = stage
	var c := _house_colors[i]
	if stage == 1:
		c = c * BURNT
	elif stage == 2:
		c.a = 0.0
	var h: Array = _where["houses"][i]
	(h[0] as MultiMesh).set_instance_color(h[1], c)
	if _where.has("shadow") and i < _where["shadow"].size():
		var w: Array = _where["shadow"][i]
		var s := (w[0] as MultiMesh).get_instance_color(w[1])
		s.a = 0.0 if stage == 2 else 0.42
		(w[0] as MultiMesh).set_instance_color(w[1], s)


func stage_of(i: int) -> int:
	return _stage[i] if i >= 0 and i < _stage.size() else 0
