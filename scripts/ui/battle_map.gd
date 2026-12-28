class_name BattleScreen
extends Node2D
## The battle screen: joins the rules (BattleState), the computer player and the effects to the map and the panel.

signal stepped(what: String)     ## something happened that a guide may wait for: a button, an action, a turn

const MODELS_FROM := 0.30       ## below this zoom small signs replace the models
const NIGHT := DayLight.NIGHT    ## moonlit blue; day, night, dusk and dawn are in scripts/ui/day_light.gd

var state: BattleState
var map: HexMap
var ai: BattleAI
var settings := GameSettings.new()
var ground := MapGround.new()
var scars := Scars.new()
var traces := Traces.new()
var land := LandFx.new()        ## water that glints, wet ground in the rain: scripts/ui/land_fx.gd
var ruins := Ruins.new()        ## houses wrecked where the fighting was: scripts/ui/ruins.gd
var weather := Weather.new()    ## rain on the days the history gives rain: scripts/ui/weather.gd
var light := DayLight.new()     ## day and night, dusk and dawn, the rainy night: scripts/ui/day_light.gd
var camps := Camps.new()        ## trenches, tents and fires where units hold their ground: scripts/ui/camps.gd
var units := UnitLayer.new()
var cam := MapCamera.new()
var over := MapOverlay.new()
var hud := Hud.new()
var show_ := ActionShow.new()
var font: Font = preload("res://assets/font_full.otf")
var _world := Node2D.new()
var _hq := Sprite2D.new()        ## the one building that has a picture of its own; not every battle has one
var _hq_whole: Texture2D
var _hq_hit: Texture2D            ## ready beforehand: loading it in a fight would halt the picture
var _reach: Dictionary[Vector2i, Dictionary] = {}
var _busy := false
var _mode := ""                 ## "" normal, "guns" choosing a gun target, "lay" / "sweep" choosing a cell
var _marks: Dictionary = {}     ## achievements that have been announced
var _calm := 0                  ## until this moment (ms) "end turn" is deaf: the click was still meant for "skip"
var _result: ResultPage
var _stop_until := 0            ## a second click before this time ends the battle
var _push_until := 0            ## the same for the great counter-attack
var _asked := Callable()        ## what happens when the forecast is confirmed
var _asked_cell := HexMap.NONE
var tutorial: Tutorial           ## the guide through the first turns, when the player asked for it
var camp: Campaign               ## the four battles one after another; null when this battle is played alone
var deeds: Dictionary = {}       ## unit id -> {"took": [place names], "kills": n}: what the player's counters did, for the campaign
var replay: Replay              ## the battle as it went in 1937, shown instead of played; null in a game
var stories: Dictionary = {}     ## unit id -> what the unit did in 1937 and what became of it
var _told: Dictionary = {}       ## units whose leaving the field has been told
var _fallen: Array[BattleUnit] = []   ## destroyed since the last look, with commanders or fallen to remember
var _mourned: Dictionary = {}    ## people already remembered in this game, each only once
var memorial: Memorial           ## the page in memory of them, while it is open
var friend: FriendAI             ## single-division mode: moves the other Chinese units; null when the player commands all
var _friends := false            ## the friends are acting
var choice: ChoiceCard           ## a battlefield choice waiting for an answer, scripts/ui/choice_card.gd
var choice_wait := false         ## one is due and waits until the other cards are closed
var chronicle := Chronicle.new()   ## each unit turn by turn, for the review after the battle: scripts/core/chronicle.gd
var review: Review               ## the review after the battle, while it is open: scripts/ui/review.gd
var flow := TurnFlow.new()       ## next unit by itself, hold, undo, Enter: scripts/ui/turn_flow.gd
var heads := PortraitBadges.new()   ## the commanders' heads beside their divisions: scripts/ui/portrait_badges.gd


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("1d1a16"))
	state = BattleState.load_battle(Session.folder(), 0, Session.course)
	state.level = Session.level as BattleState.Level
	state.choices.ask = true          # the player answers the battlefield choices on a card
	if Session.solo != "" and Session.slot == "":        # single-division mode: battles/solo.json, scripts/ui/solo_play.gd
		camp = Solo.read(Session.solo)
		if camp:
			state.apply_veterans(camp.changes(state))
	elif Session.campaign and Session.slot == "":
		camp = Campaign.open()
		state.apply_veterans(camp.changes(state))
	map = state.map
	ai = BattleAI.for_battle(state)
	SoloPlay.setup(self)
	add_child(_world)
	ground.with_art = true
	ground.setup(Session.folder() + "/map", map.size)
	_world.add_child(ground)
	land.setup(Session.folder() + "/map", map.size)
	land.motion = settings.motion
	_world.add_child(land)
	if ground.take_art():           # the houses and trees stand above the water's glint: scripts/ui/map_art.gd
		_world.add_child(ground.art)
	scars.state = state
	_world.add_child(scars)
	ruins.state = state
	ruins.traces = traces
	ruins.art = ground.art
	ruins.setup(Session.folder() + "/map")
	_world.add_child(ruins)
	camps.state = state
	camps.chronicle = func() -> Chronicle: return chronicle
	_world.add_child(camps)
	traces.state = state
	traces.flashes = settings.flashes
	_world.add_child(traces)
	var mark: Dictionary = state.texts.get("landmark", {})
	if not mark.is_empty():
		_hq.scale = Vector2.ONE * float(mark["scale"])
		_hq.position = map.center(map.place(mark["place"])["cell"]) + Vector2(mark["offset"][0], mark["offset"][1])
		_hq_whole = load("res://assets/%s.png" % mark["image"])
		_hq_hit = load("res://assets/%s.png" % mark["hit"])
	_hq.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var under := Node2D.new()
	_world.add_child(under)
	_world.add_child(_hq)
	_world.add_child(light)          # the low sun lies over the land, under the counters
	units.setup(state, font)
	_world.add_child(units)
	weather.motion = settings.motion
	_world.add_child(weather)
	add_child(show_)
	show_.redraw = over.queue_redraw
	show_.over = over
	show_.setup(state, units, cam, settings, font, under)
	_grade()
	var ui := CanvasLayer.new()
	ui.layer = 2
	add_child(ui)
	over.map = map
	over.cam = cam
	over.font = font
	over.state = state
	over.layer = units
	over.vets = _vets()
	ui.add_child(over)
	heads.setup(state, cam, units, over, font)
	ui.add_child(heads)
	hud.layer = 3
	hud.setup(state, font, settings)
	add_child(hud)
	light.world = _world
	light.units = units
	light.weather = weather
	light.hud = hud
	light.motion = settings.motion
	light.flashes = settings.flashes
	hud.pressed.connect(_on_button)
	hud.held = flow.held
	hud.left_count = func() -> int: return flow.left(self).size()
	hud.place_chosen.connect(_go)
	hud.settings_changed.connect(func() -> void:
		show_.apply_settings()
		traces.flashes = settings.flashes
		land.motion = settings.motion
		weather.motion = settings.motion
		light.motion = settings.motion
		light.flashes = settings.flashes
		_scout()
		hud.update(_selected(), _mode == "guns")
		over.queue_redraw()
		settings.save())
	cam.map_size = map.size
	cam.panel = Hud.WIDTH
	add_child(cam)
	cam.view_changed.connect(_on_view)
	cam.clicked.connect(_on_click)
	cam.ordered.connect(_on_order)
	get_viewport().size_changed.connect(func() -> void: cam.set_view(cam.position, cam.zoom.x))
	var v: Array = state.texts["view"]
	cam.set_view(Vector2(v[0], v[1]), v[2])
	FrameMeter.watch(self, cam)
	select(null)
	_refresh()
	stories = Stories.of(state.battle)
	if Session.watch and Replay.exists(Session.folder()):
		Session.watch = false
		hud.visible = false
		replay = Replay.new(self)
		add_child(replay)
		Session.teach = false
		return
	Session.watch = false
	if Session.slot != "":
		_load(Session.slot, "找不到这个存档")
		Session.slot = ""
		if Session.review != "":         # the review of a finished battle, opened from the menu
			Session.review = ""
			if state.phase == BattleState.Phase.OVER and not chronicle.is_empty():
				hud.hide_toast()
				open_review(true)
				return
	elif Session.teach and FileAccess.file_exists(Session.folder() + "/tutorial.json"):
		tutorial = Tutorial.new(self, Session.json("tutorial.json"))
		add_child(tutorial)
	Session.teach = false
	_leavers()
	View3D.attach(self)          # the 3D sample of the Luodian battle, a button away: scripts/ui/view3d/view_3d.gd


