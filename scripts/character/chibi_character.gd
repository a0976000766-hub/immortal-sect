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
var demonized := false
var backlash := false
var _demon_fx: Node3D
var _magic_circle: Node3D
var _burst: Node3D
var _burst_t := 0.0
var _hair_nodes: Array = []
var _horn_nodes: Array = []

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

static func race_is_demonized(c: Dictionary) -> bool:
	return RaceTraitManager.is_demonized(c)

static func race_is_backlash(c: Dictionary) -> bool:
	return RaceTraitManager.is_backlash(c)

func build(c: Dictionary) -> void:
	data = c
	for child in get_children():
		remove_child(child)
		child.free()
	_eyes.clear()
	_hair_nodes.clear()
	_horn_nodes.clear()
	_demon_fx = null
	_magic_circle = null
	_burst = null
	_burst_t = 0.0
	demonized = race_is_demonized(c)
	backlash = race_is_backlash(c)
	_tail = null
	_weapon = null
	_particles = null
	_wing_l = null
	_wing_r = null
	var race: String = c.get("race", "human")
	var gender: String = c.get("gender", "男")
	var app: Dictionary = c.get("appearance", {})
	var hair: Color = HAIR_COLORS.get(app.get("hair_color", "黑色"), HAIR_COLORS["黑色"])
	if demonized:
		hair = Color(0.62, 0.08, 0.72)
	elif backlash:
		hair = Color(0.48, 0.48, 0.52)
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
	_mesh(_body, _cyl(0.235, 0.26, 0.10), trim_c, Vector3(0, 0.66, 0), Vector3.ONE, Vector3.ZERO, "Belt")
	_mesh(_body, _cyl(0.16, 0.21, 0.14), trim_c, Vector3(0, 0.90, 0), Vector3.ONE, Vector3.ZERO, "Collar")
	# 玉佩
	_mesh(_body, _sphere(0.05), Color(0.35, 0.85, 0.65), Vector3(0.14, 0.58, 0.24))

	# 腿/鞋（袍下露出）
	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(0.13 * side, 0.22, 0)
		_body.add_child(leg)
		_mesh(leg, _box(Vector3(0.13, 0.10, 0.22)), Color(0.25, 0.20, 0.18), Vector3(0, -0.16, 0.04), Vector3.ONE, Vector3.ZERO, "ShoeL" if side < 0 else "ShoeR")
		if side < 0: _leg_l = leg
		else: _leg_r = leg

	# 手臂（肩部樞軸）+ 寬袖 + 手
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0.27 * side, 0.84, 0)
		arm.rotation.z = 0.35 * side
		_body.add_child(arm)
		_mesh(arm, _cyl(0.07, 0.13, 0.42), main_c, Vector3(0, -0.20, 0), Vector3.ONE, Vector3.ZERO, "SleeveL" if side < 0 else "SleeveR")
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
	_hair_nodes.append(_mesh(head, _sphere(0.335), hair, Vector3(0, 0.07, -0.045), Vector3(1, 0.92, 1), Vector3.ZERO, "Hair"))
	_hair_nodes.append(_mesh(head, _sphere(0.30), hair, Vector3(0, 0.16, 0.10), Vector3(1.02, 0.55, 0.85), Vector3.ZERO, "HairFront"))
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
			_horn_nodes.append(_mesh(head, _cone(0.075, 0.34), Color(0.30, 0.22, 0.38), Vector3(0.22 * side, 0.34, -0.02), Vector3.ONE, Vector3(0, 0, -0.45 * side), "HornL" if side < 0 else "HornR"))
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

	if race == "demon" and (demonized or backlash):
		_apply_demon_state_visuals(head)

	# 境界光環（預留：強度隨境界提升，凡人微光）
	var realm_idx := int(c.get("realm_index", 0))
	var aura_c := Color(0.55, 0.85, 1.0) if race == "human" else (Color(0.55, 1.0, 0.70) if race == "demon_beast" else (Color(0.90, 0.12, 1.0) if demonized else (Color(0.48, 0.48, 0.52) if backlash else Color(0.85, 0.45, 1.0))))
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
	label.font_size = 72
	label.pixel_size = 0.0036
	label.modulate = Color(1, 0.95, 0.80)
	label.outline_size = 12
	label.outline_modulate = Color(0.10, 0.12, 0.20)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 2.08, 0)
	_name_label = label
	add_child(label)
	_apply_paper_doll(c)

