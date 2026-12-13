class_name InventoryManager
extends RefCounted
## Phase 9：背包（丹藥/符籙）、裝備（武器/衣服/頭飾/鞋子/法寶，品質詞綴）、靈獸寵物。

static func _cfg() -> Dictionary:
	return GameTables.load_tables().get("combat", {})

static func ensure_fields(c: Dictionary) -> Dictionary:
	if not c.has("bag") or not (c["bag"] is Dictionary):
		var items := {}
		for k in _cfg().get("starter_items", {}):
			items[k] = int(_cfg()["starter_items"][k])
		c["bag"] = {"items": items, "equipment_bag": [], "equipped": {}, "pets": [], "active_pet": -1, "uid_seq": 1}
		for eq_id in ["wood_sword", "cloth_robe", "cloth_cap", "cloth_shoes"]:
			var eq := make_equipment(eq_id, "凡品", [])
			if not eq.is_empty():
				c["bag"]["equipped"][eq["slot"]] = eq
	var inv: Dictionary = c["bag"]
	for key in ["items", "equipped"]:
		if not inv.has(key) or not (inv[key] is Dictionary): inv[key] = {}
	for key in ["equipment_bag", "pets"]:
		if not inv.has(key) or not (inv[key] is Array): inv[key] = []
	if not inv.has("active_pet"): inv["active_pet"] = -1
	if not inv.has("uid_seq"): inv["uid_seq"] = 1
	return inv

static func item_catalog() -> Array:
	return _cfg().get("items", [])

static func item_by_id(item_id: String) -> Dictionary:
	for it in item_catalog():
		if str(it.get("id", "")) == item_id: return it
	return {}

static func item_count(c: Dictionary, item_id: String) -> int:
	return int(ensure_fields(c)["items"].get(item_id, 0))

static func add_item(c: Dictionary, item_id: String, amount: int = 1) -> void:
	var inv := ensure_fields(c)
	inv["items"][item_id] = int(inv["items"].get(item_id, 0)) + amount

static func consume_item(c: Dictionary, item_id: String) -> bool:
	if item_count(c, item_id) <= 0: return false
	var inv := ensure_fields(c)
	inv["items"][item_id] = int(inv["items"][item_id]) - 1
	return true

static func equipment_catalog() -> Array:
	return _cfg().get("equipment_catalog", [])

static func equipment_by_id(eq_id: String) -> Dictionary:
	for e in equipment_catalog():
		if str(e.get("id", "")) == eq_id: return e
	return {}

static func quality_by_name(qname: String) -> Dictionary:
	for q in _cfg().get("qualities", []):
		if str(q.get("name", "")) == qname: return q
	return {"name": "凡品", "multiplier": 1.0}

static func make_equipment(eq_id: String, quality: String, affixes: Array) -> Dictionary:
	var base := equipment_by_id(eq_id)
	if base.is_empty(): return {}
	var mult := float(quality_by_name(quality).get("multiplier", 1.0))
	var eq := {"uid": 0, "id": eq_id, "name": str(base["name"]), "slot": str(base["slot"]),
		"quality": quality,
		"attack": int(round(float(base.get("attack", 0)) * mult)),
		"defense": int(round(float(base.get("defense", 0)) * mult)),
		"hp": int(round(float(base.get("hp", 0)) * mult)),
		"mp": int(round(float(base.get("mp", 0)) * mult)),
		"affixes": affixes.duplicate(),
		"visual": base.get("visual", {}).duplicate(true)}
	for a in affixes:
		eq[str(a["stat"])] = int(eq.get(str(a["stat"]), 0)) + int(a["value"])
	return eq

