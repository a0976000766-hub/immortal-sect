class_name InventoryManager
extends RefCounted
## Phase 9：背包（丹藥/符籙）、裝備（武器/衣服/頭飾/鞋子/法寶，品質詞綴）、靈獸寵物。

static func _cfg() -> Dictionary:
	return GameTables.load_tables().get("combat", {})

static func _bp_cfg() -> Dictionary:
	return GameTables.load_tables().get("backpack", {})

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
	if not inv.has("backpacks") or not (inv["backpacks"] is Array) or inv["backpacks"].is_empty():
		inv["backpacks"] = [{"id": "cloth_bag", "bonus": 0, "uid": 0}]
	if not inv.has("sort_mode"): inv["sort_mode"] = "quality"
	return inv

# ---------- 背包容量（空間最大為主） ----------
static func backpack_tiers() -> Array:
	return _bp_cfg().get("tiers", [])

static func backpack_tier(tier_id: String) -> Dictionary:
	for t in backpack_tiers():
		if str(t.get("id", "")) == tier_id: return t
	return backpack_tiers()[0] if not backpack_tiers().is_empty() else {"name": "布袋", "capacity": 20}

static func backpack_capacity_of(bp: Dictionary) -> int:
	return int(backpack_tier(str(bp.get("id", "cloth_bag"))).get("capacity", 20)) + int(bp.get("bonus", 0))

static func active_backpack(c: Dictionary) -> Dictionary:
	var inv := ensure_fields(c)
	var best: Dictionary = inv["backpacks"][0]
	for bp in inv["backpacks"]:
		if backpack_capacity_of(bp) > backpack_capacity_of(best): best = bp
	return best

static func capacity(c: Dictionary) -> int:
	return backpack_capacity_of(active_backpack(c)) + SectManager.backpack_bonus(c)

static func _stack_slots(count: int, stack_max: int) -> int:
	return int(ceil(float(maxi(count, 0)) / float(maxi(stack_max, 1)))) if count > 0 else 0

static func used_slots(c: Dictionary) -> int:
	var inv := ensure_fields(c)
	var sm: Dictionary = _bp_cfg().get("stack_max", {})
	var used: int = inv["equipment_bag"].size()
	for item_id in inv["items"]:
		var kind := str(item_by_id(str(item_id)).get("kind", "pill"))
		used += _stack_slots(int(inv["items"][item_id]), int(sm.get(kind, 99)))
	for mat in c.get("materials", {}):
		used += _stack_slots(int(c["materials"][mat]), int(sm.get("material", 99)))
	return used

static func free_slots(c: Dictionary) -> int:
	return maxi(capacity(c) - used_slots(c), 0)

static func is_full(c: Dictionary) -> bool:
	return used_slots(c) >= capacity(c)

static func capacity_text(c: Dictionary) -> String:
	var bp := active_backpack(c)
	return "%s（+%d）空間 %d/%d" % [backpack_tier(str(bp.get("id", ""))).get("name", "布袋"),
		int(bp.get("bonus", 0)), used_slots(c), capacity(c)]

static func grant_backpack(c: Dictionary, tier_id: String) -> Dictionary:
	var inv := ensure_fields(c)
	var before := capacity(c)
	var bp := {"id": tier_id, "bonus": 0, "uid": int(inv["uid_seq"])}
	inv["uid_seq"] = int(inv["uid_seq"]) + 1
	inv["backpacks"].append(bp)
	return {"ok": true, "backpack": bp, "name": str(backpack_tier(tier_id).get("name", tier_id)),
		"capacity_before": before, "capacity_after": capacity(c),
		"became_active": capacity(c) > before}

static func buy_backpack(c: Dictionary, tier_id: String) -> Dictionary:
	var tier := backpack_tier(tier_id)
	var price := int(tier.get("price", 0))
	if price <= 0: return {"ok": false, "reason": "此背包不可購買"}
	if SectManager.resource(c, "靈石") < price:
		return {"ok": false, "reason": "靈石不足（需 %d）" % price}
	SectManager.add_resource(c, "靈石", -price)
	var r := grant_backpack(c, tier_id)
	r["price"] = price
	return r

