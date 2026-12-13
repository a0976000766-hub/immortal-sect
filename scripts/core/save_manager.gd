class_name SaveManager
extends RefCounted
## 存檔系統：user:// JSON、版本、損壞處理、多角色槽

const SAVE_PATH := "user://saves.json"
const SAVE_VERSION := 1
const MAX_SLOTS := 3

static func _empty() -> Dictionary:
	return {"version": SAVE_VERSION, "slots": {}}

static func load_all(path: String = SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _empty()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return _empty()
	var text := f.get_as_text()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("slots"):
		# 損壞存檔：備份後回退空存檔，不崩潰
		var bak := FileAccess.open(path + ".bak", FileAccess.WRITE)
		if bak != null:
			bak.store_string(text)
		push_warning("存檔損壞，已備份並重置")
		return _empty()
	return parsed

static func save_all(data: Dictionary, path: String = SAVE_PATH) -> bool:
	data["version"] = SAVE_VERSION
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	return true

static func save_character(slot: int, character: Dictionary, path: String = SAVE_PATH) -> bool:
	if slot < 0 or slot >= MAX_SLOTS:
		return false
	var data := load_all(path)
	character["last_saved_unix"] = Time.get_unix_time_from_system()
	data["slots"][str(slot)] = {"character": character, "saved_at": Time.get_datetime_string_from_system(), "saved_at_unix": character["last_saved_unix"]}
	return save_all(data, path)

static func load_character(slot: int, path: String = SAVE_PATH) -> Dictionary:
	var data := load_all(path)
	var entry: Variant = data["slots"].get(str(slot), null)
	if typeof(entry) != TYPE_DICTIONARY:
		return {}
	return entry.get("character", {})

static func delete_character(slot: int, path: String = SAVE_PATH) -> bool:
	var data := load_all(path)
	data["slots"].erase(str(slot))
	return save_all(data, path)
