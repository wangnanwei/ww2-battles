class_name FrameMeter
extends CanvasLayer
## Frame counter, switched on and off with F3: now, average and lowest of the last 10 seconds.
## While it is on, one line per 10 seconds goes to user://frames.log.
## All times are real ones; Engine.time_scale has no say here. The lowest figure is the slowest single frame.

const LOG := "user://frames.log"
const STEP := 250000           ## the figures change four times a second (microseconds)
const STEPS := 40              ## 10 seconds
const SETTLE := 500000         ## a new screen loads its pictures first; that does not count

static var _meter: FrameMeter
var _where := ""
var _cam: Camera2D
var _text := Label.new()
var _last := 0                 ## when the previous frame began, 0 = not yet counting
var _from := 0
var _now := Vector3i.ZERO      ## the running step: frames, time, slowest frame
var _steps: Array[Vector3i] = []
var _unsaved := 0


## Each screen calls this when it opens. `cam` is given where the zoom matters.
static func watch(scene: Node, cam: Camera2D = null) -> void:
	if not is_instance_valid(_meter):
		_meter = FrameMeter.new()
		scene.get_tree().root.add_child.call_deferred(_meter)
	_meter._where = scene.scene_file_path.get_file().get_basename()
	_meter._cam = cam
	_meter._restart()
	scene.tree_exiting.connect(_meter._restart)      # nor does the time of loading the next screen


func _init() -> void:
	layer = 100
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	Look.label(_text, 16, Look.PAPER)
	_text.add_theme_font_override("font", Look.FONT)
	var b := Look.box(Color(Look.INK, 0.85), Color("5d5238"))
	b.content_margin_left = 9
	b.content_margin_right = 9
	b.content_margin_top = 2
	b.content_margin_bottom = 3
	_text.add_theme_stylebox_override("normal", b)
	_text.position = Vector2(10, 8)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_text)


func _ready() -> void:
	set_process(visible)       # having a _process switches it on again when the node enters the tree
	get_window().focus_entered.connect(_restart)      # the system slows down a window that is not in front


## Comes before _unhandled_input, so that F3 does not end the opening film.
func _shortcut_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F3:
		visible = not visible
		set_process(visible)
		_restart()
		get_viewport().set_input_as_handled()


func _restart() -> void:
	_steps.clear()
	_now = Vector3i.ZERO
	_unsaved = 0
	_last = 0
	_from = Time.get_ticks_usec() + SETTLE
	_text.text = "帧数 …"
	_text.reset_size()


func _process(_dt: float) -> void:
	var t := Time.get_ticks_usec()
	if t < _from:
		return
	if _last > 0:
		var d := t - _last
		_now = Vector3i(_now.x + 1, _now.y + d, maxi(_now.z, d))
		if _now.y >= STEP:
			_step()
	_last = t


func _step() -> void:
	_steps.append(_now)
	if _steps.size() > STEPS:
		_steps.pop_front()
	var sum := Vector3i.ZERO
	for s in _steps:
		sum = Vector3i(sum.x + s.x, sum.y + s.y, maxi(sum.z, s.z))
	var avg := sum.x * 1e6 / sum.y
	var low := 1e6 / sum.z
	_text.text = "%d 帧　平均 %d　最低 %d" % [roundi(_now.x * 1e6 / _now.y), roundi(avg), roundi(low)]
	_text.reset_size()
	_unsaved += _now.y
	_now = Vector3i.ZERO
	if _unsaved >= STEP * STEPS:
		_unsaved = 0
		_save(avg, low)


func _save(avg: float, low: float) -> void:
	var f := FileAccess.open(LOG, FileAccess.READ_WRITE if FileAccess.file_exists(LOG) else FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	var zoom := "  zoom %.2f" % _cam.zoom.x if is_instance_valid(_cam) else ""
	f.store_line("%s  %s%s  average %.1f  lowest %.1f" % [Time.get_datetime_string_from_system(false, true), _where, zoom, avg, low])
