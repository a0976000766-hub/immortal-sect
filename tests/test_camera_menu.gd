extends SceneTree
## 相機旋轉 + 移動方向換算 + 菜單版本測試

var failures := 0

func check(cond: bool, name: String) -> void:
	if cond: print("PASS: ", name)
	else:
		failures += 1
		printerr("FAIL: ", name)

func approx(a: Vector2, b: Vector2) -> bool:
	return a.distance_to(b) < 0.01

func _init() -> void:
	await process_frame
	var world = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	# yaw=0：上=北(-z)、右=東(+x)（與舊行為一致）
	world.cam_yaw = 0.0
	check(approx(world.camera_relative_direction(Vector2(0, -1)), Vector2(0, -1)), "yaw0 上=北")
	check(approx(world.camera_relative_direction(Vector2(1, 0)), Vector2(1, 0)), "yaw0 右=東")
	# yaw=90度（相機移到東側看西）：上=西、右=北
	world.cam_yaw = PI / 2.0
	check(approx(world.camera_relative_direction(Vector2(0, -1)), Vector2(-1, 0)), "yaw90 上=西")
	check(approx(world.camera_relative_direction(Vector2(1, 0)), Vector2(0, -1)), "yaw90 右=北")
	# yaw=180：上=南
	world.cam_yaw = PI
	check(approx(world.camera_relative_direction(Vector2(0, -1)), Vector2(0, 1)), "yaw180 上=南")
	# 旋轉夾角與 pitch 限制
	world.cam_yaw = 0.0
	world.rotate_camera(0.5, 10.0)
	check(absf(world.cam_yaw - 0.5) < 0.001 and world.cam_pitch <= 1.15, "pitch 上限")
	world.rotate_camera(0.0, -10.0)
	check(world.cam_pitch >= 0.25, "pitch 下限")
	# 旋轉後實際移動：yaw90 按上應往 -x 移動
	world.cam_yaw = PI / 2.0
	world.player.position = Vector3(0, 0.12, 4)
	world.apply_move(Vector2(0, -1), 0.5)
	check(world.player.position.x < -1.0 and absf(world.player.position.z - 4.0) < 0.6, "旋轉後移動方向正確")
	# 右半螢幕拖曳旋轉（模擬觸控事件）
	world.cam_yaw = 0.0
	var vp: Vector2 = world.get_viewport().get_visible_rect().size
	var touch := InputEventScreenTouch.new()
	touch.index = 3
	touch.pressed = true
	touch.position = Vector2(vp.x * 0.8, vp.y * 0.5)
	world._unhandled_input(touch)
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.position = touch.position + Vector2(-120, 0)
	drag.relative = Vector2(-120, 0)
	world._unhandled_input(drag)
	check(absf(world.cam_yaw) > 0.3, "右半拖曳旋轉 yaw")
	# 左半觸控不旋轉（留給搖桿）
	world.cam_yaw = 0.0
	var touch2 := InputEventScreenTouch.new()
	touch2.index = 4
	touch2.pressed = true
	touch2.position = Vector2(vp.x * 0.2, vp.y * 0.5)
	world._unhandled_input(touch2)
	var drag2 := InputEventScreenDrag.new()
	drag2.index = 4
	drag2.position = touch2.position + Vector2(-120, 0)
	drag2.relative = Vector2(-120, 0)
	world._unhandled_input(drag2)
	check(absf(world.cam_yaw) < 0.001, "左半拖曳不旋轉")
	world.queue_free()
	await process_frame
	# 菜單：版本號 + 背景 + 內容存在
	var menu = load("res://scenes/main.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	var texts: Array = []
	for n in menu.find_children("*", "Label", true, false):
		texts.append((n as Label).text)
	check(texts.any(func(t): return str(t).contains("版本 v")), "菜單版本號顯示")
	check(menu.find_children("*", "SubViewportContainer", true, false).size() >= 1, "角色展示存在")
	check(menu.get_child(0) is MenuBackground, "背景節點存在")
	if failures == 0:
		print("ALL PASS")
	else:
		printerr("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
