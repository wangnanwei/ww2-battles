class_name Ground3D
extends Node3D
## The ground of the 3D sample: the painted battle map (the same tiles as the 2D map, without the houses and trees that
## are painted into its half-size picture) laid over gently rolling ground from map3d/height.bin
## (tools/map3d/make.py). Far away a quarter-size picture of the whole map covers it; near the camera the sharp tiles
## are loaded, a few at a time, as in 2D. Only a picture: the rules never read it.

const STEP := 32.0             ## map pixels between the points of the ground's mesh
const TILE := 1024             ## the sharp tiles of the 2D map, and the pieces of the 3D ground
const KEEP := 30               ## sharp tiles kept loaded
const SHARP_WITHIN := 2600.0   ## sharp tiles for the pieces whose middle is this near the point the camera looks at

var map_size := Vector2.ZERO
var folder := ""
var water_image: Image         ## the water of the map at a quarter size (map/water.png), for the bridges
var _cols := 0
var _rows := 0
var _h := PackedFloat32Array() ## heights on the STEP grid
var _pieces: Dictionary[Vector2i, ShaderMaterial] = {}
var _sharp: Dictionary[Vector2i, bool] = {}
var _jobs: Dictionary[Vector2i, int] = {}
var _done: Dictionary[Vector2i, Image] = {}
var _lock := Mutex.new()
var _far: Texture2D
var _water: ImageTexture


func setup(p_folder: String, p_size: Vector2) -> void:
	folder = p_folder
	map_size = p_size
	_read_heights(folder + "/map3d/height.bin")
	_far = load(folder + "/map3d/ground_far.webp")
	var wt: Texture2D = load(folder + "/map/water.png")
	water_image = wt.get_image()
	if water_image.is_compressed():
		water_image.decompress()
	water_image.convert(Image.FORMAT_L8)
	var wm := water_image.duplicate() as Image
	wm.generate_mipmaps()
	_water = ImageTexture.create_from_image(wm)
	var shader: Shader = preload("res://scripts/ui/view3d/ground3d.gdshader")
	for j in ceili(map_size.y / TILE):
		for i in ceili(map_size.x / TILE):
			var t := Vector2i(i, j)
			var m := ShaderMaterial.new()
			m.shader = shader
			m.set_shader_parameter("far_tex", _far)
			m.set_shader_parameter("near_tex", _far)
			m.set_shader_parameter("water_tex", _water)
			m.set_shader_parameter("map_size", map_size)
			m.set_shader_parameter("tile_origin", Vector2(t) * TILE)
			var mi := MeshInstance3D.new()
			mi.mesh = _piece(t)
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_pieces[t] = m
	# beyond the edges of the map: plain dark country fading into the haze, so that the board does not float in the air
	var round_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60000, 60000)
	round_.mesh = pm
	round_.position = Vector3(map_size.x * 0.5, -20.0, map_size.y * 0.5)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color("4d5233")
	rm.roughness = 1.0
	round_.material_override = rm
	round_.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(round_)
	_river_plane(p_folder)


var _river: ShaderMaterial


## The Yangtze: a sheet of water over the river's bed and out past the edge of the map, north-east of the river cells.
func _river_plane(p_folder: String) -> void:
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(p_folder + "/map.json"))
	if not m is Dictionary:
		return
	var hex := float(m["hex"])
	var origin := Vector2(m["origin"][0], m["origin"][1])
	var radius := hex / sqrt(3.0)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var rows: Array = m["terrain"]
	for r in rows.size():
		var row: String = rows[r]
		for c in row.length():
			if row[c] == "W":
				var p := origin + Vector2(hex * (c + 0.5 * (r & 1)), radius * 1.5 * r)
				lo = lo.min(p)
				hi = hi.max(p)
	if lo.x == INF:
		return
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40000, 40000)
	plane.mesh = pm
	# from the westmost river cell eastwards, from the southmost northwards
	plane.position = Vector3(lo.x - hex + 20000.0, -12.0, hi.y + hex * 0.5 - 20000.0)
	_river = ShaderMaterial.new()
	_river.shader = preload("res://scripts/ui/view3d/river3d.gdshader")
	plane.material_override = _river
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plane)


