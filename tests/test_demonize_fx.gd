extends SceneTree
## v1.1.2 魔化效果強化測試

var failures := 0

func check(cond: bool, name: String) -> void:
	if cond: print("PASS: ", name)
	else:
		failures += 1
		printerr("FAIL: ", name)

func _count_named(root: Node, node_name: String) -> int:
	var n := 1 if root.name == node_name else 0
	for c in root.get_children():
		n += _count_named(c, node_name)
	return n

func _init() -> void:
	await process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 112
	var demon := CharacterData.generate(rng, "demon", "邪派")
	demon["talents"] = []
	RaceTraitManager.activate_demonization(demon)
	var ch := ChibiCharacter.new()
	root.add_child(ch)
	ch.build(demon)
	check(ch.demonized and not ch.backlash, "魔化狀態旗標")
	check(_count_named(ch, "DemonizedFX") == 1, "魔化FX節點")
	check(_count_named(ch, "DemonMagicCircle") == 1, "地面魔紋光圈")
	check(_count_named(ch, "DemonAuraParticles") == 1, "紫紅魔氣粒子")
	check(_count_named(ch, "DemonEmbers") == 1, "魔氣火星")
	check(_count_named(ch, "WeaponDemonFlame") == 1, "武器魔焰")
	check(_count_named(ch, "DemonRune0") == 1 and _count_named(ch, "DemonRune7") == 1, "魔紋放射符文")
	var body := ch.find_child("Body", true, false) as Node3D
	check(body != null and body.scale.x > 1.15, "魔化身體放大")
	var horn := ch.find_child("HornL", true, false) as MeshInstance3D
	check(horn != null and horn.scale.x > 1.5, "魔化角變大")
	var wing := ch.find_child("WingL", true, false) as Node3D
	check(wing != null and wing.scale.x > 1.5, "魔化翅膀變大")
	var hair := ch.find_child("Hair", true, false) as MeshInstance3D
	var hm := hair.material_override as StandardMaterial3D if hair else null
	check(hm != null and hm.albedo_color.r > 0.5 and hm.albedo_color.b > 0.6, "魔化頭髮變紫紅")
	var aura := ch.find_child("DemonAuraParticles", true, false) as CPUParticles3D
	check(aura != null and aura.amount >= 80, "魔氣粒子數量充足")
	ch.play_demon_burst()
	check(_count_named(ch, "DemonBurst") == 1, "啟動爆發動畫節點")
	check(_count_named(ch, "DemonBurstPillar") == 1, "爆發魔柱粒子")
	check(_count_named(ch, "BurstRing0") == 1 and _count_named(ch, "BurstRing2") == 1, "爆發擴散魔環")
	ch.queue_free()
	# 反噬灰暗虛弱
	RaceTraitManager.tick(demon, 31.0)
	check(RaceTraitManager.is_backlash(demon), "反噬狀態判定")
	var ch2 := ChibiCharacter.new()
	root.add_child(ch2)
	ch2.build(demon)
	check(ch2.backlash and not ch2.demonized, "反噬旗標")
	check(_count_named(ch2, "BacklashFX") == 1, "反噬FX節點")
	check(_count_named(ch2, "BacklashParticles") == 1, "反噬灰霧粒子")
	check(_count_named(ch2, "WeaponDemonFlame") == 0, "反噬無魔焰")
	var body2 := ch2.find_child("Body", true, false) as Node3D
	check(body2 != null and body2.scale.x < 1.0, "反噬身體縮小虛弱")
	var hair2 := ch2.find_child("Hair", true, false) as MeshInstance3D
	var hm2 := hair2.material_override as StandardMaterial3D if hair2 else null
	check(hm2 != null and absf(hm2.albedo_color.r - hm2.albedo_color.g) < 0.05, "反噬頭髮灰暗")
	ch2.queue_free()
	# 世界暈影節點存在（場景實例化）
	var world_scene := load("res://scenes/world.tscn") as PackedScene
	check(world_scene != null, "世界場景可載入")
	print("ALL PASS" if failures == 0 else "FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)
