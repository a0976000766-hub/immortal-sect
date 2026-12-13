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
	if not s.has("disciples") or not (s["disciples"] is Array): s["disciples"] = []
	if not s.has("skill_exp"): s["skill_exp"] = 0
	if not s.has("invasion_acc"): s["invasion_acc"] = 0.0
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
	var unlock := int(cfg.get("unlock_hall_level", 1))
	if sect_level(c) < unlock:
		return {"ok": false, "reason": "需宗門大殿 Lv.%d 解鎖%s" % [unlock, cfg.get("name", type_id)]}
	if count_of(c, type_id) >= max_count(c, type_id):
		return {"ok": false, "reason": "%s已達上限 %d 座" % [cfg.get("name", type_id), max_count(c, type_id)]}
	var cost := cost_for(type_id, 1)
	if not can_afford(c, cost): return {"ok": false, "reason": "資源不足"}
	var s := ensure_fields(c)
	if pos == Vector2.INF:
		var slots: Array = _cfg().get("placement_slots", [[0, 12]])
		var slot: Array = slots[s["buildings"].size() % slots.size()]
		for cand in slots:
			var taken := false
			for ob in s["buildings"]:
				if absf(float(ob["x"]) - float(cand[0])) < 1.0 and absf(float(ob["z"]) - float(cand[1])) < 1.0: taken = true
			if not taken:
				slot = cand
				break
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
	if str(b["type"]) != "hall" and int(b["level"]) + 1 > sect_level(c):
		return {"ok": false, "reason": "建築等級不可超過宗門大殿 Lv.%d" % sect_level(c)}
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
	# 弟子自動生產
	var dprod: Dictionary = _cfg().get("disciple", {}).get("production_per_game_hour", {})
	for res in dprod:
		var acc_d := float(s["production_acc"].get("弟子" + res, 0.0)) + float(dprod[res]) * float(s["disciples"].size()) * game_hours
		var whole_d := mini(int(floor(acc_d)), maxi(resource_cap(c) - resource(c, res), 0))
		s["production_acc"]["弟子" + res] = acc_d - float(int(floor(acc_d)))
		if whole_d > 0:
			add_resource(c, res, whole_d)
			gained[res] = int(gained.get(res, 0)) + whole_d
	# 妖獸入侵事件（護山大陣防禦）
	s["invasion_acc"] = float(s.get("invasion_acc", 0.0)) + game_hours
	var interval := float(_cfg().get("invasion_interval_game_hours", 24))
	if float(s["invasion_acc"]) >= interval:
		s["invasion_acc"] = 0.0
		var arr := latest_of(c, "array")
		if not arr.is_empty():
			var reward := 30 * int(arr["level"])
			add_resource(c, "靈石", reward)
			gained["event"] = "妖獸入侵被護山大陣擊退，繳獲靈石 %d" % reward
		elif not s["buildings"].is_empty():
			var loss := mini(int(float(resource(c, "靈石")) * 0.05), 100)
			add_resource(c, "靈石", -loss)
			gained["event"] = "妖獸入侵宗門，損失靈石 %d（建造護山大陣可防禦）" % loss
	for b in s["buildings"]:
		var cfg := building_cfg(str(b["type"]))
		var res := str(cfg.get("production_resource", ""))
		if res == "": continue
		var rate := float(cfg.get("production_per_game_hour", 0.0)) * float(int(b["level"]))
		var acc := float(s["production_acc"].get(res, 0.0)) + rate * game_hours
		var whole := mini(int(floor(acc)), maxi(resource_cap(c) - resource(c, res), 0))
		s["production_acc"][res] = acc - float(whole)
		if whole > 0:
			add_resource(c, res, whole)
			gained[res] = int(gained.get(res, 0)) + whole
	return gained

static func resources_text(c: Dictionary) -> String:
	ensure_fields(c)
	return "靈石 %d・靈草 %d・鐵礦 %d" % [resource(c, "靈石"), resource(c, "靈草"), resource(c, "鐵礦")]


## ---------- v1.3.0 宗門等級/限蓋/功能/弟子 ----------
static func hall_level(c: Dictionary) -> int:
	var h := latest_of(c, "hall")
	return int(h["level"]) if not h.is_empty() else 0

static func sect_level(c: Dictionary) -> int:
	return maxi(hall_level(c), 1)

static func sect_level_name(c: Dictionary) -> String:
	var names: Array = _cfg().get("sect_level_names", [])
	var lv := sect_level(c)
	return str(names[clampi(lv, 0, names.size() - 1)]) if not names.is_empty() else "宗門"

static func max_count(c: Dictionary, type_id: String) -> int:
	var cfg := building_cfg(type_id)
	var m := int(cfg.get("max_count", 1))
	if m > 0: return m
	return sect_level(c) + 1

static func building_level(c: Dictionary, type_id: String) -> int:
	var b := latest_of(c, type_id)
	return int(b["level"]) if not b.is_empty() else 0

static func resource_cap(c: Dictionary) -> int:
	return int(_cfg().get("resource_cap_base", 3000)) + building_level(c, "treasury") * int(_cfg().get("resource_cap_per_treasury_level", 4000))

