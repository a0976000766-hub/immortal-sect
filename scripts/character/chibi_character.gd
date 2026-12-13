class_name ChibiCharacter
extends Node3D
## Q版 2.5-3 頭身程式建模角色：三族外觀差異、男女髮型、服裝配色、武器、境界光環
## 全部 unshaded 平面色，避免 WebGL 光照差異；無外部素材。

const HAIR_COLORS := {
	"黑色": Color(0.12, 0.10, 0.14), "白色": Color(0.95, 0.95, 0.97),
	"銀色": Color(0.78, 0.82, 0.90), "紅色": Color(0.75, 0.18, 0.16),
	"藍色": Color(0.16, 0.32, 0.78), "紫色": Color(0.48, 0.24, 0.72),
	"金色": Color(0.92, 0.74, 0.28),
}
const OUTFIT_COLORS := {
	"青衫道袍": [Color(0.20, 0.55, 0.50), Color(0.92, 0.90, 0.80)],
	"白衣劍袍": [Color(0.94, 0.94, 0.92), Color(0.30, 0.55, 0.85)],
	"黑袍勁裝": [Color(0.16, 0.16, 0.22), Color(0.75, 0.20, 0.22)],
	"紅裙霓裳": [Color(0.82, 0.24, 0.30), Color(0.98, 0.80, 0.45)],
	"獸皮戰甲": [Color(0.55, 0.36, 0.20), Color(0.85, 0.70, 0.45)],
	"魔紋長袍": [Color(0.30, 0.16, 0.45), Color(0.85, 0.30, 0.55)],
}
const SKIN := Color(1.0, 0.85, 0.72)

var data: Dictionary = {}
var move_speed := 0.0  # 由世界場景設定，驅動走路動畫
var meditating := false  # 打坐盤腿坐姿
var _phase := 0.0
var _time := 0.0
var _body: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _tail: Node3D
var _wing_l: Node3D
var _wing_r: Node3D
var _aura_ring: MeshInstance3D
var _eyes: Array = []
var _weapon: Node3D
var _particles: CPUParticles3D
var _cushion: MeshInstance3D
var _cross_l: MeshInstance3D
var _cross_r: MeshInstance3D
var _robe: MeshInstance3D
var _name_label: Label3D

static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