static func upgrade_cost(c: Dictionary) -> Dictionary:
	var up: Dictionary = _bp_cfg().get("upgrade", {})
	var bp := active_backpack(c)
	var level: int = int(bp.get("bonus", 0)) / maxi(int(up.get("slots_per_upgrade", 10)), 1)
	return {"spirit_stones": int(round(float(up.get("base_spirit_stones", 150)) * pow(float(up.get("stone_growth", 1.6)), level))),
		"material": str(up.get("material", "鐵礦")),
		"material_count": int(round(float(up.get("base_material", 20)) * pow(float(up.get("material_growth", 1.5)), level))),
		"slots": int(up.get("slots_per_upgrade", 10)),
		"maxed": int(bp.get("bonus", 0)) >= int(up.get("max_bonus", 100))}

static func upgrade_backpack(c: Dictionary) -> Dictionary:
	var cost := upgrade_cost(c)
	if cost["maxed"]: return {"ok": false, "reason": "背包擴容已達上限"}
	if SectManager.resource(c, "靈石") < int(cost["spirit_stones"]):
		return {"ok": false, "reason": "靈石不足（需 %d）" % int(cost["spirit_stones"])}
	if SectManager.resource(c, str(cost["material"])) < int(cost["material_count"]):
		return {"ok": false, "reason": "%s不足（需 %d）" % [cost["material"], int(cost["material_count"])]}
	SectManager.add_resource(c, "靈石", -int(cost["spirit_stones"]))
	SectManager.add_resource(c, str(cost["material"]), -int(cost["material_count"]))
	var bp := active_backpack(c)
	bp["bonus"] = int(bp.get("bonus", 0)) + int(cost["slots"])
	return {"ok": true, "capacity": capacity(c), "bonus": int(bp["bonus"]), "cost": cost}

static func decompose_backpack(c: Dictionary, uid: int) -> Dictionary:
	var inv := ensure_fields(c)
	if inv["backpacks"].size() <= 1:
		return {"ok": false, "reason": "至少保留一個背包"}
	var active := active_backpack(c)
	for i in range(inv["backpacks"].size()):
		var bp: Dictionary = inv["backpacks"][i]
		if int(bp.get("uid", -1)) == uid:
			if bp == active and used_slots(c) > capacity(c) - backpack_capacity_of(bp) + _next_capacity(c, bp):
				pass
			inv["backpacks"].remove_at(i)
			if used_slots(c) > capacity(c):
				inv["backpacks"].insert(i, bp)
				return {"ok": false, "reason": "分解後空間不足裝現有道具，先整理背包"}
			var gains: Dictionary = _bp_cfg().get("decompose", {}).get(str(bp.get("id", "")), {})
			for k in gains: SectManager.add_resource(c, k, int(gains[k]))
			return {"ok": true, "gains": gains, "name": str(backpack_tier(str(bp.get("id", ""))).get("name", ""))}
	return {"ok": false, "reason": "找不到此背包"}

static func _next_capacity(c: Dictionary, exclude: Dictionary) -> int:
	var best := 0
	for bp in ensure_fields(c)["backpacks"]:
		if bp != exclude: best = maxi(best, backpack_capacity_of(bp))
	return best

static func roll_backpack_drop(c: Dictionary, danger: int, rng: RandomNumberGenerator, chance_override: float = -1.0) -> Dictionary:
	var drop: Dictionary = _bp_cfg().get("drop", {})
	var chance := chance_override if chance_override >= 0.0 else float(drop.get("exploration_chance_per_danger", 0.02)) * float(danger)
	if rng.randf() > chance: return {}
	var weights: Array = drop.get("tier_weights_by_danger", {}).get(str(danger), [70, 25, 5, 0, 0])
	var total := 0.0
	for w in weights: total += float(w)
	var roll := rng.randf() * total
	var tiers := backpack_tiers()
	for i in range(mini(weights.size(), tiers.size())):
		roll -= float(weights[i])
		if roll <= 0.0:
			return grant_backpack(c, str(tiers[i]["id"]))
	return grant_backpack(c, str(tiers[0]["id"]))

