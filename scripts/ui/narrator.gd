class_name Narrator
extends Node
## Reads the narration of the history film aloud in a woman's Mandarin voice, with the computer's own text-to-speech
## (on a Mac the voices of 系统设置 > 辅助功能 > 朗读内容). Only the subtitle is read: no source, no 【史实】 tag. Numbers
## are written out the way they are said. The film asks `busy()` to know when the line has been read to the end.

const LEVELS := [0, 55, 100]       ## volume for GameSettings.narration: off, soft, normal
const RATES := [0.95, 1.45]        ## the film at normal speed and fast
const DUCK := -6.0                 ## the guns and the music step back while she speaks
const FEMALE := ["tingting", "ting-ting", "婷婷", "lili", "莉莉", "yu-shu", "yushu", "语舒", "meijia", "mei-jia", "美佳", "shasha",
		"珊珊", "lanlan", "sinji", "sin-ji", "善怡", "huihui", "yaoyao", "xiaoxiao", "xiaoyi", "xiaochen", "xiaohan", "xiaomo",
		"xiaorui", "xiaoxuan", "hanhan", "yating", "hsiaochen", "hsiaoyu", "female", "woman", "女"]
const MALE := ["li-mu", "limu", "李牧", "kangkang", "yunyang", "yunxi", "yunjian", "yunye", "yunfeng", "yunhao", "yunze",
		"zhiwei", "danny", "male", "男"]
const DIGITS := ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
const UNITS := "师团|师|旅|团|营|连|排|联队|大队|中队|集团军|军|舰队|号|高地"     ## a number before these is a name, read digit by digit when long


## The computer's speech. Tests put a stand-in in `Narrator.stand_in` before the film starts.
class Speech:
	extends RefCounted

	## On a Mac and on Windows. Linux would need Speech Dispatcher, and asking it without one is an error, so it is not asked.
	func can() -> bool:
		return OS.get_name() in ["macOS", "Windows"] and ProjectSettings.get_setting("audio/general/text_to_speech", false) \
				and DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH)

	func voices() -> Array:
		return DisplayServer.tts_get_voices()

	func speak(text: String, voice: String, volume: int, rate: float, id: int) -> void:
		DisplayServer.tts_speak(text, voice, volume, 1.0, rate, id, true)

	func pause() -> void:
		DisplayServer.tts_pause()

	func resume() -> void:
		DisplayServer.tts_resume()

	func stop() -> void:
		DisplayServer.tts_stop()

	## `call` gets the id of a line that has been read to its end, or cut off.
	func on_end(call: Callable) -> void:
		DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_ENDED, call)
		DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_CANCELED, call)


static var stand_in: Speech = null

var speech: Speech
var voice := ""             ## id of the voice used; "" = none, the film is only read
var voice_name := ""
var note := ""              ## one line for the player about the voice
var level := 2              ## GameSettings.narration
var fast := false
var paused := false         ## by the player
var held := false           ## by the film, while the memorial is open
var spoken: Array[String] = []      ## what was given to the voice, for tests
var _id := 0
var _now := -1              ## id of the line being read; -1 none
var _since := 0.0           ## seconds the line has been read, pauses left out
var _ducked := false


func _init(p_level := 2) -> void:
	level = p_level
	speech = stand_in if stand_in else Speech.new()
	if not speech.can():
		note = "这台电脑上不能朗读，解说只有字幕。"
		return
	var v := pick(speech.voices())
	if v.is_empty():
		note = "这台电脑没有中文朗读声音，解说只有字幕。装法见说明（README）。"
		return
	voice = v["id"]
	voice_name = v.get("name", voice)
	note = "解说声音：%s（系统声音）" % voice_name
	speech.on_end(_ended)


func _process(dt: float) -> void:
	if _now >= 0 and not (paused or held):
		_since += dt / maxf(Engine.time_scale, 0.01)


func _exit_tree() -> void:
	stop()
	if voice != "":
		speech.on_end(Callable())


## The best voice for the narration: Mandarin of the mainland, then of Taiwan, then any Chinese; a woman's name before
## an unknown one, a man's last; the premium and enhanced voices before the plain one. {} if there is no Chinese voice.
static func pick(voices: Array) -> Dictionary:
	var best := {}
	var top := -1000
	for v: Dictionary in voices:
		var lang := String(v.get("language", "")).to_lower().replace("-", "_")
		if not (lang.begins_with("zh") or lang.begins_with("cmn") or lang.begins_with("yue")):
			continue
		var words := (String(v.get("name", "")) + " " + String(v.get("id", ""))).to_lower()
		var score := 0
		if lang in ["zh", "zh_cn", "zh_hans", "zh_hans_cn", "zh_sg", "cmn", "cmn_cn"]:
			score += 100
		elif lang.begins_with("zh_tw") or lang.begins_with("zh_hant") or lang.begins_with("cmn"):
			score += 70
		else:           # Cantonese reads the characters in its own way
			score += 20
		var she := false
		for k: String in FEMALE:
			if words.contains(k):
				she = true
		if she:
			score += 50
		else:
			for k: String in MALE:
				if words.contains(k):
					score -= 80
					break
		if words.contains("premium") or words.contains("高级") or words.contains("优化"):
			score += 25
		elif words.contains("enhanced") or words.contains("增强"):
			score += 15
		if score > top:
			top = score
			best = v
	return best


