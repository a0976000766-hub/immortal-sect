extends SceneTree
## 影片異常修正：戰鬥結算/面板標題關閉/宣告逐字/存檔槽卡片

var failures := 0

func check(cond: bool, name: String) -> void:
	if cond: print("PASS: ", name)
	else:
		failures += 1
		printerr("FAIL: ", name)

func _init() -> void:
	await process_frame
	# 宣告：全文一次排版，只以 visible_characters 逐字顯示，不重排閃爍
	var intro := IntroDeclaration.new()
	root.add_child(intro)
	await process_frame
	var dlabel := intro.find_child("DeclarationText", true, false) as Label
	check(dlabel != null and dlabel.text == IntroDeclaration.declaration_text(), "宣告全文預先排版")
	check(dlabel.visible_characters >= 0 and dlabel.visible_characters < dlabel.text.length(), "宣告逐字顯示中")
	check(intro.find_child("IntroCloud", true, false) != null, "宣告雲霧流動")
	check(intro.find_child("IntroLightning", true, false) != null, "宣告雷電閃爍")
	check(intro.find_child("IntroPetal", true, false) != null and intro.find_child("IntroLightParticle", true, false) != null, "宣告櫻花光粒")
	check(intro.find_child("MountainSectSilhouette", true, false) != null, "宣告遠山宗門剪影")
	check(intro.find_child("DeclarationScroll", true, false) != null, "宣告卷軸")
	check(intro.find_child("KeywordCloseup", true, false) != null, "逆天改命特寫")
	check(intro.find_child("DeclarationSentence_0", true, false) != null, "宣告逐句淡入")
	var full := IntroDeclaration.declaration_text()
	check(IntroDeclaration.char_interval(full, full.find("，") + 1) > 0.25, "標點停頓")
	check(IntroDeclaration.char_interval(full, full.find("逆天改命")) > 0.15, "關鍵詞慢速")
	check(IntroDeclaration.char_interval(full, full.find("\n") + 1) > 0.7, "句間呼吸停頓")
	var before_text := dlabel.text
	for i in range(30):
		intro._process(0.12)
	check(dlabel.text == before_text and dlabel.visible_characters > 0, "宣告逐字不改文字排版")
	check(intro._keyword_shown, "逆天改命特寫已觸發")
	intro.finish()

	# 存檔槽：大卡片與大字
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	main.show_slots()
	await process_frame
	var card := main.find_child("SaveSlotCard_0", true, false) as PanelContainer
	var heading := main.find_child("SaveSlotHeading_0", true, false) as Label
	var detail := main.find_child("SaveSlotDetail_0", true, false) as Label
	check(card != null and card.custom_minimum_size.y >= 170, "存檔槽面板卡片")
	check(heading != null and heading.get_theme_font_size("font_size") >= 36, "存檔槽標題放大")
	check(detail != null and detail.get_theme_font_size("font_size") >= 28 and detail.text != "", "存檔槽詳情放大")

	# 世界面板：固定標題列、關閉在畫面內；背包標題不被 HUD 遮
	var world_scene: PackedScene = load("res://scenes/world.tscn")
	var world = world_scene.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._refresh_inventory_overlay()
	world._inventory_overlay.visible = true
	await process_frame
	var inv_title := world._inventory_overlay.find_child("PanelTitle", true, false) as Label
	var inv_close := world._inventory_overlay.find_child("PanelCloseButton", true, false) as Button
	check(inv_title != null and inv_title.text == "背包・裝備・靈獸", "背包面板標題存在")
	check(inv_title.global_position.y >= 0 and inv_title.global_position.y < 160, "背包標題在安全區")
	check(inv_close != null and inv_close.global_position.y >= 0 and inv_close.global_position.y < 160, "背包關閉按鈕可見")
	check(world._inventory_overlay.z_index >= 200, "面板層級高於HUD")
	world._inventory_overlay.visible = false
	# 每個面板：入口開啟 -> 關閉鈕關閉 -> 入口再開 -> 點背景關閉 -> 入口切換關閉
	var panels := [
		["背包", "InventoryEntryButton", world._inventory_overlay],
		["建設", "SectEntryButton", world._sect_overlay],
		["探索", "ExploreEntryButton", world._explore_overlay],
	]
	for spec in panels:
		var entry := world.find_child(spec[1], true, false) as Button
		var panel := spec[2] as PanelContainer
		entry.pressed.emit()
		await process_frame
		check(panel.visible, spec[0] + "入口開啟")
		var close_btn := panel.find_child("PanelCloseButton", true, false) as Button
		check(close_btn != null and not close_btn.disabled and close_btn.global_position.y >= 0, spec[0] + "關閉鈕可點不被遮")
		close_btn.pressed.emit()
		check(not panel.visible, spec[0] + "關閉鈕關閉")
		entry.pressed.emit()
		await process_frame
		var dim := world.find_child("PanelDim_" + (panel.find_child("PanelTitle", true, false) as Label).text, true, false) as ColorRect
		check(dim != null and dim.visible, spec[0] + "背景遮罩")
		var click := InputEventMouseButton.new()
		click.pressed = true
		dim.gui_input.emit(click)
		check(not panel.visible, spec[0] + "點背景關閉")
		entry.pressed.emit()
		await process_frame
		entry.pressed.emit()
		check(not panel.visible, spec[0] + "再次點入口關閉")

	# 戰鬥勝利結算：技能/道具/捕捉/逃離停用，顯示結算+關閉/再戰
	world.character["realm_index"] = 3
	world._start_combat("wild")
	await process_frame
	var combat_close := world._combat_overlay.find_child("PanelCloseButton", true, false) as Button
	check(combat_close != null and not combat_close.disabled and combat_close.global_position.y >= 0 and combat_close.global_position.y < root.get_visible_rect().size.y, "戰鬥關閉按鈕可點不被遮")
	check(world.combat_anim_state == "confrontation", "戰鬥3D對峙")
	check(world.find_child("CombatPet", true, false) != null or InventoryManager.active_pet(world.character).is_empty(), "靈獸助戰模型")
	world._battle["enemy_hp"] = 1
	world._combat_skill("sword_qi")
	await process_frame
	check(world.combat_animating, "戰鬥動畫播放中")
	var early_result := world._combat_overlay.find_child("CombatResult", true, false) as Label
	check(not early_result.visible, "動畫播完前不顯示結算")
	var guard := 0
	while world.combat_animating and guard < 600:
		await process_frame
		guard += 1
	check(not world.combat_animating and world.combat_anim_state == "settlement", "動畫後結算")
	check("player_attack" in world.combat_anim_history and "hit_reaction" in world.combat_anim_history, "攻擊衝刺與受擊動畫")
	check("enemy_death" in world.combat_anim_history and "victory_celebration" in world.combat_anim_history, "怪物消散與勝利慶祝")
	check(world._battle.get("finished", false) and world._battle.get("victory", false), "戰鬥勝利結束")
	var result := world._combat_overlay.find_child("CombatResult", true, false) as Label
	var settle := world._combat_overlay.find_child("CombatSettlementRow", true, false) as HBoxContainer
	check(result != null and result.visible and "戰鬥勝利" in result.text, "勝利結算顯示")
	check(settle != null and settle.visible, "結算操作列顯示")
	check(world._combat_overlay.find_child("CombatCloseButton", true, false) != null, "結算關閉按鈕")
	check(world._combat_overlay.find_child("CombatRematchButton", true, false) != null, "結算再戰按鈕")
	var all_disabled := true
	for skill in CombatManager.skills():
		var b := world._combat_overlay.find_child("Skill_" + str(skill["id"]), true, false) as Button
		if b == null or not b.disabled: all_disabled = false
	for item in InventoryManager.item_catalog():
		var b := world._combat_overlay.find_child("Item_" + str(item["id"]), true, false) as Button
		if b == null or not b.disabled: all_disabled = false
	var cap := world._combat_overlay.find_child("CaptureBtn", true, false) as Button
	var flee := world._combat_overlay.find_child("FleeButton", true, false) as Button
	check(all_disabled and cap.disabled and flee.disabled, "勝利後技能道具捕捉逃離全停用")
	var log_size: int = world._battle.get("log", []).size()
	world._combat_skill("sword_qi")
	world._combat_item("heal_pill")
	check(world._battle.get("log", []).size() == log_size, "結算後點擊不觸發戰鬥")
	world._close_combat_settlement()
	check(not world._combat_overlay.visible and world._battle.is_empty(), "關閉結算面板")
	world._start_combat("wild")
	world._battle["enemy_hp"] = 1
	world._combat_skill("sword_qi")
	guard = 0
	while world.combat_animating and guard < 600:
		await process_frame
		guard += 1
	world._combat_rematch()
	await process_frame
	check(world._combat_overlay.visible and not world._battle.get("finished", true), "再戰開始新戰鬥")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