func _read_heights(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	var w := 0
	var h := 0
	var raw := PackedByteArray()
	if f and f.get_buffer(4).get_string_from_ascii() == "HGT1":
		w = f.get_32()
		h = f.get_32()
		raw = f.get_buffer(w * h * 2)
	_cols = int(ceil(map_size.x / STEP)) + 1
	_rows = int(ceil(map_size.y / STEP)) + 1
	_h.resize(_cols * _rows)
	if raw.size() < w * h * 2 or w == 0:
		return              # flat, if the file is missing
	var k := int(STEP / 8.0)            # the file is on an 8-pixel grid: each point here is the mean of k x k of its points
	for r in _rows:
		for c in _cols:
			var s := 0.0
			var n := 0
			for dy in range(-k / 2, k / 2 + 1):
				var y := clampi(r * k + dy, 0, h - 1)
				for dx in range(-k / 2, k / 2 + 1):
					var x := clampi(c * k + dx, 0, w - 1)
					s += raw.decode_u16((y * w + x) * 2)
					n += 1
			_h[r * _cols + c] = (s / n) / 65535.0 * 80.0 - 40.0


func _hp(c: int, r: int) -> float:
	return _h[clampi(r, 0, _rows - 1) * _cols + clampi(c, 0, _cols - 1)]


## The height of the ground at a point of the map (map pixels), the same as the mesh shows.
func height_at(p: Vector2) -> float:
	var fx := clampf(p.x / STEP, 0.0, _cols - 1.001)
	var fy := clampf(p.y / STEP, 0.0, _rows - 1.001)
	var c := int(fx)
	var r := int(fy)
	var u := fx - c
	var v := fy - r
	# the same two triangles as the mesh (see _piece)
	if u + v <= 1.0:
		return _hp(c, r) + (_hp(c + 1, r) - _hp(c, r)) * u + (_hp(c, r + 1) - _hp(c, r)) * v
	return _hp(c + 1, r + 1) + (_hp(c, r + 1) - _hp(c + 1, r + 1)) * (1.0 - u) + (_hp(c + 1, r) - _hp(c + 1, r + 1)) * (1.0 - v)


func point(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x, height_at(p) + lift, p.y)


## Is there water at this point of the map?
func is_water(p: Vector2) -> bool:
	var x := clampi(int(p.x / 4.0), 0, water_image.get_width() - 1)
	var y := clampi(int(p.y / 4.0), 0, water_image.get_height() - 1)
	return water_image.get_pixel(x, y).r > 0.5


func _piece(t: Vector2i) -> ArrayMesh:
	var c0 := int(t.x * TILE / STEP)
	var r0 := int(t.y * TILE / STEP)
	var c1 := mini(int((t.x + 1) * TILE / STEP), _cols - 1)
	var r1 := mini(int((t.y + 1) * TILE / STEP), _rows - 1)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	var w := c1 - c0 + 1
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			v.append(Vector3(minf(c * STEP, map_size.x), _hp(c, r), minf(r * STEP, map_size.y)))
			var dx := _hp(c + 1, r) - _hp(c - 1, r)
			var dz := _hp(c, r + 1) - _hp(c, r - 1)
			n.append(Vector3(-dx, 2.0 * STEP, -dz).normalized())
	for r in r1 - r0:
		for c in w - 1:
			var a := r * w + c
			idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func set_weather(wet: float, motion: bool) -> void:
	if _river:
		_river.set_shader_parameter("motion", 1.0 if motion else 0.0)
	for t in _pieces:
		_pieces[t].set_shader_parameter("wet", wet)
		_pieces[t].set_shader_parameter("motion", 1.0 if motion else 0.0)


## Call when the camera moves: the sharp tiles near `focus` are loaded (a few at a time, on another thread), far ones let go.
func show_near(focus: Vector2, dist: float) -> void:
	var want: Array[Vector2i] = []
	if dist < 3200.0:
		var reach := SHARP_WITHIN * clampf(dist / 1400.0, 0.6, 1.4)
		for t in _pieces:
			var mid := (Vector2(t) + Vector2(0.5, 0.5)) * TILE
			if mid.distance_to(focus) < reach:
				want.append(t)
	want.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return ((Vector2(a) + Vector2(0.5, 0.5)) * TILE).distance_squared_to(focus) < ((Vector2(b) + Vector2(0.5, 0.5)) * TILE).distance_squared_to(focus))
	want = want.slice(0, KEEP)
	for t: Vector2i in _sharp.keys():
		if not t in want:
			_sharp.erase(t)
			_pieces[t].set_shader_parameter("near_on", 0.0)
			_pieces[t].set_shader_parameter("near_tex", _far)
	for t in want:
		if not _sharp.has(t) and not _jobs.has(t) and _jobs.size() < 3:
			var path := "%s/map/a_%d_%d.webp" % [folder, t.x, t.y]
			_jobs[t] = WorkerThreadPool.add_task(_load_tile.bind(t, path))


## On another thread: the tile read straight from its picture file (a resource loaded on a thread of our own would be
## kept by the engine), with smaller copies of itself, so that it stays smooth when seen at a slant.
func _load_tile(t: Vector2i, path: String) -> void:
	var img: Image = null
	var bytes := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	if not bytes.is_empty():
		img = Image.new()
		if img.load_webp_from_buffer(bytes) != OK:
			img = null
	else:               # the exported game has only the imported picture, not the file itself
		var tex := ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
		if tex:
			img = tex.get_image()
			if img and img.is_compressed():
				img.decompress()
	if img:
		img.generate_mipmaps()
	_lock.lock()
	_done[t] = img
	_lock.unlock()


func is_loading() -> bool:
	return not _jobs.is_empty()


func _process(_dt: float) -> void:
	if _jobs.is_empty():
		return
	_lock.lock()
	var ready := _done.duplicate()
	_done.clear()
	_lock.unlock()
	for t: Vector2i in ready:
		WorkerThreadPool.wait_for_task_completion(_jobs[t])
		_jobs.erase(t)
		var img: Image = ready[t]
		if img == null:
			continue
		_sharp[t] = true
		_pieces[t].set_shader_parameter("near_tex", ImageTexture.create_from_image(img))
		_pieces[t].set_shader_parameter("near_on", 1.0)
		_pieces[t].set_shader_parameter("near_size", Vector2(img.get_size()))
		break           # one a frame keeps the picture smooth


func _exit_tree() -> void:
	for t: Vector2i in _jobs:
		WorkerThreadPool.wait_for_task_completion(_jobs[t])
	_jobs.clear()
