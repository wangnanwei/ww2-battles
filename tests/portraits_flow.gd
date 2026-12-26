extends "res://tests/looks_flow.gd"
## The commanders of the units: battles/portraits.json, their drawn heads (示意像), the unit panel by date, the heads on
## the map, a photo that the player puts in place (here a stand-in picture in the test's own user:// folder, removed at
## the end), 将领与英烈 with the heads and the page of all commanders, and the single-division page.
## Run: mkdir -p /tmp/pt /tmp/xdg_pt && XDG_DATA_HOME=/tmp/xdg_pt SHOTS=/tmp/pt xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --audio-driver Dummy --resolution 1920x1080 -s tests/portraits_flow.gd

const FAKE := "user://portraits_test/"
const SPAN := {"shanghai_1937": [814, 822], "luodian_1937": [823, 905], "dachang_1937": [1014, 1026], "hangzhouwan_1937": [1105, 1112]}


## A stand-in "photograph" of a person: a tall picture in colour, so that the grey, the frame and the round head show.
func _fake(id: String, w := 600, h := 900) -> void:
	DirAccess.make_dir_recursive_absolute(FAKE)
	var im := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
	im.fill(Color(0.7, 0.6, 0.45))
	im.fill_rect(Rect2i(w / 4, h / 8, w / 2, h / 3), Color(0.85, 0.7, 0.55))      # a "face"
	im.fill_rect(Rect2i(w / 6, h / 2, w * 2 / 3, h / 2), Color(0.25, 0.3, 0.2))    # a "tunic"
	im.save_jpg(FAKE + id + ".jpg", 0.9)


func _clear_fakes() -> void:
	DirAccess.make_dir_recursive_absolute(FAKE)
	for f in DirAccess.get_files_at(FAKE):
		DirAccess.remove_absolute(FAKE + f)


func _lead(b: String, unit: String, name_: String, day: int) -> String:
	var f := Portraits.for_unit(b, unit, name_, day)
	return "" if f.is_empty() else f["lead"]["who"]["id"]


func _data() -> void:
	var people := Portraits.all()
	_expect(people.size() >= 50, "将领资料：%d人" % people.size())
	var units := {}
	for b: String in SPAN:
		var st := BattleState.load_battle("res://battles/" + b, 0)
		units[b] = {}
		for u in st.units:
			units[b][u.id] = u
	var good := true
	var heads := true
	for p: Dictionary in people:
		for k in ["id", "name", "line", "src", "tag"]:
			if String(p.get(k, "")) == "":
				good = false
				print("  缺 ", k, " ：", p["id"])
		heads = heads and ResourceLoader.exists("res://assets/portraits/%s.png" % p["id"]) and ResourceLoader.exists("res://assets/portraits/badge/%s.png" % p["id"])
		if p.has("hero"):
			good = good and not Heroes.one(p["hero"]).is_empty()
		if p.has("photo"):
			var ph: Dictionary = p["photo"]
			good = good and String(ph["page"]).begins_with("https://commons.wikimedia.org/wiki/") and String(ph["licence"]) != "" and ph["checked"] == false
		for q: Dictionary in p["posts"]:
			var span: Array = SPAN[q["battle"]]
			if int(q["from"]) < span[0] or int(q["to"]) > span[1] or int(q["from"]) > int(q["to"]):
				good = false
				print("  日期不在这一场里：", p["id"], " ", q)
			for id: String in q["units"]:
				if id != "*" and not (units[q["battle"]].has(id) and units[q["battle"]][id].side == "CN"):
					good = false
					print("  部队不在这一场里：", p["id"], " ", id)
			if q.has("badge") and not q["badge"] in q["units"]:
				good = false
				print("  小头像不在自己的部队上：", p["id"])
	_expect(good, "每个人都写了名字、一句话、来源；职务的部队都在那一场里，日期都在那一场的日子里；照片页是维基共享资源的，授权还没核对（checked=false）")
	_expect(heads, "每个人都有画好的头像和地图上的小圆头像")
	var all_heroes := true
	for h: Dictionary in Heroes.all():
		all_heroes = all_heroes and not Portraits.of_hero(h["id"]).is_empty()
	_expect(all_heroes, "“将领与英烈”里的%d人都有头像" % Heroes.all().size())
	# who leads a counter changes with the day
	_expect(_lead("dachang_1937", "c87", "第87师", 1014) == "wang_jingjiu" and _lead("dachang_1937", "c87", "第87师", 1015) == "shen_fazao", "第87师：10月14日师长王敬久，15日起沈发藻")
	_expect(_lead("luodian_1937", "c62", "62团", 823) == "han_yingbin" and _lead("luodian_1937", "c62", "62团", 824) == "peng_shan", "第62团：8月23日团长韩应斌（当天阵亡），24日起显示师长彭善")
	_expect(_lead("shanghai_1937", "c527", "527团", 814) == "huang_meixing" and _lead("shanghai_1937", "c527", "527团", 815) == "sun_yuanliang", "第264旅：14日旅长黄梅兴，15日起显示师长孙元良")
	_expect(_lead("luodian_1937", "c172", "58师甲团", 901) == "yu_jishi" and _lead("hangzhouwan_1937", "c172", "第172旅", 1106) == "feng_shengfa", "第58师：罗店时师长俞济时，11月代理师长冯圣法")
	_expect(_lead("luodian_1937", "c302", "302团", 903) == "wang_yaowu" and _lead("hangzhouwan_1937", "c151", "第151旅", 1108) == "wang_yaowu", "王耀武：罗店和杭州湾的第51师")
	_expect(_lead("dachang_1937", "c519", "第519旅", 1021) == "pang_hanzhen" and _lead("dachang_1937", "c519", "第519旅", 1023) == "he_weizhen", "第519旅：22日旅长庞汉祯阵亡以后，显示师长贺维珍")
	var bd := Portraits.badges("dachang_1937", 1020)
	_expect(bd.get("c87", "") == "shen_fazao" and bd.get("c88", "") == "sun_yuanliang" and not bd.has("c519"), "大场的小头像按日期：第87师沈发藻，第88师孙元良；旅不重复放")