func can_speak() -> bool:
	return voice != "" and level > 0


## Starts reading a line; false when there is no voice or the narration is off (the film then gives time to read it).
func say(text: String) -> bool:
	stop()
	var t := clean(text)
	if not can_speak() or t == "":
		return false
	if paused or held:          # a new line after a pause starts at once; the old pause is over
		speech.resume()
		paused = false
		held = false
	_id += 1
	_now = _id
	_since = 0.0
	spoken.append(t)
	speech.speak(t, voice, LEVELS[level], RATES[1 if fast else 0], _id)
	_duck(true)
	return true


## A line is being read, or waits paused.
func busy() -> bool:
	return _now >= 0


## Seconds of reading so far, pauses left out.
func reading() -> float:
	return _since


func stop() -> void:
	if _now >= 0:
		_now = -1
		speech.stop()
	_duck(false)


func set_paused(on: bool) -> void:
	var was := paused or held
	paused = on
	_turn(was)


func set_held(on: bool) -> void:
	var was := paused or held
	held = on
	_turn(was)


func _turn(was: bool) -> void:
	if _now < 0 or was == (paused or held):
		return
	if paused or held:
		speech.pause()
	else:
		speech.resume()


func _ended(id: int) -> void:
	if id == _now:
		_now = -1
		_duck(false)


func _duck(on: bool) -> void:
	var tree := Engine.get_main_loop() as SceneTree       # also while the film is being closed
	if on != _ducked and tree:
		_ducked = on
		SoundDesk.of(tree).duck(DUCK if on else 0.0)


# ---- the words as they are said

## The narration as it is to be read: markup, tags and sources out; numbers in Chinese words.
static func clean(text: String) -> String:
	var t := text
	t = _re("\\[[^\\]]*\\]").sub(t, "", true)                     # [color=...] and the like
	t = _re("【[^】]*】").sub(t, "", true)
	t = _re("[（(][^）)]*(来源|出处|见|参见|《)[^）)]*[）)]").sub(t, "", true)
	t = _re("(来源|出处)[:：].*$").sub(t, "", true)
	t = _re("(?<=\\d),(?=\\d{3})").sub(t, "", true)
	t = _re("(\\d+)\\s*[-–—~～至]\\s*(\\d+)").sub(t, "$1到$2", true)
	t = _each(t, "(\\d{4})(?=年)", func(m: RegExMatch) -> String: return _digits(m.get_string(1)))
	t = _each(t, "(\\d{3,})(?=(" + UNITS + "))", func(m: RegExMatch) -> String: return _digits(m.get_string(1)))
	t = _each(t, "(\\d{1,2})[:：](\\d{2})", func(m: RegExMatch) -> String:
		var mm := int(m.get_string(2))
		return _number(int(m.get_string(1))) + "点" + ("" if mm == 0 else ("零" if mm < 10 else "") + _number(mm) + "分"))
	t = _each(t, "(\\d+(?:\\.\\d+)?)\\s*%", func(m: RegExMatch) -> String: return "百分之" + _decimal(m.get_string(1)))
	t = _each(t, "\\d+\\.\\d+", func(m: RegExMatch) -> String: return _decimal(m.get_string()))
	t = _each(t, "\\d+", func(m: RegExMatch) -> String: return _number(int(m.get_string())))
	return t.strip_edges()


static func _re(p: String) -> RegEx:
	var r := RegEx.new()
	r.compile(p)
	return r


static func _each(t: String, p: String, f: Callable) -> String:
	var out := ""
	var at := 0
	for m in _re(p).search_all(t):
		out += t.substr(at, m.get_start() - at) + f.call(m)
		at = m.get_end()
	return out + t.substr(at)


static func _digits(s: String) -> String:
	var out := ""
	for c in s:
		out += DIGITS[int(c)] if c >= "0" and c <= "9" else c
	return out


static func _decimal(s: String) -> String:
	var p := s.split(".")
	return _number(int(p[0])) + ("点" + _digits(p[1]) if p.size() > 1 else "")


## 0 -> 零, 12 -> 十二, 105 -> 一百零五, 3000 -> 三千, 20000 -> 两万 (二万 sounds wrong), 1937 -> 一千九百三十七.
static func _number(n: int) -> String:
	if n == 0:
		return "零"
	var groups: Array[int] = []
	while n > 0:
		groups.append(n % 10000)
		n = floori(n / 10000.0)
	var out := ""
	var zero := false
	for i in range(groups.size() - 1, -1, -1):
		var g := groups[i]
		if g == 0:
			zero = out != ""
			continue
		if out != "" and (zero or g < 1000):
			out += "零"
		out += _small(g, out == "") + ["", "万", "亿", "万亿"][i]
		zero = false
	if out.begins_with("二万") or out.begins_with("二亿"):
		out = "两" + out.substr(1)
	return out


static func _small(g: int, first: bool) -> String:
	var out := ""
	var gap := false
	for k in [[1000, "千"], [100, "百"], [10, "十"], [1, ""]]:
		var d := floori(g / float(k[0])) % 10
		if d == 0:
			gap = out != ""
			continue
		if gap:
			out += "零"
			gap = false
		if not (d == 1 and k[1] == "十" and out == "" and first):     # 十二, not 一十二
			out += DIGITS[d]
		out += k[1]
	return out