func _apply_demon_state_visuals(head: Node3D) -> void:
	# 身體放大/虛弱縮小與駝背（_process 會保留基礎偏移）
	_body.scale = Vector3.ONE * (1.24 if demonized else 0.94)
	# 眼睛紅光 / 反噬灰暗
	for eye in _eyes:
		var e := eye as MeshInstance3D
		e.material_override = _mat(Color(1.0, 0.08, 0.12) if demonized else Color(0.35, 0.35, 0.38))
		_glow(e, Color(1.0, 0.05, 0.10), "仙器" if demonized else "凡品")
		e.scale = Vector3(1.45, 1.9, 0.6) if demonized else Vector3(1.0, 0.85, 0.5)
	# 角與翅膀變大；反噬垂落縮小
	for horn in _horn_nodes:
		(horn as MeshInstance3D).scale = Vector3.ONE * (1.75 if demonized else 0.85)
		(horn as MeshInstance3D).material_override = _mat(Color(0.22, 0.05, 0.30) if demonized else Color(0.42, 0.42, 0.45))
	if _wing_l: _wing_l.scale = Vector3.ONE * (1.75 if demonized else 0.82)
	if _wing_r: _wing_r.scale = Vector3.ONE * (1.75 if demonized else 0.82)
	# 額印放大發光
	var mark := find_child("DemonMark", true, false) as MeshInstance3D
	if mark:
		mark.scale = Vector3(1.8, 2.4, 0.5) if demonized else Vector3(0.8, 1.0, 0.4)
		mark.material_override = _mat(Color(1.0, 0.10, 0.35) if demonized else Color(0.45, 0.38, 0.42))
		_glow(mark, Color(1.0, 0.1, 0.4), "仙器" if demonized else "凡品")
	_demon_fx = Node3D.new()
	_demon_fx.name = "DemonizedFX" if demonized else "BacklashFX"
	add_child(_demon_fx)
	var main_col := Color(0.78, 0.10, 0.95) if demonized else Color(0.45, 0.45, 0.50)
	var red_col := Color(1.0, 0.12, 0.28) if demonized else Color(0.38, 0.36, 0.40)
	# 地面魔紋光圈：雙環 + 放射魔紋
	_magic_circle = Node3D.new()
	_magic_circle.name = "DemonMagicCircle" if demonized else "BacklashCircle"
	_magic_circle.position = Vector3(0, 0.035, 0)
	_demon_fx.add_child(_magic_circle)
	for cfg in [[0.92, 1.08, main_col], [0.62, 0.72, red_col]]:
		var torus := TorusMesh.new()
		torus.inner_radius = cfg[0]
		torus.outer_radius = cfg[1]
		torus.rings = 48
		torus.ring_segments = 8
		var ring := _mesh(_magic_circle, torus, cfg[2], Vector3.ZERO, Vector3.ONE, Vector3.ZERO, "DemonAura" if cfg[0] > 0.8 else "DemonInnerRing")
		var m := ring.material_override as StandardMaterial3D
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = 0.88 if demonized else 0.38
		_glow(ring, cfg[2], "仙器" if demonized else "凡品")
	for i in range(8):
		var a := TAU * float(i) / 8.0
		var rune := _mesh(_magic_circle, _box(Vector3(0.34, 0.025, 0.09)), red_col, Vector3(cos(a) * 0.82, 0.015, sin(a) * 0.82), Vector3.ONE, Vector3(0, -a, 0), "DemonRune%d" % i)
		var rm := rune.material_override as StandardMaterial3D
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.albedo_color.a = 0.9 if demonized else 0.35
	# 紫紅魔氣粒子環繞全身（反噬為稀疏灰霧下沉）
	var aura := CPUParticles3D.new()
	aura.name = "DemonAuraParticles" if demonized else "BacklashParticles"
	aura.amount = 90 if demonized else 22
	aura.lifetime = 1.15 if demonized else 1.8
	aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	aura.emission_ring_radius = 0.62
	aura.emission_ring_height = 0.75
	aura.direction = Vector3.UP if demonized else Vector3.DOWN
	aura.spread = 28.0
	aura.initial_velocity_min = 0.9 if demonized else 0.12
	aura.initial_velocity_max = 1.7 if demonized else 0.30
	aura.gravity = Vector3(0, 0.55, 0) if demonized else Vector3(0, -0.18, 0)
	aura.scale_amount_min = 0.035
	aura.scale_amount_max = 0.085 if demonized else 0.055
	aura.color = Color(0.82, 0.16, 1.0, 0.88) if demonized else Color(0.48, 0.48, 0.52, 0.55)
	aura.mesh = _sphere(0.055 if demonized else 0.04)
	aura.position = Vector3(0, 0.18, 0)
	_demon_fx.add_child(aura)
	var embers := CPUParticles3D.new()
	embers.name = "DemonEmbers"
	embers.amount = 42 if demonized else 1
	embers.emitting = demonized
	embers.lifetime = 0.75
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	embers.emission_sphere_radius = 0.58
	embers.direction = Vector3.UP
	embers.spread = 55.0
	embers.initial_velocity_min = 1.2
	embers.initial_velocity_max = 2.2
	embers.gravity = Vector3.ZERO
	embers.scale_amount_min = 0.018
	embers.scale_amount_max = 0.045
	embers.color = Color(1.0, 0.16, 0.30, 0.95)
	embers.mesh = _sphere(0.035)
	embers.position = Vector3(0, 0.65, 0)
	_demon_fx.add_child(embers)
	# 武器魔焰
	if _weapon and demonized:
		var flame := CPUParticles3D.new()
		flame.name = "WeaponDemonFlame"
		flame.amount = 55
		flame.lifetime = 0.55
		flame.direction = Vector3.UP
		flame.spread = 38.0
		flame.initial_velocity_min = 0.55
		flame.initial_velocity_max = 1.15
		flame.gravity = Vector3(0, 0.7, 0)
		flame.scale_amount_min = 0.025
		flame.scale_amount_max = 0.065
		flame.color = Color(0.90, 0.12, 0.85, 0.92)
		flame.mesh = _sphere(0.04)
		flame.position = Vector3(0, 0.48, 0)
		_weapon.add_child(flame)
		var idx := 0
		for child in _weapon.get_children():
			if child is MeshInstance3D and idx >= 2:
				(child as MeshInstance3D).material_override = _mat(Color(0.55, 0.08, 0.72))
				_glow(child as MeshInstance3D, Color(1.0, 0.1, 0.55), "仙器")
			idx += 1
	if backlash:
		# 灰暗虛弱：袍色去飽和、名牌灰字
		_recolor("Robe", Color(0.42, 0.42, 0.46))
		_recolor("SleeveL", Color(0.42, 0.42, 0.46))
		_recolor("SleeveR", Color(0.42, 0.42, 0.46))

