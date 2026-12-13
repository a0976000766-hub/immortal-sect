extends SceneTree
## Phase 9 測試：開頭宣告/技能冷卻/裝備品質詞綴穿戴/丹藥符籙/靈獸捕捉培養/怪物BOSS勝負獎勵/存檔

var failures := 0

func check(cond: bool, name: String) -> void:
	if cond: print("PASS: ", name)
	else:
		failures += 1
		printerr("FAIL: ", name)

func _init() -> void:
	await process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	# 開頭宣告文字與開關
	var text := IntroDeclaration.declaration_text()
	check("逆天改命" in text and "唯爭渡而已" in text, "宣告文字完整")
	IntroDeclaration.set_intro_enabled(false)
	check(not IntroDeclaration.intro_enabled(), "宣告可關閉")
	IntroDeclaration.set_intro_enabled(true)
	check(IntroDeclaration.intro_enabled(), "宣告可開啟")
	var intro := IntroDeclaration.new()
	root.add_child(intro)
	await process_frame
	intro.reveal_all()
	var label := intro.find_child("DeclarationText", true, false) as Label
	check(label != null and label.text == text, "宣告逐字後全文顯示")
	check(intro.find_child("SkipButton", true, false) != null, "宣告可跳過按鈕")
	var finished := [false]
	intro.finished.connect(func() -> void: finished[0] = true)
	intro.finish()
	check(finished[0], "宣告跳過結束")

	var c := CharacterData.generate(rng, "human", "正派")
	CombatManager.ensure_fields(c)
	# 初始裝備與道具
	check(not InventoryManager.ensure_fields(c)["equipped"].is_empty(), "初始穿戴裝備")
	check(InventoryManager.item_count(c, "heal_pill") == 3, "初始回春丹")
	var s0 := CombatManager.stats(c)
	check(int(s0["attack"]) > 18 and int(s0["defense"]) > 6, "裝備提升攻防")
	# 裝備品質詞綴與穿戴
	var eq := InventoryManager.make_equipment("spirit_sword", "仙器",
		[{"name": "破軍", "stat": "attack", "value": 10}])
	check(int(eq["attack"]) > 40, "仙器品質倍率+詞綴")
	var rolled := InventoryManager.roll_equipment(c, rng)
	check(rolled.has("quality") and InventoryManager.ensure_fields(c)["equipment_bag"].size() == 1, "掉落裝備入背包")
	var atk_before := int(CombatManager.stats(c)["attack"])
	var er := InventoryManager.equip(c, int(rolled["uid"]))
	check(er.get("ok", false), "穿戴背包裝備")
	check(InventoryManager.ensure_fields(c)["equipped"].has(str(rolled["slot"])), "穿戴欄位更新")
	# 技能：未習得/冷卻/靈力
	var battle := CombatManager.start_battle(c, "wild", rng)
	check(battle.get("ok", false) and int(battle["enemy_hp"]) > 0, "開始戰鬥遭遇怪物")
	check(not CombatManager.use_skill(c, battle, "thunder", rng).get("ok", true), "境界不足未習得雷霆咒")
	var hp_before := int(battle["enemy_hp"])
	var r1 := CombatManager.use_skill(c, battle, "fireball", rng)
	check(r1.get("ok", false) and int(battle["enemy_hp"]) < hp_before, "火球術造成傷害")
	check(not CombatManager.use_skill(c, battle, "fireball", rng).get("ok", true), "技能冷卻中不可用")
	# 丹藥與符籙
	battle["player_hp"] = 10
	var r2 := CombatManager.use_item(c, battle, "heal_pill", rng)
	check(r2.get("ok", false) and int(battle["player_hp"]) > 10, "回春丹恢復氣血")
	check(InventoryManager.item_count(c, "heal_pill") == 2, "丹藥消耗")
	var ehp := int(battle["enemy_hp"])
	var r3 := CombatManager.use_item(c, battle, "fire_talisman", rng)
	check(r3.get("ok", false), "烈火符使用")
	# 捕捉靈獸：壓低血量成功率提升，種子搜尋成功案例
	var fresh := CombatManager.start_battle(c, "wild", rng)
	var chance_full := CombatManager.capture_chance(c, fresh)
	fresh["enemy_hp"] = 1
	check(CombatManager.capture_chance(c, fresh) > chance_full, "低血量捕捉率提升")
	var captured := false
	for i in range(30):
		var b2 := CombatManager.start_battle(c, "wild", rng)
		b2["enemy_hp"] = 1
		var cr := CombatManager.capture(c, b2, rng, true)
		if b2.get("captured", false):
			captured = true
			break
		InventoryManager.add_item(c, "capture_talisman", 1)
	check(captured and not InventoryManager.active_pet(c).is_empty(), "捕捉靈獸並出戰")
	# 靈獸餵養升級
	SectManager.add_resource(c, "靈草", 100)
	var pet_idx := int(InventoryManager.ensure_fields(c)["active_pet"])
	var lv_before := int(InventoryManager.active_pet(c)["level"])
	for i in range(3):
		InventoryManager.feed_pet(c, pet_idx)
	check(int(InventoryManager.active_pet(c)["level"]) > lv_before, "餵養靈獸升級")
	# 戰鬥勝利獎勵
	c["realm_index"] = 3
	c["cultivation"] = 0.0
	var b3 := CombatManager.start_battle(c, "wild", rng)
	b3["enemy_hp"] = 1
	var stones_before := SectManager.resource(c, "靈石")
	var wr := CombatManager.use_skill(c, b3, "sword_qi", rng)
	check(wr.get("ok", false) and b3.get("finished", false) and b3.get("victory", false), "戰鬥勝利")
	check(SectManager.resource(c, "靈石") > stones_before and float(c["cultivation"]) > 0.0, "勝利獎勵資源修為")
	# BOSS 戰鬥
	var bb := CombatManager.start_battle(c, "boss", rng)
	check(bool(bb["monster"].get("boss", false)) and int(bb["enemy_max_hp"]) > 500, "世界BOSS戰鬥")
	bb["enemy_hp"] = 1
	CombatManager.use_skill(c, bb, "sword_qi", rng)
	check(bb.get("victory", false) and ExplorationManager.ensure_fields(c)["boss_defeated"] >= 1, "擊敗BOSS記錄")
	check(ReincarnationManager.material_count(c, "忘川水") >= 2, "BOSS掉落輪迴材料")
	# 戰敗不死亡、損失修為
	c["cultivation"] = 1000.0
	var b4 := CombatManager.start_battle(c, "boss", rng)
	b4["player_hp"] = 1
	b4["enemy_attack"] = 9999
	CombatManager.use_skill(c, b4, "sword_qi", rng)
	check(b4.get("finished", false) and not b4.get("victory", true), "戰鬥失敗")
	check(not DeathManager.is_dead(c) and float(c["cultivation"]) < 1000.0, "戰敗不死亡損失修為")
	# 逃離
	var b5 := CombatManager.start_battle(c, "wild", rng)
	check(CombatManager.flee(c, b5).get("ok", false) and b5.get("fled", false), "逃離戰鬥")
	# 存檔保存背包裝備寵物戰績
	SaveManager.save_character(1, c)
	var loaded := SaveManager.load_character(1)
	check(not InventoryManager.active_pet(loaded).is_empty(), "存檔保存靈獸")
	check(int(loaded["combat"].get("wins", 0)) >= 2, "存檔保存戰績")
	check(not InventoryManager.ensure_fields(loaded)["equipped"].is_empty(), "存檔保存裝備")
	# 世界場景戰鬥/背包面板與主選單宣告存在
	var world_scene: PackedScene = load("res://scenes/world.tscn")
	var world = world_scene.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._start_combat("wild")
	check(world._combat_overlay.visible and not world._battle.is_empty(), "世界戰鬥面板開啟")
	check(world.find_child("Skill_fireball", true, false) != null, "技能按鈕存在")
	world._refresh_inventory_overlay()
	check(world.find_child("InventoryInfo", true, false) != null, "背包面板存在")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	check(main.find_child("IntroDeclaration", true, false) != null, "主選單前播放宣告")
	# 紙娃娃：穿戴外觀節點變化/品質特效/卸下恢復
	var doll_c := CharacterData.generate(rng, "human", "正派")
	CombatManager.ensure_fields(doll_c)
	var doll := ChibiCharacter.new()
	root.add_child(doll)
	doll.build(doll_c)
	await process_frame
	check(doll.find_child("Weapon_wood_sword", true, false) != null, "紙娃娃初始武器外觀")
	check(doll.find_child("Headgear_cloth_cap", true, false) != null, "紙娃娃初始頭飾")
	check(doll.find_child("ShoeL", true, false) != null, "紙娃娃鞋子節點")
	var immortal := InventoryManager.make_equipment("sky_mirror", "仙器", [])
	immortal["uid"] = 9001
	InventoryManager.ensure_fields(doll_c)["equipment_bag"].append(immortal)
	InventoryManager.equip(doll_c, 9001)
	var crown := InventoryManager.make_equipment("jade_crown", "靈器", [])
	crown["uid"] = 9002
	InventoryManager.ensure_fields(doll_c)["equipment_bag"].append(crown)
	InventoryManager.equip(doll_c, 9002)
	var boots := InventoryManager.make_equipment("cloud_boots", "寶器", [])
	boots["uid"] = 9003
	InventoryManager.ensure_fields(doll_c)["equipment_bag"].append(boots)
	InventoryManager.equip(doll_c, 9003)
	doll.build(doll_c)
	await process_frame
	check(doll.find_child("Artifact_sky_mirror", true, false) != null, "紙娃娃法寶背後外觀")
	check(doll.find_child("ArtifactHalo", true, false) != null, "仙器法寶光環")
	check(doll.find_child("ArtifactGlow", true, false) != null, "仙器特效粒子")
	check(doll.find_child("Headgear_jade_crown", true, false) != null, "更換頭冠外觀")
	check(doll.find_child("CloudSole", true, false) != null, "踏雲靴雲底外觀")
	var robe := doll.find_child("Robe", true, false) as MeshInstance3D
	check(robe != null, "衣服節點存在")
	var un := InventoryManager.unequip(doll_c, "artifact")
	check(un.get("ok", false), "卸下法寶")
	doll.build(doll_c)
	await process_frame
	check(doll.find_child("Artifact_sky_mirror", true, false) == null, "卸下後外觀恢復")
	check(world.find_child("DollPreview", true, false) != null, "裝備面板角色預覽")
	check(world.find_child("EquipmentSlots", true, false) != null, "裝備面板部位槽")
	# 建築等級外觀 Lv1茅草屋→Lv5仙宮
	var expected := ["茅草屋", "木屋", "磚屋", "樓閣", "仙宮"]
	for lv in range(1, 6):
		check(str(SectManager.level_appearance(lv).get("name", "")) == expected[lv - 1], "建築Lv%d外觀%s" % [lv, expected[lv - 1]])
	check(float(SectManager.level_appearance(5)["scale"]) > float(SectManager.level_appearance(1)["scale"]), "建築升級變大")
	SectManager.add_resource(world.character, "靈石", 100000)
	var built := SectManager.build(world.character, "hall", Vector2(8, 8))
	check(built.get("ok", false), "建造大殿Lv1")
	world._spawn_sect_buildings()
	await process_frame
	check(world.find_child("Walls_Lv1_0", true, false) != null, "Lv1茅草屋牆節點")
	check(world.find_child("Signboard_hall", true, false) != null, "建築招牌")
	for i in range(4):
		SectManager.upgrade(world.character, int(built["building"]["id"]))
	world._spawn_sect_buildings()
	await process_frame
	check(world.find_child("Walls_Lv5_1", true, false) != null, "Lv5仙宮雙層節點")
	check(world.find_child("FloatingIsland", true, false) != null, "Lv5浮島")
	check(world.find_child("JadePillar", true, false) != null, "Lv5玉柱")
	check(world.find_child("PalaceParticles", true, false) != null, "Lv5光效粒子")
	check(world.find_child("Lantern", true, false) != null, "Lv4起燈籠")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
