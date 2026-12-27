class_name SoundDesk
extends Node
## Background music that goes on when the screen changes, the sounds of the battlefield under it, and the volumes.

const FADE := 2.5
const LEVELS := [-80.0, -13.0, -4.0]       ## off, soft, normal
const FX_LEVEL := -8.0          ## the samples are nearly at full scale, several at once would clip
const VOICE_LEVEL := -8.0       ## the soldiers' shouts and the bugles (tools/make_voices.py), a little under the gunfire
const CEILING := -2.0           ## of the limiter on Master, a safety net that normally has nothing to do
const HUSH := -4.0              ## how far the music steps back while there is fighting
const HUSH_TIME := 3.0          ## seconds from the start of a fight; longer than the way to the next one
const HEAT_FROM := 2.0          ## fights in a short while before the drums come in
const HEAT_FULL := 5.0          ## and when they are at full strength
const HEAT_MOST := 8.0
const COOL := 0.12              ## how fast the heat goes down, a fight's worth in about eight seconds
const SILENCE := 9.0            ## seconds without music after a key place is lost

static var _desk: SoundDesk
static var _level := 0.0
static var _hush := 0.0
static var _duck := 0.0         ## dB the sounds of the game step back while the narrator speaks (narrator.gd)
var _duck_goal := 0.0
var _now := ""
var _player: AudioStreamPlayer
var _parts: Dictionary[AudioStreamPlayer, float] = {}      ## how far each piece is faded in, 0 to 1
var _fighting := 0.0
var _drums: Dictionary[AudioStreamPlayer, AudioStreamPlayer] = {}   ## piece -> its drum layer, playing in step with it
var _heat := 0.0                ## how heavy the fighting is: every fight adds one, and it cools down by itself
var _drum_mix := 0.0            ## how loud the drums are now, 0 to 1
var _silent := 0.0              ## seconds the music still keeps silent, after a key place was lost
var _quiet := 1.0               ## 1 normally, 0 while silent
var _beds: Dictionary[String, AudioStreamPlayer] = {}     ## loops of wind, insects, water, distant guns
var _bed_goal: Dictionary = {}          ## name -> how loud it should become, 0 to 1


## The one desk of the game; made when it is first needed.
static func of(tree: SceneTree) -> SoundDesk:
	if _desk == null or not is_instance_valid(_desk):
		_desk = SoundDesk.new()
		_desk.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child.call_deferred(_desk)
	return _desk


static func apply(s: GameSettings) -> void:
	for b in ["Fx", "Music", "Ambient", "Voices"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	if AudioServer.get_bus_effect_count(0) == 0:
		var l := AudioEffectHardLimiter.new()
		l.ceiling_db = CEILING
		AudioServer.add_bus_effect(0, l)
	var f := AudioServer.get_bus_index("Fx")
	AudioServer.set_bus_mute(f, not s.sound)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Ambient"), not s.sound)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Voices"), not (BattleVoices.enabled and s.sound and s.shouts))
	_set_duck()
	var m := AudioServer.get_bus_index("Music")
	AudioServer.set_bus_mute(m, s.music == 0)
	_level = LEVELS[s.music]
	AudioServer.set_bus_volume_db(m, _level + _hush + _duck * 0.7)


static func _set_duck() -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Fx"), FX_LEVEL + _duck)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Voices"), VOICE_LEVEL + _duck)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambient"), _duck)


## While the narrator speaks, everything else steps back by `db` (0: comes back). Slowly, so it is not heard as a jump.
func duck(db: float) -> void:
	_duck_goal = db


func duck_level() -> float:
	return _duck


## The music steps back a little; every fight calls this again, so it does not swing up and down between them.
## Many fights close together bring in the drums.
func hush() -> void:
	_fighting = HUSH_TIME
	_heat = minf(_heat + 1.0, HEAT_MOST)


## A key place has been lost: the music falls silent for a while, then comes back slowly.
func fall_silent(seconds := SILENCE) -> void:
	_silent = seconds


func drums_level() -> float:
	return _drum_mix


func quiet_level() -> float:
	return _quiet


## The sounds of the battlefield: name -> loudness 0..1, of "wind", "insects", "water", "guns"; {} for none.
## They fade slowly from one mix to the next, and each loop starts at a chance point, so two battles never sound the same.
func ambience(mix: Dictionary) -> void:
	_bed_goal = mix
	if not is_inside_tree():
		await ready
	for k: String in mix:
		if not _beds.has(k) and float(mix[k]) > 0.0:
			var s: AudioStreamOggVorbis = load("res://assets/ambience/%s.ogg" % k)
			s.loop = true
			var p := AudioStreamPlayer.new()
			p.stream = s
			p.bus = "Ambient"
			p.volume_linear = 0.0
			add_child(p)
			p.play(randf() * s.get_length())
			_beds[k] = p


func bed_level(k: String) -> float:
	return _beds[k].volume_linear if _beds.has(k) else 0.0


## Changes slowly to another piece: "menu", "day", "night" or "" for silence. The menu and silence also end the battlefield sounds.
func play(piece: String) -> void:
	if piece in ["menu", ""]:
		ambience({})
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
	var path := "res://assets/music/%s_drums.ogg" % piece
	if ResourceLoader.exists(path):        # the same length and tempo: started together, they stay together
		var d := AudioStreamPlayer.new()
		var ds: AudioStreamOggVorbis = load(path)
		ds.loop = true
		d.stream = ds
		d.bus = "Music"
		d.volume_linear = 0.0
		add_child(d)
		_drums[_player] = d
		d.play()
	_player.play()
	_parts[_player] = 0.0


func _process(dt: float) -> void:
	# in real seconds, also while the fights are shown faster; a hitch must not become a jump
	dt = minf(dt / Engine.time_scale, 0.1)
	for p: AudioStreamPlayer in _parts.keys():
		var u := move_toward(_parts[p], 1.0 if p == _player else 0.0, dt / FADE)
		_parts[p] = u
		p.volume_linear = sin(u * PI * 0.5)       # two such curves add up to the same loudness all the way
		if _drums.has(p):
			_drums[p].volume_linear = p.volume_linear * _drum_mix
		if u == 0.0 and p != _player:
			_parts.erase(p)
			if _drums.has(p):
				_drums[p].queue_free()
				_drums.erase(p)
			p.queue_free()
	_heat = maxf(0.0, _heat - COOL * dt)
	_drum_mix = move_toward(_drum_mix, clampf((_heat - HEAT_FROM) / (HEAT_FULL - HEAT_FROM), 0.0, 1.0), dt / 2.0)
	_silent = maxf(0.0, _silent - dt)
	var q := move_toward(_quiet, 0.0 if _silent > 0.0 else 1.0, dt / (1.2 if _silent > 0.0 else 8.0))
	for k: String in _beds.keys():
		var p := _beds[k]
		var goal := float(_bed_goal.get(k, 0.0))
		p.volume_linear = move_toward(p.volume_linear, goal, dt / 3.0)
		if p.volume_linear == 0.0 and goal == 0.0:
			_beds.erase(k)
			p.queue_free()
	_fighting = maxf(0.0, _fighting - dt)
	var h := move_toward(_hush, HUSH if _fighting > 0.0 else 0.0, dt * (8.0 if _fighting > 0.0 else 2.0))
	var d := move_toward(_duck, _duck_goal, dt * 12.0)
	var ducking := d != _duck
	if ducking:
		_duck = d
		_set_duck()
	if h != _hush or q != _quiet or ducking:
		_hush = h
		_quiet = q
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), _level + _hush + _duck * 0.7 + linear_to_db(maxf(_quiet, 0.0001)))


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
