extends SceneTree
## 背包系統測試：容量/最大生效/購買/升級/分解/堆疊/滿包/掉落/整理/存檔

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
	CombatManager.ensure_fields(c)
	SectManager.ensure_fields(c)
	# 五階資料表
	var tiers := InventoryManager.backpack_tiers()
	check(tiers.size() == 5, "背包五階")
	check(int(tiers[0]["capacity"]) == 20 and int(tiers[4]["capacity"]) == 320, "布袋20小世界320")
	check(InventoryManager.capacity(c) == 20, "初始布袋容量20")
	# 堆疊：丹藥99一格
	var used0 := InventoryManager.used_slots(c)
	InventoryManager.add_item(c, "heal_pill", 50)
	check(InventoryManager.used_slots(c) == used0, "丹藥堆疊不占新格")
	InventoryManager.add_item(c, "heal_pill", 60)
	check(InventoryManager.used_slots(c) == used0 + 1, "超過99開新堆疊格")
	# 最大生效
	var r := InventoryManager.grant_backpack(c, "storage_ring")
	check(r["became_active"] and InventoryManager.capacity(c) == 80, "儲物戒最大生效80")
	InventoryManager.grant_backpack(c, "qiankun_bag")
	check(InventoryManager.capacity(c) == 80, "小背包不覆蓋大空間")
	# 購買
	SectManager.add_resource(c, "靈石", 10000)
	var stones_before := SectManager.resource(c, "靈石")
	var buy := InventoryManager.buy_backpack(c, "xumi_ring")
	check(buy.get("ok", false) and InventoryManager.capacity(c) == 160, "購買須彌戒160")
	check(SectManager.resource(c, "靈石") == stones_before - 5000, "購買扣靈石")
	var poor := CharacterData.generate(rng, "human", "正派")
	CombatManager.ensure_fields(poor)
	check(not InventoryManager.buy_backpack(poor, "small_world").get("ok", true), "靈石不足不可購買")
	# 升級擴容
	SectManager.add_resource(c, "鐵礦", 1000)
	var up := InventoryManager.upgrade_backpack(c)
	check(up.get("ok", false) and InventoryManager.capacity(c) == 170, "擴容升級+10")
	# 分解舊背包
	var inv := InventoryManager.ensure_fields(c)
	var cloth_uid := -1
	for bp in inv["backpacks"]:
		if str(bp["id"]) == "cloth_bag": cloth_uid = int(bp["uid"])
	var stones0 := SectManager.resource(c, "靈石")
	var dec := InventoryManager.decompose_backpack(c, cloth_uid)
	check(dec.get("ok", false) and SectManager.resource(c, "靈石") > stones0, "分解布袋得材料")
	check(InventoryManager.capacity(c) == 170, "分解舊包不影響最大空間")
	# 滿包
	var c2 := CharacterData.generate(rng, "demon", "邪派")
	CombatManager.ensure_fields(c2)
	for i in range(30):
		InventoryManager.roll_equipment(c2, rng)
	check(InventoryManager.is_full(c2), "裝備不堆疊填滿背包")
	var full_eq := InventoryManager.roll_equipment(c2, rng)
	check(bool(full_eq.get("full", false)), "滿包裝備無法拾取")
	var add := InventoryManager.add_item(c2, "cult_pill", 1)
	check(int(add["added"]) == 0 and int(add["overflow"]) == 1, "滿包新道具無法拾取")
	var add2 := InventoryManager.add_item(c2, "heal_pill", 5)
	check(int(add2["added"]) == 5, "滿包既有堆疊仍可疊加")
	# 整理排序
	InventoryManager.sort_bag(c2, "quality")
	var bag: Array = InventoryManager.ensure_fields(c2)["equipment_bag"]
	var q_rank := {"仙器": 0, "寶器": 1, "靈器": 2, "凡品": 3}
	var sorted := true
	for i in range(bag.size() - 1):
		if int(q_rank.get(str(bag[i]["quality"]), 9)) > int(q_rank.get(str(bag[i + 1]["quality"]), 9)):
			sorted = false
	check(sorted, "整理依品質排序")
	# 掉落（強制機率）
	var c3 := CharacterData.generate(rng, "demon_beast", "正派")
	CombatManager.ensure_fields(c3)
	var drop := InventoryManager.roll_backpack_drop(c3, 5, rng, 1.0)
	check(not drop.is_empty() and InventoryManager.capacity(c3) >= 20, "秘境掉落背包")
	var no_drop := InventoryManager.roll_backpack_drop(c3, 1, rng, 0.0)
	check(no_drop.is_empty(), "機率0不掉落")
	# 存檔還原
	SaveManager.save_character(0, c)
	var loaded := SaveManager.load_character(0)
	check(InventoryManager.capacity(loaded) == 170, "存檔背包容量還原")
	check(InventoryManager.ensure_fields(loaded)["backpacks"].size() == inv["backpacks"].size(), "存檔背包列表還原")
	# 世界 UI 格子
	var world = load("res://scenes/world.tscn").instantiate()
	GameState.current_character = c
	GameState.current_slot = 0
	root.add_child(world)
	await process_frame
	await process_frame
	world._refresh_inventory_overlay()
	var grid = world.find_child("BagGrid", true, false)
	check(grid != null and grid.get_child_count() > 0, "背包格子UI生成")
	var cap = world.find_child("CapacityLabel", true, false)
	check(cap != null and "170" in cap.text, "容量標籤顯示")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
