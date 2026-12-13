class_name TribulationManager
extends RefCounted
## Phase 6：天劫系統。強度 = 境界基礎 × 種族倍率 × 資質倍率 × 天命倍率，數值全在 data/tables.json。
## 渡劫成功晉升境界並更新壽元上限；失敗角色死亡、寫入死亡紀錄、不可復活（輪迴 Phase 7 接口）。

static func _cfg() -> Dictionary:
	return GameTables.load_tables().get("tribulation", {})

static func aptitude_multiplier(c: Dictionary) -> float:
	var cfg := _cfg()
	return float(cfg.get("aptitude_base", 0.8)) + float(c.get("aptitude", 50)) * float(cfg.get("aptitude_scale", 0.004))

static func destiny_multiplier(c: Dictionary) -> float:
	var table: Dictionary = _cfg().get("destiny_talent_multiplier", {})
	var mult := 1.0
	for t in c.get("talents", []):
		mult *= float(table.get(t, 1.0))
	return mult

static func next_realm(c: Dictionary) -> String:
	var realms: Array = GameTables.load_tables().get("realms", [])
	var idx := int(c.get("realm_index", 0)) + 1
	return str(realms[idx]) if idx < realms.size() else "飛升"

static func kinds(c: Dictionary) -> Array:
	return _cfg().get("kinds_by_race", {}).get(c.get("race", "human"), ["雷劫"])

static func waves(c: Dictionary) -> int:
	var arr: Array = _cfg().get("waves_by_current_realm", [])
	var idx := int(c.get("realm_index", 0))
	if idx < 0 or idx >= arr.size(): return 3
	return int(arr[idx])

static func strength(c: Dictionary) -> float:
	return GameTables.tribulation_strength(next_realm(c), c.get("race", "human"),
		aptitude_multiplier(c), destiny_multiplier(c))

static func success_chance(c: Dictionary) -> float:
	var arr: Array = GameTables.load_tables().get("cultivation", {}).get("breakthrough_success", [])
	var idx := int(c.get("realm_index", 0))
	var base := float(arr[idx]) if idx >= 0 and idx < arr.size() else 0.0
	var race_penalty := (GameTables.race_tribulation_multiplier(c.get("race", "human")) - 1.0) * float(_cfg().get("race_success_penalty", 0.08))
	return clampf(base - race_penalty + (float(c.get("aptitude", 50)) - 50.0) * 0.001, 0.05, 0.99)

static func preview(c: Dictionary) -> Dictionary:
	var t := GameTables.load_tables()
	return {
		"next_realm": next_realm(c),
		"base_strength": float(t.get("tribulation_base", {}).get(next_realm(c), 0)),
		"race_multiplier": GameTables.race_tribulation_multiplier(c.get("race", "human")),
		"aptitude_multiplier": aptitude_multiplier(c),
		"destiny_multiplier": destiny_multiplier(c),
		"strength": strength(c),
		"waves": waves(c),
		"kinds": kinds(c),
		"chance": success_chance(c),
	}

static func resolve(c: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	CultivationManager.ensure_fields(c)
	if DeathManager.is_dead(c):
		return {"ok": false, "reason": "角色已死亡"}
	if not CultivationManager.can_breakthrough(c):
		return {"ok": false, "reason": "修為未滿"}
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var p := preview(c)
	var next_idx := int(c["realm_index"]) + 1
	if rng.randf() <= float(p["chance"]):
		c["realm_index"] = next_idx
		c["realm"] = p["next_realm"]
		c["cultivation"] = 0.0
		c["tribulations_survived"] = int(c.get("tribulations_survived", 0)) + 1
		return {"ok": true, "success": true, "chance": p["chance"], "realm": p["next_realm"],
			"tribulation_strength": p["strength"], "waves": p["waves"], "kinds": p["kinds"],
			"lifespan": GameTables.lifespan(c.get("race", "human"), next_idx)}
	var cause := "渡劫失敗・%s" % "、".join(p["kinds"])
	var rec := DeathManager.record_death(c, cause)
	return {"ok": true, "success": false, "chance": p["chance"], "realm": c["realm"],
		"tribulation_strength": p["strength"], "waves": p["waves"], "kinds": p["kinds"],
		"death_record": rec, "reincarnation_ready": true}
