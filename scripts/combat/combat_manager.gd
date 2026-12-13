class_name CombatManager
extends RefCounted
## Phase 9：回合制戰鬥。技能/丹藥符籙/靈獸助戰捕捉/怪物BOSS/勝負獎勵。數值在 tables.json combat 區。

static func _cfg() -> Dictionary:
	return GameTables.load_tables().get("combat", {})

static func ensure_fields(c: Dictionary) -> Dictionary:
	InventoryManager.ensure_fields(c)
	if not c.has("combat") or not (c["combat"] is Dictionary):
		c["combat"] = {"wins": 0, "losses": 0, "captures": 0, "hp": -1, "mp": -1}
	return c["combat"]

static func skills() -> Array:
	return _cfg().get("skills", [])

static func skill_by_id(skill_id: String) -> Dictionary:
	for s in skills():
		if str(s.get("id", "")) == skill_id: return s
	return {}

static func stats(c: Dictionary) -> Dictionary:
	ensure_fields(c)
	var cfg := _cfg()
	var realm := int(c.get("realm_index", 0))
	var eq := InventoryManager.equipment_stats(c)
	var max_hp := int(cfg.get("base_hp", 120)) + realm * int(cfg.get("hp_per_realm", 90)) + int(eq["hp"]) + int(float(c.get("aptitude", 50)) * 0.6)
	var max_mp := int(cfg.get("base_mp", 60)) + realm * int(cfg.get("mp_per_realm", 35)) + int(eq["mp"])
	var attack := SectManager.attack_bonus(c) + int(cfg.get("base_attack", 18)) + realm * int(cfg.get("attack_per_realm", 16)) + int(eq["attack"]) + int(float(c.get("aptitude", 50)) * 0.15)
	var defense := SectManager.defense_bonus(c) + int(cfg.get("base_defense", 6)) + realm * int(cfg.get("defense_per_realm", 5)) + int(eq["defense"])
	var st: Dictionary = c["combat"]
	if int(st.get("hp", -1)) < 0 or int(st["hp"]) > max_hp: st["hp"] = max_hp
	if int(st.get("mp", -1)) < 0 or int(st["mp"]) > max_mp: st["mp"] = max_mp
	return {"max_hp": max_hp, "max_mp": max_mp, "attack": attack, "defense": defense, "hp": int(st["hp"]), "mp": int(st["mp"])}

static func monsters() -> Array:
	return _cfg().get("monsters", [])

static func monster_for_zone(zone_id: String) -> Dictionary:
	for m in monsters():
		if str(m.get("zone", "")) == zone_id: return m
	return monsters()[0] if not monsters().is_empty() else {}

static func start_battle(c: Dictionary, zone_id: String, rng: RandomNumberGenerator = null) -> Dictionary:
	if DeathManager.is_dead(c):
		return {"ok": false, "reason": "角色已死亡"}
	ensure_fields(c)
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var m := monster_for_zone(zone_id)
	var scale := 1.0 + float(int(c.get("realm_index", 0))) * 0.22
	var enemy_hp := int(round(float(m.get("hp", 90)) * scale))
	var s := stats(c)
	c["combat"]["hp"] = maxi(int(s["hp"]), int(float(s["max_hp"]) * 0.6))
	c["combat"]["mp"] = maxi(int(s["mp"]), int(float(s["max_mp"]) * 0.6))
	s = stats(c)
	return {"ok": true, "zone": zone_id, "monster": m.duplicate(true),
		"enemy_hp": enemy_hp, "enemy_max_hp": enemy_hp,
		"enemy_attack": int(round(float(m.get("attack", 14)) * scale)),
		"enemy_defense": int(m.get("defense", 3)),
		"player_hp": int(s["hp"]), "player_max_hp": int(s["max_hp"]),
		"player_mp": int(s["mp"]), "player_max_mp": int(s["max_mp"]),
		"shield": 0, "enemy_slow_turns": 0, "cooldowns": {}, "turn": 1,
		"finished": false, "victory": false, "log": ["遭遇【%s】！" % m.get("name", "妖獸")]}

static func _damage(attack: float, defense: float, rng: RandomNumberGenerator) -> int:
	return maxi(1, int(round(attack * rng.randf_range(0.9, 1.15) - defense * 0.55)))

