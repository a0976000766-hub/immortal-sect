extends SceneTree
## Phase 7 測試：打坐蒲團盤腿/天劫面板名牌隱藏/雷電加粗/轉世道具免費合成/繼承上限/前世紀錄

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
	# 打坐蒲團 + 明顯盤腿 + 身體更低
	var ch := ChibiCharacter.new()
	root.add_child(ch)
	ch.build(CharacterData.generate(rng, "human", "正派"))
	await process_frame
	check(ch._cushion != null and not ch._cushion.visible, "蒲團存在且站立隱藏")
	ch.set_meditating(true)
	ch._process(0.016)
	check(ch._cushion.visible and ch._cross_l.visible and ch._cross_r.visible, "打坐顯示蒲團與盤腿")
	check(ch._body.position.y < -0.40, "打坐身體更低 (%.2f)" % ch._body.position.y)
	check(ch._robe.scale.y < 0.8, "打坐袍子縮短不遮腿")
	check(not ch._leg_l.visible, "打坐隱藏站立腿")
	ch.set_name_visible(false)
	check(not ch._name_label.visible, "名牌可隱藏（天劫面板不遮擋）")
	ch.set_name_visible(true)
	ch.set_meditating(false)
	check(not ch._cushion.visible and ch._leg_l.visible, "結束打坐恢復")
	ch.queue_free()
	# 轉世表完整性
	var items := ReincarnationManager.items()
	check(items.size() == 3 and items.has("普通轉世符") and items.has("高階轉世符") and items.has("傳說轉世符"), "三級轉世道具表")
	check(str(GameTables.load_tables().get("reincarnation", {}).get("paid_policy", "")).contains("不得復活"), "付費不可復活政策")
	# 未死亡不能轉世
	var alive_c := CharacterData.generate(rng, "human", "正派")
	ReincarnationManager.grant_item(alive_c, "傳說轉世符")
	var r_alive := ReincarnationManager.reincarnate(alive_c, "傳說轉世符", rng)
	check(not r_alive.get("ok", true), "未死亡不可轉世跳過修煉")
	# 免費途徑：死亡→任務領材料→合成普通符→轉世
	var c := CharacterData.generate(rng, "demon_beast", "正派")
	c["aptitude"] = 80
	c["spirit_root"] = "天靈根"
	c["talents"] = ["血脈覺醒", "悟性超群"]
	c["realm_index"] = 4
	c["realm"] = "元嬰"
	c["cultivation"] = 9999
	DeathManager.record_death(c, "天劫失敗")
	check(DeathManager.is_dead(c) and bool(c["reincarnation_ready"]), "死亡待輪迴")
	var r_no_item := ReincarnationManager.reincarnate(c, "普通轉世符", rng)
	check(not r_no_item.get("ok", true), "無道具不可轉世")
	var q := ReincarnationManager.claim_free_quest(c)
	check(q.get("ok", false) and ReincarnationManager.material_count(c, "輪迴碎片") >= 3, "免費宗門輪迴任務領材料")
	check(not ReincarnationManager.claim_free_quest(c).get("ok", true), "免費任務不可重複領")
	var craft := ReincarnationManager.craft_item(c, "普通轉世符")
	check(craft.get("ok", false) and ReincarnationManager.item_count(c, "普通轉世符") == 1, "免費合成普通轉世符")
	var r := ReincarnationManager.reincarnate(c, "普通轉世符", rng, "human")
	check(r.get("ok", false), "普通轉世成功")
	var nc: Dictionary = r["character"]
	check(bool(nc["alive"]) and int(nc["realm_index"]) == 0 and float(nc["cultivation"]) == 0.0, "轉世修為境界重來")
	check(nc["race"] == "human" and int(r["lifespan_max"]) == 100, "壽元依新種族重算")
	check(int(nc["age_years"]) >= 12 and int(nc["age_years"]) <= 20, "年齡重算")
	check(nc["past_lives"].size() == 1 and nc["death_records"].size() == 1, "前世紀錄與死亡紀錄保留")
	check(int(nc["reincarnations"]) == 1, "轉世次數累計")
	check(int(nc["inherited"].get("past_memory_level", -1)) == 0, "普通轉世無前世記憶繼承")
	# 高階繼承上限
	var c2 := CharacterData.generate(rng, "human", "正派")
	c2["aptitude"] = 100
	c2["spirit_root"] = "雷靈根"
	c2["talents"] = ["劍心通明", "福緣深厚"]
	DeathManager.record_death(c2, "壽元耗盡")
	ReincarnationManager.grant_item(c2, "高階轉世符")
	var pv := ReincarnationManager.preview(c2, "高階轉世符")
	check(int(pv["inherited_aptitude_floor"]) == 60, "高階資質保底60%%")
	var r2 := ReincarnationManager.reincarnate(c2, "高階轉世符", rng, "demon")
	var nc2: Dictionary = r2["character"]
	check(int(nc2["aptitude"]) >= 60 and int(nc2["aptitude"]) <= 90, "高階資質繼承不超過上限90 (%d)" % int(nc2["aptitude"]))
	check(nc2["spirit_root"] == "雷靈根", "高階保留靈根")
	check("劍心通明" in nc2["talents"], "高階繼承1天賦")
	check(int(nc2["inherited"]["past_memory_level"]) == 1 and ReincarnationManager.memory_efficiency_multiplier(nc2) > 1.0, "前世記憶加成")
	check(int(r2["lifespan_max"]) == 500, "魔族壽元重算500")
	# 傳說血脈繼承
	var c3 := CharacterData.generate(rng, "demon_beast", "邪派")
	c3["realm_index"] = 8
	c3["realm"] = "大乘"
	DeathManager.record_death(c3, "血脈劫失敗")
	ReincarnationManager.grant_material(c3, "輪迴碎片", 30)
	ReincarnationManager.grant_material(c3, "忘川水", 5)
	ReincarnationManager.grant_material(c3, "彼岸花", 3)
	check(ReincarnationManager.craft_item(c3, "傳說轉世符").get("ok", false), "傳說材料合成")
	var r3 := ReincarnationManager.reincarnate(c3, "傳說轉世符", rng, "demon_beast")
	check(int(r3["character"]["inherited"]["bloodline_stage"]) == 4, "傳說血脈全繼承")
	# 世界場景：死亡面板轉世流程 + 天劫面板名牌隱藏
	GameState.current_character = CharacterData.generate(rng, "human", "正派")
	GameState.current_slot = 0
	var world_scene: PackedScene = load("res://scenes/world.tscn")
	var world = world_scene.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world.character["cultivation"] = CultivationManager.required(world.character)
	world._try_breakthrough()
	check(world._trib_overlay.visible and not world.player._name_label.visible, "天劫警告面板顯示且名牌隱藏")
	var desc := world._trib_overlay.find_child("TribDesc", true, false) as Label
	check(desc != null and desc.text.contains("天劫強度") and desc.text.contains("不可復活"), "天劫警告內文完整 [%s]" % (desc.text if desc else "null"))
	world._trib_overlay.visible = false
	world.player.set_name_visible(true)
	# 雷電加粗
	world._trib_waves_total = 3
	world._trib_kinds = ["雷劫"]
	world._spawn_trib_wave()
	var max_r := 0.0
	for node in world._trib_fx.get_children():
		if node is MeshInstance3D and (node as MeshInstance3D).mesh is CylinderMesh:
			max_r = maxf(max_r, ((node as MeshInstance3D).mesh as CylinderMesh).bottom_radius)
	check(max_r >= 0.30, "雷電加粗 (r=%.2f)" % max_r)
	# 死亡面板流程
	DeathManager.record_death(world.character, "天劫失敗")
	world._show_death()
	check(world._death_overlay.visible and not world.player._name_label.visible, "死亡面板顯示名牌隱藏")
	world._claim_free_quest()
	world._craft_reincarnation_item("普通轉世符")
	check(ReincarnationManager.item_count(world.character, "普通轉世符") == 1, "面板免費合成")
	world._do_reincarnate("普通轉世符")
	check(bool(world.character["alive"]) and not world._death_overlay.visible, "面板轉世成功新角色")
	check(world.character["past_lives"].size() == 1, "面板轉世前世紀錄保留")
	world.queue_free()

	# 天劫分級：道數/機率隨資質境界/表現參數
	var tiers := TribulationManager.tiers()
	check(tiers.size() == 3 and int(tiers[0]["bolts"]) == 27 and int(tiers[1]["bolts"]) == 54 and int(tiers[2]["bolts"]) == 81, "三九27/六九54/九重81道")
	var low := CharacterData.generate(rng, "human", "正派"); low["aptitude"] = 20; low["realm_index"] = 0
	var high := CharacterData.generate(rng, "human", "正派"); high["aptitude"] = 100; high["realm_index"] = 8
	var pl := TribulationManager.tier_probabilities(low)
	var ph2 := TribulationManager.tier_probabilities(high)
	check(float(ph2[2]) > float(pl[2]) * 5.0, "高資質高境界九重機率大增 (%.3f vs %.3f)" % [float(ph2[2]), float(pl[2])])
	check(float(ph2[0]) < float(pl[0]), "高資質三九機率下降")
	check(absf(float(pl[0]) + float(pl[1]) + float(pl[2]) - 1.0) < 0.001, "分級機率總和1")
	check(int(tiers[2]["cloud_count"]) > int(tiers[0]["cloud_count"]) and float(tiers[2]["cloud_radius"]) > float(tiers[0]["cloud_radius"]), "九重雷雲面積最大")
	check(int(tiers[2]["bolts_per_wave"]) == 3 and float(tiers[2]["strength_multiplier"]) > float(tiers[0]["strength_multiplier"]), "九重雷電數量與強度最高")
	var seen_tiers := {}
	for i in range(300):
		seen_tiers[str(TribulationManager.roll_tier(high, rng)["id"])] = true
	check(seen_tiers.size() == 3, "隨機分級三種皆可出現")
	# 特殊雷種
	var lts := TribulationManager.lightning_types()
	check(lts.size() == 5, "五種雷種（含凡雷）")
	var names: Array = []
	for t in lts: names.append(str(t["name"]))
	check("五行雷" in names and "紫霄神雷" in names and "混沌神雷" in names and "滅世劫雷" in names, "特殊雷種齊全")
	check(TribulationManager.lightning_by_id("wuxing")["colors"].size() == 5, "五行雷五色輪替")
	var demon_high := CharacterData.generate(rng, "demon", "邪派"); demon_high["aptitude"] = 100; demon_high["realm_index"] = 8; demon_high["pending_tribulation_tier"] = "jiuzhong"
	var human_low := CharacterData.generate(rng, "human", "正派"); human_low["aptitude"] = 20; human_low["realm_index"] = 0; human_low["pending_tribulation_tier"] = "sanjiu"
	var lp_high := TribulationManager.lightning_probabilities(demon_high)
	var lp_low := TribulationManager.lightning_probabilities(human_low)
	check(float(lp_high[4]) > float(lp_low[4]) * 10.0, "魔族九重高資質滅世劫雷機率大增")
	check(float(lp_high[0]) < float(lp_low[0]), "高階凡雷機率下降")
	check(float(TribulationManager.lightning_by_id("mieshi")["strength_multiplier"]) > float(TribulationManager.lightning_by_id("wuxing")["strength_multiplier"]), "滅世強度倍率最高")
	# 淬體增益：強制滅世+成功路徑多次嘗試
	var quench_seen := false
	for i in range(200):
		var qc := CharacterData.generate(rng, "demon", "邪派")
		qc["aptitude"] = 100
		qc["cultivation"] = CultivationManager.required(qc)
		qc["pending_tribulation_tier"] = "sanjiu"
		qc["pending_lightning_id"] = "mieshi"
		var qr := TribulationManager.resolve(qc, rng)
		if qr.get("success", false) and not (qr.get("quench", {}) as Dictionary).is_empty():
			quench_seen = true
			check(TribulationManager.quench_efficiency_multiplier(qc) > 1.0, "淬體效率增益")
			check(float(qc["lifespan_bonus_years"]) >= 400.0, "淬體壽元增益")
			break
	check(quench_seen, "渡劫成功可獲雷種淬體")
	if failures == 0:
		print("ALL PASS")
	else:
		printerr("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
