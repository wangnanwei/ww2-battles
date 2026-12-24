class_name LossText
extends Node2D
## Losses rising over a place on the map, always the same size on the screen and on top of the labels.

const LIFE := 1.9

var over: MapOverlay
var _items: Array[Dictionary] = []


func _init(p_over: MapOverlay) -> void:
	over = p_over
	over.add_child(self)


## at: place on the map
func show_at(at: Vector2, text: String) -> void:
	_items.append({"at": at, "text": text, "t": 0.0})


func _process(dt: float) -> void:
	if _items.is_empty():
		return
	for i in _items:
		i["t"] += dt
	_items = _items.filter(func(i: Dictionary) -> bool: return i["t"] < LIFE)
	queue_redraw()


func _draw() -> void:
	var z := over.cam.zoom.x
	var origin := over.cam.visible_rect().position
	for i in _items:
		var u: float = i["t"] / LIFE
		var fs := 34
		var a := clampf((1.0 - u) * 3.0, 0.0, 1.0)
		var w := over.font.get_string_size(i["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p: Vector2 = ((i["at"] as Vector2) + Vector2(0, -90) - origin) * z + Vector2(-w * 0.5, -26.0 * minf(1.0, u * 3.0))
		draw_string_outline(over.font, p, i["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, Color(0.1, 0.08, 0.06, a))
		draw_string(over.font, p, i["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.86, 0.6, a))