static func _finish(c: Dictionary, battle: Dictionary, victory: bool, rng: RandomNumberGenerator, captured: bool = false) -> Dictionary:
	battle["finished"] = true
	battle["victory"] = victory
	battle["captured"] = captured
	var st := ensure_fields(c)
	c["combat"]["hp"] = maxi(int(battle["player_hp"]), 1)
	c["combat"]["mp"] = int(battle["player_mp"])
	var rewards := {"resources": {}, "materials": {}, "cultivation": 0, "items": {}, "equipment": {}}
	if victory:
		st["wins"] = int(st.get("wins", 0)) + 1
		var m: Dictionary = battle["monster"]
		for k in m.get("resources", {}):
			SectManager.add_resource(c, k, int(m["resources"][k]))
			rewards["resources"][k] = int(m["resources"][k])
		for k in m.get("materials", {}):
			ReincarnationManager.grant_material(c, k, int(m["materials"][k]))
			rewards["materials"][k] = int(m["materials"][k])
		var cult := int(m.get("cultivation", 0))
		c["cultivation"] = float(c.get("cultivation", 0.0)) + float(cult)
		rewards["cultivation"] = cult
		if rng.randf() <= float(_cfg().get("drop_equipment_chance", 0.35)):
			rewards["equipment"] = InventoryManager.roll_equipment(c, rng)
		if rng.randf() <= float(_cfg().get("drop_item_chance", 0.5)):
			var items := InventoryManager.item_catalog()
			var it: Dictionary = items[rng.randi_range(0, items.size() - 1)]
			var added := InventoryManager.add_item(c, str(it["id"]), 1)
			if int(added.get("added", 0)) > 0:
				rewards["items"][str(it["id"])] = 1
			else:
				rewards["bag_full"] = true
		var bp_chance := float(GameTables.load_tables().get("backpack", {}).get("drop", {}).get("boss_chance" if bool(m.get("boss", false)) else "combat_chance", 0.03))
		var bp_drop := InventoryManager.roll_backpack_drop(c, 5 if bool(m.get("boss", false)) else 2, rng, bp_chance)
		if not bp_drop.is_empty():
			rewards["backpack"] = bp_drop
		if bool(m.get("boss", false)):
			var ex := ExplorationManager.ensure_fields(c)
			ex["boss_defeated"] = int(ex.get("boss_defeated", 0)) + 1
	else:
		st["losses"] = int(st.get("losses", 0)) + 1
		var loss := int(float(c.get("cultivation", 0.0)) * float(_cfg().get("defeat_cultivation_loss_fraction", 0.1)))
		c["cultivation"] = maxf(float(c.get("cultivation", 0.0)) - float(loss), 0.0)
		rewards["cultivation_loss"] = loss
		c["combat"]["hp"] = maxi(1, int(float(battle["player_max_hp"]) * 0.25))
	battle["rewards"] = rewards
	return battle

static func _enemy_turn(c: Dictionary, battle: Dictionary, rng: RandomNumberGenerator, events: Array) -> void:
	if battle["finished"]: return
	var s := stats(c)
	var atk := float(battle["enemy_attack"])
	if int(battle.get("enemy_slow_turns", 0)) > 0:
		atk *= 0.6
		battle["enemy_slow_turns"] = int(battle["enemy_slow_turns"]) - 1
	var dmg := _damage(atk, float(s["defense"]), rng)
	var absorbed := mini(int(battle.get("shield", 0)), dmg)
	battle["shield"] = int(battle.get("shield", 0)) - absorbed
	dmg -= absorbed
	battle["player_hp"] = int(battle["player_hp"]) - dmg
	events.append({"type": "enemy_attack", "damage": dmg, "absorbed": absorbed,
		"text": "%s反擊，造成 %d 傷害%s" % [battle["monster"].get("name", "妖獸"), dmg,
			"（護盾抵擋 %d）" % absorbed if absorbed > 0 else ""]})
	if int(battle["player_hp"]) <= 0:
		battle["player_hp"] = 0
		events.append({"type": "defeat", "text": "你被擊敗，帶傷退回宗門（不死亡）"})
		_finish(c, battle, false, rng)

static func _pet_turn(c: Dictionary, battle: Dictionary, rng: RandomNumberGenerator, events: Array) -> void:
	if battle["finished"]: return
	var pet := InventoryManager.active_pet(c)
	if pet.is_empty(): return
	var dmg := _damage(float(pet.get("attack", 10)), float(battle["enemy_defense"]), rng)
	battle["enemy_hp"] = int(battle["enemy_hp"]) - dmg
	events.append({"type": "pet_attack", "damage": dmg,
		"text": "靈獸%s助戰，造成 %d 傷害" % [pet.get("name", ""), dmg]})
	if int(battle["enemy_hp"]) <= 0:
		battle["enemy_hp"] = 0
		events.append({"type": "victory", "text": "擊敗【%s】！" % battle["monster"].get("name", "")})
		_finish(c, battle, true, rng)

