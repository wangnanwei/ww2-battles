class_name PortraitBadges
extends Control
## Small round heads of the commanders on the map, beside the counter of their division (or of a brigade that stands
## alone), for the day on the screen: battles/portraits.json "badge". Drawn in screen space over the map like the
## names, so they stay sharp; hidden with the names (地名 button) and when the view is very far out. The heads are the
## drawn 示意像 of scripts/ui/portraits.gd, or the player's photo when there is one. Clicks pass through to the map.

const FROM_ZOOM := 0.16          ## further out than this the heads would only clutter the map
const PAPER := Color("ddd5c0")

var state: BattleState
var cam: MapCamera
var units: UnitLayer
var over: MapOverlay
var font: Font
var shown: Dictionary = {}       ## unit id -> person id, drawn in the last frame (for tests)
var _list: Dictionary = {}       ## unit id -> person id for the day
var _day := -1


func setup(p_state: BattleState, p_cam: MapCamera, p_units: UnitLayer, p_over: MapOverlay, p_font: Font) -> void:
	state = p_state
	cam = p_cam
	units = p_units
	over = p_over
	font = p_font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_d: float) -> void:
	if state == null:
		return
	var day := state.date() if state.phase != BattleState.Phase.DEPLOY else state.date(1)
	if day != _day:
		_day = day
		_list = Portraits.badges(state.battle, day)
	queue_redraw()


## Where the head of a unit stands on the map: left of its men, at their height.
func spot(u: BattleUnit) -> Vector2:
	return units.piece(u.id).position + Vector2(-state.map.hex * 0.36, -state.map.hex * 0.06)


func _draw() -> void:
	shown.clear()
	if state == null or not over.show_names or cam.zoom.x < FROM_ZOOM:
		return
	var z := cam.zoom.x
	var view := cam.visible_rect()
	var d := clampf(state.map.hex * z * 0.34, 34.0, 62.0)
	for id: String in _list:
		var u := state.unit(id)
		if u == null or u.side != "CN" or not u.on_map():
			continue
		var at := spot(u)
		if not view.grow(200).has_point(at):
			continue
		var tex := Portraits.badge(_list[id])
		if tex == null:
			continue
		var c := (at - view.position) * z
		draw_circle(c + Vector2(2, 3), d * 0.5, Color(0, 0, 0, 0.35))
		draw_texture_rect(tex, Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d)), false)
		shown[id] = _list[id]
		if d >= 44.0:          # close enough to read his name under the head
			var who := Portraits.one(_list[id])
			var fs := 14
			var name_: String = who["name"]
			var w := font.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12
			var box := Rect2(c + Vector2(-w * 0.5, d * 0.5 + 2), Vector2(w, fs + 6))
			draw_rect(box, Color(0.1, 0.095, 0.085, 0.9))
			draw_string(font, box.position + Vector2(6, fs + 1), name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, PAPER)
