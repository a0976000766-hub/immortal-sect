extends SceneTree
## v1.2.0 軌跡風戰鬥畫面：頭像卡/敵人資訊弱點/行動順序/技能輪盤/圈選環
var failures := 0
func check(cond: bool, name: String) -> void:
	if cond:
		print("PASS: ", name)
	else:
		failures += 1
		printerr("FAIL: ", name)
func _init() -> void:
	await process_frame
	var world = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	# 給主角一隻出戰靈獸，驗證靈獸卡與行動順序
	InventoryManager.add_pet(world.character, "thunder_wolf")
	world._start_combat("wild")
	await process_frame
	var ov = world._combat_overlay
	check(ov.visible, "戰鬥層開啟")
	check(ov.find_child("EnemyInfoPanel", true, false) != null, "頂部敵人資訊面板")
	var ename := ov.find_child("EnemyInfoName", true, false) as Label
	check(ename != null and ename.text.contains("荒原野狼"), "敵人名稱顯示")
	var weak := ov.find_child("EnemyWeaknessLabel", true, false) as Label
	check(weak != null and weak.text.contains("弱點") and weak.text.contains("火"), "敵人弱點顯示")
	var ehp := ov.find_child("EnemyHpBar", true, false) as ProgressBar
	check(ehp != null and ehp.max_value > 0 and ehp.value == ehp.max_value, "敵人HP條")
	var pcard := ov.find_child("PlayerCard", true, false) as PanelContainer
	check(pcard != null and pcard.find_child("CardAvatar", true, false) != null, "主角頭像卡")
	var php := pcard.find_child("CardHpText", true, false) as Label
	check(php != null and php.text.contains("氣血"), "主角卡氣血數字")
	var pmp := pcard.find_child("CardMpText", true, false) as Label
	check(pmp != null and pmp.text.contains("靈力"), "主角卡靈力數字")
	var pet_card := ov.find_child("PetCard", true, false) as PanelContainer
	check(pet_card != null and pet_card.visible, "靈獸頭像卡顯示")
	var turn_box := ov.find_child("TurnOrderBox", true, false) as VBoxContainer
	check(turn_box != null, "左側行動順序列")
	check(turn_box.get_child_count() - 1 == 3, "行動順序三頭像（主角/靈獸/敵人）")
	var wheel := ov.find_child("CombatWheel", true, false) as Control
	check(wheel != null and wheel.visible, "右下技能輪盤")
	for bn in ["AttackButton", "SkillWheelButton", "ItemWheelButton", "CaptureBtn", "FleeButton"]:
		var b := ov.find_child(bn, true, false) as Button
		check(b != null and b.custom_minimum_size.x >= 150 and b.custom_minimum_size.x == b.custom_minimum_size.y, "輪盤圓鈕 " + bn)
	var skill_menu := ov.find_child("SkillMenu", true, false) as PanelContainer
	check(skill_menu != null and not skill_menu.visible, "技能子選單預設隱藏")
	world._toggle_combat_menu("SkillMenu")
	check(skill_menu.visible, "技能子選單開啟")
	check(ov.find_child("Skill_fireball", true, false) != null, "技能按鈕在子選單")
	world._toggle_combat_menu("ItemMenu")
	var item_menu := ov.find_child("ItemMenu", true, false) as PanelContainer
	check(item_menu.visible and not skill_menu.visible, "道具子選單互斥開啟")
	world._hide_combat_menus()
	check(not item_menu.visible, "子選單關閉")
	check(world._enemy_node.find_child("EnemyTargetRing", false, false) != null, "敵人地面圈選環")
	check(world.player.find_child("PlayerTargetRing", false, false) != null, "主角地面圈選環")
	check(world._pet_node != null and world._pet_node.find_child("PetTargetRing", false, false) != null, "靈獸地面圈選環")
	# 結算時輪盤隱藏、結算面板顯示
	world._battle["finished"] = true
	world._battle["victory"] = true
	world._combat_settlement_ready = true
	world._combat_result_text = "戰鬥勝利！"
	world._refresh_combat_overlay()
	check(not wheel.visible, "結算時輪盤隱藏")
	var settle := ov.find_child("CombatSettlementPanel", true, false) as PanelContainer
	check(settle != null and settle.visible, "結算面板顯示")
	print("FAILURES=", failures)
	quit(1 if failures > 0 else 0)
