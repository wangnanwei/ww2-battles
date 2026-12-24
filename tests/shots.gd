extends SceneTree
## Opens the real scene, drives it with real input events and saves pictures to user://shots or the folder in SHOTS.

func _init() -> void:
	_run.call_deferred()


func _wait(s: Node) -> void:
	for i in 400:
		await process_frame
		if i > 6 and not s.ground.is_loading():
			break
	await process_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + n + ".png")


func _mouse(at: Vector2, button: int, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = at
	e.global_position = at
	e.button_index = button
	e.pressed = down
	root.push_input(e, true)


func _run() -> void:
	var s: Node = load("res://scenes/battle_map.tscn").instantiate()
	root.add_child(s)
	await _wait(s)
	await _shot("1_start")
	s.cam.set_view(Vector2.ZERO, 0.0)
	await _wait(s)
	await _shot("1_all")
	for id in ["hq", "huishan", "bazi", "gongda", "hujiang", "north", "izumo", "jiangwan"]:
		s.cam.set_view(s.map.place(id)["pos"] + Vector2(230, 0), 0.8 if id in ["huishan", "hq", "north"] else 0.5)
		s.over.picked = s.map.place(id)["cell"]
		s._describe(s.over.picked)
		await _wait(s)
		await _shot("2_" + id)
	# wheel zoom, drag, click: checked by value
	var z0: float = s.cam.zoom.x
	var under: Vector2 = s.cam.visible_rect().position + Vector2(400, 400) / z0
	_mouse(Vector2(400, 400), MOUSE_BUTTON_WHEEL_UP, true)
	await process_frame
	var under2: Vector2 = s.cam.visible_rect().position + Vector2(400, 400) / s.cam.zoom.x
	print("滚轮放大 ", z0, " -> ", s.cam.zoom.x, "，鼠标下的点移动了 ", under.distance_to(under2))
	var p0: Vector2 = s.cam.position
	_mouse(Vector2(600, 500), MOUSE_BUTTON_LEFT, true)
	var m := InputEventMouseMotion.new()
	m.position = Vector2(500, 450)
	m.relative = Vector2(-100, -50)
	root.push_input(m, true)
	_mouse(Vector2(500, 450), MOUSE_BUTTON_LEFT, false)
	await process_frame
	print("拖动后画面移动 ", (s.cam.position - p0) * s.cam.zoom.x)
	_mouse(Vector2(700, 500), MOUSE_BUTTON_LEFT, true)
	_mouse(Vector2(700, 500), MOUSE_BUTTON_LEFT, false)
	await process_frame
	print("点击选中 ", s.over.picked, "，应为 ", s.map.cell_at(s.cam.visible_rect().position + Vector2(700, 500) / s.cam.zoom.x))
	quit()
