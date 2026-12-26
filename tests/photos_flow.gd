extends "res://tests/looks_flow.gd"
## Photographs of 1937: listed in battles/photos.json; shown on the day card and in the history film when the file is
## there (grey, framed, with a caption), and the silhouette when it is not. No real photograph is in the repository,
## so the test makes a stand-in picture inside its own user:// folder and nowhere else.
## Run: SHOTS=/tmp/ph xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/photos_flow.gd

const FAKE := "user://photos_test/"


## A stand-in "photograph": a gradient with a few shapes and grain, in colour, so the grey conversion can be checked.
func _fake(id: String, w := 900, h := 620) -> void:
	DirAccess.make_dir_recursive_absolute(FAKE)
	var im := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 1937
	for y in h:
		for x in w:
			var v := 0.35 + 0.4 * float(y) / h + r.randf_range(-0.06, 0.06)
			im.set_pixel(x, y, Color(v * 1.1, v * 0.9, v * 0.6))
	im.fill_rect(Rect2i(w / 5, h / 3, w / 4, h / 2), Color(0.15, 0.2, 0.4))
	im.fill_rect(Rect2i(w / 2, h / 2, w / 3, h / 4), Color(0.5, 0.15, 0.1))
	im.save_jpg(FAKE + id + ".jpg", 0.85)