func _mesh(parent: Node3D, mesh: Mesh, c: Color, pos: Vector3, scl := Vector3.ONE, rot := Vector3.ZERO, node_name := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	if node_name != "":
		mi.name = node_name
	parent.add_child(mi)
	return mi

func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 20
	s.rings = 12
	return s

func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

func _cyl(top_r: float, bot_r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bot_r
	c.height = h
	c.radial_segments = 20
	return c

func _cone(r: float, h: float) -> CylinderMesh:
	return _cyl(0.001, r, h)

func build(c: Dictionary) -> void:
	data = c
	for child in get_children():
		child.queue_free()
	_eyes.clear()
	_tail = null
	_weapon = null
	_particles = null
	_wing_l = null
	_wing_r = null
	var race: String = c.get("race", "human")
	var gender: String = c.get("gender", "男")
	var app: Dictionary = c.get("appearance", {})
	var hair: Color = HAIR_COLORS.get(app.get("hair_color", "黑色"), HAIR_COLORS["黑色"])
	var outfit: Array = OUTFIT_COLORS.get(app.get("outfit", "青衫道袍"), OUTFIT_COLORS["青衫道袍"])
	var main_c: Color = outfit[0]
	var trim_c: Color = outfit[1]
	if race == "demon":
		main_c = main_c.darkened(0.25)
	elif race == "demon_beast":
		main_c = main_c.lightened(0.08)

	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)

	# 長袍身軀（上窄下寬）+ 腰帶 + 衣領
	_robe = _mesh(_body, _cyl(0.20, 0.38, 0.72), main_c, Vector3(0, 0.52, 0), Vector3.ONE, Vector3.ZERO, "Robe")
	_mesh(_body, _cyl(0.235, 0.26, 0.10), trim_c, Vector3(0, 0.66, 0))
	_mesh(_body, _cyl(0.16, 0.21, 0.14), trim_c, Vector3(0, 0.90, 0))
	# 玉佩
	_mesh(_body, _sphere(0.05), Color(0.35, 0.85, 0.65), Vector3(0.14, 0.58, 0.24))

	# 腿/鞋（袍下露出）
	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(0.13 * side, 0.22, 0)
		_body.add_child(leg)
		_mesh(leg, _box(Vector3(0.13, 0.10, 0.22)), Color(0.25, 0.20, 0.18), Vector3(0, -0.16, 0.04))
		if side < 0: _leg_l = leg
		else: _leg_r = leg

	# 手臂（肩部樞軸）+ 寬袖 + 手
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0.27 * side, 0.84, 0)
		arm.rotation.z = 0.35 * side
		_body.add_child(arm)
		_mesh(arm, _cyl(0.07, 0.13, 0.42), main_c, Vector3(0, -0.20, 0))
		_mesh(arm, _sphere(0.065), SKIN, Vector3(0, -0.44, 0))
		if side < 0: _arm_l = arm
		else: _arm_r = arm

	# 武器：右手長劍（邪派/魔族為暗色魔劍，妖族為獸骨劍）
	var blade_c := Color(0.85, 0.90, 0.95)
	if race == "demon" or c.get("faction", "") == "邪派":
		blade_c = Color(0.45, 0.30, 0.65)
	elif race == "demon_beast":
		blade_c = Color(0.92, 0.86, 0.70)
	var weapon := Node3D.new()
	_weapon = weapon
	weapon.name = "Weapon"
	weapon.position = Vector3(0, -0.44, 0.02)
	weapon.rotation.x = -0.5
	_arm_r.add_child(weapon)
	_mesh(weapon, _cyl(0.028, 0.028, 0.16), Color(0.35, 0.22, 0.14), Vector3(0, 0.02, 0))
	_mesh(weapon, _box(Vector3(0.16, 0.035, 0.06)), Color(0.85, 0.68, 0.30), Vector3(0, 0.12, 0))
	_mesh(weapon, _box(Vector3(0.055, 0.62, 0.016)), blade_c, Vector3(0, 0.45, 0))
	_mesh(weapon, _cone(0.04, 0.14), blade_c, Vector3(0, 0.83, 0), Vector3(1, 1, 0.3))

	# 頭（大頭 Q版）+ 臉
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.22, 0)
	_body.add_child(head)
	_mesh(head, _sphere(0.31), SKIN, Vector3.ZERO)
	for side in [-1.0, 1.0]:
		var eye := _mesh(head, _sphere(0.045), Color(0.10, 0.08, 0.12), Vector3(0.11 * side, 0.02, 0.28), Vector3(1, 1.35, 0.5))
		_eyes.append(eye)
		_mesh(head, _sphere(0.055), Color(1.0, 0.62, 0.62), Vector3(0.19 * side, -0.09, 0.24), Vector3(1, 0.6, 0.4))
	_mesh(head, _sphere(0.035), Color(0.85, 0.45, 0.45), Vector3(0, -0.10, 0.30), Vector3(1.4, 0.55, 0.4))

	# 髮型：髮蓋 + 瀏海；男道髻、女長髮+雙髻
	_mesh(head, _sphere(0.335), hair, Vector3(0, 0.07, -0.045), Vector3(1, 0.92, 1), Vector3.ZERO, "Hair")
	_mesh(head, _sphere(0.30), hair, Vector3(0, 0.16, 0.10), Vector3(1.02, 0.55, 0.85))
	if gender == "女":
		_mesh(head, _box(Vector3(0.46, 0.62, 0.16)), hair, Vector3(0, -0.28, -0.24), Vector3.ONE, Vector3.ZERO, "LongHair")
		for side in [-1.0, 1.0]:
			_mesh(head, _sphere(0.11), hair, Vector3(0.27 * side, 0.24, -0.02))
			_mesh(head, _sphere(0.045), Color(0.95, 0.45, 0.60), Vector3(0.27 * side, 0.24, 0.09))
	else:
		_mesh(head, _sphere(0.115), hair, Vector3(0, 0.40, -0.03), Vector3.ONE, Vector3.ZERO, "Topknot")
		_mesh(head, _cyl(0.018, 0.018, 0.30), Color(0.85, 0.68, 0.30), Vector3(0, 0.42, -0.03), Vector3.ONE, Vector3(0, 0, PI / 2.0))

	# 種族特徵
	if race == "demon_beast":
		for side in [-1.0, 1.0]:
			var ear := _mesh(head, _cone(0.11, 0.30), hair, Vector3(0.20 * side, 0.38, -0.02), Vector3(1, 1, 0.55), Vector3(0, 0, -0.25 * side), "EarL" if side < 0 else "EarR")
			_mesh(ear, _cone(0.055, 0.17), Color(1.0, 0.70, 0.75), Vector3(0, -0.02, 0.05))
		_tail = Node3D.new()
		_tail.name = "Tail"
		_tail.position = Vector3(0, 0.42, -0.30)
		_body.add_child(_tail)
		_mesh(_tail, _cyl(0.045, 0.09, 0.55), hair, Vector3(0, 0.16, -0.20), Vector3.ONE, Vector3(-0.9, 0, 0))
		_mesh(_tail, _sphere(0.11), hair.lightened(0.35), Vector3(0, 0.38, -0.42))
		# Phase 5 血脈蛻變外觀：境界門檻越高，獸耳/尾巴/靈紋越明顯
		var blood_stage := int(RaceTraitManager.bloodline_stage(c).get("appearance_stage", 0))
		if blood_stage >= 1:
			_mesh(head, _sphere(0.055), Color(0.45, 1.0, 0.65), Vector3(0, 0.20, 0.29), Vector3(1, 1.5, 0.4), Vector3.ZERO, "BloodlineMark")
		if blood_stage >= 2:
			for side in [-1.0, 1.0]:
				var extra_tail := Node3D.new()
				extra_tail.name = "BloodlineTailL" if side < 0 else "BloodlineTailR"
				extra_tail.position = Vector3(0.18 * side, 0.40, -0.28)
				extra_tail.rotation.y = 0.45 * side
				_body.add_child(extra_tail)
				_mesh(extra_tail, _cyl(0.04, 0.08, 0.58), hair.lightened(0.12), Vector3(0, 0.18, -0.20), Vector3.ONE, Vector3(-0.9, 0, 0))
				_mesh(extra_tail, _sphere(0.12), Color(0.65, 1.0, 0.75), Vector3(0, 0.42, -0.43))
		if blood_stage >= 3:
			for side in [-1.0, 1.0]:
				_mesh(head, _cone(0.07, 0.28), Color(0.90, 0.76, 0.35), Vector3(0.13 * side, 0.48, -0.02), Vector3.ONE, Vector3(0, 0, -0.22 * side), "BloodlineHornL" if side < 0 else "BloodlineHornR")
		if blood_stage >= 4:
			_mesh(_body, _sphere(0.16), Color(0.55, 1.0, 0.70), Vector3(0, 0.72, -0.34), Vector3(1, 1.35, 0.45), Vector3.ZERO, "BloodlineCore")
	elif race == "demon":
		for side in [-1.0, 1.0]:
			_mesh(head, _cone(0.075, 0.34), Color(0.30, 0.22, 0.38), Vector3(0.22 * side, 0.34, -0.02), Vector3.ONE, Vector3(0, 0, -0.45 * side), "HornL" if side < 0 else "HornR")
		for side in [-1.0, 1.0]:
			var wing := Node3D.new()
			wing.name = "WingL" if side < 0 else "WingR"
			wing.position = Vector3(0.16 * side, 0.82, -0.18)
			_body.add_child(wing)
			_mesh(wing, _box(Vector3(0.55, 0.34, 0.035)), Color(0.36, 0.20, 0.52), Vector3(0.30 * side, 0.10, -0.06), Vector3.ONE, Vector3(0, 0.35 * side, 0.45 * side))
			_mesh(wing, _box(Vector3(0.42, 0.24, 0.035)), Color(0.48, 0.28, 0.66), Vector3(0.26 * side, -0.12, -0.08), Vector3.ONE, Vector3(0, 0.35 * side, -0.25 * side))
			if side < 0: _wing_l = wing
			else: _wing_r = wing
		# 魔紋額印
		_mesh(head, _sphere(0.04), Color(0.90, 0.25, 0.45), Vector3(0, 0.16, 0.29), Vector3(1, 1.4, 0.4), Vector3.ZERO, "DemonMark")

	if race == "demon" and RaceTraitManager.is_demonized(c):
		# 魔化：紫紅魔氣環、額印放大、翅膀張開
		var demon_torus := TorusMesh.new()
		demon_torus.inner_radius = 0.68
		demon_torus.outer_radius = 0.82
		demon_torus.rings = 40
		demon_torus.ring_segments = 8
		var demon_ring := _mesh(self, demon_torus, Color(0.85, 0.20, 0.95), Vector3(0, 0.10, 0), Vector3.ONE, Vector3.ZERO, "DemonAura")
		var dm := demon_ring.material_override as StandardMaterial3D
		dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dm.albedo_color.a = 0.72
		if _wing_l: _wing_l.scale = Vector3.ONE * 1.35
		if _wing_r: _wing_r.scale = Vector3.ONE * 1.35

	# 境界光環（預留：強度隨境界提升，凡人微光）
	var realm_idx := int(c.get("realm_index", 0))
	var aura_c := Color(0.55, 0.85, 1.0) if race == "human" else (Color(0.55, 1.0, 0.70) if race == "demon_beast" else Color(0.85, 0.45, 1.0))
	var torus := TorusMesh.new()
	torus.inner_radius = 0.52
	torus.outer_radius = 0.62
	torus.rings = 36
	torus.ring_segments = 8
	_aura_ring = _mesh(self, torus, aura_c, Vector3(0, 0.06, 0), Vector3.ONE, Vector3.ZERO, "AuraRing")
	var am := _aura_ring.material_override as StandardMaterial3D
	am.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	am.albedo_color.a = 0.35 + 0.07 * realm_idx
	var particles := CPUParticles3D.new()
	particles.name = "AuraParticles"
	particles.amount = 14 + realm_idx * 6
	particles.lifetime = 1.6
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	particles.emission_ring_radius = 0.5
	particles.emission_ring_height = 0.05
	particles.direction = Vector3.UP
	particles.spread = 12.0
	particles.initial_velocity_min = 0.35
	particles.initial_velocity_max = 0.7
	particles.gravity = Vector3.ZERO
	particles.scale_amount_min = 0.02
	particles.scale_amount_max = 0.045
	particles.color = aura_c
	particles.position = Vector3(0, 0.08, 0)
	_particles = particles
	add_child(particles)
	# 蒲團 + 明顯盤腿（打坐時顯示，袍子不再遮腿）
	_cushion = _mesh(self, _cyl(0.62, 0.70, 0.16), Color(0.85, 0.68, 0.35), Vector3(0, 0.08, 0.05), Vector3.ONE, Vector3.ZERO, "Cushion")
	_mesh(_cushion, _cyl(0.50, 0.56, 0.06), Color(0.72, 0.30, 0.28), Vector3(0, 0.10, 0))
	_cross_l = _mesh(self, _box(Vector3(0.72, 0.16, 0.20)), main_c.darkened(0.15), Vector3(-0.10, 0.20, 0.34), Vector3.ONE, Vector3(0, 0.65, 0), "CrossLegL")
	_cross_r = _mesh(self, _box(Vector3(0.72, 0.16, 0.20)), main_c.lightened(0.10), Vector3(0.10, 0.26, 0.34), Vector3.ONE, Vector3(0, -0.65, 0), "CrossLegR")
	_mesh(_cross_l, _sphere(0.09), SKIN, Vector3(0.38, 0.02, 0))
	_mesh(_cross_r, _sphere(0.09), SKIN, Vector3(-0.38, 0.02, 0))
	_cushion.visible = meditating
	_cross_l.visible = meditating
	_cross_r.visible = meditating

	# 名牌
	var label := Label3D.new()
	label.name = "NameLabel"
	label.text = "%s・%s" % [c.get("name", "無名"), c.get("realm", "凡人")]
	label.font_size = 96
	label.pixel_size = 0.0052
	label.modulate = Color(1, 0.95, 0.80)
	label.outline_size = 18
	label.outline_modulate = Color(0.10, 0.12, 0.20)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 2.08, 0)
	_name_label = label
	add_child(label)