func _run() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	OldPhoto.folders = PackedStringArray([FAKE])        # look only in the test's own folder
	_clear_fakes()
	Portraits.reset()
	_data()

	# 1. the unit panel: the commander of the day, drawn and labelled 示意像, and who stood above him
	await _open("shanghai_1937")
	var st: BattleState = s.state
	var u := st.unit("c523")
	s.select(u)
	await _wait(0.2)
	var t: String = s.hud._info.text
	_expect("彭巩英" in t and "第262旅旅长" in t and "assets/portraits/peng_gongying.png" in t, "选中第523团：面板上是旅长彭巩英的头像、名字、职务")
	_expect("示意像" in t and "来源：" in t and "上级：" in t and "孙元良" in t and "张治中" in t, "写明是示意像，有来源；上级是师长孙元良、总司令张治中")
	_panel_fits("选中部队")
	await _center(u.cell, 0.55)
	await _wait(0.3)
	await _shot("p1_panel")
	t = Portraits.unit_text("shanghai_1937", "c215", "215团", 821)
	_expect("宋希濂" in t and "第36师师长" in t, "第215团（8月21日）：师长宋希濂")
	s.select(st.unit("j1"))
	_expect(not "示意像" in s.hud._info.text, "日军部队不放将领头像")
	s.select(null)

	# 2. the heads on the map: by their division, hidden with the place names
	await _center(st.unit("c523").cell, 0.55)
	await _wait(0.3)
	_expect(s.heads.shown.get("c523", "") == "sun_yuanliang", "地图上：第88师（第523团）旁边是师长孙元良的小头像")
	_expect(s.heads.shown.size() <= 6, "一场只放几个师长的头像（%d个），不挤" % s.heads.shown.size())
	await _shot("p2_badges")
	s._on_button("names")
	await _wait(0.1)
	_expect(s.heads.shown.is_empty(), "关掉“地名”，小头像也收起来")
	s._on_button("names")
	await _wait(0.1)
	_expect(not s.heads.shown.is_empty(), "再打开，又出来")
	await _center(st.unit("c518").cell, 0.55)
	await _wait(0.3)
	_expect(s.heads.shown.get("c518", "") == "wang_jingjiu", "第87师（第518团）旁边是师长王敬久")
	await _center(st.unit("c523").cell, 0.12)
	await _wait(0.2)
	_expect(s.heads.shown.is_empty(), "缩得很远时不放小头像")
	await _center(st.unit("c523").cell, 0.25)
	await _wait(0.3)
	_expect(not s.heads.shown.is_empty(), "平常的远近（开局的大小）看得到")
	await _shot("p3_badges_far")

	# 3. a photo put in place: it replaces the drawing, in grey and framed, with its source and licence
	_fake("peng_gongying")
	Portraits.reset()
	_expect(Portraits.has_photo("peng_gongying"), "放进照片文件以后，读得到")
	var tex := Portraits.texture("peng_gongying")
	var im := tex.get_image()
	var c := im.get_pixel(im.get_width() / 2, im.get_height() / 3)
	_expect(is_equal_approx(c.r, c.g) and is_equal_approx(c.g, c.b), "照片变成黑白")
	_expect(im.get_pixel(1, 1).is_equal_approx(Color(OldPhoto.FRAME.r8 / 255.0, OldPhoto.FRAME.g8 / 255.0, OldPhoto.FRAME.b8 / 255.0)), "照片有一圈细边框，和别的老照片一样")
	_expect(im.get_height() < 900, "竖的照片只取上面一段（有脸的地方）")
	var bt := Portraits.badge("peng_gongying")
	_expect(bt != null and bt.get_width() == Portraits.BADGE and not "res://" in bt.resource_path.get_base_dir(), "地图上的小圆头像也换成照片")
	s.select(st.unit("c523"))
	t = s.hud._info.text
	_expect(Portraits.img_path("peng_gongying") in t and "照片：彭巩英" in t and "授权：" in t and not "示意像" in t, "面板上换成照片，写了来源和授权，不再写示意像")
	await _center(st.unit("c523").cell, 0.55)
	await _wait(0.3)
	await _shot("p4_photo")
	_clear_fakes()
	Portraits.reset()
	s.select(st.unit("c523"))
	_expect("示意像" in s.hud._info.text and not Portraits.has_photo("peng_gongying"), "照片删掉（重新读）以后，回到示意像")
	s.select(null)

	# 4. the third battle: the division commander changes on the 15th of October
	await _open("dachang_1937")
	st = s.state
	s.select(st.unit("c87"))
	_expect("王敬久" in s.hud._info.text, "大场第一天（10月14日）：第87师是王敬久")
	await _button("start")
	if s.hud.card_open():
		await _button("card_ok")
	while st.date() < 1015:
		st.turn += 1
	s.select(st.unit("c87"))
	_expect("沈发藻" in s.hud._info.text and "上级：第71军军长王敬久" in s.hud._info.text, "10月15日起：师长沈发藻，上级是军长王敬久")
	await _center(st.unit("c87").cell, 0.55)
	await _wait(0.4)
	_expect(s.heads.shown.get("c87", "") == "shen_fazao", "地图上第87师旁边换成沈发藻")
	await _shot("p5_dachang")
	s.queue_free()
	s = null
	await process_frame

	# 5. 将领与英烈: the heads beside the names, the memorial page with the head, and the page of all commanders
	Engine.time_scale = 1.0        # the battle may have been left in the middle of a shown fight
	Session.battle = "shanghai_1937"
	var m: Node = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(m)
	await _time(1.2)
	var b: Button = m._buttons["heroes"]
	await _click(b.get_global_rect().get_center())
	await _time(0.8)
	var with_icon := 0
	for k: String in m._buttons:
		if k.begins_with("hero_") and m._buttons[k].icon != null:
			with_icon += 1
	_expect(with_icon == Heroes.all().size(), "将领与英烈：每个名字旁边有头像（%d）" % with_icon)
	await _shot("p6_heroes")
	await _click(m._buttons["hero_huang_meixing"].get_global_rect().get_center())
	await _time(1.0)
	_expect(m.memorial != null and m.memorial.find_child("Head", true, false) != null, "黄梅兴的纪念画面：事迹旁边有他的头像")
	await _shot("p7_memorial")
	m.memorial.close()
	var end := Time.get_ticks_msec() + 5000
	while m.memorial != null and Time.get_ticks_msec() < end:
		await process_frame
	_expect(m.memorial == null, "纪念画面关上")
	await _click(m._buttons["commanders"].get_global_rect().get_center())
	await _time(0.6)
	var cp := m._page as CommanderPage
	_expect(cp != null and cp.buttons.has("luodian_1937_wang_yaowu") and cp.buttons.has("hangzhouwan_1937_wang_yaowu"), "各部队的将领：按四场列出，王耀武在罗店和杭州湾都有")
	await _click(cp.buttons["luodian_1937_wang_yaowu"].get_global_rect().get_center())
	await _time(0.3)
	_expect(cp.chosen == "wang_yaowu" and "王耀武" in cp.detail.text and "第51师师长" in cp.detail.text and "示意像" in cp.detail.text and "来源：" in cp.detail.text, "点王耀武：大头像、职务和日期、示意像的说明、来源")
	await _shot("p8_commanders")
	await _click(cp.buttons["back"].get_global_rect().get_center())
	await _time(0.4)
	_expect(m._page != null and m._buttons.has("hero_xie_jinyuan"), "返回到将领与英烈")
	m.queue_free()
	await process_frame

	# 6. single-division mode: the page of the division shows its commanders through the battles
	var sp := SoloPage.new()
	root.add_child(sp)
	await _time(0.3)
	sp.show_division(Solo.begin("87"))
	await _time(0.4)
	var heads := sp.find_child("Heads", true, false)
	_expect(heads != null and heads.get_child_count() == 2, "单支部队第87师：师长王敬久、沈发藻两人（%d）" % (heads.get_child_count() if heads else 0))
	await _shot("p9_solo")
	sp.queue_free()
	DirAccess.remove_absolute(Solo.SAVE)
	OldPhoto.folders = PackedStringArray(["res://assets/photos/"])
	Portraits.reset()
	quit()