static func roll_equipment(c: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var catalog := equipment_catalog()
	var base: Dictionary = catalog[rng.randi_range(0, catalog.size() - 1)]
	var total := 0.0
	for q in _cfg().get("qualities", []): total += float(q.get("weight", 1))
	var roll := rng.randf() * total
	var quality := "凡品"
	for q in _cfg().get("qualities", []):
		roll -= float(q.get("weight", 1))
		if roll <= 0.0:
			quality = str(q["name"])
			break
	var affix_count: int = {"凡品": 0, "靈器": 1, "寶器": 2, "仙器": 3}.get(quality, 0)
	var pool: Array = _cfg().get("affixes", []).duplicate()
	var affixes: Array = []
	for i in range(mini(affix_count, pool.size())):
		affixes.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	var eq := make_equipment(str(base["id"]), quality, affixes)
	var inv := ensure_fields(c)
	eq["uid"] = int(inv["uid_seq"])
	inv["uid_seq"] = int(inv["uid_seq"]) + 1
	inv["equipment_bag"].append(eq)
	return eq

static func equip(c: Dictionary, uid: int) -> Dictionary:
	var inv := ensure_fields(c)
	for i in range(inv["equipment_bag"].size()):
		var eq: Dictionary = inv["equipment_bag"][i]
		if int(eq.get("uid", -1)) == uid:
			inv["equipment_bag"].remove_at(i)
			var old: Dictionary = inv["equipped"].get(str(eq["slot"]), {})
			inv["equipped"][str(eq["slot"])] = eq
			if not old.is_empty():
				inv["equipment_bag"].append(old)
			return {"ok": true, "equipped": eq}
	return {"ok": false, "reason": "背包中找不到此裝備"}

static func unequip(c: Dictionary, slot: String) -> Dictionary:
	var inv := ensure_fields(c)
	var eq: Dictionary = inv["equipped"].get(slot, {})
	if eq.is_empty():
		return {"ok": false, "reason": "此部位沒有裝備"}
	inv["equipped"].erase(slot)
	inv["equipment_bag"].append(eq)
	return {"ok": true, "unequipped": eq}

static func equipment_stats(c: Dictionary) -> Dictionary:
	var inv := ensure_fields(c)
	var s := {"attack": 0, "defense": 0, "hp": 0, "mp": 0}
	for slot in inv["equipped"]:
		var eq: Dictionary = inv["equipped"][slot]
		for k in s:
			s[k] = int(s[k]) + int(eq.get(k, 0))
	return s

static func slot_name(slot: String) -> String:
	return {"weapon": "武器", "armor": "衣服", "head": "頭飾", "shoes": "鞋子", "artifact": "法寶"}.get(slot, slot)

static func equipment_text(eq: Dictionary) -> String:
	if eq.is_empty(): return "（無）"
	var parts: Array = ["【%s】%s" % [eq.get("quality", "凡品"), eq.get("name", "")]]
	if int(eq.get("attack", 0)) > 0: parts.append("攻+%d" % int(eq["attack"]))
	if int(eq.get("defense", 0)) > 0: parts.append("防+%d" % int(eq["defense"]))
	if int(eq.get("hp", 0)) > 0: parts.append("血+%d" % int(eq["hp"]))
	if int(eq.get("mp", 0)) > 0: parts.append("靈+%d" % int(eq["mp"]))
	var names: Array = []
	for a in eq.get("affixes", []): names.append(str(a["name"]))
	if not names.is_empty(): parts.append("詞綴：" + "、".join(names))
	return " ".join(parts)

static func pet_catalog() -> Array:
	return _cfg().get("pets", [])

static func pet_by_id(pet_id: String) -> Dictionary:
	for p in pet_catalog():
		if str(p.get("id", "")) == pet_id: return p
	return {}

static func add_pet(c: Dictionary, pet_id: String) -> Dictionary:
	var base := pet_by_id(pet_id)
	if base.is_empty(): return {}
	var inv := ensure_fields(c)
	var pet := {"id": pet_id, "name": str(base["name"]), "level": 1, "exp": 0,
		"attack": int(base["attack"]), "hp": int(base["hp"])}
	inv["pets"].append(pet)
	if int(inv["active_pet"]) < 0:
		inv["active_pet"] = inv["pets"].size() - 1
	return pet

static func active_pet(c: Dictionary) -> Dictionary:
	var inv := ensure_fields(c)
	var idx := int(inv.get("active_pet", -1))
	if idx >= 0 and idx < inv["pets"].size():
		return inv["pets"][idx]
	return {}

static func set_active_pet(c: Dictionary, idx: int) -> bool:
	var inv := ensure_fields(c)
	if idx < 0 or idx >= inv["pets"].size(): return false
	inv["active_pet"] = idx
	return true

static func feed_pet(c: Dictionary, idx: int) -> Dictionary:
	var inv := ensure_fields(c)
	if idx < 0 or idx >= inv["pets"].size():
		return {"ok": false, "reason": "沒有這隻靈獸"}
	var cost := int(_cfg().get("pet_feed_cost_herb", 5))
	if SectManager.resource(c, "靈草") < cost:
		return {"ok": false, "reason": "靈草不足（需 %d）" % cost}
	SectManager.add_resource(c, "靈草", -cost)
	var pet: Dictionary = inv["pets"][idx]
	pet["exp"] = int(pet["exp"]) + 40
	var leveled := false
	while int(pet["exp"]) >= int(_cfg().get("pet_exp_per_level", 100)):
		pet["exp"] = int(pet["exp"]) - int(_cfg().get("pet_exp_per_level", 100))
		pet["level"] = int(pet["level"]) + 1
		pet["attack"] = int(pet["attack"]) + int(_cfg().get("pet_attack_per_level", 4))
		pet["hp"] = int(pet["hp"]) + int(_cfg().get("pet_hp_per_level", 25))
		leveled = true
	return {"ok": true, "pet": pet, "leveled": leveled}
