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

static func tiers() -> Array:
	return _cfg().get("tiers", [])

static func tier_by_id(tier_id: String) -> Dictionary:
	for t in tiers():
		if str(t.get("id", "")) == tier_id: return t
	return tiers()[0] if not tiers().is_empty() else {}

## 分級權重：資質與境界越高，高階劫權重越大（資料表 slope 控制）。
static func tier_weights(c: Dictionary) -> Array:
	var apt_factor := clampf((float(c.get("aptitude", 50)) - 50.0) / 50.0, -1.0, 1.0)
	var realm_factor := clampf(float(c.get("realm_index", 0)) / 8.0, 0.0, 1.0)
	var weights: Array = []
	for t in tiers():
		var w := float(t.get("base_weight", 1.0))
		w *= maxf(0.05, 1.0 + apt_factor * float(t.get("aptitude_slope", 0.0)))
		w *= maxf(0.05, 1.0 + realm_factor * float(t.get("realm_slope", 0.0)))
		weights.append(w)
	return weights

static func tier_probabilities(c: Dictionary) -> Array:
	var weights := tier_weights(c)
	var total := 0.0
	for w in weights: total += float(w)
	var probs: Array = []
	for w in weights: probs.append(float(w) / total if total > 0.0 else 0.0)
	return probs