## 啟動爆發：擴散魔環 + 沖天魔柱粒子，約 0.9 秒。
func play_demon_burst() -> void:
	if _burst and is_instance_valid(_burst):
		_burst.free()
	_burst = Node3D.new()
	_burst.name = "DemonBurst"
	add_child(_burst)
	_burst_t = 0.9
	for i in range(3):
		var torus := TorusMesh.new()
		torus.inner_radius = 0.55 + i * 0.16
		torus.outer_radius = 0.68 + i * 0.16
		torus.rings = 48
		torus.ring_segments = 8
		var ring := _mesh(_burst, torus, Color(0.85, 0.10, 1.0) if i % 2 == 0 else Color(1.0, 0.12, 0.30), Vector3(0, 0.12 + i * 0.22, 0), Vector3.ONE, Vector3.ZERO, "BurstRing%d" % i)
		var m := ring.material_override as StandardMaterial3D
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = 0.95
		_glow(ring, m.albedo_color, "仙器")
	var pillar := CPUParticles3D.new()
	pillar.name = "DemonBurstPillar"
	pillar.one_shot = true
	pillar.explosiveness = 0.92
	pillar.amount = 140
	pillar.lifetime = 0.85
	pillar.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	pillar.emission_ring_radius = 0.55
	pillar.emission_ring_height = 0.10
	pillar.direction = Vector3.UP
	pillar.spread = 22.0
	pillar.initial_velocity_min = 2.4
	pillar.initial_velocity_max = 4.2
	pillar.gravity = Vector3(0, -1.2, 0)
	pillar.scale_amount_min = 0.03
	pillar.scale_amount_max = 0.09
	pillar.color = Color(0.88, 0.16, 1.0, 0.95)
	pillar.mesh = _sphere(0.05)
	pillar.position = Vector3(0, 0.08, 0)
	_burst.add_child(pillar)
	pillar.emitting = true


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
	if _magic_circle:
		_magic_circle.rotation.y += delta * (1.5 if demonized else 0.25)
		var pulse := 1.0 + sin(_time * 4.2) * (0.07 if demonized else 0.02)
		_magic_circle.scale = Vector3(pulse, 1, pulse)
	if backlash and not meditating:
		_body.rotation.x = 0.16 + sin(_time * 1.4) * 0.025
		_arm_l.rotation.z = -0.12
		_arm_r.rotation.z = 0.12
	elif demonized and not meditating:
		_body.rotation.x = -0.04
		_body.position.y += 0.045 + sin(_time * 3.2) * 0.025
	if _burst_t > 0.0 and _burst:
		_burst_t -= delta
		var t := clampf(1.0 - _burst_t / 0.9, 0.0, 1.0)
		_burst.scale = Vector3.ONE * (1.0 + t * 2.6)
		_burst.position.y = t * 0.55
		for child in _burst.get_children():
			if child is MeshInstance3D:
				var bm := (child as MeshInstance3D).material_override as StandardMaterial3D
				if bm: bm.albedo_color.a = 0.95 * (1.0 - t)
		if _burst_t <= 0.0:
			_burst.free()
			_burst = null
	# 眨眼
	var blink := 0.12 if fmod(_time, 3.4) > 3.28 else 1.0
	for eye in _eyes:
		(eye as MeshInstance3D).scale.y = (1.9 if demonized else (0.85 if backlash else 1.35)) * blink