## The same film grading that the approved sample uses.
func _grade() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/grade.gdshader")
	r.material = m
	layer.add_child(r)


func _refresh() -> void:
	units.refresh()
	scars.refresh()
	ruins.refresh()
	camps.refresh()
	traces.refresh(state.phase != BattleState.Phase.DEPLOY and state.is_night())
	if _hq_whole:
		var hf: Dictionary = state.forts.get(map.place(state.texts["landmark"]["place"])["cell"], {})
		# a barricade there means that the building's own works are gone
		var hit: bool = not hf.is_empty() and (hf["kind"] != "fort" or hf["hp"] <= hf["max"] / 2)
		_hq.texture = _hq_hit if hit else _hq_whole
	var night := state.phase != BattleState.Phase.DEPLOY and state.is_night()
	var rain := rain_now()
	land.set_weather(rain, night)
	weather.set_weather(rain, night, 0.42 if rain >= 1.0 else 0.18)
	light.set_time(night, rain)
	hud.update(_selected(), _mode == "guns")
	over.queue_redraw()
	SoundDesk.of(get_tree()).play("menu" if state.phase == BattleState.Phase.OVER else "night" if night else _day_piece())
	_ambience()
	flow.tell(self)


## How much it rains in the turn on the screen: only on days whose weather the history gives (units.json "days").
func rain_now() -> float:
	if state.phase == BattleState.Phase.DEPLOY:
		return 0.0
	return Weather.amount(str(state.day_info().get("weather", "")))


func _on_view() -> void:
	ground.show_view(cam.visible_rect(), cam.zoom.x)
	weather.show_view(cam.visible_rect())
	light.show_view(cam.visible_rect())
	units.set_models_visible(cam.zoom.x >= MODELS_FROM)
	if _asked_cell != HexMap.NONE:       # the forecast stays beside its target
		hud.place_ask(_cell_on_screen(_asked_cell))
	units.show_view(cam.visible_rect())
	traces.show_view(cam.visible_rect())
	_ambience()
	over.queue_redraw()


# ---- choosing, moving and attacking

func _selected() -> BattleUnit:
	var u := state.unit(over.selected) if over.selected != "" else null
	return u if friend == null or friend.commands(u) else null      # a friend can be looked at, not ordered


func _cancel() -> void:
	if _busy:
		return
	select(null)


func select(u: BattleUnit) -> void:
	over.selected = u.id if u else ""
	over.picked = u.cell if u else HexMap.NONE
	over.marks.clear()
	over.route.clear()
	_reach = {}
	_mode = ""
	hud.planning = false
	_forget()
	if u and u.side == BattleState.PLAYER and (friend == null or friend.commands(u)):
		if state.phase == BattleState.Phase.DEPLOY:
			for c in state.deploy_cells(u):
				over.marks[c] = "place"
		else:
			_reach = state.reach(u)
			for c in _reach:
				if state.can_stop(_reach, c):
					over.marks[c] = "stop" if _reach[c]["stop"] else "go"
			for o in state.targets(u):
				over.marks[o.cell] = "hit"
	over.ways = _ways()
	hud.describe(_unit_text(u) + SoloPlay.unit_line(self, u) + TacticsUI.unit_line(self, u) + PlanUI.unit_line(self, u) if u else _hint())
	hud.update(_selected(), false)
	over.queue_redraw()
	stepped.emit("select")


func _forget() -> void:
	_asked = Callable()
	_asked_cell = HexMap.NONE
	hud.hide_ask()


func _ask(c: Vector2i, text: String, yes: String, what: Callable) -> void:
	_asked = what
	_asked_cell = c
	hud.ask(text, yes, _cell_on_screen(c))


func _cell_on_screen(c: Vector2i) -> Rect2:
	var full := Vector2(map.hex, map.radius * 2.0)
	return Rect2((map.center(c) - full * 0.5 - cam.visible_rect().position) * cam.zoom.x, full * cam.zoom.x)


func _confirm() -> void:
	var f := _asked
	_forget()
	if f.is_valid():
		f.call()


func _on_click(at: Vector2) -> void:
	if replay:
		replay.clicked(map.cell_at(at))
		return
	if review:
		review.clicked(map.cell_at(at))
		return
	if _busy or hud.card_open():
		return
	var c := map.cell_at(at)
	if _asked_cell != HexMap.NONE:
		if c == _asked_cell:         # a second click on the target confirms
			_confirm()
			return
		_forget()
	var sel := _selected()
	if _mode != "":
		if over.marks.has(c):
			_special(sel, c)
		else:
			select(sel)
		return
	var u := state.unit_at(c)
	if u:
		select(u)
		return
	select(null)
	over.picked = c
	if c != HexMap.NONE:
		hud.describe(_cell_text(c, {}))


## The right button (or Ctrl and the left one) gives the order: move, attack, place before the battle.
## The left button only chooses. A right click on a unit that is no target chooses it; on ground where the unit cannot
## go it keeps the unit and says why.
func _on_order(at: Vector2) -> void:
	if replay or review or _busy or hud.card_open():
		return
	var c := map.cell_at(at)
	var sel := _selected()
	if _asked_cell != HexMap.NONE:
		if c == _asked_cell:         # a second order on the target confirms
			_confirm()
			return
		_forget()
	if _mode != "":
		if over.marks.has(c):
			_special(sel, c)
		else:
			select(sel)
		return
	if sel and over.marks.has(c):
		if state.phase == BattleState.Phase.DEPLOY:
			state.deploy(sel, c)
			_refresh()
			select(sel)
		elif over.marks[c] == "hit":
			_ask_attack(sel, state.unit_at(c))
		else:
			_move(sel, c)
		return
	_missed(sel, c)


