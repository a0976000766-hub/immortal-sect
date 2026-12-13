class_name CalendarManager
extends RefCounted
## Phase 4：曆法（年月日時辰季節）。數值來自 data/tables.json time 區。

const SHICHEN := ["子時", "丑時", "寅時", "卯時", "辰時", "巳時", "午時", "未時", "申時", "酉時", "戌時", "亥時"]

static func cfg() -> Dictionary:
	return GameTables.load_tables().get("time", {})

static func days_per_year() -> int:
	return int(cfg().get("days_per_month", 30)) * int(cfg().get("months_per_year", 12))

static func ensure_fields(c: Dictionary) -> Dictionary:
	if not c.has("calendar") or typeof(c["calendar"]) != TYPE_DICTIONARY:
		c["calendar"] = {
			"year": int(cfg().get("start_year", 1)),
			"month": int(cfg().get("start_month", 1)),
			"day": int(cfg().get("start_day", 1)),
			"hour": float(cfg().get("start_hour", 8.0)),
		}
	if not c.has("elapsed_game_hours"): c["elapsed_game_hours"] = 0.0
	if not c.has("age_years"): c["age_years"] = 16.0
	return c

static func advance_hours(c: Dictionary, game_hours: float) -> void:
	ensure_fields(c)
	if game_hours <= 0.0: return
	c["elapsed_game_hours"] = float(c["elapsed_game_hours"]) + game_hours
	c["age_years"] = float(c["age_years"]) + game_hours / (24.0 * float(days_per_year()))
	var cal: Dictionary = c["calendar"]
	var total := float(cal["hour"]) + game_hours
	var add_days := int(floor(total / 24.0))
	cal["hour"] = total - float(add_days) * 24.0
	var dpm := int(cfg().get("days_per_month", 30))
	var mpy := int(cfg().get("months_per_year", 12))
	var day_index := (int(cal["year"]) - 1) * dpm * mpy + (int(cal["month"]) - 1) * dpm + (int(cal["day"]) - 1) + add_days
	cal["year"] = day_index / (dpm * mpy) + 1
	var rem := day_index % (dpm * mpy)
	cal["month"] = rem / dpm + 1
	cal["day"] = rem % dpm + 1
	c["calendar"] = cal

static func season(c: Dictionary) -> String:
	ensure_fields(c)
	var seasons: Array = cfg().get("seasons", ["春", "夏", "秋", "冬"])
	var m := int(c["calendar"]["month"])
	return str(seasons[clampi((m - 1) / 3, 0, seasons.size() - 1)])

static func shichen(c: Dictionary) -> String:
	ensure_fields(c)
	var h := float(c["calendar"]["hour"])
	return SHICHEN[int(floor(fmod(h + 1.0, 24.0) / 2.0)) % 12]

static func hour(c: Dictionary) -> float:
	ensure_fields(c)
	return float(c["calendar"]["hour"])

static func is_night(c: Dictionary) -> bool:
	var h := hour(c)
	return h < 6.0 or h >= 18.0

static func format(c: Dictionary) -> String:
	ensure_fields(c)
	var cal: Dictionary = c["calendar"]
	return "第%d年 %d月%d日 %s %02d時・%s季" % [int(cal["year"]), int(cal["month"]), int(cal["day"]), shichen(c), int(floor(float(cal["hour"]))), season(c)]
