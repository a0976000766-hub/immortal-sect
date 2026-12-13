class_name ExplorationManager
extends RefCounted
## Phase 8：探索。野外/妖獸/秘境/奇遇/洞府/尋寶/世界BOSS，隨機事件與材料掉落（接入輪迴材料）。
## 數值全在 data/tables.json exploration 區。

static func _cfg() -> Dictionary:
	return GameTables.load_tables().get("exploration", {})

static func zones() -> Array:
	return _cfg().get("zones", [])

static func zone_by_id(zone_id: String) -> Dictionary:
	for z in zones():
		if str(z.get("id", "")) == zone_id: return z
	return zones()[0] if not zones().is_empty() else {}

static func ensure_fields(c: Dictionary) -> Dictionary:
	SectManager.ensure_fields(c)
	ReincarnationManager.ensure_fields(c)
	if not c.has("exploration") or not (c["exploration"] is Dictionary):
		c["exploration"] = {"zone": "wild", "explorations": 0, "discoveries": 0, "boss_defeated": 0}
	return c["exploration"]

static func can_enter(c: Dictionary, zone_id: String) -> bool:
	return int(c.get("realm_index", 0)) >= int(zone_by_id(zone_id).get("min_realm", 0))

static func travel(c: Dictionary, zone_id: String) -> Dictionary:
	var z := zone_by_id(zone_id)
	if z.is_empty(): return {"ok": false, "reason": "未知區域"}
	if not can_enter(c, zone_id):
		var realms: Array = GameTables.load_tables().get("realms", [])
		var need := str(realms[int(z.get("min_realm", 0))]) if int(z.get("min_realm", 0)) < realms.size() else "更高境界"
		return {"ok": false, "reason": "需達%s境界才能前往%s" % [need, z.get("name", "")]}
	ensure_fields(c)["zone"] = zone_id
	return {"ok": true, "zone": z}

static func _apply_rewards(c: Dictionary, ev: Dictionary, danger: int) -> Dictionary:
	var res_gained := {}
	for k in ev.get("resources", {}):
		var amt := int(round(float(int(ev["resources"][k]) * danger) * SectManager.exploration_reward_multiplier(c)))
		SectManager.add_resource(c, k, amt)
		res_gained[k] = amt
	var mat_gained := {}
	for k in ev.get("materials", {}):
		var amt := int(ev["materials"][k])
		ReincarnationManager.grant_material(c, k, amt)
		mat_gained[k] = amt
	var cult := int(round(float(int(ev.get("cultivation", 0)) * danger) * SectManager.exploration_reward_multiplier(c)))
	c["cultivation"] = float(c.get("cultivation", 0.0)) + float(cult)
	return {"resources": res_gained, "materials": mat_gained, "cultivation": cult}

## 在目前區域探索一次，隨機事件（權重資料表）。
static func explore(c: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	if DeathManager.is_dead(c): return {"ok": false, "reason": "角色已死亡"}
	var ex := ensure_fields(c)
	var z := zone_by_id(str(ex.get("zone", "wild")))
	if str(z.get("id", "")) == "boss":
		return challenge_boss(c, rng)
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var events: Array = _cfg().get("events", [])
	var total := 0.0
	for e in events: total += float(e.get("weight", 1.0))
	var roll := rng.randf() * total
	var ev: Dictionary = events[-1]
	for e in events:
		roll -= float(e.get("weight", 1.0))
		if roll <= 0.0:
			ev = e
			break
	ex["explorations"] = int(ex.get("explorations", 0)) + 1
	ex["discoveries"] = int(ex.get("discoveries", 0)) + 1
	var rewards := _apply_rewards(c, ev, int(z.get("danger", 1)))
	var bp_drop := InventoryManager.roll_backpack_drop(c, int(z.get("danger", 1)), rng)
	return {"ok": true, "zone": z, "event": ev, "event_name": str(ev.get("name", "")),
		"resources": rewards["resources"], "materials": rewards["materials"], "cultivation": rewards["cultivation"],
		"backpack": bp_drop}

## 世界BOSS：戰力 = 境界/資質/修為估算，勝得大量資源與輪迴材料，敗損失部分修為（不死亡）。
static func boss_power(c: Dictionary) -> float:
	return float(_cfg().get("boss", {}).get("power_base", 120)) * (1.0 + float(int(c.get("realm_index", 0))) * 0.35)

static func player_power(c: Dictionary) -> float:
	return 40.0 + float(int(c.get("realm_index", 0))) * 55.0 + float(c.get("aptitude", 50)) * 0.8 + float(c.get("cultivation", 0.0)) * 0.01

static func challenge_boss(c: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	if DeathManager.is_dead(c): return {"ok": false, "reason": "角色已死亡"}
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var ex := ensure_fields(c)
	ex["explorations"] = int(ex.get("explorations", 0)) + 1
	var boss: Dictionary = _cfg().get("boss", {})
	var chance := clampf(player_power(c) / maxf(player_power(c) + boss_power(c), 1.0), 0.05, 0.95)
	if rng.randf() <= chance:
		ex["boss_defeated"] = int(ex.get("boss_defeated", 0)) + 1
		var rewards := _apply_rewards(c, {"resources": boss.get("reward_resources", {}),
			"materials": boss.get("reward_materials", {}), "cultivation": int(boss.get("cultivation", 0))}, 1)
		var bp_drop := InventoryManager.roll_backpack_drop(c, 5, rng,
			float(GameTables.load_tables().get("backpack", {}).get("drop", {}).get("boss_chance", 0.25)))
		return {"ok": true, "boss": true, "success": true, "event_name": "擊敗世界BOSS・%s" % boss.get("name", ""),
			"chance": chance, "resources": rewards["resources"], "materials": rewards["materials"], "cultivation": rewards["cultivation"],
			"backpack": bp_drop}
	var loss := int(float(c.get("cultivation", 0.0)) * 0.1)
	c["cultivation"] = maxf(float(c.get("cultivation", 0.0)) - float(loss), 0.0)
	return {"ok": true, "boss": true, "success": false, "event_name": "挑戰世界BOSS・%s失敗" % boss.get("name", ""),
		"chance": chance, "cultivation_loss": loss, "resources": {}, "materials": {}, "cultivation": 0}
