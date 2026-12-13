class_name ReincarnationManager
extends RefCounted
## Phase 7：輪迴轉世。死亡後以轉世道具轉世，繼承上限依道具等級（data/tables.json）。
## 原則：不可復活原角色、修為/境界一律重來、付費不得跳過修煉與天劫；
## 免費玩家可由宗門輪迴任務與材料合成取得轉世道具。

static func _cfg() -> Dictionary:
	return GameTables.load_tables().get("reincarnation", {})

static func items() -> Dictionary:
	return _cfg().get("items", {})

static func ensure_fields(c: Dictionary) -> Dictionary:
	DeathManager.ensure_fields(c)
	if not c.has("inventory") or not (c["inventory"] is Dictionary): c["inventory"] = {}
	if not c.has("materials") or not (c["materials"] is Dictionary): c["materials"] = {}
	if not c.has("past_lives") or not (c["past_lives"] is Array): c["past_lives"] = []
	if not c.has("inherited") or not (c["inherited"] is Dictionary): c["inherited"] = {}
	if not c.has("reincarnations"): c["reincarnations"] = 0
	if not c.has("free_quest_claimed_deaths"): c["free_quest_claimed_deaths"] = 0
	return c

static func item_count(c: Dictionary, item_name: String) -> int:
	ensure_fields(c)
	return int(c["inventory"].get(item_name, 0))

static func material_count(c: Dictionary, mat_name: String) -> int:
	ensure_fields(c)
	return int(c["materials"].get(mat_name, 0))

static func grant_item(c: Dictionary, item_name: String, count: int = 1) -> Dictionary:
	ensure_fields(c)
	if not items().has(item_name): return {"ok": false, "reason": "未知轉世道具"}
	c["inventory"][item_name] = item_count(c, item_name) + count
	return {"ok": true, "item": item_name, "count": item_count(c, item_name)}

static func grant_material(c: Dictionary, mat_name: String, count: int = 1) -> Dictionary:
	ensure_fields(c)
	if mat_name not in _cfg().get("materials", []): return {"ok": false, "reason": "未知輪迴材料"}
	c["materials"][mat_name] = material_count(c, mat_name) + count
	return {"ok": true, "material": mat_name, "count": material_count(c, mat_name)}

## 免費途徑：每次死亡可完成一次宗門輪迴任務領材料（足夠合成普通轉世符）。
static func claim_free_quest(c: Dictionary) -> Dictionary:
	ensure_fields(c)
	if not DeathManager.is_dead(c):
		return {"ok": false, "reason": "角色未死亡，無需輪迴任務"}
	var deaths := int(c.get("death_records", []).size())
	if int(c["free_quest_claimed_deaths"]) >= deaths:
		return {"ok": false, "reason": "本次死亡的輪迴任務已領取"}
	c["free_quest_claimed_deaths"] = deaths
	var reward: Dictionary = _cfg().get("free_quest_reward", {})
	for mat_name in reward:
		grant_material(c, mat_name, int(reward[mat_name]))
	return {"ok": true, "reward": reward}

static func can_craft(c: Dictionary, item_name: String) -> bool:
	ensure_fields(c)
	if not items().has(item_name): return false
	var cost: Dictionary = items()[item_name].get("craft_cost", {})
	for mat_name in cost:
		if material_count(c, mat_name) < int(cost[mat_name]): return false
	return true

## 免費合成：消耗材料換轉世道具（高階/傳說材料來自秘境/BOSS，Phase 8/9 接入掉落）。
static func craft_item(c: Dictionary, item_name: String) -> Dictionary:
	ensure_fields(c)
	if not items().has(item_name): return {"ok": false, "reason": "未知轉世道具"}
	if not can_craft(c, item_name): return {"ok": false, "reason": "輪迴材料不足"}
	var cost: Dictionary = items()[item_name].get("craft_cost", {})
	for mat_name in cost:
		c["materials"][mat_name] = material_count(c, mat_name) - int(cost[mat_name])
	grant_item(c, item_name)
	return {"ok": true, "item": item_name, "count": item_count(c, item_name)}

static func preview(c: Dictionary, item_name: String) -> Dictionary:
	ensure_fields(c)
	if not items().has(item_name): return {"ok": false, "reason": "未知轉世道具"}
	var cfg: Dictionary = items()[item_name]
	var inherited_aptitude := mini(int(floor(float(c.get("aptitude", 0)) * float(cfg.get("aptitude_inherit_fraction", 0.0)))), int(cfg.get("aptitude_cap", 100)))
	return {
		"ok": true, "item": item_name, "tier": cfg.get("tier", "normal"),
		"inherited_aptitude_floor": inherited_aptitude,
		"keep_spirit_root": bool(cfg.get("keep_spirit_root", false)),
		"inherit_talents": int(cfg.get("inherit_talents", 0)),
		"bloodline_inherit_fraction": float(cfg.get("bloodline_inherit_fraction", 0.0)),
		"past_memory_level": int(cfg.get("past_memory_level", 0)),
		"technique_memory_level": int(cfg.get("technique_memory_level", 0)),
		"free_source": str(cfg.get("free_source", "")),
		"note": "轉世後年齡/壽元依新種族重算，修為與境界重來，不可復活原角色",
	}

