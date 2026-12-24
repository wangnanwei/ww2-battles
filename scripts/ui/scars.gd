class_name Scars
extends Node2D
## Lane blocks that shell fire has turned into ruins.
## Each has a node of its own, painted only once; the engine leaves out those that are not in view.

var state: BattleState
var _shown: Array[Vector2i] = []


## Brings the ruins up to date with the rules.
func refresh() -> void:
	var now: Array[Vector2i] = []
	for c in state.shelled:
		if state.is_ruin(c):
			now.append(c)
	if now == _shown:
		return
	_shown = now
	for n in get_children():
		n.queue_free()
	for c in now:
		var n := Node2D.new()
		n.draw.connect(_paint.bind(n, c))
		add_child(n)


func _paint(n: Node2D, c: Vector2i) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = c.x * 100 + c.y
	var o := state.map.center(c)
	for i in 26:
		var p := o + Vector2.from_angle(r.randf() * TAU) * sqrt(r.randf()) * 135.0
		n.draw_circle(p, r.randf_range(18, 46), Color(0.12, 0.10, 0.08, 0.20))
	for i in 230:
		var p := o + Vector2.from_angle(r.randf() * TAU) * sqrt(r.randf()) * 146.0
		n.draw_set_transform(p, r.randf() * TAU)
		var s := Vector2(r.randf_range(4, 17), r.randf_range(3, 8))
		var g := r.randf_range(0.24, 0.5)
		n.draw_rect(Rect2(-s * 0.5 + Vector2(2, 2), s), Color(0.08, 0.07, 0.06, 0.6))
		n.draw_rect(Rect2(-s * 0.5, s), Color(g * 1.05, g * 0.94, g * 0.82))
