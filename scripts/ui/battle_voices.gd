class_name BattleVoices
extends Node
## The men on the battlefield: Chinese soldiers shout in Chinese (冲啊, 杀, 顶住, 打), Japanese soldiers in Japanese
## (突撃, 進め, 万歳, 撃て), a bugle sounds the charge, and a unit that breaks falls back in a din of cries, running feet and
## scattered shots. Short and now and then, never all the time. The sounds are made by tools/make_voices.py.
## Only the picture asks for them: the rules never wait for a voice and draw no random number for one.

const CLIPS := {
	"CN": {"charge": ["cn_charge1", "cn_charge2", "cn_charge3"], "hold": ["cn_hold1", "cn_hold2"], "din": ["din_cn"], "bugle": ["bugle_cn"]},
	"JP": {"charge": ["jp_charge1", "jp_charge2", "jp_charge3"], "hold": ["jp_hold1"], "din": ["din_jp"], "bugle": ["bugle_jp"]},
}
const DB := {"charge": -4.0, "hold": -5.0, "din": -3.0, "bugle": -7.0}
const AGAIN := {"charge": 12.0, "hold": 10.0, "din": 7.0, "bugle": 40.0}     ## seconds before the same side shouts the same again
const CHANCE := {"charge": 0.6, "hold": 0.4, "din": 1.0, "bugle": 0.6}
const GAP := 3.0            ## seconds between two charges or two dins of any side: the field is not a choir
const MOST := 2             ## voices heard at the same time
const BUS := "Voices"

var settings: GameSettings
var rng := RandomNumberGenerator.new()      ## its own: the rules' random numbers are never touched
var heard: Array[String] = []               ## the clips played, newest last, for tests
var clock := -1.0                           ## seconds; tests set it, -1 = the real clock
var _last: Dictionary = {}                  ## "CN charge" -> when
var _last_big := -100.0                     ## the last charge or din, any side
var _streams: Dictionary = {}


func _init(p_settings: GameSettings = null) -> void:
	settings = p_settings
	rng.randomize()


func _now() -> float:
	return clock if clock >= 0.0 else Time.get_ticks_msec() / 1000.0


## Off in the game since 2026-12-27: the player found the made voices unbearable. The clips and this code stay, so that
## real recordings can take their place later; tests turn it on to keep the machinery checked.
static var enabled := false


func on() -> bool:
	return enabled and (settings == null or (settings.sound and settings.shouts))


## A fight: the side that attacks shouts its charge (Chinese infantry often to a bugle), the side attacked shouts to hold.
## `rides`: the attacker is a tank or a car, and nobody shouts.
func fight(attacker: String, defender: String, rides := false, night := false, sure := false) -> void:
	if not on():
		return
	if not rides and _free(attacker, "charge"):
		var calls := attacker == BattleState.PLAYER or rng.randf() < 0.3          # the Japanese charge was mostly without the call
		if calls and not night and _play(attacker, "bugle", 0.0):
			_play(attacker, "charge", 1.6, sure)       # the men take up the call
		else:
			_play(attacker, "charge", 0.1, sure)
	_play(defender, "hold", 1.1)


## A unit breaks and runs, or falls back in disorder.
func din(side: String) -> void:
	if on():
		_play(side, "din", 0.0)


## The charge of the special actions (敢死队, 夜袭): always heard, unless it was a moment ago.
func charge(side: String) -> void:
	if on():
		_play(side, "charge", 0.0, true)


## Not too soon after the last time.
func _free(side: String, kind: String) -> bool:
	var now := _now()
	if now - float(_last.get(side + " " + kind, -100.0)) < AGAIN[kind]:
		return false
	return not (kind in ["charge", "din"] and now - _last_big < GAP)


func _may(side: String, kind: String, sure: bool) -> bool:
	return _free(side, kind) and (sure or rng.randf() < CHANCE[kind])


## Plays one of the side's clips of this kind after `delay` seconds, if it is not too soon; true if it will be heard.
func _play(side: String, kind: String, delay: float, sure := false) -> bool:
	if not _may(side, kind, sure):
		return false
	var now := _now()
	_last[side + " " + kind] = now + delay
	if kind in ["charge", "din"]:
		_last_big = now + delay
	var list: Array = CLIPS[side][kind]
	var clip: String = list[rng.randi() % list.size()]
	heard.append(clip)
	if heard.size() > 60:
		heard.pop_front()
	_sound(clip, kind, delay)
	return true


func _sound(clip: String, kind: String, delay: float) -> void:
	if delay > 0.0:
		await get_tree().create_timer(delay, true, false, true).timeout
		if not is_inside_tree() or not on():
			return
	_room()
	var p := AudioStreamPlayer.new()
	p.stream = _stream(clip)
	p.bus = BUS
	p.volume_db = DB[kind] + rng.randf_range(-1.5, 1.0)
	p.pitch_scale = rng.randf_range(0.97, 1.03)
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _stream(clip: String) -> AudioStream:
	if not _streams.has(clip):
		_streams[clip] = load("res://assets/voices/%s.ogg" % clip)
	return _streams[clip]


## No more than MOST at once: the oldest fades out.
func _room() -> void:
	var on_now: Array[AudioStreamPlayer] = []
	for c in get_children():
		if c is AudioStreamPlayer and not c.has_meta("leaving"):
			on_now.append(c)
	while on_now.size() >= MOST:
		var old: AudioStreamPlayer = on_now.pop_front()
		old.set_meta("leaving", true)
		var t := old.create_tween().set_ignore_time_scale()
		t.tween_property(old, "volume_db", old.volume_db - 30.0, 0.4)
		t.tween_callback(old.queue_free)


## How many are sounding now, for tests.
func sounding() -> int:
	var n := 0
	for c in get_children():
		if c is AudioStreamPlayer and not c.has_meta("leaving"):
			n += 1
	return n
