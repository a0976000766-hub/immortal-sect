extends SceneTree
## Phase 2 測試：三族外觀差異 / 搖桿觸控 / 世界場景移動 / 相機跟隨

var failures := 0

func check(cond: bool, name: String) -> void:
	if cond:
		print("PASS: ", name)
	else:
		failures += 1
		printerr("FAIL: ", name)

func _count_named(root: Node, node_name: String) -> int:
	var n := 1 if root.name == node_name else 0
	for c in root.get_children():
		n += _count_named(c, node_name)
	return n

func _init() -> void:
	await process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# 三族特徵
	var expect := {"human": ["EarL", 0], "demon_beast": ["EarL", 1], "demon": ["HornL", 1]}
	for race in expect:
		var c := CharacterData.generate(rng, race, "正派")
		var ch := ChibiCharacter.new()
		root.add_child(ch)
		ch.build(c)
		check(_count_named(ch, expect[race][0]) == expect[race][1], race + " 特徵 " + expect[race][0])
		check(_count_named(ch, "Weapon") == 1, race + " 武器")
		check(_count_named(ch, "AuraRing") == 1, race + " 光環")
		check(_count_named(ch, "AuraParticles") == 1, race + " 光環粒子")
		check(_count_named(ch, "NameLabel") == 1, race + " 名牌")
		if race == "demon_beast":
			check(_count_named(ch, "Tail") == 1, "妖族尾巴")
		if race == "demon":
			check(_count_named(ch, "WingL") == 1 and _count_named(ch, "WingR") == 1, "魔族翅膀")
			check(_count_named(ch, "DemonMark") == 1, "魔族額印")
		ch.queue_free()
	await process_frame

	# 搖桿觸控模擬
	var joy := SectJoystick.new()
	root.add_child(joy)
	await process_frame
	check(joy.mouse_filter == Control.MOUSE_FILTER_IGNORE, "搖桿 mouse_filter IGNORE")
	var center := joy.center()
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.pressed = true
	touch.position = center + Vector2(80, 0)
	joy._input(touch)
	check(joy.vector.x > 0.5, "搖桿觸控產生向量 (%.2f)" % joy.vector.x)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = center + Vector2(0, -90)
	drag.relative = Vector2(-80, -90)
	joy._input(drag)
	check(joy.vector.y < -0.5, "搖桿拖曳改變方向")
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.pressed = false
	release.position = drag.position
	joy._input(release)
	check(joy.vector == Vector2.ZERO, "搖桿放開歸零")
	joy.queue_free()

	# 世界場景 + 移動 + 相機
	var c2 := CharacterData.generate(rng, "demon_beast", "正派")
	GameState.current_character = c2
	var world = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	check(world.player != null, "世界玩家存在")
	check(world.camera != null, "相機存在")
	check(world.joystick != null, "世界搖桿存在")
	var start: Vector3 = world.player.position
	for i in range(30):
		world.apply_move(Vector2(0, -1), 1.0 / 30.0)
	check(world.player.position.z < start.z - 3.0, "角色向前移動 (%.1f -> %.1f)" % [start.z, world.player.position.z])
	check(world.player.move_speed > 0.0, "走路動畫速度")
	world.apply_move(Vector2.ZERO, 0.016)
	check(world.player.move_speed == 0.0, "停止待機")
	# 邊界
	for i in range(300):
		world.apply_move(Vector2(1, 0), 1.0 / 30.0)
	check(Vector2(world.player.position.x, world.player.position.z).length() <= 16.6, "廣場邊界")
	world._update_camera(0.5)
	check(world.camera.position.distance_to(world.player.position) > 5.0, "相機跟隨距離")

	print("RESULT: ", "ALL PASS" if failures == 0 else str(failures) + " FAILURES")
	quit(1 if failures > 0 else 0)