func _missed(sel: BattleUnit, c: Vector2i) -> void:
	if _busy:
		return
	var o := state.unit_at(c)
	if o and (sel == null or o.side == sel.side):
		select(o)
	elif sel and c != HexMap.NONE and c != sel.cell:
		var t := "只能放在发亮的格子里" if state.phase == BattleState.Phase.DEPLOY else "这个部队这一回合已经行动过了" if sel.acted \
			else "要先走到它旁边才能进攻" if o else "这一回合走不到这一格"
		hud.toast(t, 1.6)


func _span(a: Array) -> String:
	return str(a[0]) if a[0] == a[1] else "%d到%d" % [a[0], a[1]]


func _ask_attack(u: BattleUnit, o: BattleUnit) -> void:
	var f := state.forecast(u, o)
	var t := "[font_size=21]%s 进攻 %s[/font_size]\n" % [u.name, o.name]
	t += "预计敌军损失　[color=#98281a]%s[/color]（现有%d）\n" % [_span(f["hit"]), o.strength]
	t += "预计我军损失　[color=#1b467a]%s[/color]（现有%d）" % [_span(f["back"]), u.strength]
	var w := state.fort_for(o.cell, o.side)
	var raid := state is FieldState and (state as FieldState).is_raid(u)
	if not w.is_empty():
		t += "\n工事损失　%s（现有%d）" % [_span(f["fort"]), w["hp"]]
		if not raid:
			t += "\n[color=#4f412a]工事没破，守军受到的伤害减半%s。[/color]" % ("，也不会被消灭" if w["kind"] == "fort" else "")
	if raid:
		t += "\n[color=#1b467a]夜袭：敌人的工事不起作用，地形掩护减半，我军挨的还击也减半。[/color]"
	if o.fresh:
		t += "\n[color=#1b467a]敌人刚上岸，立足未稳，损失增加一半。[/color]"
	if state is CreekState and o.is_vehicle():
		t += "\n[color=#80380a]步兵用集束手榴弹打战车：伤害加倍，自己的损失也加倍。[/color]"
	if state is CreekState and (state as CreekState).pushing():
		t += "\n[color=#1b467a]总反攻：这个目标这一回合已经被打了 %d 次，每打一次，下一次伤害增加%d%%（最多算%d次）。[/color]" % [(state as CreekState)._blows.get(o.id, 0), roundi((state as CreekState).push_share() * 100), int(state._rules["field"]["offensive"]["most"])]
	if u.is_vehicle() and not state.infantry_beside(u.cell, u.side, u):
		t += "\n[color=#80380a]战车旁边没有步兵，损失会增加一半。[/color]"
	_ask(o.cell, t, "进攻", func() -> void: _do(state.attack(u, o), u))


func _ask_guns(c: Vector2i) -> void:
	var f := state.gun_forecast(c)
	var o := state.unit_at(c)
	var t := "[font_size=21]重炮轰击%s[/font_size]" % (" " + o.name if o else "工事")
	if o:
		t += "\n预计敌军损失　[color=#98281a]%s[/color]（现有%d）" % [_span(f["hit"]), o.strength]
	var w := state.fort_for(c, BattleState.ENEMY)
	if not w.is_empty():
		t += "\n工事损失　%s（现有%d）" % [_span(f["fort"]), w["hp"]]
	t += "\n[color=#4f412a]有步兵在旁边观察，打得准。[/color]" if f["observed"] else "\n[color=#80380a]旁边没有步兵观察，伤害减半%s。[/color]" % ("，几乎打不动工事" if not w.is_empty() else "")
	_ask(c, t, "开火", func() -> void: _do(state.fire_guns(c), _selected()))


func _special(u: BattleUnit, c: Vector2i) -> void:
	match _mode:
		"guns":
			_ask_guns(c)
		"lay":
			_do(state.lay_mine(u, c), u)
		"sweep":
			_do(state.sweep(u, c), u)
		"regroup":
			_do((state as FieldState).regroup(u, c), u)
		"blow":
			_do((state as CreekState).blow(u, c), u)
		"fall":
			_do((state as RetreatState).fall_back(u, c), u)
		"storm", "raid":
			TacticsUI.target(self, u, c, _mode)
		"plan":
			PlanUI.special(self, c)


func _move(u: BattleUnit, c: Vector2i) -> void:
	_do(state.move(u, c), u)


## Shows something the player's side has just done, then brings the screen up to date.
func _do(e: Dictionary, u: BattleUnit) -> void:
	if e.is_empty():
		return
	_busy = true
	var deeds_before := deeds.duplicate(true)
	over.marks.clear()
	over.route.clear()
	over.picked = HexMap.NONE
	hud.update(null, false)
	over.queue_redraw()
	await show_.play(e)
	_tally(e)
	var won := state.mark_news(_marks)
	_marks = state.marks.duplicate()
	_busy = false
	select(u if u and u.on_map() and state.phase == BattleState.Phase.PLAY else null)
	_refresh()
	_news(e, won)
	flow.after(self, e, u, deeds_before)
	var gone := _leavers()
	if not gone.is_empty() and state.phase != BattleState.Phase.OVER:
		hud.show_card(Stories.farewell(stories, gone))
	stepped.emit(e["k"])
	if state.phase == BattleState.Phase.OVER:
		_show_result()
	_mourn()


## Units that have left the field since the last look and have a story of how the real ones left it.
## The first look, when the screen opens or a game is loaded, only takes note of those already gone.
func _leavers() -> Array[BattleUnit]:
	var first := _told.is_empty()
	var out: Array[BattleUnit] = []
	if first:
		_mourned.clear()
	for u in state.units:
		if u.arrived and not u.on_map() and not _told.has(u.id):
			_told[u.id] = true
			if u.strength <= 0 and not Heroes.of_unit(state.battle, u.id).is_empty():
				if first:          # destroyed before this game was loaded: remembered then
					for h: Dictionary in Heroes.of_unit(state.battle, u.id):
						_mourned[h["id"]] = true
				else:
					_fallen.append(u)
			if not first and stories.has(u.id) and stories[u.id].get("end", "") != "":
				out.append(u)
	if _told.is_empty():
		_told[""] = true
	return out


## The page in memory of the commanders and the fallen of the units destroyed since the last look; each person once a game.
## It lies over the map and the cards, and the game waits until it is closed.
func _mourn() -> void:
	if memorial or _fallen.is_empty():
		return
	var people: Array = []
	for u in _fallen:
		for h: Dictionary in Heroes.of_unit(state.battle, u.id):
			if not _mourned.has(h["id"]):
				_mourned[h["id"]] = true
				people.append(h)
	_fallen.clear()
	if people.is_empty():
		return
	memorial = Memorial.new(people, Hud.WIDTH)
	add_child(memorial)
	hud.cover(true)
	memorial.closed.connect(func() -> void:
		memorial = null
		hud.cover(_result != null and _result.visible))


