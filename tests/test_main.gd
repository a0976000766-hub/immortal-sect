extends SceneTree
## Phase 1 headless 測試：角色生成 / 存檔還原 / 損壞存檔 / 數值表

var failures := 0

func check(cond: bool, name: String) -> void:
	if cond:
		print("PASS: ", name)
	else:
		failures += 1
		printerr("FAIL: ", name)

func _init() -> void:
	# 數值表完整性
	var t := GameTables.load_tables()
	check(t["realms"].size() == 9, "九境界")
	for race in ["human", "demon_beast", "demon"]:
		check(t["lifespan"][race].size() == 9, race + " 壽元表 9 項")
		check(t["cultivation_efficiency"][race].size() == 9, race + " 修煉效率表 9 項")
	check(GameTables.lifespan("human", 0) == 100, "人族凡人壽元 100")
	check(GameTables.lifespan("demon", 8) == 500000, "魔族大乘壽元 500000")
	check(is_equal_approx(GameTables.tribulation_strength("金丹", "human"), 40.0), "人族金丹天劫 40")
	check(is_equal_approx(GameTables.tribulation_strength("金丹", "demon"), 60.0), "魔族金丹天劫 60 (1.5x)")
	check(is_equal_approx(GameTables.tribulation_strength("飛升", "demon_beast"), 2560.0 * 1.35), "妖族飛升天劫")

	# 角色生成
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var races_seen := {}
	for i in range(60):
		var c := CharacterData.generate(rng)
		check(CharacterData.validate(c), "角色資料合法 #%d" % i)
		races_seen[c["race"]] = true
	check(races_seen.size() == 3, "三族皆可生成")
	var fixed := CharacterData.generate(rng, "demon", "邪派")
	check(fixed["race"] == "demon" and fixed["faction"] == "邪派", "指定種族派別")
	check(CharacterData.aptitude_grade(96) == "絕世", "資質評級")

	# 存檔還原
	var path := "user://test_saves.json"
	var c2 := CharacterData.generate(rng, "human", "正派")
	check(SaveManager.save_character(0, c2, path), "存檔寫入")
	var loaded := SaveManager.load_character(0, path)
	check(loaded.get("name", "") == c2["name"], "存檔還原姓名")
	check(loaded.get("race", "") == "human", "存檔還原種族")
	check(SaveManager.load_character(2, path).is_empty(), "空槽位")
	check(not SaveManager.save_character(99, c2, path), "槽位越界拒絕")

	# 損壞存檔
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{{{broken")
	f.close()
	var recovered := SaveManager.load_all(path)
	check(recovered["slots"].is_empty(), "損壞存檔回退空存檔")
	check(FileAccess.file_exists(path + ".bak"), "損壞存檔備份")
	check(SaveManager.save_character(1, c2, path), "損壞後可再存檔")

	print("RESULT: ", "ALL PASS" if failures == 0 else str(failures) + " FAILURES")
	quit(1 if failures > 0 else 0)
