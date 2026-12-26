class_name BlastLayer
extends Node2D
## The shock of a heavy burst running over the ground: a ring of dust and pressure, drawn under the smoke.
## Painted only while a ring is on its way.

var _rings: Array[Dictionary] = []


func _ready() -> void:
	set_process(false)


## at: where it bursts; radius: how far the ring runs; strength 0..1 how thick the dust is.
func ring(at: Vector2, radius: float, strength := 1.0, life := 0.55) -> void:
	_rings.append({"p": at, "r": radius, "s": clampf(strength, 0.2, 1.0), "t": 0.0, "life": life})
	set_process(true)


func _process(dt: float) -> void:
	for r in _rings:
		r["t"] += dt
	_rings = _rings.filter(func(r: Dictionary) -> bool: return r["t"] < r["life"])
	queue_redraw()
	if _rings.is_empty():
		set_process(false)


func _draw() -> void:
	for r in _rings:
		var u: float = r["t"] / r["life"]
		var rad: float = r["r"] * (1.0 - pow(1.0 - u, 3.0))
		var fade: float = pow(1.0 - u, 1.4) * r["s"]
		draw_set_transform(r["p"], 0, Vector2(1, 0.42))
		# a broad soft band of dust thrown out along the ground, and the sharp front of the pressure wave
		for i in 4:
			var w: float = r["r"] * (0.16 - i * 0.03) * (1.0 - u * 0.5)
			draw_arc(Vector2.ZERO, maxf(1.0, rad - w * 0.4), 0, TAU, 56, Color(0.34, 0.3, 0.24, 0.2 * fade), w, true)
		draw_arc(Vector2.ZERO, rad, 0, TAU, 64, Color(0.9, 0.84, 0.72, 0.6 * fade), maxf(2.0, r["r"] * 0.028), true)
	draw_set_transform(Vector2.ZERO)
