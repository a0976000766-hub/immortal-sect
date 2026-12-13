extends SceneTree
## Phase 8 測試：雷劫公告/宗門建設11建築/資源生產/探索事件與材料掉落/BOSS

var failures := 0

func check(cond: bool, name: String) -> void:
	if cond: print("PASS: ", name)
	else:
		failures += 1
		printerr("FAIL: ", name)

func _init() -> void:
	await process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# 建築目錄 11 種
	var names: Array = []
	for b in SectManager.catalog(): names.append(str(b["name"]))
	check(names.size() == 11, "11種建築目錄")
	for n in ["宗門大殿","藏經閣","煉丹房","靈藥園","修煉室","練武場","鍛造坊","靈獸園","護山大陣","傳送陣","宗門寶庫"]:
		check(n in names, "建築：" + n)
	var c := CharacterData.generate(rng, "human", "正派")
	SectManager.ensure_fields(c)
	check(SectManager.resource(c, "靈石") == 500, "初始靈石")
	var r := SectManager.build(c, "herb_garden")
	check(r.get("ok", false) and SectManager.count_of(c, "herb_garden") == 1, "建造靈藥園")
	check(SectManager.resource(c, "靈石") == 400, "建造扣資源")
	var bid := int(r["building"]["id"])
	SectManager.add_resource(c, "靈石", 1000)
	var hall_r := SectManager.build(c, "hall")
	SectManager.upgrade(c, int(hall_r["building"]["id"]))
	var up := SectManager.upgrade(c, bid)
	check(up.get("ok", false) and int(SectManager.find_building(c, bid)["level"]) == 2, "升級建築")
	var rot0 := float(SectManager.find_building(c, bid)["rot"])
	SectManager.rotate_building(c, bid)
	check(absf(float(SectManager.find_building(c, bid)["rot"]) - rot0) > 0.1, "旋轉建築")
	SectManager.move_building(c, bid, Vector2(3, 7))
	check(float(SectManager.find_building(c, bid)["x"]) == 3.0, "擺放移動建築")
	# 資源生產：靈藥園 Lv2 每遊戲小時 12 靈草，10 小時 = 120
	var herb0 := SectManager.resource(c, "靈草")
	var gained := SectManager.tick_production(c, 10.0)
	check(int(gained.get("靈草", 0)) == 120 and SectManager.resource(c, "靈草") == herb0 + 120, "資源生產入帳")
	# 資源不足不可建造
	c["sect_state"]["resources"]["靈石"] = 10
	check(not SectManager.build(c, "array").get("ok", true), "資源不足不可建造")
	var dem := SectManager.demolish(c, bid)
	check(dem.get("ok", false) and SectManager.count_of(c, "herb_garden") == 0, "拆除建築")
	check(SectManager.resource(c, "靈石") > 10, "拆除返還資源")
	# 存檔佈局保存
	SectManager.add_resource(c, "靈石", 1000)
	SectManager.latest_of(c, "hall")["rot"] = 0.5
	SaveManager.save_character(2, c)
	var loaded := SaveManager.load_character(2)
	check(SectManager.count_of(loaded, "hall") == 1 and absf(float(SectManager.latest_of(loaded, "hall")["rot"]) - 0.5) < 0.01, "存檔保存建築佈局")
	# 探索：區域門檻/事件/材料
	var c2 := CharacterData.generate(rng, "human", "正派")
	ExplorationManager.ensure_fields(c2)
	check(not ExplorationManager.travel(c2, "secret").get("ok", true), "境界不足不可進秘境")
	check(ExplorationManager.travel(c2, "wild").get("ok", false), "前往野外")
	var saw_material := false
	var cult0 := float(c2.get("cultivation", 0.0))
	for i in range(60):
		var er := ExplorationManager.explore(c2, rng)
		if not er.get("materials", {}).is_empty(): saw_material = true
	check(int(c2["exploration"]["explorations"]) == 60, "探索次數累計")
	check(float(c2["cultivation"]) > cult0, "探索獲得修為")
	check(saw_material, "探索掉落輪迴材料")
	check(ReincarnationManager.material_count(c2, "忘川水") + ReincarnationManager.material_count(c2, "彼岸花") + ReincarnationManager.material_count(c2, "輪迴碎片") > 0, "材料接入輪迴庫存")
	# 世界BOSS
	c2["realm_index"] = 5
	c2["realm"] = "化神"
	c2["aptitude"] = 100
	check(ExplorationManager.travel(c2, "boss").get("ok", false), "前往世界BOSS區域")
	var boss_win := false
	for i in range(30):
		var br := ExplorationManager.explore(c2, rng)
		if br.get("success", false): boss_win = true
	check(boss_win and int(c2["exploration"]["boss_defeated"]) >= 1, "擊敗世界BOSS")
	# 雷劫公告：世界場景整合
	GameState.current_character = CharacterData.generate(rng, "demon", "邪派")
	GameState.current_character["cultivation"] = 99999.0
	var world = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	check(world._trib_announce != null and not world._trib_announce.visible, "雷劫公告橫幅存在且初始隱藏")
	check(str(world.character.get("sect","")) != "" and world.character["sect_state"] is Dictionary, "宗門名稱與建設狀態不衝突")
	check(world._sect_overlay != null and world._explore_overlay != null, "建設/探索面板存在")
	world._try_breakthrough()
	check(world._trib_overlay.visible, "天劫警告面板顯示")
	world._start_tribulation()
	check(world._trib_announcing and world._trib_announce.visible, "渡劫前先顯示雷劫公告")
	var body := world._trib_announce.find_child("AnnounceBody", true, false) as Label
	check(body != null and body.text.contains("渡劫者") and body.text.contains("道雷劫"), "公告含渡劫者與道數")
	check(body.text.contains(world._trib_tier.get("name", "")) and body.text.contains(world._trib_lightning.get("name", "")), "公告含劫名與雷種")
	check(world._trib_wave == 0, "公告期間尚未落雷")
	check(world._trib_fx != null and world._trib_fx.name == "TribulationClouds", "公告期間烏雲聚集前奏")
	# 公告結束後開始落雷
	world._process(10.0)
	check(not world._trib_announcing and not world._trib_announce.visible and world._trib_wave >= 1, "公告停留後開始落雷")
	# 建造模式UI動作生成實體
	world._sect_action("build", "library")
	check(SectManager.count_of(world.character, "library") >= 1 and world._sect_nodes.size() >= 1, "建造UI生成建築實體")
	world.queue_free()
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
