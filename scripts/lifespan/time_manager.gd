class_name GameTimeManager
extends RefCounted
## Phase 4：遊戲時間推進（現實1分鐘=遊戲1小時）+ 離線進度結算。
## 推進同時消耗壽元（年齡增長）並做死亡判定；離線修為以 offline_rate_fraction 結算。

static func real_seconds_per_game_hour() -> float:
	return float(CalendarManager.cfg().get("real_seconds_per_game_hour", 60))

static func ensure_fields(c: Dictionary) -> Dictionary:
	DeathManager.ensure_fields(c)
	CultivationManager.ensure_fields(c)
	return c

## 推進現實秒數。回傳 {game_hours, died}
static func advance_real_seconds(c: Dictionary, real_seconds: float) -> Dictionary:
	ensure_fields(c)
	if real_seconds <= 0.0 or DeathManager.is_dead(c):
		return {"game_hours": 0.0, "died": false}
	var game_hours := real_seconds / real_seconds_per_game_hour()
	CalendarManager.advance_hours(c, game_hours)
	return {"game_hours": game_hours, "died": DeathManager.check_lifespan_death(c)}

## 離線結算：以存檔時間戳 last_saved_unix 計算，上限 offline_cap_real_hours。
## 回傳摘要供 UI 顯示；無時間戳（新角色）只補上時間戳不結算。
static func settle_offline(c: Dictionary, now_unix: float = -1.0) -> Dictionary:
	ensure_fields(c)
	if now_unix < 0.0:
		now_unix = Time.get_unix_time_from_system()
	var last := float(c.get("last_saved_unix", 0.0))
	c["last_saved_unix"] = now_unix
	if last <= 0.0 or DeathManager.is_dead(c):
		return {"offline_real_seconds": 0.0, "game_hours": 0.0, "cultivation_gained": 0.0, "died": false}
	var cap := float(CalendarManager.cfg().get("offline_cap_real_hours", 72)) * 3600.0
	var offline := clampf(now_unix - last, 0.0, cap)
	if offline < 60.0:
		return {"offline_real_seconds": offline, "game_hours": 0.0, "cultivation_gained": 0.0, "died": false}
	var fraction := float(GameTables.load_tables().get("cultivation", {}).get("offline_rate_fraction", 0.5))
	var gained := CultivationManager.gain(c, offline * fraction, false)
	var adv := advance_real_seconds(c, offline)
	return {
		"offline_real_seconds": offline,
		"game_hours": float(adv["game_hours"]),
		"cultivation_gained": gained,
		"died": bool(adv["died"]),
	}
