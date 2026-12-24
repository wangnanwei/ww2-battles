class_name SoundDesk
extends Node
## Background music that goes on when the screen changes, and the volumes of music and effects.

const FADE := 2.5
const LEVELS := [-80.0, -13.0, -4.0]       ## off, soft, normal
const FX_LEVEL := -8.0          ## the samples are nearly at full scale, several at once would clip
const CEILING := -2.0           ## of the limiter on Master, a safety net that normally has nothing to do
const HUSH := -4.0              ## how far the music steps back while there is fighting
const HUSH_TIME := 3.0          ## seconds from the start of a fight; longer than the way to the next one

static var _desk: SoundDesk
static var _level := 0.0
static var _hush := 0.0
var _now := ""
var _player: AudioStreamPlayer
var _parts: Dictionary[AudioStreamPlayer, float] = {}      ## how far each piece is faded in, 0 to 1
var _fighting := 0.0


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
	if AudioServer.get_bus_effect_count(0) == 0:
		var l := AudioEffectHardLimiter.new()
		l.ceiling_db = CEILING
		AudioServer.add_bus_effect(0, l)
	var f := AudioServer.get_bus_index("Fx")
	AudioServer.set_bus_mute(f, not s.sound)
	AudioServer.set_bus_volume_db(f, FX_LEVEL)
	var m := AudioServer.get_bus_index("Music")
	AudioServer.set_bus_mute(m, s.music == 0)
	_level = LEVELS[s.music]
	AudioServer.set_bus_volume_db(m, _level + _hush)


## The music steps back a little; every fight calls this again, so it does not swing up and down between them.
func hush() -> void:
	_fighting = HUSH_TIME


## Changes slowly to another piece: "menu", "day", "night" or "" for silence.
func play(piece: String) -> void:
	if piece == _now:
		return
	_now = piece
	if not is_inside_tree():
		await ready
		if piece != _now:
			return
	_player = null
	if piece == "":
		return
	var s: AudioStreamOggVorbis = load("res://assets/music/%s.ogg" % piece)
	s.loop = true
	_player = AudioStreamPlayer.new()
	_player.stream = s
	_player.bus = "Music"
	_player.volume_linear = 0.0
	add_child(_player)
	_player.play()
	_parts[_player] = 0.0


func _process(dt: float) -> void:
	# in real seconds, also while the fights are shown faster; a hitch must not become a jump
	dt = minf(dt / Engine.time_scale, 0.1)
	for p: AudioStreamPlayer in _parts.keys():
		var u := move_toward(_parts[p], 1.0 if p == _player else 0.0, dt / FADE)
		_parts[p] = u
		p.volume_linear = sin(u * PI * 0.5)       # two such curves add up to the same loudness all the way
		if u == 0.0 and p != _player:
			_parts.erase(p)
			p.queue_free()
	_fighting = maxf(0.0, _fighting - dt)
	var h := move_toward(_hush, HUSH if _fighting > 0.0 else 0.0, dt * (8.0 if _fighting > 0.0 else 2.0))
	if h != _hush:
		_hush = h
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), _level + _hush)


func _ready() -> void:
	get_tree().auto_accept_quit = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit()


## Leaves the game; all sounds are stopped first, or the engine complains about sounds still in use.
func quit() -> void:
	set_process(false)
	Engine.time_scale = 0.0       # a fight that is being shown stands still and fires no more
	for p: AudioStreamPlayer in get_tree().root.find_children("*", "AudioStreamPlayer", true, false):
		p.stop()
		p.stream = null
	for i in 6:
		await get_tree().process_frame
	get_tree().quit()


func playing() -> String:
	return _now if _player and _player.playing else ""