## A line at the top for things that are easy to miss.
func _news(e: Dictionary, won: PackedStringArray = []) -> void:
	var t: Array[String] = []
	match e["k"]:
		"move":
			var u := state.unit(e["id"])
			if e["mine"]:
				t.append("%s 踩到地雷，损失 %d%s" % [u.name, e["hit"], "，被消灭" if e["dead"] else ""])
			if not (e["found"] as Array).is_empty():
				t.append("%s 发现了日军地雷" % u.name)
			if e["took"] != "":
				t.append("%s 占领 %s" % [u.name, map.place(e["took"])["name"]])
		"attack", "guns", "ships", "air", "battery":
			if e["broke"]:
				t.append("工事被打破了")
			if e["dead"]:
				t.append("%s 被消灭" % state.unit(e["target"]).name)
			if e.get("lost", false):
				t.append("%s 被消灭" % state.unit(e["id"]).name)
			if e.get("ruin", false):
				t.append(state.texts.get("ruin", "这片街区变成了废墟，战车不能进入"))
		"build":
			if state.unit(e["id"]).side == BattleState.PLAYER:
				t.append("%s修好了" % state.forts[e["at"]]["name"])
		"regroup":
			t.append("%s 调到新的位置，还能调动 %d 个部队" % [state.unit(e["id"]).name, (state as FieldState).regroup_left])
		"blow":
			var ferry: bool = state is RetreatState and (state as RetreatState).is_ferry(e["at"])
			t.append("渡口毁掉了。日军要花两个回合架浮桥" if ferry else "桥炸断了。日军步兵到桥边，要花一个回合才能修好")
		"repair":
			t.append(("日军%s修好了一座桥" if e.get("done", true) else "日军%s正在架浮桥") % state.unit(e["id"]).name)
		"fall":
			t.append("%s边打边退：到下一回合受到的伤害减半，挨着它的日军下一回合走得慢一半" % state.unit(e["id"]).name)
		"push":
			t.append("总反攻开始。集中几个部队打同一个目标，一个比一个狠；重炮能开火 %d 次，过了这一回合就没有了" % state.guns_left)
		"lay":
			t.append("那里已经有日军地雷，没有埋成" if e["met"] else "地雷埋好了，还剩 %d 处" % state.mines_left)
		"sweep":
			t.append("地雷已排除")
		"reserve":
			t.append(PlanUI.news(self, e))
	if e.has("tactic"):          # bundled grenades, a night raid, holding to the death: scripts/ui/tactics_ui.gd
		t.append(TacticsUI.news(self, e))
	if state.phase == BattleState.Phase.PLAY:
		t.append_array(won)
	if not t.is_empty():
		hud.toast("；".join(t), 3.0)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var c := map.cell_at(cam.visible_rect().position + e.position / cam.zoom.x)
		if c != over.hover:
			over.hover = c
			over.route.clear()
			if not _busy and not _reach.is_empty() and over.selected != "" and state.can_stop(_reach, c):
				over.route = state.path(_selected(), _reach, c)
			over.queue_redraw()
	elif e is InputEventKey and e.pressed and not e.echo and replay:
		replay.key(e)
	elif e is InputEventKey and e.pressed and not e.echo and review:
		review.key(e)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:          # one layer at a time: a card, the forecast, choosing a target, the unit
				if hud.card_open() and not (_result and _result.visible):
					hud.hide_card()
					hud.show_settings(false)
				elif _asked_cell != HexMap.NONE:
					_forget()
				elif _mode != "" and not _busy:
					select(_selected())
				else:
					_cancel()
			KEY_SPACE, KEY_N, KEY_TAB:
				_on_button("card_ok" if hud.card_shown() and e.keycode == KEY_SPACE else "next")
			KEY_H:
				_on_button("hold")
			KEY_B:               # build a barricade, or dig in where the battle has trenches
				if not hud.card_open():
					_on_button("build")
			KEY_Z:               # also with Ctrl or Cmd
				_on_button("undo")
			KEY_ENTER, KEY_KP_ENTER:
				if hud.card_shown():
					_on_button("card_ok")
				else:
					flow.end_key(self)
			KEY_M:              # the whole theatre, at any time
				if not hud.card_open():
					_on_button("theatre")


# ---- buttons

func _on_button(what: String) -> void:
	if what == "end" and (state.phase == BattleState.Phase.ENEMY or _friends):
		show_.skip = true
		return
	if what == "grid":              # these two only change the view, so they always work and never disagree with the map
		over.show_grid = not over.show_grid
		over.queue_redraw()
		return
	if what == "names":
		over.show_names = not over.show_names
		over.queue_redraw()
		return
	if _busy or (hud.card_open() and not what in ["card_ok", "settings_ok"]):
		if not _busy:
			hud.update(_selected(), _mode == "guns")      # a refused press must not leave the button down
		return
	if not what in ["ask_yes", "ask_no"]:
		_forget()
	match what:
		"ask_yes":
			_confirm()
		"ask_no":
			_forget()
		"card_ok":
			if memorial:
				memorial.close()
			else:
				hud.hide_card()
		"menu":
			_leave()
		"settings":
			hud.show_settings(true)
		"settings_ok":
			hud.show_settings(false)
		"restore":
			state.reset_plan()
			select(null)
			_refresh()
			hud.toast("已回到历史上的位置：部队放回1937年的部署，战前修的工事拆掉，预备队取消")
		"start":
			state.start()
			chronicle = Chronicle.new()
			chronicle.snap(state, 0)
			_scout()
			select(null)
			_refresh()
			_autosave()
			_show_day([])
			if _scout_line() != "":
				hud.toast(_scout_line(), 4.0)
			ChoiceCard.offer(self)
		"next":
			flow.next(self)
		"hold":
			flow.hold(self)
		"undo":
			flow.undo(self)
		"build":
			var u := _selected()
			if u:
				_do(state.build(u), u)
		"lay", "sweep":
			var u := _selected()
			if u:
				_choose(what, state.mine_cells(u) if what == "lay" else state.sweep_cells(u))
		"regroup":
			var u := _selected()
			if u:
				_choose(what, (state as FieldState).regroup_cells(u))
		"blow":
			var u := _selected()
			if u:
				_choose(what, (state as CreekState).blow_cells(u))
		"fall":
			var u := _selected()
			if u:
				_choose(what, (state as RetreatState).fall_cells(u))
		"march":
			_march()
		"storm", "raid", "stand":
			TacticsUI.press(self, what)
		"plan_work", "plan_reserve", "reserve":      # the plan before the battle: scripts/ui/plan_ui.gd
			PlanUI.press(self, what)
		"push":
			if Time.get_ticks_msec() > _push_until:      # there is only one, so it takes two clicks
				_push_until = Time.get_ticks_msec() + 5000
				hud.toast("总反攻只有一次，只管这一回合。最好在夜里，几个部队都靠近敌人的时候下令。\n再点一次就下令。", 4.5)
				return
			_push_until = 0
			_do((state as CreekState).order_push(), _selected())
		"guns":
			if _mode == "guns":
				select(null)
			else:
				_choose("guns", state.gun_targets())
		"end":
			if state.phase == BattleState.Phase.OVER:
				_show_result()
			elif Time.get_ticks_msec() >= _calm:
				_end_turn()
			else:                      # still hurrying
				_calm = Time.get_ticks_msec() + 400
		"stop":
			if Time.get_ticks_msec() > _stop_until:      # it ends the battle, so it takes two clicks
				_stop_until = Time.get_ticks_msec() + 4000
				hud.toast("再点一次“到此收兵”，战役就结束并结算", 3.5)
				return
			_stop_until = 0
			state.stop_here()
			select(null)
			_refresh()
			_show_result()
		"save":
			hud.toast("已保存" if _save("manual") else "保存失败，磁盘可能写不进去")
		"load":
			_load(Session.save_name("manual"), "还没有保存过")
		"load_auto":
			_load(Session.save_name("auto"), "还没有自动存档")
		"theatre":
			_theatre()
		"all":
			cam.fly_to(map.size * 0.5, cam.limits().x)
	stepped.emit(what)


