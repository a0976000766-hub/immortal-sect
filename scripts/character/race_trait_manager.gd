class_name RaceTraitManager
extends RefCounted
## Phase 5：人妖魔種族差異深化。所有倍率/門檻/冷卻均來自 data/tables.json。

static func _cfg() -> Dictionary:
	return GameTables.load_tables().get("race_traits", {})

static func ensure_fields(c: Dictionary) -> Dictionary:
	if not c.has("race_state") or not (c["race_state"] is Dictionary):
		c["race_state"] = {}
	var s: Dictionary = c["race_state"]
	if not s.has("demonized_remaining"): s["demonized_remaining"] = 0.0
	if not s.has("demonize_cooldown"): s["demonize_cooldown"] = 0.0
	if not s.has("backlash_remaining"): s["backlash_remaining"] = 0.0
	c["race_state"] = s
	return c

static func human_late_bonus(c: Dictionary) -> float:
	if c.get("race", "") != "human":
		return 1.0
	var arr: Array = _cfg().get("human", {}).get("late_realm_bonus", [])
	var idx := int(c.get("realm_index", 0))
	return float(arr[idx]) if idx >= 0 and idx < arr.size() else 1.0

static func bloodline_stage(c: Dictionary) -> Dictionary:
	if c.get("race", "") != "demon_beast":
		return {}
	var realm := int(c.get("realm_index", 0))
	var current: Dictionary = {}
	for stage in _cfg().get("demon_beast", {}).get("bloodline_stages", []):
		if realm >= int(stage.get("min_realm", 0)):
			current = stage
	return current

static func bloodline_multiplier(c: Dictionary) -> float:
	var stage := bloodline_stage(c)
	return float(stage.get("efficiency_multiplier", 1.0)) if not stage.is_empty() else 1.0

static func talent_multiplier(c: Dictionary) -> float:
	var effects: Dictionary = _cfg().get("talent_effects", {})
	var mult := 1.0
	for talent in c.get("talents", []):
		mult *= float(effects.get(talent, {}).get("efficiency_multiplier", 1.0))
	return mult

static func demonization_cfg() -> Dictionary:
	return _cfg().get("demon", {}).get("demonization", {})

static func is_demonized(c: Dictionary) -> bool:
	ensure_fields(c)
	return c.get("race", "") == "demon" and float(c["race_state"].get("demonized_remaining", 0.0)) > 0.0

static func is_backlash(c: Dictionary) -> bool:
	ensure_fields(c)
	return c.get("race", "") == "demon" and not is_demonized(c) and float(c["race_state"].get("backlash_remaining", 0.0)) > 0.0

static func demonization_multiplier(c: Dictionary) -> float:
	ensure_fields(c)
	if c.get("race", "") != "demon":
		return 1.0
	if is_demonized(c):
		return float(demonization_cfg().get("efficiency_multiplier", 1.0))
	if float(c["race_state"].get("backlash_remaining", 0.0)) > 0.0:
		return float(demonization_cfg().get("backlash_efficiency_multiplier", 1.0))
	return 1.0

static func efficiency_multiplier(c: Dictionary) -> float:
	return human_late_bonus(c) * bloodline_multiplier(c) * talent_multiplier(c) * demonization_multiplier(c)

static func activate_demonization(c: Dictionary) -> Dictionary:
	ensure_fields(c)
	if c.get("race", "") != "demon":
		return {"ok": false, "reason": "只有魔族可魔化"}
	var s: Dictionary = c["race_state"]
	if float(s.get("demonized_remaining", 0.0)) > 0.0:
		return {"ok": false, "reason": "魔化中"}
	if float(s.get("demonize_cooldown", 0.0)) > 0.0:
		return {"ok": false, "reason": "魔化冷卻中", "cooldown": float(s["demonize_cooldown"])}
	var cfg := demonization_cfg()
	s["demonized_remaining"] = float(cfg.get("duration_seconds", 30.0))
	s["demonize_cooldown"] = float(cfg.get("cooldown_seconds", 90.0))
	s["backlash_remaining"] = 0.0
	c["race_state"] = s
	return {"ok": true, "duration": float(s["demonized_remaining"]), "cooldown": float(s["demonize_cooldown"])}

## 推進魔化/冷卻/反噬；魔化結束時回傳反噬事件。
static func tick(c: Dictionary, delta: float) -> Dictionary:
	ensure_fields(c)
	if delta <= 0.0:
		return {}
	var s: Dictionary = c["race_state"]
	var event := {}
	var was_demonized := float(s.get("demonized_remaining", 0.0)) > 0.0
	s["demonized_remaining"] = maxf(0.0, float(s.get("demonized_remaining", 0.0)) - delta)
	s["demonize_cooldown"] = maxf(0.0, float(s.get("demonize_cooldown", 0.0)) - delta)
	s["backlash_remaining"] = maxf(0.0, float(s.get("backlash_remaining", 0.0)) - delta)
	if was_demonized and float(s["demonized_remaining"]) <= 0.0:
		var cfg := demonization_cfg()
		var required := CultivationManager.required(c)
		var loss := minf(float(c.get("cultivation", 0.0)), required * float(cfg.get("backlash_cultivation_loss_fraction", 0.0)))
		c["cultivation"] = maxf(0.0, float(c.get("cultivation", 0.0)) - loss)
		s["backlash_remaining"] = float(cfg.get("backlash_debuff_seconds", 0.0))
		event = {"backlash": true, "cultivation_loss": loss, "debuff_seconds": float(s["backlash_remaining"])}
	c["race_state"] = s
	return event

static func status_text(c: Dictionary) -> String:
	ensure_fields(c)
	match str(c.get("race", "")):
		"human":
			return "人族・中後期悟道 ×%.2f・天劫 ×%.2f" % [human_late_bonus(c), GameTables.race_tribulation_multiplier("human")]
		"demon_beast":
			var stage := bloodline_stage(c)
			return "妖族・%s ×%.2f・天劫 ×%.2f" % [stage.get("name", "血脈"), bloodline_multiplier(c), GameTables.race_tribulation_multiplier("demon_beast")]
		"demon":
			var s: Dictionary = c["race_state"]
			if is_demonized(c):
				return "魔族・魔化中 %d秒・修煉 ×%.2f・天劫 ×%.2f" % [ceili(float(s["demonized_remaining"])), demonization_multiplier(c), GameTables.race_tribulation_multiplier("demon")]
			if float(s.get("backlash_remaining", 0.0)) > 0.0:
				return "魔族・心魔反噬 %d秒・修煉 ×%.2f" % [ceili(float(s["backlash_remaining"])), demonization_multiplier(c)]
			if float(s.get("demonize_cooldown", 0.0)) > 0.0:
				return "魔族・魔化冷卻 %d秒・天劫 ×%.2f" % [ceili(float(s["demonize_cooldown"])), GameTables.race_tribulation_multiplier("demon")]
			return "魔族・魔化就緒・天劫 ×%.2f" % GameTables.race_tribulation_multiplier("demon")
	return ""
