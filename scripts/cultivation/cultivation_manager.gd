class_name CultivationManager
extends RefCounted
## Phase 3：靈根 / 修煉 / 境界突破。數值全來自 data/tables.json。
## Phase 6：breakthrough() 委派 TribulationManager 渡劫判定。

static func _cfg() -> Dictionary:
	return GameTables.load_tables().get("cultivation", {})

static func ensure_fields(c: Dictionary) -> Dictionary:
	if not c.has("realm_index"): c["realm_index"] = 0
	if not c.has("cultivation"): c["cultivation"] = 0.0
	RaceTraitManager.ensure_fields(c)
	var realms: Array = GameTables.load_tables().get("realms", [])
	var idx := clampi(int(c["realm_index"]), 0, maxi(realms.size() - 1, 0))
	c["realm_index"] = idx
	if realms.size() > 0: c["realm"] = realms[idx]
	return c

static func required(c: Dictionary) -> float:
	ensure_fields(c)
	var arr: Array = _cfg().get("realm_required", [])
	var idx := int(c["realm_index"])
	if idx < 0 or idx >= arr.size(): return 0.0
	return float(arr[idx])

static func is_max_realm(c: Dictionary) -> bool:
	return required(c) <= 0.0

static func spirit_root_multiplier(c: Dictionary) -> float:
	return float(_cfg().get("spirit_root_multiplier", {}).get(c.get("spirit_root", ""), 1.0))

static func aptitude_multiplier(c: Dictionary) -> float:
	var cfg := _cfg()
	return float(cfg.get("aptitude_base", 0.5)) + float(c.get("aptitude", 50)) * float(cfg.get("aptitude_scale", 0.01))

static func race_multiplier(c: Dictionary) -> float:
	ensure_fields(c)
	var arr: Array = GameTables.load_tables().get("cultivation_efficiency", {}).get(c.get("race", "human"), [])
	var idx := int(c["realm_index"])
	if idx < 0 or idx >= arr.size(): return 1.0
	return float(arr[idx])

static func efficiency(c: Dictionary) -> float:
	return race_multiplier(c) * spirit_root_multiplier(c) * aptitude_multiplier(c) * RaceTraitManager.efficiency_multiplier(c) * ReincarnationManager.memory_efficiency_multiplier(c) * TribulationManager.quench_efficiency_multiplier(c) * SectManager.cultivation_multiplier(c)

static func rate_per_second(c: Dictionary, meditating: bool = false) -> float:
	if is_max_realm(c): return 0.0
	var r := float(_cfg().get("base_rate_per_second", 1.0)) * efficiency(c)
	if meditating: r *= float(_cfg().get("meditation_multiplier", 5.0))
	return r

static func gain(c: Dictionary, seconds: float, meditating: bool = false) -> float:
	ensure_fields(c)
	if seconds <= 0.0 or is_max_realm(c): return 0.0
	var before := float(c["cultivation"])
	c["cultivation"] = minf(before + rate_per_second(c, meditating) * seconds, required(c))
	return float(c["cultivation"]) - before

static func progress(c: Dictionary) -> float:
	var req := required(c)
	if req <= 0.0: return 1.0
	return clampf(float(c.get("cultivation", 0.0)) / req, 0.0, 1.0)

static func can_breakthrough(c: Dictionary) -> bool:
	return not is_max_realm(c) and float(c.get("cultivation", 0.0)) >= required(c)

static func success_chance(c: Dictionary) -> float:
	ensure_fields(c)
	var arr: Array = _cfg().get("breakthrough_success", [])
	var idx := int(c["realm_index"])
	if idx < 0 or idx >= arr.size(): return 0.0
	# 資質微調 ±5%，夾在 5%~99%
	return clampf(float(arr[idx]) + (float(c.get("aptitude", 50)) - 50.0) * 0.001, 0.05, 0.99)

static func breakthrough(c: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	# Phase 6：突破即渡劫，成敗由 TribulationManager 判定（失敗死亡，不可復活）
	return TribulationManager.resolve(c, rng)
