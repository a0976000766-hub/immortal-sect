extends SceneTree
## Phase 3 測試：修煉效率/打坐/突破/存檔 + 碰撞阻擋 + 直式相機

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
	# 效率：天靈根 > 雜靈根；魔族凡人 > 人族凡人
	var a := CharacterData.generate(rng, "human", "正派")
	a["spirit_root"] = "天靈根"; a["aptitude"] = 90
	var b := CharacterData.generate(rng, "human", "正派")
	b["spirit_root"] = "雜靈根"; b["aptitude"] = 30
	check(CultivationManager.efficiency(a) > CultivationManager.efficiency(b), "靈根資質影響效率")
	var demon := CharacterData.generate(rng, "demon", "邪派")
	demon["spirit_root"] = a["spirit_root"]; demon["aptitude"] = a["aptitude"]
	check(CultivationManager.race_multiplier(demon) > CultivationManager.race_multiplier(a), "魔族前期修煉快")
	# 修煉累積與上限
	var c := CharacterData.generate(rng, "human", "正派")
	var g1 := CultivationManager.gain(c, 10.0, false)
	check(g1 > 0.0 and float(c["cultivation"]) > 0.0, "自動修煉累積")
	var c2 := CharacterData.generate(rng, "human", "正派")
	c2["spirit_root"] = c["spirit_root"]; c2["aptitude"] = c["aptitude"]
	CultivationManager.gain(c2, 10.0, true)
	check(float(c2["cultivation"]) > float(c["cultivation"]) * 3.0, "打坐加速")
	CultivationManager.gain(c, 100000.0, true)
	check(float(c["cultivation"]) == CultivationManager.required(c), "修為封頂不溢出")
	check(CultivationManager.can_breakthrough(c), "修為滿可突破")
	# 突破成功（種子掃描找成功）與渡劫失敗死亡
	var ok_seen := false
	for i in range(50):
		var cc := CharacterData.generate(rng, "human", "正派")
		cc["cultivation"] = CultivationManager.required(cc)
		var r := CultivationManager.breakthrough(cc, rng)
		if r.get("success", false):
			ok_seen = true
			check(int(cc["realm_index"]) == 1 and cc["realm"] == "練氣", "突破晉升練氣")
			check(float(cc["cultivation"]) == 0.0, "突破後修為歸零")
			check(float(r["tribulation_strength"]) > 0.0, "天劫接口強度")
			break
	check(ok_seen, "突破成功路徑")
	var fail_seen := false
	for i in range(200):
		var cc := CharacterData.generate(rng, "demon", "邪派")
		cc["realm_index"] = 7; cc["realm"] = "合體"; cc["aptitude"] = 20
		cc["cultivation"] = CultivationManager.required(cc)
		var before := float(cc["cultivation"])
		var r := CultivationManager.breakthrough(cc, rng)
		if not r.get("success", true):
			fail_seen = true
			check(DeathManager.is_dead(cc) and cc.get("reincarnation_ready", false), "渡劫失敗角色死亡待輪迴")
			break
	check(fail_seen, "突破失敗路徑")
	var not_full := CharacterData.generate(rng, "human", "正派")
	check(not CultivationManager.breakthrough(not_full, rng).get("ok", true), "修為未滿不可突破")
	# 存檔保存修為
	c["cultivation"] = 42.0
	SaveManager.save_character(1, c, "user://test_phase3.json")
	var loaded := SaveManager.load_character(1, "user://test_phase3.json")
	check(int(loaded.get("cultivation", 0)) == 42, "存檔保存修為")
	# 世界：碰撞阻擋 + 打坐鎖移動 + HUD
	GameState.current_character = CharacterData.generate(rng, "human", "正派")
	GameState.current_slot = 0
	var world = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	check(world.blockers.size() >= 20, "阻擋物註冊 (%d)" % world.blockers.size())
	# 朝宗門大殿 (0,-17) 直走，不得進入建築半徑
	world.player.position = Vector3(0, 0.12, -8)
	for i in range(300):
		world.apply_move(Vector2(0, -1), 1.0 / 30.0)
	var dist_hall := Vector2(world.player.position.x, world.player.position.z).distance_to(Vector2(0, -17))
	check(dist_hall >= 6.0, "建築碰撞阻擋 (距大殿 %.1f)" % dist_hall)
	# 邊界
	for i in range(600):
		world.apply_move(Vector2(1, 0), 1.0 / 30.0)
	check(Vector2(world.player.position.x, world.player.position.z).length() <= 27.1, "場景邊界")
	# 打坐鎖移動 + 修煉
	world.meditating = true
	var pos_before: Vector3 = world.player.position
	world.apply_move(Vector2(1, 0), 0.5)
	check(world.player.position == pos_before, "打坐時不可移動")
	world._process(1.0)
	check(float(world.character["cultivation"]) > 0.0, "世界打坐修煉累積")
	check(world._bar != null and world._break_btn != null, "修煉 HUD 存在")
	world._update_camera(0.5)
	check(world.camera.position.distance_to(world.player.position) > 3.5, "相機跟隨/避障距離 (%.1f)" % world.camera.position.distance_to(world.player.position))
	print("RESULT: ", "ALL PASS" if failures == 0 else str(failures) + " FAILURES")
	quit(1 if failures > 0 else 0)