func _choose(mode: String, cells: Array[Vector2i]) -> void:
	over.marks.clear()
	over.route.clear()
	_reach = {}
	_mode = mode
	for c in cells:
		over.marks[c] = "hit" if mode in ["guns", "storm", "raid"] else "work"
	hud.update(_selected(), mode == "guns")
	stepped.emit("mode")
	hud.describe({"fall": "[color=#4f412a]点旁边的一个虚线格，边打边退过去。每个部队一天只能用一次。[/color]", "blow": "[color=#4f412a]点旁边的一座桥%s，把它毁掉。上面不能有人。我军自己也过不去了。[/color]" % ("或渡口" if state is RetreatState else ""), "guns": "[color=#4f412a]点一个带准星的目标，先看预计损失，再决定开不开火。\n有中国步兵在目标旁边观察才打得准。[/color]",
		"lay": "[color=#4f412a]点旁边的一个虚线格埋地雷。日军看不到。[/color]", "sweep": "[color=#4f412a]点旁边的地雷，把它排除。[/color]",
		"regroup": "[color=#4f412a]点一个虚线格，把部队调过去。可以去%s。调动以后，这一回合不能再行动。[/color]" % state.texts.get("regroup", "西边、南边的集结地，也可以去镇外防线附近")}.get(mode, TacticsUI.hint(mode)))
	over.queue_redraw()


## The columns go on by themselves for this turn. Those that the player has moved stay as they are.
func _march() -> void:
	select(null)
	_busy = true
	var n := 0
	while true:
		var e := friend.march_one(true) if friend else (state as RetreatState).march_next()
		if e.is_empty():
			break
		chronicle.note(state, e)
		n += 1
		units.refresh()
		over.queue_redraw()
		await get_tree().create_timer(0.0 if show_.off() else 0.12).timeout
	_busy = false
	select(null)
	_refresh()
	hud.toast("%d 支纵队往前走了" % n if n > 0 else "没有能往前走的纵队：路被堵住了，或者桥已经过满")


func _end_turn() -> void:
	if state.phase != BattleState.Phase.PLAY:
		return
	var last := state.turn
	select(null)
	if friend:
		await SoloPlay.friends_act(self)
		if state.phase == BattleState.Phase.OVER:
			_refresh()
			_show_result()
			return
	state.end_turn()
	stepped.emit("end_turn")
	_busy = true
	show_.skip = false
	_refresh()
	hud.toast("日军行动")
	ai.begin()
	var lost: Array[String] = []
	while true:
		var list := ai.next()
		if list.is_empty():
			break
		for e in list:
			if _far_march(e):           # nobody of ours is near: no need to go and look
				_tally(e)
				units.refresh()
				over.queue_redraw()
				continue
			await show_.play(e, true)
			_tally(e)
			if e["k"] == "move" and e.get("took", "") in state.objectives:      # a key place is lost: the music stops
				SoundDesk.of(get_tree()).fall_silent()
			if e["k"] in ["attack", "ships", "air", "battery"] and e["dead"]:
				lost.append(state.unit(e["target"]).name)
			if not show_.off():
				_news(e)
				hud.update(null, false)
	var before := state.marks.duplicate()
	var come := state.finish_enemy()
	if state.phase != BattleState.Phase.OVER:
		chronicle.snap(state, state.turn - 1)
	if show_.off():       # skipped, or animations switched off: a hurried second click must not end the next turn too
		_calm = Time.get_ticks_msec() + (800 if show_.skip else 400)
	show_.skip = false
	_busy = false
	select(null)
	_refresh()
	if state.phase == BattleState.Phase.OVER:
		_show_result()
		return
	var said: Array[String] = []        # all in one message: a second one would hide the first
	_scout()
	if _scout_line() != "":
		said.append(_scout_line())
	if not _save("auto"):
		said.append("自动保存失败，磁盘可能写不进去")
	var gone := _leavers()
	if state.date() != state.date(last) or not come.is_empty():
		_show_day(come, gone)
	elif not gone.is_empty():
		hud.show_card(Stories.farewell(stories, gone))
	_mourn()
	if state.is_night():
		said.append(state.date_text() + "　" + state.texts.get("night", "移动力减1，重炮不能开火"))
	if state is FieldState:
		said.append_array((state as FieldState).notices)
	if not lost.is_empty():
		said.append("被消灭：" + "、".join(lost))
	var won := state.mark_news(before)
	_marks = state.marks.duplicate()
	said.append_array(won)
	if not said.is_empty():
		hud.toast("\n".join(said), 5.0 if said.size() > 1 or not won.is_empty() else 2.6)
	ChoiceCard.offer(self)
	stepped.emit("enemy_done")


## In the open country Japanese battalions march a long way before they meet anyone.
func _far_march(e: Dictionary) -> bool:
	if not state is FieldState or not e["k"] in ["move", "build"] or e.get("mine", false) or e.get("took", "") != "":
		return false
	var c := state.unit(e["id"]).cell
	return c == HexMap.NONE or not state.side_units(BattleState.PLAYER).any(func(u: BattleUnit) -> bool: return map.distance(u.cell, c) <= 6)


func _show_day(come: Array[BattleUnit], gone: Array[BattleUnit] = []) -> void:
	var d := state.day_info()
	var t := ""
	var rest: Dictionary = state.texts.get("pause", {})
	if not rest.is_empty() and state is FieldState and (state as FieldState).after_pause():
		t = "[font_size=30]%s[/font_size]\n\n%s\n[font_size=15][color=#5d4f37]来源：%s[/color][/font_size]\n\n[color=#6b440c]休整[/color]　%s\n\n" % [rest["title"], rest["text"], rest["source"], rest["game"]]
	t += DayPicture.bbcode(DayPicture.find(state.battle, state.date(), state.is_night()), 606)
	t += "[font_size=30]%s[/font_size]" % state.date_text()
	if d.get("weather", "") != "":
		t += "　[color=#4f412a]天气：%s[/color]" % d["weather"]
	t += "\n\n[color=#4f412a]历史上的这一天[/color]\n%s\n[font_size=15][color=#5d4f37]来源：%s[/color][/font_size]" % [d["text"], d["source"]]
	if state.is_hypothesis() and state.turn == 1:
		t += "\n\n[color=#6b440c]【历史假设】[/color]" + state.texts["first_day"][state.variant["id"]]
	if camp is Solo and state.turn == 1:
		t += SoloPlay.intro(self)
	if camp and state.turn == 1 and not over.vets.is_empty():
		t += "\n\n[color=#6b440c]从前面几场带来的部队[/color]"
		for line: String in _vet_lines():
			t += "\n" + line
	var new := come.filter(func(u: BattleUnit) -> bool: return not state.is_reserve(u))
	if not new.is_empty():
		t += "\n\n[color=#6b440c]到达战场[/color]"
		for u: BattleUnit in new:
			t += "\n%s　%s%s" % ["中国军队" if u.side == "CN" else "日军", u.full, "，在江边上岸" if u.fresh else ""]
	t += PlanUI.day_line(self, come)
	if not gone.is_empty():
		t += "\n\n" + Stories.farewell(stories, gone).replace("[font_size=30]退出战场[/font_size]", "[color=#6b440c]退出战场[/color]")
	hud.show_card(t)