## 紙娃娃：依穿戴裝備即時更換武器/衣服/頭飾/鞋子/法寶外觀，品質決定發光特效。
func _quality_color(quality: String) -> Color:
	return {"凡品": Color(0.80, 0.80, 0.80), "靈器": Color(0.48, 0.84, 1.0),
		"寶器": Color(0.79, 0.60, 1.0), "仙器": Color(1.0, 0.82, 0.30)}.get(quality, Color.WHITE)

func _glow(node: MeshInstance3D, color: Color, quality: String) -> void:
	if node == null: return
	var m := node.material_override as StandardMaterial3D
	if m == null: return
	if quality in ["靈器", "寶器", "仙器"]:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 0.7 if quality == "靈器" else (1.2 if quality == "寶器" else 2.0)

func _recolor(node_name: String, color: Color, quality := "凡品") -> void:
	var n := find_child(node_name, true, false) as MeshInstance3D
	if n:
		n.material_override = _mat(color)
		_glow(n, color, quality)

func _apply_paper_doll(c: Dictionary) -> void:
	var equipped: Dictionary = c.get("bag", {}).get("equipped", {})
	if equipped.is_empty():
		return
	# 衣服：袍身/袖子主色、腰帶衣領紋路色，靈器以上加胸前紋飾
	var armor: Dictionary = equipped.get("armor", {})
	if not armor.is_empty():
		var vis: Dictionary = armor.get("visual", {})
		var main_c := Color.html(str(vis.get("color", "#8a7a5f")))
		var trim_c := Color.html(str(vis.get("trim", "#d8c9a3")))
		var q := str(armor.get("quality", "凡品"))
		_recolor("Robe", main_c, q)
		_recolor("SleeveL", main_c, q)
		_recolor("SleeveR", main_c, q)
		_recolor("Belt", trim_c, q)
		_recolor("Collar", trim_c, q)
		_recolor("CrossLegL", main_c.darkened(0.15), q)
		_recolor("CrossLegR", main_c.lightened(0.10), q)
		if q != "凡品":
			_mesh(_body, _sphere(0.09), _quality_color(q), Vector3(0, 0.80, 0.23), Vector3(1, 1.3, 0.35), Vector3.ZERO, "ArmorPattern")
	# 武器：形狀長度/劍身顏色/品質光芒
	var weapon_eq: Dictionary = equipped.get("weapon", {})
	if not weapon_eq.is_empty() and _weapon:
		var vis: Dictionary = weapon_eq.get("visual", {})
		var blade := Color.html(str(vis.get("color", "#bfe8ff")))
		var q := str(weapon_eq.get("quality", "凡品"))
		_weapon.name = "Weapon_" + str(weapon_eq.get("id", ""))
		var idx := 0
		for child in _weapon.get_children():
			if child is MeshInstance3D and idx >= 2:
				(child as MeshInstance3D).material_override = _mat(blade)
				_glow(child as MeshInstance3D, _quality_color(q), q)
			idx += 1
		_weapon.scale = Vector3.ONE * (1.0 if q == "凡品" else (1.12 if q == "靈器" else (1.22 if q == "寶器" else 1.38)))
		if q in ["寶器", "仙器"]:
			var wp := CPUParticles3D.new()
			wp.name = "WeaponGlow"
			wp.amount = 18 if q == "仙器" else 10
			wp.lifetime = 0.9
			wp.direction = Vector3.UP
			wp.spread = 35.0
			wp.initial_velocity_min = 0.2
			wp.initial_velocity_max = 0.5
			wp.gravity = Vector3.ZERO
			wp.scale_amount_min = 0.015
			wp.scale_amount_max = 0.035
			wp.color = _quality_color(q)
			wp.position = Vector3(0, 0.55, 0)
			_weapon.add_child(wp)
	# 頭飾：道冠/玉冠
	var head_eq: Dictionary = equipped.get("head", {})
	if not head_eq.is_empty():
		var head := find_child("Head", true, false) as Node3D
		if head:
			var vis: Dictionary = head_eq.get("visual", {})
			var col := Color.html(str(vis.get("color", "#6b5a43")))
			var q := str(head_eq.get("quality", "凡品"))
			var crown := Node3D.new()
			crown.name = "Headgear_" + str(head_eq.get("id", ""))
			crown.position = Vector3(0, 0.34, -0.02)
			head.add_child(crown)
			var band := _mesh(crown, _cyl(0.30, 0.32, 0.13), col, Vector3.ZERO)
			_glow(band, _quality_color(q), q)
			if str(vis.get("style", "")) == "crown":
				var jewel := _mesh(crown, _sphere(0.09), _quality_color(q), Vector3(0, 0.10, 0.26))
				_glow(jewel, _quality_color(q), q)
				for side in [-1.0, 1.0]:
					_mesh(crown, _cone(0.045, 0.26), col, Vector3(0.20 * side, 0.16, 0), Vector3.ONE, Vector3(0, 0, -0.35 * side))
			else:
				_mesh(crown, _box(Vector3(0.30, 0.16, 0.30)), col.darkened(0.12), Vector3(0, 0.13, 0))
	# 鞋子
	var shoes: Dictionary = equipped.get("shoes", {})
	if not shoes.is_empty():
		var vis: Dictionary = shoes.get("visual", {})
		var col := Color.html(str(vis.get("color", "#5a4632")))
		var q := str(shoes.get("quality", "凡品"))
		_recolor("ShoeL", col, q)
		_recolor("ShoeR", col, q)
		if str(vis.get("style", "")) == "cloud":
			for leg_name in ["ShoeL", "ShoeR"]:
				var shoe := find_child(leg_name, true, false) as MeshInstance3D
				if shoe:
					_mesh(shoe, _sphere(0.10), Color(0.92, 0.98, 1.0), Vector3(0, -0.05, 0.02), Vector3(1.2, 0.55, 1.5), Vector3.ZERO, "CloudSole")
	# 法寶：背後光環/寶鏡/玉佩
	var artifact: Dictionary = equipped.get("artifact", {})
	if not artifact.is_empty():
		var vis: Dictionary = artifact.get("visual", {})
		var col := Color.html(str(vis.get("color", "#35d99a")))
		var q := str(artifact.get("quality", "凡品"))
		var node := Node3D.new()
		node.name = "Artifact_" + str(artifact.get("id", ""))
		node.position = Vector3(0, 0.95, -0.42)
		_body.add_child(node)
		if str(vis.get("style", "")) == "mirror":
			var mirror := _mesh(node, _cyl(0.34, 0.34, 0.06), col, Vector3.ZERO, Vector3.ONE, Vector3(PI / 2.0, 0, 0))
			_glow(mirror, _quality_color(q), q)
			var torus := TorusMesh.new()
			torus.inner_radius = 0.40
			torus.outer_radius = 0.48
			torus.rings = 36
			torus.ring_segments = 8
			var halo := _mesh(node, torus, _quality_color(q), Vector3.ZERO, Vector3.ONE, Vector3(PI / 2.0, 0, 0), "ArtifactHalo")
			_glow(halo, _quality_color(q), q)
		else:
			var pendant := _mesh(node, _sphere(0.16), col, Vector3(0, 0, 0.55), Vector3(1, 1.3, 0.5))
			_glow(pendant, _quality_color(q), q)
		if q in ["寶器", "仙器"]:
			var ap := CPUParticles3D.new()
			ap.name = "ArtifactGlow"
			ap.amount = 22 if q == "仙器" else 12
			ap.lifetime = 1.4
			ap.direction = Vector3.UP
			ap.spread = 30.0
			ap.initial_velocity_min = 0.25
			ap.initial_velocity_max = 0.6
			ap.gravity = Vector3.ZERO
			ap.scale_amount_min = 0.02
			ap.scale_amount_max = 0.04
			ap.color = _quality_color(q)
			node.add_child(ap)