static func sort_bag(c: Dictionary, mode: String = "") -> void:
	var inv := ensure_fields(c)
	if mode != "": inv["sort_mode"] = mode
	var m := str(inv.get("sort_mode", "quality"))
	var q_rank := {"仙器": 0, "寶器": 1, "靈器": 2, "凡品": 3}
	inv["equipment_bag"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if m == "slot":
			return str(a.get("slot", "")) < str(b.get("slot", ""))
		if m == "power":
			return int(a.get("attack", 0)) + int(a.get("defense", 0)) > int(b.get("attack", 0)) + int(b.get("defense", 0))
		return int(q_rank.get(str(a.get("quality", "凡品")), 9)) < int(q_rank.get(str(b.get("quality", "凡品")), 9)))

static func item_catalog() -> Array:
	return _cfg().get("items", [])

static func item_by_id(item_id: String) -> Dictionary:
	for it in item_catalog():
		if str(it.get("id", "")) == item_id: return it
	return {}

static func item_count(c: Dictionary, item_id: String) -> int:
	return int(ensure_fields(c)["items"].get(item_id, 0))

static func add_item(c: Dictionary, item_id: String, amount: int = 1) -> Dictionary:
	var inv := ensure_fields(c)
	var sm: Dictionary = _bp_cfg().get("stack_max", {})
	var kind := str(item_by_id(item_id).get("kind", "pill"))
	var stack_max := int(sm.get(kind, 99))
	var cur := int(inv["items"].get(item_id, 0))
	var added := 0
	while added < amount:
		var before := _stack_slots(cur + added, stack_max)
		var after := _stack_slots(cur + added + 1, stack_max)
		if after > before and free_slots(c) <= 0: break
		added += 1
	if added > 0:
		inv["items"][item_id] = cur + added
	return {"ok": added == amount, "added": added, "overflow": amount - added,
		"reason": "" if added == amount else "背包已滿，無法拾取"}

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

static func roll_equipment(c: Dictionary, rng: RandomNumberGenerator, quality_bonus: int = 0) -> Dictionary:
	var catalog := equipment_catalog()
	var base: Dictionary = catalog[rng.randi_range(0, catalog.size() - 1)]
	var total := 0.0
	for q in _cfg().get("qualities", []): total += float(q.get("weight", 1)) * (1.0 + float(quality_bonus) * 0.6 if str(q.get("name", "")) != "凡品" else 1.0)
	var roll := rng.randf() * total
	var quality := "凡品"
	for q in _cfg().get("qualities", []):
		roll -= float(q.get("weight", 1)) * (1.0 + float(quality_bonus) * 0.6 if str(q.get("name", "")) != "凡品" else 1.0)
		if roll <= 0.0:
			quality = str(q["name"])
			break
	var affix_count: int = {"凡品": 0, "靈器": 1, "寶器": 2, "仙器": 3}.get(quality, 0)
	var pool: Array = _cfg().get("affixes", []).duplicate()
	var affixes: Array = []
	for i in range(mini(affix_count, pool.size())):
		affixes.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	if is_full(c):
		return {"full": true, "reason": "背包已滿，裝備無法拾取"}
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
	if is_full(c):
		return {"ok": false, "reason": "背包已滿，無法卸下"}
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
	if inv["pets"].size() >= SectManager.pet_capacity(c): return {}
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
	pet["exp"] = int(pet["exp"]) + 40 + SectManager.building_level(c, "beast_garden") * 15
	var leveled := false
	while int(pet["exp"]) >= int(_cfg().get("pet_exp_per_level", 100)):
		pet["exp"] = int(pet["exp"]) - int(_cfg().get("pet_exp_per_level", 100))
		pet["level"] = int(pet["level"]) + 1
		pet["attack"] = int(pet["attack"]) + int(_cfg().get("pet_attack_per_level", 4))
		pet["hp"] = int(pet["hp"]) + int(_cfg().get("pet_hp_per_level", 25))
		leveled = true
	return {"ok": true, "pet": pet, "leveled": leveled}