static func _after_player(c: Dictionary, battle: Dictionary, rng: RandomNumberGenerator, events: Array) -> Dictionary:
	if int(battle["enemy_hp"]) <= 0 and not battle["finished"]:
		battle["enemy_hp"] = 0
		events.append({"type": "victory", "text": "擊敗【%s】！" % battle["monster"].get("name", "")})
		_finish(c, battle, true, rng)
	if not battle["finished"]:
		_pet_turn(c, battle, rng, events)
	if not battle["finished"]:
		_enemy_turn(c, battle, rng, events)
	for k in battle["cooldowns"]:
		battle["cooldowns"][k] = maxi(0, int(battle["cooldowns"][k]) - 1)
	battle["player_mp"] = mini(int(battle["player_max_mp"]), int(battle["player_mp"]) + 6)
	battle["turn"] = int(battle["turn"]) + 1
	for e in events:
		battle["log"].append(str(e.get("text", "")))
	return {"ok": true, "events": events, "battle": battle}

static func use_skill(c: Dictionary, battle: Dictionary, skill_id: String, rng: RandomNumberGenerator = null) -> Dictionary:
	if battle.get("finished", true):
		return {"ok": false, "reason": "戰鬥已結束"}
	if rng == null:
		rng = RandomNumberGenerator.new(); rng.randomize()
	var skill := skill_by_id(skill_id)
	if skill.is_empty():
		return {"ok": false, "reason": "未知技能"}
	if int(c.get("realm_index", 0)) < int(skill.get("min_realm", 0)):
		return {"ok": false, "reason": "境界不足，尚未習得%s" % skill["name"]}
	if int(battle["cooldowns"].get(skill_id, 0)) > 0:
		return {"ok": false, "reason": "%s冷卻中（%d 回合）" % [skill["name"], int(battle["cooldowns"][skill_id])]}
	if int(battle["player_mp"]) < int(skill.get("mp_cost", 0)):
		return {"ok": false, "reason": "靈力不足"}
	battle["player_mp"] = int(battle["player_mp"]) - int(skill.get("mp_cost", 0))
	battle["cooldowns"][skill_id] = int(skill.get("cooldown_turns", 0)) + 1
	var events: Array = []
	var s := stats(c)
	if float(skill.get("heal_fraction", 0)) > 0.0:
		var heal := int(float(battle["player_max_hp"]) * float(skill["heal_fraction"]))
		battle["player_hp"] = mini(int(battle["player_max_hp"]), int(battle["player_hp"]) + heal)
		events.append({"type": "heal", "skill_id": skill_id, "amount": heal, "color": str(skill.get("color", "#7dff9a")),
			"text": "施展%s，恢復 %d 氣血" % [skill["name"], heal]})
	elif float(skill.get("shield_fraction", 0)) > 0.0:
		var sh := int(float(battle["player_max_hp"]) * float(skill["shield_fraction"]))
		battle["shield"] = int(battle.get("shield", 0)) + sh
		events.append({"type": "shield", "skill_id": skill_id, "amount": sh, "color": str(skill.get("color", "#ffe27a")),
			"text": "施展%s，護盾 +%d" % [skill["name"], sh]})
	else:
		var dmg := _damage(float(s["attack"]) * float(skill.get("multiplier", 1.0)), float(battle["enemy_defense"]), rng)
		battle["enemy_hp"] = int(battle["enemy_hp"]) - dmg
		if int(skill.get("slow_turns", 0)) > 0:
			battle["enemy_slow_turns"] = int(skill["slow_turns"])
		events.append({"type": "skill", "skill_id": skill_id, "damage": dmg, "color": str(skill.get("color", "#ffffff")),
			"text": "施展%s，造成 %d 傷害" % [skill["name"], dmg]})
	return _after_player(c, battle, rng, events)