func set_meditating(on: bool) -> void:
	meditating = on
	if _weapon:
		_weapon.visible = not on
	if _cushion: _cushion.visible = on
	if _cross_l: _cross_l.visible = on
	if _cross_r: _cross_r.visible = on
	if _robe:
		_robe.scale = Vector3(1.15, 0.72, 1.15) if on else Vector3.ONE
		_robe.position.y = 0.62 if on else 0.52
	if _leg_l: _leg_l.visible = not on
	if _leg_r: _leg_r.visible = not on

func set_name_visible(on: bool) -> void:
	if _name_label: _name_label.visible = on
	if _particles:
		_particles.scale = Vector3.ONE * (1.35 if on else 1.0)

func _process(delta: float) -> void:
	_time += delta
	if _body == null:
		return
	var walking := move_speed > 0.1 and not meditating
	if meditating:
		# 盤腿打坐：身體降低、雙腿交叉盤起、雙手結印於腹前、光環呼吸
		var breathe := sin(_time * 1.6) * 0.018
		_body.position.y = -0.46 + breathe
		_body.rotation.z = 0.0
		_leg_l.rotation = Vector3(-1.25, 0.85, 0.55)
		_leg_r.rotation = Vector3(-1.25, -0.85, -0.55)
		_arm_l.rotation = Vector3(-0.95, 0.0, -0.55)
		_arm_r.rotation = Vector3(-0.95, 0.0, 0.55)
	elif walking:
		_phase += delta * (4.0 + move_speed * 1.6)
		var swing := sin(_phase) * 0.65
		_arm_l.rotation = Vector3(swing, 0, -0.35)
		_arm_r.rotation = Vector3(-swing * 0.7, 0, 0.35)
		_leg_l.rotation.x = -swing * 0.8
		_leg_r.rotation.x = swing * 0.8
		_body.position.y = absf(sin(_phase)) * 0.07
		_body.rotation.z = sin(_phase) * 0.045
	else:
		var breathe := sin(_time * 2.0) * 0.02
		_arm_l.rotation = Vector3(breathe, 0, -0.35)
		_arm_r.rotation = Vector3(-breathe, 0, 0.35)
		_leg_l.rotation = Vector3.ZERO
		_leg_r.rotation = Vector3.ZERO
		_body.position.y = breathe * 0.6
		_body.rotation.z = 0.0
	if _tail:
		_tail.rotation.y = sin(_time * (5.0 if walking else 2.2)) * 0.35
	if _wing_l and _wing_r:
		var flap := sin(_time * (7.0 if walking else 2.6)) * 0.22
		_wing_l.rotation.z = flap
		_wing_r.rotation.z = -flap
	if _aura_ring:
		_aura_ring.rotation.y += delta * 0.8
		var s := 1.0 + sin(_time * (1.6 if meditating else 2.4)) * (0.14 if meditating else 0.05)
		_aura_ring.scale = Vector3(s, 1, s)
	# 眨眼
	var blink := 0.12 if fmod(_time, 3.4) > 3.28 else 1.0
	for eye in _eyes:
		(eye as MeshInstance3D).scale.y = 1.35 * blink