static func memory_efficiency_multiplier(c: Dictionary) -> float:
	ensure_fields(c)
	var inh: Dictionary = c["inherited"]
	var bonus := float(_cfg().get("memory_efficiency_bonus_per_level", 0.0)) * int(inh.get("past_memory_level", 0))
	bonus += float(_cfg().get("technique_efficiency_bonus_per_level", 0.0)) * int(inh.get("technique_memory_level", 0))
	return 1.0 + bonus

## 執行轉世：回傳 {ok, character(新角色), inherited}。新角色為全新個體，前世紀錄保留。
static func reincarnate(c: Dictionary, item_name: String, rng: RandomNumberGenerator = null, race: String = "") -> Dictionary:
	ensure_fields(c)
	if not DeathManager.is_dead(c) or not bool(c.get("reincarnation_ready", false)):
		return {"ok": false, "reason": "角色未死亡，不能轉世（轉世道具不可復活或跳過修煉）"}
	if not items().has(item_name):
		return {"ok": false, "reason": "未知轉世道具"}
	if item_count(c, item_name) <= 0:
		return {"ok": false, "reason": "沒有%s，可由宗門輪迴任務與材料免費合成" % item_name}
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var cfg: Dictionary = items()[item_name]
	c["inventory"][item_name] = item_count(c, item_name) - 1
	# 前世紀錄
	var past_lives: Array = c["past_lives"].duplicate(true)
	past_lives.append({
		"name": str(c.get("name", "")), "race": str(c.get("race", "")),
		"realm": str(c.get("realm", "")), "sect": str(c.get("sect", "")),
		"spirit_root": str(c.get("spirit_root", "")), "aptitude": int(c.get("aptitude", 0)),
		"death": c.get("death_record", {}).duplicate(true),
	})
	var death_records: Array = c["death_records"].duplicate(true)
	var inventory: Dictionary = c["inventory"].duplicate(true)
	var materials: Dictionary = c["materials"].duplicate(true)
	var claimed := int(c["free_quest_claimed_deaths"])
	# 新角色（種族可選，未指定隨機；壽元依新種族凡人表重算）
	var new_c := CharacterData.generate(rng, race)
	# 資質繼承：普通隨機；高階/傳說保底繼承比例且不超過上限
	var floor_apt := mini(int(floor(float(c.get("aptitude", 0)) * float(cfg.get("aptitude_inherit_fraction", 0.0)))), int(cfg.get("aptitude_cap", 100)))
	if floor_apt > 0:
		new_c["aptitude"] = clampi(maxi(int(new_c["aptitude"]), floor_apt), 0, int(cfg.get("aptitude_cap", 100)))
		new_c["aptitude_grade"] = CharacterData.aptitude_grade(int(new_c["aptitude"]))
	if bool(cfg.get("keep_spirit_root", false)):
		new_c["spirit_root"] = str(c.get("spirit_root", new_c["spirit_root"]))
	# 天賦繼承（上限依道具），其餘保留新角色隨機天賦
	var inherit_n := int(cfg.get("inherit_talents", 0))
	var old_talents: Array = c.get("talents", [])
	var new_talents: Array = []
	for i in range(mini(inherit_n, old_talents.size())):
		if old_talents[i] not in new_talents: new_talents.append(old_talents[i])
	for t in new_c["talents"]:
		if t not in new_talents and new_talents.size() < 2: new_talents.append(t)
	new_c["talents"] = new_talents
	# 血脈繼承（妖族前世血脈階段 × 比例）
	var blood_stage := 0
	if c.get("race", "") == "demon_beast":
		blood_stage = int(floor(float(RaceTraitManager.bloodline_stage(c).get("appearance_stage", 0)) * float(cfg.get("bloodline_inherit_fraction", 0.0))))
	new_c["inherited"] = {
		"from_name": str(c.get("name", "")), "item": item_name, "tier": str(cfg.get("tier", "normal")),
		"aptitude_floor": floor_apt, "bloodline_stage": blood_stage,
		"past_memory_level": int(cfg.get("past_memory_level", 0)),
		"technique_memory_level": int(cfg.get("technique_memory_level", 0)),
	}
	new_c["past_lives"] = past_lives
	new_c["death_records"] = death_records
	new_c["inventory"] = inventory
	new_c["materials"] = materials
	new_c["free_quest_claimed_deaths"] = claimed
	new_c["reincarnations"] = int(c.get("reincarnations", 0)) + 1
	new_c["alive"] = true
	new_c["reincarnation_ready"] = false
	new_c["realm_index"] = 0
	new_c["realm"] = "凡人"
	new_c["cultivation"] = 0
	new_c["lifespan_bonus_years"] = 0.0
	# 年齡依資料表重算（generate 已隨機，夾回表內範圍確保一致）
	var age_range: Array = _cfg().get("starting_age_range", [12, 20])
	new_c["age_years"] = clampi(int(new_c["age_years"]), int(age_range[0]), int(age_range[1]))
	ensure_fields(new_c)
	return {"ok": true, "character": new_c, "inherited": new_c["inherited"],
		"lifespan_max": LifespanManager.max_years(new_c)}