static func roll_tier(c: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var probs := tier_probabilities(c)
	var roll := rng.randf()
	var acc := 0.0
	for i in range(tiers().size()):
		acc += float(probs[i])
		if roll <= acc:
			var t: Dictionary = tiers()[i].duplicate(true)
			t["probability"] = float(probs[i])
			return t
	var last: Dictionary = tiers()[-1].duplicate(true)
	last["probability"] = float(probs[-1])
	return last

## 目前待渡劫級：警告面板 preview 時擲定並存入角色，resolve 沿用同一劫級。
static func pending_tier(c: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var tier_id := str(c.get("pending_tribulation_tier", ""))
	if tier_id != "":
		var t := tier_by_id(tier_id)
		if not t.is_empty(): return t
	var rolled := roll_tier(c, rng)
	c["pending_tribulation_tier"] = str(rolled.get("id", "sanjiu"))
	return rolled

static func lightning_types() -> Array:
	return _cfg().get("special_lightning", [])

static func lightning_by_id(lid: String) -> Dictionary:
	for t in lightning_types():
		if str(t.get("id", "")) == lid: return t
	return lightning_types()[0] if not lightning_types().is_empty() else {}

## 特殊雷種權重：劫級/資質/境界/種族共同影響（資料表）。
static func lightning_weights(c: Dictionary) -> Array:
	var tier_id := str(pending_tier(c).get("id", "sanjiu"))
	var apt_factor := clampf((float(c.get("aptitude", 50)) - 50.0) / 50.0, -1.0, 1.0)
	var realm_factor := clampf(float(c.get("realm_index", 0)) / 8.0, 0.0, 1.0)
	var weights: Array = []
	for t in lightning_types():
		var w := float(t.get("base_weight", 1.0))
		w *= maxf(0.02, 1.0 + apt_factor * float(t.get("aptitude_slope", 0.0)))
		w *= maxf(0.02, 1.0 + realm_factor * float(t.get("realm_slope", 0.0)))
		w *= float(t.get("tier_weight", {}).get(tier_id, 1.0))
		w *= float(t.get("race_weight", {}).get(c.get("race", "human"), 1.0))
		weights.append(w)
	return weights

static func lightning_probabilities(c: Dictionary) -> Array:
	var weights := lightning_weights(c)
	var total := 0.0
	for w in weights: total += float(w)
	var probs: Array = []
	for w in weights: probs.append(float(w) / total if total > 0.0 else 0.0)
	return probs

static func roll_lightning(c: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var probs := lightning_probabilities(c)
	var roll := rng.randf()
	var acc := 0.0
	for i in range(lightning_types().size()):
		acc += float(probs[i])
		if roll <= acc:
			var t: Dictionary = lightning_types()[i].duplicate(true)
			t["probability"] = float(probs[i])
			return t
	var last: Dictionary = lightning_types()[-1].duplicate(true)
	last["probability"] = float(probs[-1])
	return last

static func pending_lightning(c: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var lid := str(c.get("pending_lightning_id", ""))
	if lid != "":
		var t := lightning_by_id(lid)
		if not t.is_empty(): return t
	var rolled := roll_lightning(c, rng)
	c["pending_lightning_id"] = str(rolled.get("id", "normal"))
	return rolled

## 雷種淬體增益倍率（渡劫成功機率獲得，永久小幅效率加成）。
static func quench_efficiency_multiplier(c: Dictionary) -> float:
	return 1.0 + float(c.get("lightning_quench", {}).get("efficiency_bonus", 0.0))

static func waves(c: Dictionary) -> int:
	return int(pending_tier(c).get("bolts", 27))

static func strength(c: Dictionary) -> float:
	return GameTables.tribulation_strength(next_realm(c), c.get("race", "human"),
		aptitude_multiplier(c), destiny_multiplier(c)) * float(pending_tier(c).get("strength_multiplier", 1.0)) * float(pending_lightning(c).get("strength_multiplier", 1.0))

static func success_chance(c: Dictionary) -> float:
	var arr: Array = GameTables.load_tables().get("cultivation", {}).get("breakthrough_success", [])
	var idx := int(c.get("realm_index", 0))
	var base := float(arr[idx]) if idx >= 0 and idx < arr.size() else 0.0
	var race_penalty := (GameTables.race_tribulation_multiplier(c.get("race", "human")) - 1.0) * float(_cfg().get("race_success_penalty", 0.08))
	return clampf(base - race_penalty - float(pending_tier(c).get("success_penalty", 0.0)) - float(pending_lightning(c).get("success_penalty", 0.0)) + (float(c.get("aptitude", 50)) - 50.0) * 0.001, 0.05, 0.99)

static func preview(c: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var t := GameTables.load_tables()
	var tier := pending_tier(c, rng)
	var lightning := pending_lightning(c, rng)
	return {
		"lightning": lightning,
		"lightning_name": str(lightning.get("name", "凡雷")),
		"lightning_probabilities": lightning_probabilities(c),
		"tier": tier,
		"tier_name": str(tier.get("name", "三九天劫")),
		"bolts": int(tier.get("bolts", 27)),
		"tier_probabilities": tier_probabilities(c),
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
	var p := preview(c, rng)
	c.erase("pending_tribulation_tier")
	c.erase("pending_lightning_id")
	var next_idx := int(c["realm_index"]) + 1
	if rng.randf() <= float(p["chance"]):
		c["realm_index"] = next_idx
		c["realm"] = p["next_realm"]
		c["cultivation"] = 0.0
		c["tribulations_survived"] = int(c.get("tribulations_survived", 0)) + 1
		var quench := {}
		var lt: Dictionary = p["lightning"]
		if rng.randf() <= float(lt.get("quench_chance", 0.0)):
			quench = {"id": str(lt.get("id", "")), "name": str(lt.get("name", "")) + "淬體",
				"efficiency_bonus": float(lt.get("quench_efficiency_bonus", 0.0)),
				"lifespan_years": int(lt.get("quench_lifespan_years", 0))}
			var old_bonus := float(c.get("lightning_quench", {}).get("efficiency_bonus", 0.0))
			if float(quench["efficiency_bonus"]) >= old_bonus:
				c["lightning_quench"] = quench
			c["lifespan_bonus_years"] = float(c.get("lifespan_bonus_years", 0.0)) + float(quench["lifespan_years"])
		return {"ok": true, "success": true, "chance": p["chance"], "realm": p["next_realm"], "quench": quench,
			"tribulation_strength": p["strength"], "waves": p["waves"], "kinds": p["kinds"], "tier_name": p["tier_name"], "bolts": p["bolts"], "lightning_name": p["lightning_name"],
			"lifespan": GameTables.lifespan(c.get("race", "human"), next_idx)}
	var cause := "渡劫失敗・%s・%s・%s" % [p["tier_name"], p["lightning_name"], "、".join(p["kinds"])]
	var rec := DeathManager.record_death(c, cause)
	return {"ok": true, "success": false, "chance": p["chance"], "realm": c["realm"],
		"tribulation_strength": p["strength"], "waves": p["waves"], "kinds": p["kinds"], "tier_name": p["tier_name"], "bolts": p["bolts"], "lightning_name": p["lightning_name"],
		"death_record": rec, "reincarnation_ready": true}
