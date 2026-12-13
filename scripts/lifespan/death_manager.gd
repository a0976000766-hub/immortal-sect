class_name DeathManager
extends RefCounted
## Phase 4：死亡判定與死亡紀錄。輪迴轉世 Phase 7 以 death_record / reincarnation_ready 為接口，
## 死亡後不可直接復活原角色（延壽道具亦不可，見 LifespanManager）。

static func ensure_fields(c: Dictionary) -> Dictionary:
	LifespanManager.ensure_fields(c)
	if not c.has("death_records"): c["death_records"] = []
	if not c.has("reincarnation_ready"): c["reincarnation_ready"] = false
	return c

static func is_dead(c: Dictionary) -> bool:
	ensure_fields(c)
	return not bool(c.get("alive", true))

static func record_death(c: Dictionary, cause: String) -> Dictionary:
	ensure_fields(c)
	if is_dead(c) and c.has("death_record"):
		return c["death_record"]
	c["alive"] = false
	c["reincarnation_ready"] = true
	var rec := {
		"name": str(c.get("name", "")),
		"race": str(c.get("race", "")),
		"realm": str(c.get("realm", "")),
		"age_years": LifespanManager.age(c),
		"cause": cause,
		"calendar": CalendarManager.format(c),
		"reincarnations": int(c.get("reincarnations", 0)),
	}
	c["death_record"] = rec
	var records: Array = c["death_records"]
	records.append(rec)
	c["death_records"] = records
	return rec

## 每幀/結算後呼叫：壽元耗盡即死亡。回傳是否本次新死亡。
static func check_lifespan_death(c: Dictionary) -> bool:
	ensure_fields(c)
	if is_dead(c): return false
	if LifespanManager.is_expired(c):
		record_death(c, "壽元耗盡")
		return true
	return false
