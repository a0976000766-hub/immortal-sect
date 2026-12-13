extends SceneTree
## v1.3.0 宗門重設計：限蓋/大殿解鎖/建築功能/弟子/房屋比例/存檔相容
var failures := 0
func check(cond: bool, name: String) -> void:
	if cond: print("PASS: ", name)
	else:
		failures += 1
		printerr("FAIL: ", name)
func _init() -> void:
	await process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var c := CharacterData.generate(rng, "human", "正派")
	SectManager.ensure_fields(c)
	SectManager.add_resource(c, "靈石", 100000)
	SectManager.add_resource(c, "靈草", 1000)
	SectManager.add_resource(c, "鐵礦", 1000)
	# 無大殿 sect Lv1：基本建築可蓋、高階鎖定
	check(SectManager.sect_level(c) == 1, "無大殿宗門Lv1")
	check(not SectManager.build(c, "alchemy").get("ok", true), "煉丹房需大殿Lv2解鎖")
	check(SectManager.build(c, "library").get("ok", false), "藏經閣Lv1可蓋")
	check(not SectManager.build(c, "library").get("ok", true), "藏經閣限蓋1座")
	# 靈藥園多座上限 = 宗門等級+1 = 2
	check(SectManager.build(c, "herb_garden").get("ok", false), "靈藥園第1座")
	check(SectManager.build(c, "herb_garden").get("ok", false), "靈藥園第2座")
	check(not SectManager.build(c, "herb_garden").get("ok", true), "靈藥園達上限2座")
	# 建築等級不可超過大殿
	var lib_id := int(SectManager.latest_of(c, "library")["id"])
	check(not SectManager.upgrade(c, lib_id).get("ok", true), "建築等級不可超過大殿")
	# 大殿升級解鎖
	var hall := SectManager.build(c, "hall")
	check(hall.get("ok", false), "建造大殿")
	SectManager.upgrade(c, int(hall["building"]["id"]))
	check(SectManager.sect_level(c) == 2, "大殿Lv2宗門升級")
	check(SectManager.build(c, "alchemy").get("ok", false), "大殿Lv2解鎖煉丹房")
	check(SectManager.max_count(c, "herb_garden") == 3, "大殿升級多座上限提升")
	check(SectManager.upgrade(c, lib_id).get("ok", false), "大殿Lv2後藏經閣可升Lv2")
	# 功能：修煉效率（藏經閣Lv2 +16%）
	check(SectManager.cultivation_multiplier(c) > 1.15, "藏經閣修煉效率加成")
	var eff0 := CultivationManager.efficiency(c)
	SectManager.build(c, "cultivation_room")
	check(CultivationManager.efficiency(c) > eff0, "修煉室效率疊加")
	# 煉丹/演武/鍛造
	var herb0 := SectManager.resource(c, "靈草")
	var al := SectManager.use_function(c, "alchemy", rng)
	check(al.get("ok", false) and SectManager.resource(c, "靈草") == herb0 - 20, "煉丹消耗靈草產丹藥")
	SectManager.build(c, "training")
	var atk0: int = CombatManager.stats(c)["attack"]
	check(SectManager.use_function(c, "training", rng).get("ok", false), "練武場演武")
	check(CombatManager.stats(c)["attack"] >= atk0, "技能經驗攻擊加成")
	SectManager.build(c, "forge")
	var eq0: int = InventoryManager.ensure_fields(c)["equipment_bag"].size()
	check(SectManager.use_function(c, "forge", rng).get("ok", false), "鍛造坊打造裝備")
	check(InventoryManager.ensure_fields(c)["equipment_bag"].size() == eq0 + 1, "鍛造裝備入背包")
	# 寶庫背包/資源上限
	var cap0 := InventoryManager.capacity(c)
	SectManager.build(c, "treasury")
	check(InventoryManager.capacity(c) == cap0 + 10, "寶庫背包空間+10")
	check(SectManager.resource_cap(c) > 3000, "寶庫資源上限提升")
	# 靈獸園容量
	check(SectManager.pet_capacity(c) == 3, "無靈獸園靈獸上限3")
	SectManager.build(c, "beast_garden")
	check(SectManager.pet_capacity(c) == 5, "靈獸園靈獸上限+2")
	# 弟子招募與生產
	check(SectManager.disciple_cap(c) == 10, "弟子上限依大殿等級")
	var rec := SectManager.use_function(c, "hall", rng)
	check(rec.get("ok", false) and SectManager.ensure_fields(c)["disciples"].size() == 1, "大殿招募弟子")
	c["sect_state"]["resources"]["靈石"] = 100
	var stone0 := SectManager.resource(c, "靈石")
	SectManager.tick_production(c, 10.0)
	check(SectManager.resource(c, "靈石") > stone0, "弟子自動生產")
	# 入侵事件：無大陣損失、有大陣擊退
	var c2 := CharacterData.generate(rng, "human", "正派")
	SectManager.ensure_fields(c2)
	SectManager.add_resource(c2, "靈石", 1000)
	SectManager.build(c2, "library")
	var ev := SectManager.tick_production(c2, 25.0)
	check(str(ev.get("event", "")).contains("入侵"), "無護山大陣入侵事件")
	# 存檔相容：舊存檔重複建築保留、缺欄位補齊
	var old := CharacterData.generate(rng, "human", "正派")
	old["sect_state"] = {"resources": {"靈石": 999, "靈草": 0, "鐵礦": 0}, "buildings": [
		{"id": 1, "type": "library", "name": "藏經閣", "level": 3, "x": 0, "z": 0, "rot": 0},
		{"id": 2, "type": "library", "name": "藏經閣", "level": 1, "x": 5, "z": 5, "rot": 0}], "next_id": 3}
	SectManager.ensure_fields(old)
	check(SectManager.count_of(old, "library") == 2, "舊存檔重複建築保留")
	check(old["sect_state"].has("disciples"), "舊存檔補弟子欄位")
	check(not SectManager.build(old, "library").get("ok", true), "舊存檔不可再超限建造")
	SaveManager.save_character(1, c)
	var loaded := SaveManager.load_character(1)
	check(SectManager.ensure_fields(loaded)["disciples"].size() == 1, "存檔保存弟子")
	# 世界場景：房屋比例1.6、面板功能按鈕
	GameState.current_character = c
	var world = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	check(float(GameTables.load_tables()["sect"]["house_scale"]) == 1.6, "房屋比例1.6倍")
	var walls: Array = []
	for n in world._sect_nodes.values():
		for ch in n.get_children():
			if str(ch.name).begins_with("Walls_"): walls.append(ch)
	check(not walls.is_empty(), "建築實體生成")
	world._refresh_sect_overlay()
	var info := world._sect_overlay.find_child("SectInfo", true, false) as Label
	check(info != null and info.text.contains("弟子"), "面板顯示宗門等級弟子")
	var lab := world._sect_overlay.find_child("SectLabel_library", true, false) as Label
	check(lab != null and lab.text.contains("功法"), "面板顯示建築功能與上限")
	world.queue_free()
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
