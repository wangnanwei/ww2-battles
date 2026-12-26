class_name MapGround
extends Node2D
## Shows the painted battlefield. A half-size picture is always there; sharp tiles are loaded only near the view.

const TILE := 1024
const KEEP := 40
const SHARP_FROM := 0.36
const AT_ONCE := 2             ## tiles loading at the same time; more would reach the graphics card in one frame and halt it

var folder := ""
var map_size := Vector2.ZERO
var _tiles: Dictionary[Vector2i, Sprite2D] = {}
var _wanted: Array[Vector2i] = []
var _pending: Dictionary[Vector2i, bool] = {}
var _sharp := Node2D.new()
var art: MapArt                  ## houses, trees and the rest that stand on the ground (scripts/ui/map_art.gd); null if the map has none
var with_art := false            ## set before setup where the camera comes close (the battle); the menus show the half-size picture only


func setup(p_folder: String, p_size: Vector2) -> void:
	folder = p_folder
	map_size = p_size
	for j in ceili(p_size.y / 2.0 / TILE):
		for i in ceili(p_size.x / 2.0 / TILE):
			var s := _sprite(load(_path("b", Vector2i(i, j))), Vector2(i, j) * TILE * 2.0)
			s.scale = Vector2(2, 2)
			add_child(s)
	add_child(_sharp)
	var a := MapArt.new()
	if with_art and a.setup(p_folder):
		art = a
		art.visible = false          # until a close view asks for it (show_view): the half-size picture has them painted in
		add_child(art)


## Takes the houses and trees off the ground so that they can lie above what is drawn over the ground (the water).
func take_art() -> MapArt:
	if art and art.get_parent() == self:
		remove_child(art)
	return art


func _path(tag: String, t: Vector2i) -> String:
	return "%s/%s_%d_%d.webp" % [folder, tag, t.x, t.y]


func _sprite(tex: Texture2D, at: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.position = at
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return s


## Call when the view changes. `view` is the visible part of the map.
func show_view(view: Rect2, zoom: float) -> void:
	_sharp.visible = zoom >= SHARP_FROM
	if art:                 # from far away the half-size picture has them painted in
		art.visible = _sharp.visible
	_wanted.clear()
	if not _sharp.visible:
		return
	var last := Vector2i((map_size / TILE).ceil()) - Vector2i.ONE
	var a := Vector2i((view.position / TILE).floor()).clamp(Vector2i.ZERO, last)
	var b := Vector2i((view.end / TILE).floor()).clamp(Vector2i.ZERO, last)
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var t := Vector2i(x, y)
			if not _tiles.has(t) and not _pending.has(t):
				_wanted.append(t)
	_ask()
	if _tiles.size() > KEEP:
		var mid := view.get_center() / TILE - Vector2(0.5, 0.5)
		var far: Array[Vector2i] = _tiles.keys()
		far.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return Vector2(p).distance_squared_to(mid) > Vector2(q).distance_squared_to(mid))
		for t in far.slice(0, _tiles.size() - KEEP):
			_tiles[t].queue_free()
			_tiles.erase(t)


func is_loading() -> bool:
	return not (_pending.is_empty() and _wanted.is_empty())


func _ask() -> void:
	while _pending.size() < AT_ONCE and not _wanted.is_empty():
		var t: Vector2i = _wanted.pop_front()
		_pending[t] = true
		ResourceLoader.load_threaded_request(_path("a", t))


func _process(_dt: float) -> void:
	_fetch()
	_ask()


func _fetch() -> void:
	for t: Vector2i in _pending.keys():
		var st := ResourceLoader.load_threaded_get_status(_path("a", t))
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_pending.erase(t)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var s := _sprite(ResourceLoader.load_threaded_get(_path("a", t)), Vector2(t) * TILE)
			_sharp.add_child(s)
			_tiles[t] = s
			return   # one per frame keeps dragging smooth
