class_name MapCamera
extends Camera2D
## Drag, scroll, pinch and keyboard control of the view.

signal view_changed
signal clicked(at: Vector2)
signal ordered(at: Vector2)    ## right click without dragging, or Ctrl and the left button: move or attack there

const MAX_ZOOM := 1.6          ## twice the size of a cell in the approved sample (0.8): close enough to see faces
const MAX_STRETCH := 3.0       ## one picture pixel never covers more screen pixels than this. It was 1.5 for the sake
                               ## of the map ground; the player wanted to come twice as close (2026-12-26), so the
                               ## ground may now be a little soft at the closest zoom, while men and flags stay sharp

var map_size := Vector2.ZERO
var panel := 0.0               ## width of the side panel, in screen units
var _pressed := false
var _moved := 0.0
var _fly: Tween


func limits() -> Vector2:
	var v := get_viewport_rect().size
	var density := maxf(1.0, get_viewport().get_screen_transform().get_scale().x)
	var lo := minf((v.x - panel) / map_size.x, v.y / map_size.y)
	return Vector2(lo, maxf(lo, minf(MAX_ZOOM, MAX_STRETCH / density)))


func visible_rect() -> Rect2:
	var v := get_viewport_rect().size / zoom.x
	return Rect2(position - v * 0.5, v)


func set_view(center: Vector2, z: float) -> void:
	var lim := limits()
	z = clampf(z, lim.x, lim.y)
	zoom = Vector2(z, z)
	var half := get_viewport_rect().size * 0.5 / z
	var free := map_size + Vector2(panel / z, 0) - half * 2.0   # what lies outside the view
	position = Vector2(
			clampf(center.x, half.x, half.x + free.x) if free.x > 0 else half.x + free.x * 0.5,
			clampf(center.y, half.y, half.y + free.y) if free.y > 0 else half.y + free.y * 0.5)
	force_update_scroll()
	view_changed.emit()


func zoom_at(screen: Vector2, factor: float) -> void:
	_stop()
	var lim := limits()
	var z := clampf(zoom.x * factor, lim.x, lim.y)
	var off := screen - get_viewport_rect().size * 0.5
	set_view(position + off / zoom.x - off / z, z)


func fly_to(target: Vector2, z: float) -> void:
	_stop()
	target.x += panel * 0.5 / z
	var from := position
	var z0 := zoom.x
	_fly = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_fly.tween_method(func(t: float) -> void: set_view(from.lerp(target, t), lerpf(z0, z, t)), 0.0, 1.0, 0.7)


func _stop() -> void:
	if _fly:
		_fly.kill()
		_fly = null


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			zoom_at(e.position, 1.0 + 0.12 * (e.factor if e.factor > 0 else 1.0))
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			zoom_at(e.position, 1.0 / (1.0 + 0.12 * (e.factor if e.factor > 0 else 1.0)))
		elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			if e.pressed:
				_stop()
				_moved = 0.0
			elif _pressed and _moved < 6.0 and (e.button_index == MOUSE_BUTTON_RIGHT or (e.button_index == MOUSE_BUTTON_LEFT and e.ctrl_pressed)):
				ordered.emit(visible_rect().position + e.position / zoom.x)
			elif _pressed and _moved < 6.0 and e.button_index == MOUSE_BUTTON_LEFT:
				clicked.emit(visible_rect().position + e.position / zoom.x)
			_pressed = e.pressed
	elif e is InputEventMouseMotion and _pressed:
		_moved += e.relative.length()
		set_view(position - e.relative / zoom.x, zoom.x)
	elif e is InputEventPanGesture:
		_stop()
		set_view(position + e.delta * 22.0 / zoom.x, zoom.x)
	elif e is InputEventMagnifyGesture:
		zoom_at(e.position, e.factor)


func _process(dt: float) -> void:
	var d := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if d != Vector2.ZERO:
		_stop()
		set_view(position + d * dt * 900.0 / zoom.x, zoom.x)
