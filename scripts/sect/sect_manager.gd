class_name SectManager
extends RefCounted
## Phase 8：宗門建設。11 種建築建造/升級/擺放/旋轉/拆除/資源生產，數值全在 data/tables.json sect 區。
## 佈局與資源存於角色 sect_state 欄位（勿與宗門名稱 sect 衝突），隨存檔保存。

static func _cfg() -> Dictionary:
	return GameTables.load_tables().get("sect", {})

static func catalog() -> Array:
	return _cfg().get("buildings", [])

static func building_cfg(type_id: String) -> Dictionary:
	for b in catalog():
		if str(b.get("id", "")) == type_id: return b
	return {}

static func ensure_fields(c: Dictionary) -> Dictionary:
	if not c.has("sect_state") or not (c["sect_state"] is Dictionary):
		c["sect_state"] = {"resources": _cfg().get("initial_resources", {}).duplicate(true), "buildings": [], "next_id": 1, "production_acc": {}}
	var s: Dictionary = c["sect_state"]
	if not s.has("resources"): s["resources"] = _cfg().get("initial_resources", {}).duplicate(true)
	if not s.has("buildings"): s["buildings"] = []
	if not s.has("next_id"): s["next_id"] = 1
	if not s.has("production_acc"): s["production_acc"] = {}
	return s

static func resource(c: Dictionary, name: String) -> int:
	return int(ensure_fields(c)["resources"].get(name, 0))

static func add_resource(c: Dictionary, name: String, amount: int) -> void:
	var s := ensure_fields(c)
	s["resources"][name] = int(s["resources"].get(name, 0)) + amount

static func cost_for(type_id: String, level: int) -> Dictionary:
	var base: Dictionary = building_cfg(type_id).get("base_cost", {})
	var mult := pow(float(_cfg().get("upgrade_cost_multiplier", 1.8)), float(maxi(level - 1, 0)))
	var out := {}
	for k in base: out[k] = int(ceil(float(base[k]) * mult))
	return out

static func can_afford(c: Dictionary, cost: Dictionary) -> bool:
	for k in cost:
		if resource(c, k) < int(cost[k]): return false
	return true

static func _pay(c: Dictionary, cost: Dictionary) -> void:
	for k in cost: add_resource(c, k, -int(cost[k]))

static func count_of(c: Dictionary, type_id: String) -> int:
	var n := 0
	for b in ensure_fields(c)["buildings"]:
		if str(b.get("type", "")) == type_id: n += 1
	return n

static func find_building(c: Dictionary, bid: int) -> Dictionary:
	for b in ensure_fields(c)["buildings"]:
		if int(b.get("id", 0)) == bid: return b
	return {}

static func latest_of(c: Dictionary, type_id: String) -> Dictionary:
	var found := {}
	for b in ensure_fields(c)["buildings"]:
		if str(b.get("type", "")) == type_id: found = b
	return found

## 建造：未指定位置時依 placement_slots 依序擺放。
static func build(c: Dictionary, type_id: String, pos := Vector2.INF, rot := 0.0) -> Dictionary:
	var cfg := building_cfg(type_id)
	if cfg.is_empty(): return {"ok": false, "reason": "未知建築"}
	var cost := cost_for(type_id, 1)
	if not can_afford(c, cost): return {"ok": false, "reason": "資源不足"}
	var s := ensure_fields(c)
	if pos == Vector2.INF:
		var slots: Array = _cfg().get("placement_slots", [[0, 12]])
		var slot: Array = slots[s["buildings"].size() % slots.size()]
		pos = Vector2(float(slot[0]), float(slot[1]))
	_pay(c, cost)
	var b := {"id": int(s["next_id"]), "type": type_id, "name": str(cfg.get("name", type_id)),
		"level": 1, "x": pos.x, "z": pos.y, "rot": rot}
	s["next_id"] = int(s["next_id"]) + 1
	s["buildings"].append(b)
	return {"ok": true, "building": b, "cost": cost}

static func upgrade(c: Dictionary, bid: int) -> Dictionary:
	var b := find_building(c, bid)
	if b.is_empty(): return {"ok": false, "reason": "建築不存在"}
	var max_level := int(_cfg().get("max_level", 5))
	if int(b["level"]) >= max_level: return {"ok": false, "reason": "已達最高等級"}
	var cost := cost_for(str(b["type"]), int(b["level"]) + 1)
	if not can_afford(c, cost): return {"ok": false, "reason": "資源不足"}
	_pay(c, cost)
	b["level"] = int(b["level"]) + 1
	return {"ok": true, "building": b, "cost": cost}

static func rotate_building(c: Dictionary, bid: int, delta := PI / 4.0) -> Dictionary:
	var b := find_building(c, bid)
	if b.is_empty(): return {"ok": false, "reason": "建築不存在"}
	b["rot"] = wrapf(float(b.get("rot", 0.0)) + delta, -PI, PI)
	return {"ok": true, "building": b}

static func move_building(c: Dictionary, bid: int, pos: Vector2) -> Dictionary:
	var b := find_building(c, bid)
	if b.is_empty(): return {"ok": false, "reason": "建築不存在"}
	b["x"] = pos.x
	b["z"] = pos.y
	return {"ok": true, "building": b}

static func demolish(c: Dictionary, bid: int) -> Dictionary:
	var s := ensure_fields(c)
	for i in range(s["buildings"].size()):
		var b: Dictionary = s["buildings"][i]
		if int(b.get("id", 0)) == bid:
			var refund := {}
			var ratio := float(_cfg().get("demolish_refund_ratio", 0.5))
			for lv in range(1, int(b["level"]) + 1):
				for k in cost_for(str(b["type"]), lv):
					refund[k] = int(refund.get(k, 0)) + int(floor(float(cost_for(str(b["type"]), lv)[k]) * ratio))
			for k in refund: add_resource(c, k, int(refund[k]))
			s["buildings"].remove_at(i)
			return {"ok": true, "refund": refund, "name": str(b.get("name", ""))}
	return {"ok": false, "reason": "建築不存在"}

## 資源生產：依遊戲小時累積（小數保留），回傳本次實際入帳。
static func tick_production(c: Dictionary, game_hours: float) -> Dictionary:
	var s := ensure_fields(c)
	var gained := {}
	if game_hours <= 0.0: return gained
	for b in s["buildings"]:
		var cfg := building_cfg(str(b["type"]))
		var res := str(cfg.get("production_resource", ""))
		if res == "": continue
		var rate := float(cfg.get("production_per_game_hour", 0.0)) * float(int(b["level"]))
		var acc := float(s["production_acc"].get(res, 0.0)) + rate * game_hours
		var whole := int(floor(acc))
		s["production_acc"][res] = acc - float(whole)
		if whole > 0:
			add_resource(c, res, whole)
			gained[res] = int(gained.get(res, 0)) + whole
	return gained

static func resources_text(c: Dictionary) -> String:
	ensure_fields(c)
	return "靈石 %d・靈草 %d・鐵礦 %d" % [resource(c, "靈石"), resource(c, "靈草"), resource(c, "鐵礦")]

## 建築等級外觀階梯（Lv1茅草屋→Lv5仙宮），11種建築共用，參數在 tables.json sect.level_appearance。
static func level_appearance(level: int) -> Dictionary:
	var list: Array = _cfg().get("level_appearance", [])
	if list.is_empty():
		return {"level": level, "name": "建築", "wall": "#f2ead8", "roof": "#1e7a5a", "trim": "#c93a3a", "scale": 1.0, "stories": 1, "features": []}
	return list[clampi(level - 1, 0, list.size() - 1)]