## Each battle has its own variation of the main theme by day, "shanghai_day" and so on; the nights share one piece.
func _day_piece() -> String:
	var own := state.battle.get_slice("_", 0) + "_day"
	return own if ResourceLoader.exists("res://assets/music/%s.ogg" % own) else "day"


## Wind and distant guns by day; insects, less wind and fewer guns at night; water when the view is near a river or the sea.
func _ambience() -> void:
	if state.phase == BattleState.Phase.OVER:
		SoundDesk.of(get_tree()).ambience({})
		return
	var night := state.phase != BattleState.Phase.DEPLOY and state.is_night()
	var c := map.cell_at(cam.position - Vector2(Hud.WIDTH * 0.5 / cam.zoom.x, 0))     # the middle of the map, beside the panel
	var near := 1.0 - clampf((map.water_distance(c) - 1) / 5.0, 0.0, 1.0) if map.has_cell(c) else 0.0
	near *= clampf(cam.zoom.x / MODELS_FROM, 0.3, 1.0)       # from far above the water is only faintly heard
	var crickets := 0.9 if state.date() < 1101 else 0.45   # fewer of them in November
	var mix := {"wind": 0.35, "insects": crickets, "guns": 0.55} if night else {"wind": 0.75, "guns": 0.85}
	mix["water"] = near * 0.8
	SoundDesk.of(get_tree()).ambience(mix)


func _theatre() -> void:
	var t := TheatrePage.new(state)
	add_child(t)
	hud.cover(true)
	cam.set_process(false)
	cam.set_process_unhandled_input(false)
	t.closed.connect(func() -> void:
		t.queue_free()
		hud.cover(false)
		cam.set_process(true)
		cam.set_process_unhandled_input(true))


func _show_result() -> void:
	hud.hide_toast()
	if camp:
		camp.record(state, deeds)
		camp.save()
	chronicle.snap(state, state.turn, true)
	_save_review()
	if _result:
		_result.queue_free()
	_result = ResultPage.new(state, camp)
	_result.pressed.connect(_on_result)
	add_child(_result)
	hud.cover(true)


func _on_result(what: String) -> void:
	match what:
		"look":
			_result.visible = false
			hud.cover(false)
		"review":
			open_review()
		"again":
			Session.course = state.variant["id"]
			Session.level = state.level
			Session.campaign = camp != null and not camp is Solo
			get_tree().reload_current_scene()
		"ending":
			Session.film = "ending.json"
			get_tree().change_scene_to_file(Session.OPENING)
		"last":
			get_tree().change_scene_to_file(Session.LAST)
		"menu":
			get_tree().change_scene_to_file(Session.MENU)
		"camp":          # the roster of the divisions, and the next battle
			if camp is Solo:
				Session.page = "solo"
				get_tree().change_scene_to_file(Session.MENU)
				return
			Session.campaign = true
			var next := camp.next_battle()
			Session.battle = next if next != "" else state.battle
			Session.page = "campaign"
			get_tree().change_scene_to_file(Session.MENU)


## Closing the window keeps the moves made so far in this turn.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and state and state.phase == BattleState.Phase.PLAY and not _busy:
		_save("auto")


## Back to the title. The battle can be taken up again where it was left.
func _leave() -> void:
	if hud.only_map():
		Session.battle = BattleState.FIRST
	if state.phase == BattleState.Phase.PLAY:
		_autosave()
	get_tree().change_scene_to_file(Session.MENU)


func _save(slot: String) -> bool:
	var d := state.to_dict()
	d["traces"] = traces.to_list()
	d["when"] = "战前部署" if state.phase == BattleState.Phase.DEPLOY else state.date_text().replace("　", "")
	if camp:
		d["campaign"] = {"veterans": state.veterans, "deeds": deeds}
		d["when"] = "会战　" + d["when"]
	if camp is Solo:
		d["solo"] = (camp as Solo).key
		d["when"] = "单支部队　" + d["when"].trim_prefix("会战　")
	d["chronicle"] = chronicle.to_dict()
	return SaveFile.write(Session.save_name(slot), d)


## The finished battle is kept for its review, one file for each way of playing it (scripts/ui/review.gd).
func _save_review() -> void:
	var d := state.to_dict()
	d["traces"] = traces.to_list()
	d["chronicle"] = chronicle.to_dict()
	d["when"] = state.date_text().replace("　", "")
	if camp:
		d["campaign"] = {"veterans": state.veterans, "deeds": deeds}
		d["record"] = camp.done.get(state.battle, {})
	if camp is Solo:
		d["solo"] = (camp as Solo).key
	SaveFile.write(Review.slot_for(state.battle, camp), d)


## The review after the battle: the game turn by turn beside 1937. `from_file`: opened from the menu.
func open_review(from_file := false) -> void:
	if review:
		return
	if _result:
		_result.visible = false
	review = Review.new(self, from_file)
	review.closed.connect(func() -> void:
		review = null
		if _result:
			_result.visible = true
			hud.cover(true))
	add_child(review)


func _autosave() -> void:
	if not _save("auto"):
		hud.toast("自动保存失败，磁盘可能写不进去")


func _load(slot: String, none: String) -> void:
	var d := SaveFile.read(slot)        # `slot` is the name of the file
	if not SaveFile.exists(slot):
		hud.toast(none)
	elif state.from_dict(d):
		var c: Variant = d.get("campaign")
		camp = Campaign.open() if c is Dictionary and c.get("veterans") is Dictionary else null
		if camp and d.get("solo") is String:
			camp = Solo.read(d["solo"])
		state.apply_veterans(c["veterans"] if camp else {})
		deeds = c["deeds"] if camp and c.get("deeds") is Dictionary else {}
		Session.campaign = camp != null and not camp is Solo
		Session.solo = (camp as Solo).key if camp is Solo else ""
		SoloPlay.setup(self)
		over.vets = _vets()
		over.intents = []
		traces.from_list(d.get("traces"))
		if not chronicle.from_dict(d.get("chronicle"), state):     # saved before the record was kept: it starts here
			chronicle = Chronicle.new()
		if state.phase == BattleState.Phase.PLAY and not chronicle.frames.has(state.turn - 1):
			chronicle.snap(state, state.turn - 1)
		_told.clear()
		_leavers()
		_scout()
		if _result:
			_result.queue_free()
			_result = null
		_marks = state.marks.duplicate()
		show_.fx._marks.clear()        # craters of the battle that was on the screen before
		flow.reset()                   # nothing on hold, nothing to take back
		select(null)
		_refresh()
		hud.toast("已读取：" + ("战前部署" if state.phase == BattleState.Phase.DEPLOY else state.date_text()))
		ChoiceCard.offer(self)
	else:
		hud.toast("这个存档读不出来：来自旧版本，或者已经损坏")