static func cultivation_multiplier(c: Dictionary) -> float:
	var mult := 1.0 + 0.08 * float(building_level(c, "library"))
	for b in ensure_fields(c)["buildings"]:
		if str(b["type"]) == "cultivation_room":
			mult += 0.06 * float(int(b["level"]))
	return mult

static func attack_bonus(c: Dictionary) -> int:
	return int(ensure_fields(c).get("skill_exp", 0)) / 100 * 2 + building_level(c, "training") * 3

static func defense_bonus(c: Dictionary) -> int:
	return building_level(c, "array") * 4

static func exploration_reward_multiplier(c: Dictionary) -> float:
	return 1.0 + 0.15 * float(building_level(c, "teleport"))

static func backpack_bonus(c: Dictionary) -> int:
	return building_level(c, "treasury") * 10

static func pet_capacity(c: Dictionary) -> int:
	return 3 + building_level(c, "beast_garden") * 2

static func disciple_cap(c: Dictionary) -> int:
	return sect_level(c) * int(_cfg().get("disciple", {}).get("cap_per_hall_level", 5))

static func recruit_disciple(c: Dictionary) -> Dictionary:
	var s := ensure_fields(c)
	if s["disciples"].size() >= disciple_cap(c):
		return {"ok": false, "reason": "弟子已達上限 %d（升級大殿擴充）" % disciple_cap(c)}
	var cost: Dictionary = _cfg().get("disciple", {}).get("recruit_cost", {"靈石": 80})
	if not can_afford(c, cost): return {"ok": false, "reason": "資源不足"}
	_pay(c, cost)
	var names: Array = _cfg().get("disciple", {}).get("names", ["弟子"])
	var d := {"name": str(names[s["disciples"].size() % names.size()]), "level": 1}
	s["disciples"].append(d)
	return {"ok": true, "disciple": d, "count": s["disciples"].size(), "cap": disciple_cap(c)}

## 建築主動功能（煉丹/演武/鍛造/招募等），回傳訊息。
static func use_function(c: Dictionary, type_id: String, rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var lv := building_level(c, type_id)
	if lv <= 0: return {"ok": false, "reason": "尚未建造此建築"}
	match type_id:
		"alchemy":
			var cost := 20
			if resource(c, "靈草") < cost: return {"ok": false, "reason": "靈草不足（需 %d）" % cost}
			add_resource(c, "靈草", -cost)
			var pills := ["heal_pill", "mp_pill", "cult_pill"]
			var pill: String = pills[rng.randi_range(0, pills.size() - 1)]
			var amount := 1 + lv / 2
			var r := InventoryManager.add_item(c, pill, amount)
			if not r.get("ok", false):
				add_resource(c, "靈草", cost)
				return {"ok": false, "reason": "背包已滿，煉丹取消"}
			return {"ok": true, "message": "煉丹成功：%s ×%d" % [InventoryManager.item_by_id(pill).get("name", pill), amount]}
		"training":
			var cost2 := 30
			if resource(c, "靈石") < cost2: return {"ok": false, "reason": "靈石不足（需 %d）" % cost2}
			add_resource(c, "靈石", -cost2)
			var s := ensure_fields(c)
			var gain := 25 * lv
			s["skill_exp"] = int(s.get("skill_exp", 0)) + gain
			return {"ok": true, "message": "演武完成：技能經驗 +%d（攻擊加成 +%d）" % [gain, attack_bonus(c)]}
		"forge":
			if resource(c, "鐵礦") < 25 or resource(c, "靈石") < 40:
				return {"ok": false, "reason": "需鐵礦25・靈石40"}
			add_resource(c, "鐵礦", -25)
			add_resource(c, "靈石", -40)
			var eq := InventoryManager.roll_equipment(c, rng, lv)
			if eq.is_empty() or eq.get("full", false):
				add_resource(c, "鐵礦", 25)
				add_resource(c, "靈石", 40)
				return {"ok": false, "reason": "背包已滿，鍛造取消"}
			return {"ok": true, "message": "鍛造完成：%s" % InventoryManager.equipment_text(eq)}
		"hall":
			var r2 := recruit_disciple(c)
			if not r2.get("ok", false): return r2
			return {"ok": true, "message": "招募弟子【%s】（%d/%d），自動生產資源" % [r2["disciple"]["name"], r2["count"], r2["cap"]]}
		_:
			var cfg := building_cfg(type_id)
			return {"ok": true, "message": str(cfg.get("function", "被動生效中"))}

## 建築等級外觀階梯（Lv1茅草屋→Lv5仙宮），11種建築共用，參數在 tables.json sect.level_appearance。
static func level_appearance(level: int) -> Dictionary:
	var list: Array = _cfg().get("level_appearance", [])
	if list.is_empty():
		return {"level": level, "name": "建築", "wall": "#f2ead8", "roof": "#1e7a5a", "trim": "#c93a3a", "scale": 1.0, "stories": 1, "features": []}
	return list[clampi(level - 1, 0, list.size() - 1)]
