extends SceneTree
## v1.2.1 戰鬥面向/裝飾建築移除/固定槽位
var failures := 0
func check(cond: bool, name: String) -> void:
	if cond: print("PASS: ", name)
	else:
		failures += 1
		printerr("FAIL: ", name)
func _init() -> void:
	await process_frame
	var world = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	# 固定槽位標記存在且數量=資料表
	var slots: Array = GameTables.load_tables().get("sect", {}).get("placement_slots", [])
	var pads: Array = world.find_children("BuildSlotPad*", "MeshInstance3D", true, false)
	check(slots.size() >= 11, "固定槽位資料>=11")
	check(pads.size() == slots.size(), "槽位空地標記數量一致")
	# 建造落入第一個固定槽位
	var before: int = SectManager.ensure_fields(world.character)["buildings"].size()
	var r := SectManager.build(world.character, "hall")
	if r.get("ok", false):
		var b: Dictionary = r["building"]
		var expect: Array = slots[before % slots.size()]
		check(is_equal_approx(float(b["x"]), float(expect[0])) and is_equal_approx(float(b["z"]), float(expect[1])), "建造落入固定槽位")
	else:
		check(false, "建造成功")
	world._spawn_sect_buildings()
	await process_frame
	var labels: Array = world.find_children("BuildingLabel", "Label3D", true, false)
	check(labels.size() >= 1 and (labels[0] as Label3D).font_size <= 56, "建築名牌縮小")
	# 戰鬥面向：玩家正面(+Z)朝怪物、怪物正面(-Z)朝玩家
	world._start_combat("wild")
	await process_frame
	var to_enemy: Vector3 = (world._enemy_node.position - world.player.position)
	to_enemy.y = 0
	to_enemy = to_enemy.normalized()
	var player_front: Vector3 = world.player.global_transform.basis.z
	player_front.y = 0
	check(player_front.normalized().dot(to_enemy) > 0.95, "玩家面向怪物")
	var enemy_front: Vector3 = -world._enemy_node.global_transform.basis.z
	enemy_front.y = 0
	check(enemy_front.normalized().dot(-to_enemy) > 0.95, "怪物面向玩家")
	print("FAILURES=", failures)
	quit(1 if failures > 0 else 0)
