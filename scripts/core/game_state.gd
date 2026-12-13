class_name GameState
extends RefCounted
## 跨場景共享的目前角色（創角/讀檔後進入 3D 世界）

static var current_character: Dictionary = {}
static var current_slot: int = 0