func _go(p: Dictionary) -> void:
	if _busy:
		return
	var area: bool = p["level"] == 0
	select(null)
	cam.fly_to(p["pos"], 0.26 if area else minf(0.62, cam.limits().y))
	over.picked = HexMap.NONE if area else p["cell"]
	hud.describe(_cell_text(p["cell"], p))


# ---- texts for the panel

func _hint() -> String:
	match state.phase:
		BattleState.Phase.DEPLOY:
			if hud.only_map():
				return "[color=#4f412a]点一个格子，看它的地形。[/color]"
			if state.side_units(BattleState.PLAYER).any(func(u: BattleUnit) -> bool: return u.cell != u.home) or not state.planned.is_empty() or not state.reserve.is_empty():
				return "[color=#1b467a]布阵已经调整过。按“回到历史上的位置”，可以全部放回1937年的样子。[/color]\n" + PlanUI.hint(state)
			return "%s\n[font_size=15][color=#5d4f37]%s[/color][/font_size]" % [PlanUI.hint(state), state.texts["deploy"][state.variant["id"]]]
		BattleState.Phase.ENEMY:
			return "[color=#4f412a]日军正在行动。[/color]"
		BattleState.Phase.OVER:
			return "[color=#4f412a]本章已经结束。点“看结算”可以再看结果。[/color]"
	var t := "[color=#4f412a]左键点一个中国部队选中它，再用右键点格子下命令。圆点：能走到。方块：走到后必须停下。准星：可以进攻。[/color]"
	if settings.intents:
		t += "\n\n[color=#98281a]红箭头：日军意图[/color][color=#4f412a]【玩法】每回合开始时侦察，标出日军下一回合最可能往哪里打，最多3路，最粗的是最急的一路（这回合就要打的排在集结、刚上岸的前面）；红圈是他们要的地方，牌子下面一行是你现在守在那里的部队。白天看得清；夜里只看到大概的主攻方向，箭头变淡，不标多少。这是推测，不是预告：你调动部队，日军也会跟着变。守哪里、放弃哪里，你来定。设置里可以关掉。[/color]"
	return t


func _fort_text(c: Vector2i) -> String:
	var f: Dictionary = state.forts.get(c, {})
	return "" if f.is_empty() else "\n[color=#4f412a]%s[/color]　工事 %d / %d%s" % [f["name"], f["hp"], f["max"], "，已打破" if f["hp"] <= 0 else ""]


func _unit_text(u: BattleUnit) -> String:
	var t := "[font_size=22]%s[/font_size]　[color=#4f412a]%s[/color]\n" % [u.name, u.full]
	t += "%s　兵力 %d" % [u.kind_name(), u.strength]
	if u.side == BattleState.PLAYER and state.phase == BattleState.Phase.PLAY:
		t += "　移动 %d / %d%s" % [u.left, state.full_move(u), "　已行动" if u.acted else ""]
	else:
		t += "　移动 %d" % state.full_move(u)
	t += _army_text(u)
	if u.side == BattleState.PLAYER:          # who led it on this day: scripts/ui/portraits.gd
		t += Portraits.unit_text(state.battle, u.id, u.name, state.date())
	if u.tired:
		t += "\n[color=#80380a]太疲惫，不能进攻。离开敌军，原地休整一回合。[/color]"
	var d := state.terrain(u.cell)
	t += "\n[color=#4f412a]地形[/color]　%s，减伤 %d%%" % [d["name"], d["cover"]]
	if over.vets.has(u.id):
		t += "\n" + _vet_line(u.id)
	if state is FieldState and state.phase != BattleState.Phase.DEPLOY:
		t += _field_text(u)
	t += _fort_text(u.cell)
	var chose := state.choices.unit_note(state, u)
	if chose != "":
		t += "\n[color=#6b440c]%s[/color]" % chose
	if u.side == BattleState.PLAYER and state.in_ship_range(u.cell):
		t += "\n[color=#80380a]在日军舰炮射程内[/color]"
	t += "\n[font_size=15][color=#5d4f37]%s【%s】[/color][/font_size]" % [u.note, u.tag]
	return t + Stories.text(stories, u, 16)


## Which army it was, what it is good and weak at; for the Chinese also the four ratings that change the fighting.
func _army_text(u: BattleUnit) -> String:
	if u.army_name == "":
		return ""
	var t := "\n[color=#6b440c]%s[/color]" % u.army_name
	if u.good != "":
		t += "　[color=#1b467a]擅长[/color] %s" % u.good
	if u.weak != "":
		t += "　[color=#80380a]弱点[/color] %s" % u.weak
	if u.side == BattleState.PLAYER:
		var dots := func(n: int) -> String: return "●".repeat(n) + "○".repeat(3 - n)
		t += "\n[font_size=16]火力 %s　防守 %s　夜战 %s[/font_size]" % [dots.call(u.fire), dots.call(u.hold), dots.call(u.night)]
	if u.why != "":
		t += "\n[font_size=14][color=#5d4f37]%s[/color][/font_size]" % u.why
	return t


func _cell_text(c: Vector2i, p: Dictionary) -> String:
	if p.is_empty():
		p = map.place_in(c)
	var t := ""
	if not p.is_empty():
		t += "[font_size=22]%s[/font_size]\n%s[color=#6b440c]【%s】[/color]\n" % [p["name"], p["note"], p["tag"]]
		if p["level"] == 0:
			return t
	var d := state.terrain(c)
	t += "[color=#4f412a]地形[/color]　%s\n" % d["name"]
	if d["infantry"] == 0:
		return t + "部队不能进入" + ("" if d["shell"] else "，也不能炮击")
	t += "[color=#4f412a]步兵移动[/color] %d　[color=#4f412a]战车移动[/color] %s　[color=#4f412a]减伤[/color] %d%%" % [d["infantry"], str(d["vehicle"]) if d["vehicle"] > 0 else "不能进入", d["cover"]]
	t += _fort_text(c)
	if state is RetreatState and (state as RetreatState).is_bridge(c):
		var r := state as RetreatState
		t += "\n[color=#1b467a]这一回合已经过了 %d 支纵队，最多 %d 支[/color]" % [r.bridge_use(c), int(r._f["column"]["bridge"])]
	if state is FieldState and not hud.only_map():
		var f := state as FieldState
		if f.is_town(c):
			t += "\n[color=#80380a]镇里不能挖战壕，挨飞机和炮弹时，损失是镇外的两倍多[/color]"
		elif f.is_camp(c):
			t += "\n[color=#1b467a]集结地：不动时恢复2点，每回合最多3个部队[/color]"
	if state.in_ship_range(c):
		t += "\n[color=#80380a]在日军舰炮射程内[/color]"
	return t


