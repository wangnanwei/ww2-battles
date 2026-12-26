class_name LossText
extends Node2D
## Losses rising over a place on the map, always the same size on the screen and on top of the labels.
## A loss comes in with a short punch, in the colour of the side that suffered it and with its small flag (so it is not
## told by colour alone); heavy losses carry a word above the number. Numbers close together are stacked, not overlapped.

const LIFE := 2.3
const PUNCH := 0.16            ## seconds of the punch-in
const SIZE := 40               ## the number, on the screen
const BIG := 52                ## the number of a heavy loss
const WORD := 26               ## the word above it
const INK := {"CN": Color(0.8, 0.88, 1.0), "JP": Color(1.0, 0.68, 0.56), "": Color(1.0, 0.86, 0.6)}
const WORD_INK := {"CN": Color(0.93, 0.95, 1.0), "JP": Color(1.0, 0.86, 0.78), "": Color(1.0, 0.92, 0.75)}
const FLAGS := {"CN": preload("res://assets/flag_cn.png"), "JP": preload("res://assets/flag_jp.png")}

var over: MapOverlay
var _items: Array[Dictionary] = []


func _init(p_over: MapOverlay) -> void:
	over = p_over
	over.add_child(self)


## at: place on the map. Plain text in the neutral colour, for anything that is not one side's loss.
func show_at(at: Vector2, text: String) -> void:
	_items.append({"at": at, "text": text, "t": 0.0, "side": "", "word": "", "big": false})


## A side's loss: n men lost (as strength), `side` the side that lost them; `word` above it for heavy losses ("重创", "全部牺牲"),
## `extra` after the number (works destroyed).
func show_loss(at: Vector2, n: int, side: String, word := "", extra := "") -> void:
	var text := ("-%d" % n if n > 0 else ("" if extra != "" else "无损失")) + extra
	_items.append({"at": at, "text": text.strip_edges(), "t": 0.0, "side": side if n > 0 else "", "word": word, "big": word != "" and n > 0})


func busy() -> bool:
	return not _items.is_empty()


func _process(dt: float) -> void:
	if _items.is_empty():
		return
	for i in _items:
		i["t"] += dt
	_items = _items.filter(func(i: Dictionary) -> bool: return i["t"] < LIFE)
	queue_redraw()


## Where each one stands on the screen, in the order they came: a later one that would cover an earlier one moves up.
func _layout() -> Array[Rect2]:
	var z := over.cam.zoom.x
	var origin := over.cam.visible_rect().position
	var placed: Array[Rect2] = []
	for i in _items:
		var fs: int = BIG if i["big"] else SIZE
		var w := over.font.get_string_size(i["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + (40.0 if i["side"] != "" else 0.0)
		if i["word"] != "":
			w = maxf(w, over.font.get_string_size(i["word"], HORIZONTAL_ALIGNMENT_LEFT, -1, WORD).x)
		var h := fs + (WORD + 6.0 if i["word"] != "" else 0.0)
		var u: float = i["t"] / LIFE
		var rise := 30.0 * minf(1.0, u * 4.0) + 14.0 * u
		var foot: Vector2 = ((i["at"] as Vector2) + Vector2(0, -90) - origin) * z - Vector2(0, rise)
		var r := Rect2(foot - Vector2(w * 0.5, h), Vector2(w, h))
		for k in 8:
			var hit := false
			for o in placed:
				if o.grow(4.0).intersects(r):
					r.position.y = o.position.y - r.size.y - 8.0
					hit = true
			if not hit:
				break
		placed.append(r)
	return placed


func _draw() -> void:
	var boxes := _layout()
	var ink := Color(0.08, 0.06, 0.05)
	for n in _items.size():
		var i := _items[n]
		var r := boxes[n]
		var t: float = i["t"]
		var a := clampf((LIFE - t) * 2.2, 0.0, 1.0) * clampf(t / 0.05, 0.0, 1.0)
		var punch := 1.0 + (0.55 if i["big"] else 0.38) * pow(1.0 - clampf(t / PUNCH, 0.0, 1.0), 2.0)
		draw_set_transform(r.get_center(), 0, Vector2.ONE * punch)
		var side: String = i["side"]
		var fs: int = BIG if i["big"] else SIZE
		var line := over.font.get_string_size(i["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + (40.0 if side != "" else 0.0)
		var base := Vector2(-line * 0.5, r.size.y * 0.5 - fs * 0.2)
		if i["word"] != "":
			var ww := over.font.get_string_size(i["word"], HORIZONTAL_ALIGNMENT_LEFT, -1, WORD).x
			var wp := Vector2(-ww * 0.5, -r.size.y * 0.5 + WORD * 0.88)
			draw_string_outline(over.font, wp, i["word"], HORIZONTAL_ALIGNMENT_LEFT, -1, WORD, 9, Color(ink, a))
			draw_string(over.font, wp, i["word"], HORIZONTAL_ALIGNMENT_LEFT, -1, WORD, Color(WORD_INK[side], a))
		if side != "":
			var tex: Texture2D = FLAGS[side]
			var fh := fs * 0.46
			var fr := Rect2(base + Vector2(0, -fs * 0.6), Vector2(fh * tex.get_width() / tex.get_height(), fh))
			draw_rect(fr.grow(2.5), Color(ink, a))
			draw_texture_rect(tex, fr, false, Color(1, 1, 1, a))
			base.x += 40.0
		draw_string_outline(over.font, base, i["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 12, Color(ink, a))
		draw_string(over.font, base, i["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(INK[side], a))
	draw_set_transform(Vector2.ZERO)
