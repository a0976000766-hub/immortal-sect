extends SceneTree
## v1.1.3：宣告第三句不重疊、面板不裁切填滿、結算獨立、怪物/名牌、HUD 隱藏
var failures := 0
func check(cond: bool, name: String) -> void:
	if cond: print("PASS: ", name)
	else:
		failures += 1
		printerr("FAIL: ", name)
func _init() -> void:
	await process_frame
	var intro := IntroDeclaration.new()
	root.add_child(intro)
	await process_frame
	for i in range(3):
		var s := intro.find_child("DeclarationSentence_%d" % i, true, false) as Label
		check(s != null and s.custom_minimum_size.y >= 220 and s.clip_text, "宣告句%d固定高度裁切" % i)
	intro.reveal_all()
	await process_frame
	var s2 := intro.find_child("DeclarationSentence_2", true, false) as Label
	check(s2.scale.x <= 1.001 and s2.visible_characters == s2.text.length(), "宣告第三句完整不放大重疊")
	intro.finish()
	var world = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	# 面板開啟 HUD 隱藏、關閉恢復
	world._sect_overlay.visible = true
	await process_frame
	var hud_hidden := true
	for c in world._hud_controls:
		if is_instance_valid(c) and (c as Control).visible: hud_hidden = false
	check(hud_hidden and world._open_panels == 1, "面板開啟HUD隱藏")
	var scroll := world._sect_overlay.find_child("PanelScroll", true, false) as ScrollContainer
	check(scroll != null and scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "面板無橫向裁切捲動")
	var sect_label := world._sect_overlay.find_child("SectLabel_hall", true, false) as Label
	if sect_label == null:
		# 取第一個宗門標籤
		for n in world._sect_overlay.find_children("SectLabel_*", "Label", true, false):
			sect_label = n
			break
	check(sect_label != null and sect_label.size_flags_horizontal == Control.SIZE_EXPAND_FILL and sect_label.custom_minimum_size.y >= 80, "宗門列填滿不裁切")
	world._sect_overlay.visible = false
	await process_frame
	var hud_shown := false
	for c in world._hud_controls:
		if is_instance_valid(c) and (c as Control).visible: hud_shown = true
	check(hud_shown and world._open_panels == 0, "面板關閉HUD恢復")
	# 探索按鈕填滿
	var zone_btn: Button = null
	for n in world._explore_overlay.find_children("Zone_*", "Button", true, false):
		zone_btn = n
		break
	check(zone_btn != null and zone_btn.size_flags_horizontal == Control.SIZE_EXPAND_FILL, "探索按鈕填滿")
	# 戰鬥結算獨立區塊、技能隱藏
	world._start_combat("wild")
	await process_frame
	world._battle["finished"] = true
	world._battle["victory"] = true
	world._combat_settlement_ready = true
	world._combat_result_text = "戰鬥勝利！\n修為 +10"
	world._refresh_combat_overlay()
	var settle := world._combat_overlay.find_child("CombatSettlementPanel", true, false) as PanelContainer
	check(settle != null and settle.visible, "結算獨立區塊顯示")
	var skill_visible := false
	for n in world._combat_overlay.find_children("Skill_*", "Button", true, false):
		if (n as Button).visible: skill_visible = true
	check(not skill_visible, "結算時技能按鈕隱藏不重疊")
	var enemy_label := world._enemy_node.find_child("EnemyNameLabel", true, false) as Label3D
	check(enemy_label != null and enemy_label.pixel_size >= 0.007, "怪物名牌放大")
	var player_label := world.player.find_child("NameLabel", true, false) as Label3D
	check(player_label != null and player_label.pixel_size <= 0.004, "角色名牌縮小")
	print("FAILURES=", failures)
	quit(1 if failures > 0 else 0)