## What the rules for the town battle add about a unit.
func _field_text(u: BattleUnit) -> String:
	var f := state as FieldState
	var t := ""
	if u.fresh:
		t += "\n[color=#1b467a]刚上岸，立足未稳，这一回合受到的伤害增加一半[/color]"
	if u in f.cut_off(u.side):
		t += "\n[color=#80380a]后路被切断，不能恢复兵力[/color]"
	elif u.side == BattleState.PLAYER and u.strength < u.full_strength and state is RetreatState:
		t += "\n[color=#4f412a]离敌人2格以外，不动就恢复1点[/color]"
	elif u.side == BattleState.PLAYER and u.strength < u.full_strength:
		if f.is_camp(u.cell):
			t += "\n[color=#1b467a]在集结地，不动就恢复2点（每回合最多3个部队）[/color]"
		elif not state.near_enemy(u.cell, u.side):
			t += "\n[color=#4f412a]离敌人2格以外，不动就恢复1点；到集结地恢复2点[/color]"
	if state is RetreatState:
		return t + _retreat_text(u)
	if state is CreekState and (state as CreekState).may_leave(u) and (state as CreekState).withdrawing():
		var e := (state as CreekState).exit_at(u.cell)
		t += "\n[color=#1b467a]在撤退口“%s”：结束回合时撤走，每回合最多撤%d个，兵力少的先走[/color]" % [e["name"], int(e["limit"])]
	if u.side == BattleState.PLAYER and f.is_town(u.cell):
		t += "\n[color=#80380a]在镇里：不能挖战壕，挨炸时损失是镇外的两倍多[/color]"
	return t


## What the rules for the last battle add about a unit.
func _retreat_text(u: BattleUnit) -> String:
	var r := state as RetreatState
	var t := ""
	if r.is_main(u):
		if not r.ordered(u):
			t += "\n[color=#80380a]大部队。还没有接到撤退命令，不能动[/color]"
		else:
			t += "\n[color=#1b467a]大部队：不能进攻。不能穿过别的部队；离开公路、大路，每格多花1点；在路上挨飞机炸，损失更大[/color]"
	elif r.falling.has(u.id):
		t += "\n[color=#1b467a]正在边打边退，受到的伤害减半[/color]"
	if r.slowed.has(u.id):
		t += "\n[color=#1b467a]被拖住了，下一回合移动力减半[/color]"
	if r.may_leave(u):
		var e := r.exit_at(u.cell)
		t += "\n[color=#1b467a]在撤退口“%s”：结束回合时撤走，每回合最多撤%d个，大部队先走[/color]" % [e["name"], int(e["limit"])]
	return t


## Cells to tint for the chosen unit: the camps, if it needs rest.
func _ways() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var u := _selected()
	if state is CreekState and (state as CreekState).withdrawing():
		return out
	if state is FieldState and u and u.side == BattleState.PLAYER and u.strength < u.full_strength and state.phase == BattleState.Phase.PLAY:
		for y in map.rows:
			for x in map.cols:
				if (state as FieldState).is_camp(Vector2i(x, y)):
					out.append(Vector2i(x, y))
	return out


# ---- the campaign: divisions that come from earlier battles

## Counters of divisions that fought in an earlier battle of the campaign: unit id -> change of strength.
func _vets() -> Dictionary:
	var out := {}
	if camp == null:
		return out
	for f: Dictionary in camp.in_battle(state.battle):
		if camp.before(f, state.battle).is_empty():
			continue
		for id: String in f["units"][state.battle]:
			out[id] = int(state.veterans.get(id, 0))
	return out


func _vet_line(id: String) -> String:
	for f: Dictionary in camp.in_battle(state.battle):
		if id in f["units"][state.battle]:
			var b := camp.before(f, state.battle)
			var n := int(state.veterans.get(id, 0))
			return "[color=#6b440c]老部队[/color]　%s在%s%s；这一场兵力%s" % [f["name"], camp.short[b["battle"]], camp.deeds_line(b), "不变" if n == 0 else "%+d" % n]
	return ""


## One line per division, for the first day's card.
func _vet_lines() -> Array[String]:
	return camp.roster(state.battle, state.veterans)


## Keeps what the player's counters do, for the campaign's record of each division.
func _tally(e: Dictionary) -> void:
	traces.note(e)
	chronicle.note(state, e)
	if camp == null:
		return
	match e["k"]:
		"move":
			var u := state.unit(e["id"])
			if u and u.side == BattleState.PLAYER and e["took"] != "":
				var d: Dictionary = deeds.get(u.id, {"took": [], "kills": 0})
				var n: String = state.texts.get("shorter", {}).get(e["took"], map.place(e["took"])["name"])
				if not n in d["took"]:
					d["took"].append(n)
				deeds[u.id] = d
		"attack", "storm":
			var a := state.unit(e["id"])
			var o := state.unit(e["target"])
			for pair: Array in [[a, o, e["dead"]], [o, a, e.get("lost", false)]]:
				var who: BattleUnit = pair[0]
				if who and who.side == BattleState.PLAYER and pair[2]:
					var d: Dictionary = deeds.get(who.id, {"took": [], "kills": 0})
					d["kills"] = int(d["kills"]) + 1
					deeds[who.id] = d


# ---- what reconnaissance sees

## What the Japanese mean to do next, as reconnaissance makes it out at the start of the player's turn (BattleAI.intentions,
## which draws no chance): by day up to three thrusts; in the dark only the rough direction of the first one, with no count.
## The arrows stay as seen until the next turn; the plates say anew who of the player's stands at each place.
func _scout() -> void:
	if state.phase != BattleState.Phase.PLAY or not settings.intents or replay != null:
		over.intents = []
	else:
		over.intents_night = state.is_night()
		var all := BattleAI.intentions(state)
		over.intents = all.slice(0, 1) if over.intents_night else all
	hud.intent_line = _intent_line()
	hud.update(_selected(), _mode == "guns")
	over.queue_redraw()


## For the message at the start of a turn; "" when nothing is to be said.
func _scout_line() -> String:
	var l := over.intents
	if l.is_empty():
		return ""
	if over.intents_night:
		return "夜里侦察看不清：日军大概往%s方向（地图上淡红箭头）" % l[0]["place"]
	var t: Dictionary = l[0]
	var more: Array[String] = []
	for x in l.slice(1):
		if x["place"] != t["place"] and not x["place"] in more:
			more.append(x["place"])
	var men := 0
	var n := 0
	for x in l:
		if x["place"] == t["place"]:
			men += int(x["men"])
			n += int(x["n"])
	return "侦察：日军%s，约%d股，兵力约%d%s" % [MapOverlay.intent_words(t), n, men, "；另有日军往" + "、".join(more) if not more.is_empty() else ""]


## The line in the panel.
func _intent_line() -> String:
	if state.phase != BattleState.Phase.PLAY or not settings.intents:
		return ""
	var l := over.intents
	if l.is_empty():
		return "日军意图：侦察没看到要进攻的迹象" if not state.is_night() else "日军意图：夜里看不清，没发现大的动静"
	if over.intents_night:
		return "日军意图：夜里看不清，大概往%s（淡红箭头）" % l[0]["place"]
	var places: Array[String] = []
	for x in l:
		if not x["place"] in places:
			places.append(x["place"])
	return "日军意图：%s%s（红箭头）" % [MapOverlay.intent_words(l[0]), "，还有" + "、".join(places.slice(1)) if places.size() > 1 else ""]
