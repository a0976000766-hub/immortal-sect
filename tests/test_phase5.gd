extends SceneTree
## Phase 5 測試：種族差異/血脈/魔化反噬/天賦 + 細節修正回歸

var failures := 0

func check(cond: bool, name: String) -> void:
	if cond: print("PASS: ", name)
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
	rng.seed = 5
	# 人族中後期效率提升（資料表）
	var human := CharacterData.generate(rng, "human", "正派")
	human["talents"] = []
	check(is_equal_approx(RaceTraitManager.human_late_bonus(human), 1.0), "人族前期無額外加成")
	human["realm_index"] = 8; human["realm"] = "大乘"
	check(RaceTraitManager.human_late_bonus(human) > 1.4, "人族後期悟道加成")
	check(CultivationManager.race_multiplier(human) > 1.4, "人族高階基礎效率最高")
	# 妖族血脈階段/門檻/外觀
	var beast := CharacterData.generate(rng, "demon_beast", "正派")
	beast["talents"] = []
	check(str(RaceTraitManager.bloodline_stage(beast).get("name", "")) == "幼獸血脈", "妖族初始血脈")
	beast["realm_index"] = 4; beast["realm"] = "元嬰"
	check(str(RaceTraitManager.bloodline_stage(beast).get("name", "")) == "王族血脈", "妖族元嬰血脈蛻變")
	check(RaceTraitManager.bloodline_multiplier(beast) > 1.1, "血脈效率加成")
	var ch := ChibiCharacter.new()
	root.add_child(ch)
	ch.build(beast)
	check(_count_named(ch, "BloodlineMark") == 1, "血脈靈紋外觀")
	check(_count_named(ch, "BloodlineTailL") == 1 and _count_named(ch, "BloodlineTailR") == 1, "血脈多尾外觀")
	var labels := ch.find_children("NameLabel", "Label3D", true, false)
	var label := labels[0] as Label3D if labels.size() > 0 else null
	check(label != null and label.font_size >= 64 and label.outline_size >= 10, "名牌描邊適中不遮擋")
	ch.queue_free()
	# 魔族魔化/冷卻/反噬
	var demon := CharacterData.generate(rng, "demon", "邪派")
	demon["talents"] = []
	demon["cultivation"] = 80.0
	check(RaceTraitManager.activate_demonization(demon).get("ok", false), "魔族可魔化")
	check(RaceTraitManager.is_demonized(demon), "魔化狀態")
	check(RaceTraitManager.demonization_multiplier(demon) > 1.5, "魔化效率提升")
	check(not RaceTraitManager.activate_demonization(demon).get("ok", true), "魔化中不可重複啟動")
	var ch2 := ChibiCharacter.new()
	root.add_child(ch2)
	ch2.build(demon)
	check(_count_named(ch2, "DemonAura") == 1, "魔化外觀魔氣環")
	ch2.queue_free()
	var before := float(demon["cultivation"])
	var ev := RaceTraitManager.tick(demon, 31.0)
	check(bool(ev.get("backlash", false)), "魔化結束反噬事件")
	check(float(demon["cultivation"]) < before, "反噬損失修為")
	check(RaceTraitManager.demonization_multiplier(demon) < 1.0, "反噬效率下降")
	check(not RaceTraitManager.activate_demonization(demon).get("ok", true), "冷卻中不可魔化")
	RaceTraitManager.tick(demon, 100.0)
	check(RaceTraitManager.activate_demonization(demon).get("ok", false), "冷卻結束可再魔化")
	check(not RaceTraitManager.activate_demonization(human).get("ok", true), "非魔族不可魔化")
	# 天賦效果與天劫倍率
	var talented := CharacterData.generate(rng, "human", "正派")
	talented["talents"] = ["悟性超群"]
	check(RaceTraitManager.talent_multiplier(talented) > 1.05, "天賦效率效果")
	check(is_equal_approx(GameTables.race_tribulation_multiplier("human"), 1.0), "人族天劫倍率")
	check(is_equal_approx(GameTables.race_tribulation_multiplier("demon_beast"), 1.35), "妖族天劫倍率")
	check(is_equal_approx(GameTables.race_tribulation_multiplier("demon"), 1.5), "魔族天劫倍率")
	# 搖桿長壓門檻：0.5秒不觸發、移動取消、靜止0.9秒才觸發
	var joy := SectJoystick.new()
	root.add_child(joy)
	await process_frame
	var center := joy.center()
	var touch := InputEventScreenTouch.new()
	touch.index = 0; touch.pressed = true; touch.position = center
	joy._input(touch)
	joy._process(0.5)
	check(not joy.move_mode, "長壓0.5秒不誤觸移動模式")
	var drag := InputEventScreenDrag.new()
	drag.index = 0; drag.position = center + Vector2(60, 0); drag.relative = Vector2(60, 0)
	joy._input(drag)
	joy._process(1.0)
	check(not joy.move_mode, "拖曳移動取消長壓")
	var release := InputEventScreenTouch.new()
	release.index = 0; release.pressed = false; release.position = drag.position
	joy._input(release)
	touch.position = joy.center()
	joy._input(touch)
	joy._process(0.95)
	check(not joy.move_mode, "中心靜止0.95秒仍不誤觸（需1.2秒）")
	joy._process(0.35)
	check(joy.move_mode, "中心靜止1.2秒進入移動模式")
	joy.queue_free()
	# 世界細節：角色放大/修為條/天空/種族HUD/相機抬高
	GameState.current_character = CharacterData.generate(rng, "demon", "邪派")
	GameState.current_slot = 0
	var world = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	check(world.player.scale.x >= 1.65, "角色放大")
	check(world._bar.custom_minimum_size.y >= 56.0, "修為條加高")
	check(world._bar.has_theme_stylebox_override("fill"), "修為條亮色樣式")
	check(world._race_label != null and world._race_label.text.contains("魔族"), "HUD種族狀態")
	check(world._demonize_btn != null and world._demonize_btn.visible, "魔族魔化按鈕")
	world.character["calendar"]["hour"] = 12.0
	world._apply_day_night()
	check(world._sky_mat.sky_top_color.b > 0.85 and world._sky_mat.sky_top_color.r < 0.15, "白天藍天")
	# 相機目標落入大殿阻擋圈時抬高至屋頂上方
	world.player.position = Vector3(0, 0.12, -24)
	world.cam_yaw = 0.0
	world.cam_pitch = 0.25
	world.cam_dist_mult = 1.0
	world._update_camera(1.0)
	check(world.camera.position.z > -24.0 or world.camera.position.y > 8.0, "相機避穿屋頂縮距/抬高 (y=%.1f z=%.1f)" % [world.camera.position.y, world.camera.position.z])
	print("RESULT: ", "ALL PASS" if failures == 0 else str(failures) + " FAILURES")
	quit(1 if failures > 0 else 0)
