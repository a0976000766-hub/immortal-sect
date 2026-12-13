class_name GameTables
extends RefCounted
## 數值表載入（data/tables.json，不寫死邏輯）

static var _cache: Dictionary = {}

static func load_tables() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	var f := FileAccess.open("res://data/tables.json", FileAccess.READ)
	if f == null:
		push_error("tables.json missing")
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("tables.json invalid")
		return {}
	_cache = parsed
	return _cache

static func lifespan(race: String, realm_index: int) -> int:
	var t := load_tables()
	var arr: Array = t.get("lifespan", {}).get(race, [])
	if realm_index < 0 or realm_index >= arr.size():
		return 0
	return int(arr[realm_index])

static func tribulation_strength(realm_name: String, race: String, aptitude_mult: float = 1.0, destiny_mult: float = 1.0) -> float:
	var t := load_tables()
	var base := float(t.get("tribulation_base", {}).get(realm_name, 0))
	var race_mult := float(t.get("race_tribulation_multiplier", {}).get(race, 1.0))
	return base * race_mult * aptitude_mult * destiny_mult

static func race_tribulation_multiplier(race: String) -> float:
	return float(load_tables().get("race_tribulation_multiplier", {}).get(race, 1.0))
