extends SceneTree
## Phase 4 測試：時間/曆法/壽元/死亡/離線 + 修煉節奏 + HUD 分區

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
	# 修煉節奏：典型人族打坐 100 修為約 2-3 分鐘
	var c := CharacterData.generate(rng, "human", "正派")
	c["spirit_root"] = "木靈根"; c["aptitude"] = 60
	var rate := CultivationManager.rate_per_second(c, true)
	var secs := CultivationManager.required(c) / rate
	check(secs >= 100.0 and secs <= 200.0, "打坐凡人到練氣約2-3分鐘 (%.0f秒)" % secs)
	var c2 := CharacterData.generate(rng, "human", "正派")
	c2["realm_index"] = 1; c2["realm"] = "練氣"; c2["spirit_root"] = "木靈根"; c2["aptitude"] = 60
	check(CultivationManager.required(c2) / CultivationManager.rate_per_second(c2, true) > secs * 2.0, "後期修煉時間遞增")
	# 時間推進：現實60秒=遊戲1小時；跨日跨月跨年
	var t := CharacterData.generate(rng, "human", "正派")
	GameTimeManager.ensure_fields(t)
	var age0 := float(t["age_years"])
	GameTimeManager.advance_real_seconds(t, 60.0)
	check(absf(CalendarManager.hour(t) - 9.0) < 0.01, "現實1分鐘=遊戲1小時")
	check(float(t["age_years"]) > age0, "年齡增長")
	CalendarManager.advance_hours(t, 24.0 * 360.0)
	check(int(t["calendar"]["year"]) == 2, "跨年曆法")
	check(CalendarManager.season(t) in ["春", "夏", "秋", "冬"], "季節")
	check(CalendarManager.shichen(t).ends_with("時"), "時辰")
	t["calendar"]["hour"] = 23.0
	check(CalendarManager.is_night(t), "夜晚判定")
	# 壽元與延壽
	var l := CharacterData.generate(rng, "human", "正派")
	GameTimeManager.ensure_fields(l)
	check(int(LifespanManager.max_years(l)) == 100, "人族凡人壽元100")
	var r := LifespanManager.use_lifespan_item(l, "延壽丹")
	check(r.get("ok", false) and int(LifespanManager.max_years(l)) == 110, "延壽丹+10年")
	check(not LifespanManager.use_lifespan_item(l, "不存在的道具").get("ok", true), "未知道具拒絕")
	# 死亡判定+紀錄+不可延壽復活
	l["age_years"] = 200.0
	check(DeathManager.check_lifespan_death(l), "壽元耗盡死亡")
	check(DeathManager.is_dead(l) and bool(l["reincarnation_ready"]), "死亡待輪迴")
	check(l["death_records"].size() == 1 and str(l["death_record"]["cause"]) == "壽元耗盡", "死亡紀錄")
	check(not LifespanManager.apply_extension(l, 100.0).get("ok", true), "死亡不可延壽復活")
	check(not DeathManager.check_lifespan_death(l), "死亡不重複判定")
	# 離線結算：離線2小時現實 -> 遊戲120小時 + 修為(半速)
	var o := CharacterData.generate(rng, "human", "正派")
	GameTimeManager.ensure_fields(o)
	o["last_saved_unix"] = 1000000.0
	var s := GameTimeManager.settle_offline(o, 1000000.0 + 7200.0)
	check(absf(float(s["game_hours"]) - 120.0) < 0.01, "離線遊戲時間120小時")
	check(float(s["cultivation_gained"]) > 0.0, "離線修為結算")
	# 離線上限72小時
	var o2 := CharacterData.generate(rng, "demon", "邪派")
	GameTimeManager.ensure_fields(o2)
	o2["last_saved_unix"] = 1000000.0
	var s2 := GameTimeManager.settle_offline(o2, 1000000.0 + 9999999.0)
	check(float(s2["offline_real_seconds"]) <= 72.0 * 3600.0, "離線結算上限")
	# 存檔時間戳
	SaveManager.save_character(2, o, "user://test_phase4.json")
	var loaded := SaveManager.load_character(2, "user://test_phase4.json")
	check(float(loaded.get("last_saved_unix", 0)) > 0.0, "存檔時間戳")
	check(loaded.has("calendar"), "存檔保存曆法")
	# 世界 HUD 分區 + 日夜
	GameState.current_character = CharacterData.generate(rng, "human", "正派")
	GameState.current_slot = 0
	var world = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	check(world._time_label != null and world._time_label.text.contains("壽元"), "HUD時間壽元顯示")
	check(world._toast.anchor_top == 1.0 and world._toast.offset_bottom <= -300.0, "訊息區底部置中與HUD分區不重疊")
	world.character["calendar"]["hour"] = 0.0
	world._apply_day_night()
	var night_top: Color = world._sky_mat.sky_top_color
	world.character["calendar"]["hour"] = 12.0
	world._apply_day_night()
	check(world._sky_mat.sky_top_color != night_top, "日夜天空變化")
	world._process(60.0)
	check(CalendarManager.hour(world.character) > 12.0, "世界時間推進")
	# 主選單美化元件
	var menu = load("res://scenes/main.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	var has_bg := false
	for ch in menu.get_children():
		if ch is MenuBackground: has_bg = true
	check(has_bg, "主選單修仙背景")
	check(menu._showcase_char != null, "主選單角色展示")
	print("RESULT: ", "ALL PASS" if failures == 0 else str(failures) + " FAILURES")
	quit(1 if failures > 0 else 0)
