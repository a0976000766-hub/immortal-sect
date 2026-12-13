class_name LifespanManager
extends RefCounted
## Phase 4：壽元上限/剩餘/延壽道具接口。基礎壽元來自 tables.json，延壽累計在 lifespan_bonus_years。

static func ensure_fields(c: Dictionary) -> Dictionary:
	CalendarManager.ensure_fields(c)
	if not c.has("lifespan_bonus_years"): c["lifespan_bonus_years"] = 0.0
	if not c.has("alive"): c["alive"] = true
	return c

static func max_years(c: Dictionary) -> float:
	ensure_fields(c)
	CultivationManager.ensure_fields(c)
	return float(GameTables.lifespan(str(c.get("race", "human")), int(c["realm_index"]))) + float(c["lifespan_bonus_years"])

static func age(c: Dictionary) -> float:
	ensure_fields(c)
	return float(c["age_years"])

static func remaining_years(c: Dictionary) -> float:
	return maxf(max_years(c) - age(c), 0.0)

static func is_expired(c: Dictionary) -> bool:
	return age(c) >= max_years(c)

static func apply_extension(c: Dictionary, years: float) -> Dictionary:
	ensure_fields(c)
	if not bool(c.get("alive", true)):
		return {"ok": false, "reason": "角色已死亡，延壽道具無法復活"}
	if years <= 0.0:
		return {"ok": false, "reason": "延壽年數無效"}
	c["lifespan_bonus_years"] = float(c["lifespan_bonus_years"]) + years
	return {"ok": true, "added_years": years, "max_years": max_years(c), "remaining_years": remaining_years(c)}

## 延壽道具接口（道具系統 Phase 9 接入背包消耗；此處只驗證道具表與套用效果）
static func use_lifespan_item(c: Dictionary, item_name: String) -> Dictionary:
	var items: Dictionary = GameTables.load_tables().get("lifespan_items", {})
	if not items.has(item_name):
		return {"ok": false, "reason": "未知延壽道具"}
	var r := apply_extension(c, float(items[item_name].get("years", 0)))
	r["item"] = item_name
	return r

static func format(c: Dictionary) -> String:
	return "年齡 %d 歲・壽元 %d / %d 年（剩 %d 年）" % [int(floor(age(c))), int(floor(age(c))), int(max_years(c)), int(floor(remaining_years(c)))]