func _clear_fakes() -> void:
	DirAccess.make_dir_recursive_absolute(FAKE)
	for f in DirAccess.get_files_at(FAKE):
		DirAccess.remove_absolute(FAKE + f)


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	OldPhoto.folders = PackedStringArray([FAKE])        # look only in the test's own folder
	_clear_fakes()
	OldPhoto.reset()
	# the data: every photo has what the caption and the download page need; the cards and film name only listed photos
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://battles/photos.json"))
	var ids := {}
	for p: Dictionary in all["photos"]:
		ids[p["id"]] = true
		for k in ["file", "what", "place", "date", "page", "download", "licence", "why"]:
			_expect(String(p.get(k, "")) != "", "%s 写了 %s" % [p["id"], k])
		_expect(String(p["page"]).begins_with("https://commons.wikimedia.org/wiki/File:"), p["id"] + "：文件页是维基共享资源的")
		if p.get("fallback", "") != "":
			_expect(ResourceLoader.exists("res://assets/pictures/%s.png" % p["fallback"]), p["id"] + "：替代的剪影存在")
	var pics: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://battles/pictures.json"))
	for k: String in pics:
		if k.begins_with("_"):
			continue
		for p: Dictionary in pics[k]:
			if p.has("photo"):
				_expect(ids.has(p["photo"]), "%s 的卡片用的照片在 photos.json 里：%s" % [p["image"], p["photo"]])
	for b in ["shanghai_1937", "luodian_1937", "dachang_1937", "hangzhouwan_1937"]:
		var rp: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://battles/%s/replay.json" % b))
		for st: Dictionary in rp["steps"]:
			if st.has("photo"):
				_expect(ids.has(st["photo"]), "%s 历史经过用的照片在 photos.json 里：%s" % [b, st["photo"]])
	_expect(not OldPhoto.has("shanghai_mg_nest"), "没有下载时，没有照片")

	# 1. the day card without the file: the silhouette
	await _open("shanghai_1937")
	var st: BattleState = s.state
	while not (st.date() == 814 and not st.is_night()):
		st.turn += 1
	s._show_day([] as Array[BattleUnit])
	var t: String = s.hud._card_text.text
	_expect("assets/pictures/shanghai_0814.png" in t and not "老照片" in t, "没有照片文件：卡片上是剪影示意图")
	await _wait(0.3)
	await _shot("card_silhouette")
	s.hud.hide_card()

	# 2. with the file: the photograph, grey and framed, with its caption line
	_fake("shanghai_mg_nest")
	OldPhoto.reset()
	_expect(OldPhoto.has("shanghai_mg_nest"), "放进照片文件以后，读得到")
	var tex := OldPhoto.texture("shanghai_mg_nest")
	var im := tex.get_image()
	var c := im.get_pixel(im.get_width() / 2, im.get_height() / 2)
	_expect(is_equal_approx(c.r, c.g) and is_equal_approx(c.g, c.b), "照片变成黑白")
	_expect(im.get_pixel(1, 1).is_equal_approx(Color(OldPhoto.FRAME.r8 / 255.0, OldPhoto.FRAME.g8 / 255.0, OldPhoto.FRAME.b8 / 255.0)), "照片有一圈细边框")
	_expect(im.get_width() == 900 + 20, "边框加在外面，照片不裁")
	s._show_day([] as Array[BattleUnit])
	t = s.hud._card_text.text
	_expect(OldPhoto.img_path("shanghai_mg_nest") in t and "老照片：" in t and "授权：" in t and "来源：" in t, "有照片文件：卡片上是照片，下面一行写了是什么、在哪、何时、来源、授权")
	_expect(not "assets/pictures/shanghai_0814.png" in t, "有照片时不再放剪影")
	await _wait(0.3)
	await _shot("card_photo")
	s.hud.hide_card()

	# 3. the file also counts under its name on Wikimedia Commons, so the player need not rename it
	_clear_fakes()
	_fake("Shanghai1937IJA_landing")
	OldPhoto.reset()
	_expect(OldPhoto.has("luodian_landing"), "用维基共享资源上原来的文件名也认得")
	_expect(not OldPhoto.has("shanghai_mg_nest"), "删掉文件以后（重新读），又没有照片")
	# a broken file is not shown, and the silhouette stays
	var f := FileAccess.open(FAKE + "hangzhou_landing.jpg", FileAccess.WRITE)
	f.store_string("not a picture at all, only text")
	f.close()
	OldPhoto.reset()
	_expect(not OldPhoto.has("hangzhou_landing"), "坏的文件不显示")

	# 4. the warehouse page: the photograph on the morning of the flag
	_fake("sihang_fire", 760, 980)       # a tall one: shown narrower, not taller than the card allows
	OldPhoto.reset()
	var sh := DayPicture.bbcode(DayPicture.find("sihang"), 720)
	_expect(OldPhoto.img_path("sihang_fire") in sh, "四行仓库升旗那天的卡片换成照片")
	var m := RegEx.create_from_string("\\[img=(\\d+)x(\\d+)\\]").search(sh)
	_expect(m != null and int(m.get_string(2)) <= roundi(720 * 0.62) and int(m.get_string(1)) < 720, "竖的照片缩窄，不会太高")

	# 5. the history film: a step with a photo shows it over the map; without the file, its silhouette stand-in
	s.queue_free()
	s = null
	await process_frame
	Session.battle = "shanghai_1937"
	Session.campaign = false
	Session.watch = true
	s = load("res://scenes/battle_map.tscn").instantiate()
	root.add_child(s)
	await _wait()
	var r: Replay = s.replay
	_clear_fakes()
	OldPhoto.reset()
	await _time(1.6)
	_expect(r.at == 0 and r.photo.visible and r.photo.showing == "shanghai_izumo" and not r.photo.is_photo, "历史经过第1段：照片没下载，显示替代的剪影")
	await _shot("film_silhouette")
	_fake("shanghai_mg_nest")
	OldPhoto.reset()
	r.go_to(1)
	var end := Time.get_ticks_msec() + 20000
	while r.at != 1 and Time.get_ticks_msec() < end:
		await process_frame
	await _time(1.4)
	_expect(r.photo.visible and r.photo.showing == "shanghai_mg_nest" and r.photo.is_photo, "历史经过第2段：显示老照片")
	_expect("授权：" in r.photo._cap.text, "照片下面有说明和授权")
	if r.memorial and r.memorial.open:
		r.memorial.close()
	await _time(0.3)
	await _shot("film_photo")
	r.go_to(4)
	end = Time.get_ticks_msec() + 20000
	while r.at != 4 and Time.get_ticks_msec() < end:
		if r.memorial and r.memorial.open:
			r.memorial.close()
		await process_frame
	await _time(1.0)
	_expect(not r.photo.visible or r.photo.modulate.a < 0.5, "没有照片的一段，照片收起来")
	_clear_fakes()
	OldPhoto.reset()
	OldPhoto.folders = PackedStringArray(["res://assets/photos/"])
	quit()