static func use_item(c: Dictionary, battle: Dictionary, item_id: String, rng: RandomNumberGenerator = null) -> Dictionary:
	if battle.get("finished", true):
		return {"ok": false, "reason": "戰鬥已結束"}
	if rng == null:
		rng = RandomNumberGenerator.new(); rng.randomize()
	var item := InventoryManager.item_by_id(item_id)
	if item.is_empty():
		return {"ok": false, "reason": "未知道具"}
	if item_id == "capture_talisman":
		return capture(c, battle, rng, true)
	if not InventoryManager.consume_item(c, item_id):
		return {"ok": false, "reason": "沒有%s" % item["name"]}
	var events: Array = []
	if float(item.get("heal_fraction", 0)) > 0.0:
		var heal := int(float(battle["player_max_hp"]) * float(item["heal_fraction"]))
		battle["player_hp"] = mini(int(battle["player_max_hp"]), int(battle["player_hp"]) + heal)
		events.append({"type": "heal", "item_id": item_id, "amount": heal, "text": "服下%s，恢復 %d 氣血" % [item["name"], heal]})
	if float(item.get("mp_fraction", 0)) > 0.0:
		var mp := int(float(battle["player_max_mp"]) * float(item["mp_fraction"]))
		battle["player_mp"] = mini(int(battle["player_max_mp"]), int(battle["player_mp"]) + mp)
		events.append({"type": "mp", "item_id": item_id, "amount": mp, "text": "服下%s，靈力 +%d" % [item["name"], mp]})
	if int(item.get("cultivation", 0)) > 0:
		c["cultivation"] = float(c.get("cultivation", 0.0)) + float(item["cultivation"])
		events.append({"type": "cultivation", "item_id": item_id, "amount": int(item["cultivation"]),
			"text": "服下%s，修為 +%d" % [item["name"], int(item["cultivation"])]})
	if float(item.get("damage_multiplier", 0)) > 0.0:
		var s := stats(c)
		var dmg := _damage(float(s["attack"]) * float(item["damage_multiplier"]), float(battle["enemy_defense"]), rng)
		battle["enemy_hp"] = int(battle["enemy_hp"]) - dmg
		events.append({"type": "talisman", "item_id": item_id, "damage": dmg, "color": "#ffb347",
			"text": "祭出%s，造成 %d 傷害" % [item["name"], dmg]})
	return _after_player(c, battle, rng, events)

static func capture_chance(c: Dictionary, battle: Dictionary, use_talisman: bool = false) -> float:
	var pet_id := str(battle.get("monster", {}).get("pet_id", ""))
	var base := float(InventoryManager.pet_by_id(pet_id).get("capture_rate", 0.3))
	var hp_frac := float(battle.get("enemy_hp", 1)) / maxf(float(battle.get("enemy_max_hp", 1)), 1.0)
	var chance := base + (1.0 - hp_frac) * 0.45
	if use_talisman:
		chance += float(InventoryManager.item_by_id("capture_talisman").get("capture_bonus", 0.35))
	return clampf(chance, 0.05, 0.95)

static func capture(c: Dictionary, battle: Dictionary, rng: RandomNumberGenerator = null, use_talisman: bool = false) -> Dictionary:
	if battle.get("finished", true):
		return {"ok": false, "reason": "戰鬥已結束"}
	if rng == null:
		rng = RandomNumberGenerator.new(); rng.randomize()
	if use_talisman and not InventoryManager.consume_item(c, "capture_talisman"):
		return {"ok": false, "reason": "沒有御獸符"}
	var chance := capture_chance(c, battle, use_talisman)
	var events: Array = []
	if rng.randf() <= chance:
		var pet := InventoryManager.add_pet(c, str(battle["monster"].get("pet_id", "")))
		var st := ensure_fields(c)
		st["captures"] = int(st.get("captures", 0)) + 1
		events.append({"type": "capture", "text": "成功捕捉靈獸【%s】！" % pet.get("name", "")})
		for e in events: battle["log"].append(str(e["text"]))
		_finish(c, battle, true, rng, true)
		return {"ok": true, "events": events, "battle": battle, "chance": chance}
	events.append({"type": "capture_fail", "text": "捕捉失敗（成功率 %d%%），妖獸掙脫了" % int(round(chance * 100.0))})
	var r := _after_player(c, battle, rng, events)
	r["chance"] = chance
	return r

static func flee(c: Dictionary, battle: Dictionary) -> Dictionary:
	if battle.get("finished", true):
		return {"ok": false, "reason": "戰鬥已結束"}
	battle["finished"] = true
	battle["victory"] = false
	battle["fled"] = true
	c["combat"]["hp"] = maxi(int(battle["player_hp"]), 1)
	c["combat"]["mp"] = int(battle["player_mp"])
	battle["log"].append("成功逃離戰鬥")
	return {"ok": true, "battle": battle}
