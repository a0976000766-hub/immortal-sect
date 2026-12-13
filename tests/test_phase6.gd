extends SceneTree
## Phase 6 測試：打坐坐姿/相機避障/搖桿長壓/天劫強度波次種族差異/成功晉升/失敗死亡

var failures := 0

func check(cond: bool, name: String) -> void:
	if cond: print("PASS: ", name)
	else:
		failures += 1
		printerr("FAIL: ", name)

func _init() -> void:
	await process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	# 打坐盤腿坐姿
	var ch := ChibiCharacter.new()
	root.add_child(ch)
	ch.build(CharacterData.generate(rng, "human", "正派"))
	await process_frame
	ch.set_meditating(true)
	ch._process(0.016)
	check(ch.meditating and ch._body.position.y < -0.25, "打坐身體降低 (%.2f)" % ch._body.position.y)
	check(absf(ch._leg_l.rotation.x) > 1.0 and absf(ch._leg_r.rotation.x) > 1.0, "打坐雙腿盤起")
	check(absf(ch._arm_l.rotation.x) > 0.7, "打坐雙手結印")
	check(not ch._weapon.visible, "打坐收起武器")
	ch.set_meditating(false)
	ch._process(0.016)
	check(ch._body.position.y > -0.1 and ch._leg_l.rotation == Vector3.ZERO, "結束打坐恢復站姿")
	ch.queue_free()
	# 天劫強度公式與種族差異
	var human := CharacterData.generate(rng, "human", "正派")
	human["aptitude"] = 50; human["talents"] = []
	var beast := CharacterData.generate(rng, "demon_beast", "正派")
	beast["aptitude"] = 50; beast["talents"] = []
	var demon := CharacterData.generate(rng, "demon", "邪派")
	demon["aptitude"] = 50; demon["talents"] = []
	var ph := TribulationManager.preview(human)
	check(ph["next_realm"] == "練氣" and float(ph["base_strength"]) == 10.0, "天劫基礎強度")
	check(is_equal_approx(float(ph["strength"]), 10.0 * 1.0 * TribulationManager.aptitude_multiplier(human) * float(ph["tier"]["strength_multiplier"]) * float(ph["lightning"]["strength_multiplier"])), "強度=基礎×種族×資質×天命×劫級×雷種")
	for cc2 in [human, beast, demon]:
		cc2["pending_tribulation_tier"] = "sanjiu"
		cc2["pending_lightning_id"] = "normal"
	check(TribulationManager.strength(demon) > TribulationManager.strength(beast) and TribulationManager.strength(beast) > TribulationManager.strength(human), "種族天劫強度魔>妖>人")
	check(TribulationManager.kinds(human) == ["雷劫"], "人族雷劫")
	check("血脈劫" in TribulationManager.kinds(beast), "妖族血脈劫")
	check("心魔劫" in TribulationManager.kinds(demon) and "魔氣反噬" in TribulationManager.kinds(demon), "魔族心魔劫反噬")
	check(TribulationManager.waves(human) >= 3, "天劫波次")
	var lucky := CharacterData.generate(rng, "human", "正派")
	lucky["aptitude"] = 50; lucky["talents"] = ["福緣深厚"]
	check(TribulationManager.destiny_multiplier(lucky) < 1.0, "天命倍率降低天劫")
	# 渡劫成功晉升+壽元
	var ok_seen := false
	for i in range(60):
		var cc := CharacterData.generate(rng, "human", "正派")
		cc["cultivation"] = CultivationManager.required(cc)
		var r := TribulationManager.resolve(cc, rng)
		if r.get("success", false):
			ok_seen = true
			check(cc["realm"] == "練氣" and int(r["lifespan"]) == 150, "渡劫成功晉升壽元更新")
			break
	check(ok_seen, "渡劫成功路徑")
	# 渡劫失敗死亡不可復活
	var fail_seen := false
	for i in range(300):
		var cc := CharacterData.generate(rng, "demon", "邪派")
		cc["realm_index"] = 7; cc["realm"] = "合體"; cc["aptitude"] = 20; cc["talents"] = []
		cc["cultivation"] = CultivationManager.required(cc)
		var r := TribulationManager.resolve(cc, rng)
		if not r.get("success", true):
			fail_seen = true
			check(DeathManager.is_dead(cc), "渡劫失敗死亡")
			check(cc.get("reincarnation_ready", false), "死亡待輪迴")
			check(str(cc["death_record"]["cause"]).contains("渡劫失敗"), "死亡紀錄原因")
			check(not TribulationManager.resolve(cc, rng).get("ok", true), "死亡不可再渡劫復活")
			break
	check(fail_seen, "渡劫失敗路徑")
	# 世界：相機避障縮短距離 + 渡劫警告/演出
	GameState.current_character = CharacterData.generate(rng, "human", "正派")
	GameState.current_character["cultivation"] = CultivationManager.required(GameState.current_character)
	GameState.current_slot = 0
	var world = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world.player.position = Vector3(0, 0.12, -8)
	var desired := Vector3(0, 3.0, -30)
	var safe: Vector3 = world.camera_avoid_position(desired)
	check(safe.z > -20.0, "相機避障停在建築前 (z=%.1f)" % safe.z)
	# 旋轉一圈相機不進阻擋圈低處
	var cam_ok := true
	for k in range(24):
		world.cam_yaw = TAU * k / 24.0
		world.cam_pitch = 0.25
		world._update_camera(1.0)
		for b in world.blockers:
			if Vector2(world.camera.position.x, world.camera.position.z).distance_to(b["pos"]) < float(b["radius"]) and world.camera.position.y < float(b["height"]):
				cam_ok = false
	check(cam_ok, "旋轉相機不穿屋頂樹木")
	world._try_breakthrough()
	check(world._trib_overlay.visible, "渡劫前警告確認")
	world._start_tribulation()
	check(world._trib_active and world.player.meditating, "渡劫演出打坐")
	world._spawn_trib_wave()
	check(world.find_child("TribulationFX", true, false) != null, "天劫烏雲雷電演出")
	world._finish_tribulation()
	check(not world._trib_active, "渡劫演出結束判定")
	print("RESULT: ", "ALL PASS" if failures == 0 else str(failures) + " FAILURES")
	quit(1 if failures > 0 else 0)
