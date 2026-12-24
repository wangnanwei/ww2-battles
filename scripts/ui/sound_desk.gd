class_name SoundDesk
extends Node
## Background music that goes on when the screen changes, and the volumes of music and effects.

const FADE := 2.5
const LEVELS := [-80.0, -13.0, -4.0]       ## off, soft, normal

static var _desk: SoundDesk
var _now := ""
var _player: AudioStreamPlayer


## The one desk of the game; made when it is first needed.
static func of(tree: SceneTree) -> SoundDesk:
	if _desk == null or not is_instance_valid(_desk):
		_desk = SoundDesk.new()
		_desk.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child.call_deferred(_desk)
	return _desk


static func apply(s: GameSettings) -> void:
	for b in ["Fx", "Music"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Fx"), not s.sound)
	var m := AudioServer.get_bus_index("Music")
	AudioServer.set_bus_mute(m, s.music == 0)
	AudioServer.set_bus_volume_db(m, LEVELS[s.music])


## Changes slowly to another piece: "menu", "day", "night" or "" for silence.
func play(piece: String) -> void:
	if piece == _now:
		return
	_now = piece
	if not is_inside_tree():
		await ready
		if piece != _now:
			return
	if _player:
		var old := _player
		var t := create_tween()
		t.tween_property(old, "volume_db", -50.0, FADE)
		t.tween_callback(old.queue_free)
		_player = null
	if piece == "":
		return
	var s: AudioStreamOggVorbis = load("res://assets/music/%s.ogg" % piece)
	s.loop = true
	_player = AudioStreamPlayer.new()
	_player.stream = s
	_player.bus = "Music"
	_player.volume_db = -30.0
	add_child(_player)
	_player.play()
	create_tween().tween_property(_player, "volume_db", 0.0, FADE)


func _ready() -> void:
	get_tree().auto_accept_quit = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit()


## Leaves the game; the music is stopped first, or the engine complains about sounds still in use.
func quit() -> void:
	for p: AudioStreamPlayer in get_children():
		p.stop()
		p.stream = null
	for i in 6:
		await get_tree().process_frame
	get_tree().quit()


func playing() -> String:
	return _now if _player and _player.playing else ""
