extends Node3D
## Phase 2：宗門廣場 3D 場景 + Q版角色操作（WASD/方向鍵 + 虛擬搖桿）+ 相機跟隨
## 場景全程式建模、unshaded 平面色；創角/讀檔後由 GameState 帶入角色。

const SPEED := 5.2
const BOUND_RADIUS := 27.0
const PLAYER_RADIUS := 0.55

var player: ChibiCharacter
var camera: Camera3D
var joystick: SectJoystick
var character: Dictionary = {}
var _cam_offset := Vector3(0, 7.6, 9.8)
var blockers: Array = []  # {pos: Vector2, radius: float} 建築/樹木阻擋
var meditating := false
var _info: Label
var _bar: ProgressBar
var _bar_label: Label
var _meditate_btn: Button
var _break_btn: Button
var _toast: Label
var _save_timer := 0.0
var _waterfalls: Array = []

static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

func _add(parent: Node3D, mesh: Mesh, c: Color, pos: Vector3, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 18
	s.rings = 10
	return s

func _cyl(top_r: float, bot_r: float, h: float, seg := 24) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bot_r
	c.height = h
	c.radial_segments = seg
	return c

func _block(pos: Vector3, radius: float) -> void:
	blockers.append({"pos": Vector2(pos.x, pos.z), "radius": radius})

func _multimesh(mesh: Mesh, c: Color, transforms: Array) -> void:
	if transforms.is_empty(): return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat(c)
	add_child(mmi)

func _xf(pos: Vector3, scl := Vector3.ONE, rot_y := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rot_y).scaled(scl), pos)

func _ready() -> void:
	character = GameState.current_character
	if character.is_empty():
		character = CharacterData.generate()
	CultivationManager.ensure_fields(character)
	_build_environment()
	_build_plaza()
	player = ChibiCharacter.new()
	player.name = "Player"
	add_child(player)
	player.build(character)
	player.position = Vector3(0, 0.12, 4)
	player.scale = Vector3.ONE * 1.3
	camera = Camera3D.new()
	camera.fov = 50.0
	add_child(camera)
	_update_camera(1.0)
	_build_hud()

func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.16, 0.42, 0.85)
	mat.sky_horizon_color = Color(0.72, 0.86, 0.98)
	mat.ground_bottom_color = Color(0.25, 0.42, 0.35)
	mat.ground_horizon_color = Color(0.72, 0.86, 0.98)
	sky.sky_material = mat
	e.sky = sky
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 0.97, 0.92)
	e.ambient_light_energy = 0.6
	e.fog_enabled = true
	e.fog_light_color = Color(0.78, 0.88, 0.98)
	e.fog_density = 0.0025
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 0.7
	add_child(sun)

func _building(pos: Vector3, w: float, h: float, wall: Color, roof: Color, rot_y := 0.0) -> void:
	_block(pos, w * 0.60)
	var b := Node3D.new()
	b.position = pos
	b.rotation.y = rot_y
	add_child(b)
	_add(b, _box(Vector3(w, h, w * 0.72)), wall, Vector3(0, h * 0.5, 0))
	# 歇山頂剪影：兩層四稜錐（PrismMesh 旋轉）
	var roof1 := PrismMesh.new()
	roof1.size = Vector3(w * 1.25, h * 0.42, w * 0.95)
	_add(b, roof1, roof, Vector3(0, h + h * 0.21, 0), Vector3.ONE)
	var roof2 := PrismMesh.new()
	roof2.size = Vector3(w * 0.8, h * 0.3, w * 0.6)
	_add(b, roof2, roof.lightened(0.08), Vector3(0, h + h * 0.5, 0), Vector3.ONE)
	# 門窗
	_add(b, _box(Vector3(w * 0.22, h * 0.55, 0.08)), Color(0.30, 0.18, 0.12), Vector3(0, h * 0.28, w * 0.37))
	for side in [-1.0, 1.0]:
		_add(b, _box(Vector3(w * 0.18, h * 0.3, 0.08)), Color(1.0, 0.85, 0.55), Vector3(w * 0.3 * side, h * 0.55, w * 0.37))
		_add(b, _cyl(0.14, 0.16, h), Color(0.72, 0.25, 0.22), Vector3(w * 0.46 * side, h * 0.5, w * 0.40))

func _build_plaza() -> void:
	# 草地 + 廣場石盤 + 太極環紋
	_add(self, _cyl(70, 70, 0.1, 48), Color(0.30, 0.72, 0.38), Vector3(0, -0.06, 0))
	_add(self, _cyl(18, 18.6, 0.24, 48), Color(0.82, 0.80, 0.74), Vector3(0, 0.0, 0))
	_add(self, _cyl(6.5, 6.5, 0.26, 40), Color(0.70, 0.72, 0.78), Vector3(0, 0.01, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 5.9
	ring.outer_radius = 6.3
	ring.rings = 48
	ring.ring_segments = 6
	_add(self, ring, Color(0.30, 0.45, 0.75), Vector3(0, 0.16, 0))
	_add(self, _cyl(1.1, 1.1, 0.28, 24), Color(0.25, 0.30, 0.45), Vector3(0, 0.02, 0))
	# 石板路
	for i in range(7):
		_add(self, _box(Vector3(2.4, 0.08, 1.5)), Color(0.76, 0.74, 0.68), Vector3(0, 0.14, 8.5 + i * 1.7))
	# 宗門大殿（北）+ 兩側建築
	_building(Vector3(0, 0, -17), 11, 5.2, Color(0.94, 0.90, 0.82), Color(0.10, 0.55, 0.42))
	_building(Vector3(-13.5, 0, -10), 6.5, 3.6, Color(0.92, 0.86, 0.76), Color(0.12, 0.60, 0.45), 0.5)
	_building(Vector3(13.5, 0, -10), 6.5, 3.6, Color(0.92, 0.86, 0.76), Color(0.08, 0.50, 0.38), -0.5)
	_building(Vector3(-16, 0, 3), 5.5, 3.2, Color(0.90, 0.84, 0.74), Color(0.15, 0.58, 0.40), 1.1)
	_building(Vector3(16, 0, 3), 5.5, 3.2, Color(0.90, 0.84, 0.74), Color(0.10, 0.52, 0.44), -1.1)
	# 山門牌坊（南）
	for side in [-1.0, 1.0]:
		_block(Vector3(3.4 * side, 0, 19.5), 0.55)
		_add(self, _cyl(0.32, 0.38, 5.6), Color(0.72, 0.25, 0.22), Vector3(3.4 * side, 2.8, 19.5))
	var gate_roof := PrismMesh.new()
	gate_roof.size = Vector3(9.5, 1.3, 2.0)
	_add(self, gate_roof, Color(0.10, 0.55, 0.42), Vector3(0, 6.1, 19.5), Vector3.ONE)
	_add(self, _box(Vector3(7.6, 0.55, 0.35)), Color(0.45, 0.30, 0.18), Vector3(0, 5.1, 19.5))
	# 燈籠柱 + 松樹 + 靈石
	for i in range(8):
		var a := TAU * i / 8.0 + 0.39
		var p := Vector3(cos(a) * 14.5, 0, sin(a) * 14.5)
		_block(p, 0.35)
		_add(self, _cyl(0.09, 0.11, 2.6), Color(0.40, 0.28, 0.18), p + Vector3(0, 1.3, 0))
		_add(self, _sphere(0.34), Color(1.0, 0.55, 0.30), p + Vector3(0, 2.75, 0), Vector3(1, 0.85, 1))
	for i in range(14):
		var a := TAU * i / 14.0 + 0.2
		var r := 21.0 + (i % 3) * 3.0
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		_block(p, 0.65)
		_add(self, _cyl(0.22, 0.34, 1.8), Color(0.42, 0.30, 0.20), p + Vector3(0, 0.9, 0))
		_add(self, _sphere(1.5), Color(0.24, 0.58, 0.36), p + Vector3(0, 2.7, 0), Vector3(1.25, 0.72, 1.25))
		_add(self, _sphere(1.0), Color(0.30, 0.66, 0.40), p + Vector3(0.5, 3.4, 0.2), Vector3(1.2, 0.7, 1.2))
	for i in range(10):
		var a := TAU * i / 10.0 + 0.7
		var p := Vector3(cos(a) * 19.5, 0, sin(a) * 19.5)
		_block(p, 0.55)
		_add(self, _cyl(0.02, 0.42, 1.5, 6), Color(0.55, 0.85, 0.95), p + Vector3(0, 0.7, 0), Vector3.ONE, Vector3(0.12, a, 0.08))
	# 遠山 + 雲
	for i in range(9):
		var a := TAU * i / 9.0 + 0.35
		var p := Vector3(cos(a) * 52, 0, sin(a) * 52)
		_add(self, _cyl(0.02, 13.0 + (i % 3) * 3.0, 15.0 + (i % 4) * 3.5, 7), Color(0.42, 0.58, 0.72), p + Vector3(0, 6, 0))
		_add(self, _cyl(0.02, 3.2, 4.2, 7), Color(0.96, 0.98, 1.0), p + Vector3(0, 13.5 + (i % 4) * 1.6, 0))
	for i in range(7):
		var p := Vector3(-38 + i * 13.0, 17.0 + (i % 3) * 2.5, -34 + (i % 2) * 16.0)
		for j in range(3):
			_add(self, _sphere(2.6 - j * 0.5), Color(1, 1, 1), p + Vector3(j * 2.6 - 2.6, j * 0.35, 0), Vector3(1.5, 0.55, 1))

	_build_scenery()

func _build_scenery() -> void:
	# 多層台地 + 石階（北側宗門高台）
	for i in range(3):
		var w := 44.0 - i * 7.0
		_add(self, _box(Vector3(w, 0.7, 7.0)), Color(0.55, 0.62, 0.68), Vector3(0, 0.35 + i * 0.7, -24.0 - i * 3.2))
		_add(self, _box(Vector3(w, 0.18, 7.2)), Color(0.34, 0.74, 0.40), Vector3(0, 0.78 + i * 0.7, -24.0 - i * 3.2))
	for i in range(6):
		_add(self, _box(Vector3(4.2, 0.22, 0.9)), Color(0.80, 0.78, 0.72), Vector3(0, 0.25 + i * 0.34, -19.6 - i * 0.85))
	# 高台綠瓦建築群
	_building(Vector3(-14, 2.1, -31), 7.5, 4.0, Color(0.95, 0.91, 0.83), Color(0.08, 0.52, 0.40))
	_building(Vector3(14, 2.1, -31), 7.5, 4.0, Color(0.95, 0.91, 0.83), Color(0.12, 0.58, 0.42))
	_building(Vector3(0, 2.1, -34), 10, 5.0, Color(0.96, 0.92, 0.84), Color(0.06, 0.48, 0.38))
	_building(Vector3(-23, 0, -14), 6, 3.4, Color(0.93, 0.88, 0.78), Color(0.10, 0.55, 0.42), 0.7)
	_building(Vector3(23, 0, -14), 6, 3.4, Color(0.93, 0.88, 0.78), Color(0.14, 0.60, 0.44), -0.7)
	_building(Vector3(-24, 0, 12), 5.5, 3.2, Color(0.93, 0.88, 0.78), Color(0.08, 0.50, 0.40), 1.2)
	_building(Vector3(24, 0, 12), 5.5, 3.2, Color(0.93, 0.88, 0.78), Color(0.12, 0.56, 0.46), -1.2)
	# 十字石板路（MultiMesh）
	var slabs: Array = []
	for i in range(-12, 13):
		if absi(i) > 3: slabs.append(_xf(Vector3(i * 1.9, 0.16, 6.0), Vector3.ONE, 0.04 * (i % 3)))
		if i > 4: slabs.append(_xf(Vector3(0, 0.16, i * 1.9)))
	_multimesh(_box(Vector3(1.7, 0.09, 1.5)), Color(0.78, 0.76, 0.70), slabs)
	# 櫻花樹（粉）+ 松樹補充：樹幹/樹冠 MultiMesh
	var trunks: Array = []
	var sakura: Array = []
	var sakura2: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in range(16):
		var a := TAU * i / 16.0 + 0.18
		var r := 20.0 + (i % 4) * 2.6
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if absf(p.x) < 5.0 and p.z > 10.0: continue
		_block(p, 0.6)
		trunks.append(_xf(p + Vector3(0, 1.0, 0)))
		for j in range(4):
			var off := Vector3(rng.randf_range(-1.1, 1.1), 2.6 + j * 0.45, rng.randf_range(-1.1, 1.1))
			(sakura if j % 2 == 0 else sakura2).append(_xf(p + off, Vector3(1.3, 0.75, 1.3)))
	_multimesh(_cyl(0.16, 0.28, 2.0), Color(0.38, 0.26, 0.18), trunks)
	_multimesh(_sphere(1.25), Color(1.0, 0.62, 0.78), sakura)
	_multimesh(_sphere(1.05), Color(1.0, 0.78, 0.88), sakura2)
	# 靈田（東西兩側田格 + 作物 MultiMesh）
	var crops: Array = []
	for side in [-1.0, 1.0]:
		for row in range(3):
			for col in range(3):
				var p := Vector3(side * (19.0 + col * 3.4), 0, 14.0 + row * 3.2)
				_add(self, _box(Vector3(3.0, 0.22, 2.8)), Color(0.45, 0.75, 0.35) if (row + col) % 2 == 0 else Color(0.85, 0.78, 0.35), p + Vector3(0, 0.12, 0))
				for k in range(6):
					crops.append(_xf(p + Vector3(-1.1 + (k % 3) * 1.1, 0.55, -0.7 + (k / 3) * 1.4), Vector3.ONE, k * 0.7))
	_multimesh(_cyl(0.02, 0.28, 0.7, 6), Color(0.25, 0.80, 0.40), crops)
	# 瀑布（東側崖壁）
	for i in range(5):
		_add(self, _cyl(0.5, 4.5 - i * 0.5, 13.0, 7), Color(0.45, 0.58, 0.78), Vector3(34.0 + i * 1.5, 5.5, -20.0 + i * 3.0))
	for i in range(3):
		var fall := _add(self, _box(Vector3(1.1, 11.0, 0.25)), Color(0.65, 0.90, 1.0, 0.85), Vector3(31.5 + i * 1.25, 5.5, -16.5))
		_waterfalls.append(fall)
	_add(self, _cyl(4.2, 4.6, 0.3, 24), Color(0.45, 0.80, 0.95), Vector3(32.5, 0.15, -13.5))
	for i in range(6):
		_add(self, _sphere(0.55), Color(1, 1, 1), Vector3(30.5 + i * 0.8, 0.45, -14.8 + (i % 2) * 0.7), Vector3(1.2, 0.6, 1))
	# 雲海（環繞低雲 MultiMesh）
	var clouds: Array = []
	for i in range(42):
		var a := TAU * i / 42.0
		var r := 40.0 + (i % 5) * 3.0
		clouds.append(_xf(Vector3(cos(a) * r, 9.5 + (i % 4) * 1.8, sin(a) * r), Vector3(1.8, 0.45, 1.2), a))
	_multimesh(_sphere(2.4), Color(1, 1, 1, 0.92), clouds)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var info := Label.new()
	_info = info
	info.add_theme_font_size_override("font_size", 40)
	info.add_theme_color_override("font_color", Color(1, 0.96, 0.85))
	info.add_theme_color_override("font_shadow_color", Color(0.05, 0.08, 0.15))
	info.add_theme_constant_override("shadow_offset_x", 2)
	info.add_theme_constant_override("shadow_offset_y", 2)
	info.position = Vector2(28, 20)
	layer.add_child(info)
	_bar = ProgressBar.new()
	_bar.min_value = 0
	_bar.max_value = 100
	_bar.custom_minimum_size = Vector2(560, 44)
	_bar.position = Vector2(28, 138)
	_bar.show_percentage = false
	layer.add_child(_bar)
	_bar_label = Label.new()
	_bar_label.add_theme_font_size_override("font_size", 30)
	_bar_label.add_theme_color_override("font_color", Color(1, 0.97, 0.88))
	_bar_label.position = Vector2(36, 142)
	layer.add_child(_bar_label)
	_toast = Label.new()
	_toast.add_theme_font_size_override("font_size", 34)
	_toast.add_theme_color_override("font_color", Color(1, 0.90, 0.45))
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.position = Vector2(-300, 90)
	_toast.custom_minimum_size = Vector2(600, 50)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(_toast)
	_meditate_btn = Button.new()
	_meditate_btn.text = "打坐修煉"
	_meditate_btn.custom_minimum_size = Vector2(260, 92)
	_meditate_btn.add_theme_font_size_override("font_size", 36)
	_meditate_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_meditate_btn.position = Vector2(-288, -228)
	_meditate_btn.pressed.connect(_toggle_meditate)
	layer.add_child(_meditate_btn)
	_break_btn = Button.new()
	_break_btn.text = "突破境界"
	_break_btn.custom_minimum_size = Vector2(260, 92)
	_break_btn.add_theme_font_size_override("font_size", 36)
	_break_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_break_btn.position = Vector2(-288, -120)
	_break_btn.pressed.connect(_try_breakthrough)
	layer.add_child(_break_btn)
	_refresh_hud()
	var hint := Label.new()
	hint.text = "WASD / 方向鍵 / 搖桿移動・長壓搖桿可移位"
	hint.add_theme_font_size_override("font_size", 24)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.position = Vector2(-260, -52)
	layer.add_child(hint)
	var back := Button.new()
	back.text = "返回主選單"
	back.custom_minimum_size = Vector2(220, 64)
	back.add_theme_font_size_override("font_size", 28)
	back.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	back.position = Vector2(-248, 20)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/main.tscn"))
	layer.add_child(back)
	joystick = SectJoystick.new()
	layer.add_child(joystick)

func input_direction() -> Vector2:
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.y += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1
	if dir == Vector2.ZERO and joystick:
		dir = joystick.vector
	return dir.limit_length(1.0)

func _resolve_blockers() -> void:
	var flat := Vector2(player.position.x, player.position.z)
	for b in blockers:
		var bp: Vector2 = b["pos"]
		var min_d: float = float(b["radius"]) + PLAYER_RADIUS
		var d := flat - bp
		if d.length() < min_d:
			flat = bp + (d.normalized() if d.length() > 0.001 else Vector2(0, 1)) * min_d
	player.position.x = flat.x
	player.position.z = flat.y

func apply_move(dir: Vector2, delta: float) -> void:
	if meditating:
		player.move_speed = 0.0
		return
	if dir.length() > 0.05:
		var step := Vector3(dir.x, 0, dir.y) * SPEED * delta
		player.position += step
		_resolve_blockers()
		var flat := Vector2(player.position.x, player.position.z)
		if flat.length() > BOUND_RADIUS:
			flat = flat.normalized() * BOUND_RADIUS
			player.position.x = flat.x
			player.position.z = flat.y
			_resolve_blockers()
		var target_yaw := atan2(dir.x, dir.y)
		player.rotation.y = lerp_angle(player.rotation.y, target_yaw, minf(1.0, delta * 10.0))
		player.move_speed = SPEED * dir.length()
	else:
		player.move_speed = 0.0

func _refresh_hud() -> void:
	if _info == null: return
	_info.text = "%s・%s・%s\n%s・%s・資質%d" % [character.get("name", ""), character.get("race_name", ""), character.get("realm", ""), character.get("sect", ""), character.get("spirit_root", ""), int(character.get("aptitude", 0))]
	_bar.value = CultivationManager.progress(character) * 100.0
	_bar_label.text = "修為 %d / %d（效率 %.2f%s）" % [int(character.get("cultivation", 0)), int(CultivationManager.required(character)), CultivationManager.efficiency(character), "・打坐中" if meditating else ""]
	_break_btn.disabled = not CultivationManager.can_breakthrough(character)
	_meditate_btn.text = "停止打坐" if meditating else "打坐修煉"

func _show_toast(msg: String) -> void:
	if _toast: _toast.text = msg

func _toggle_meditate() -> void:
	meditating = not meditating
	_show_toast("打坐修煉中，修煉速度提升" if meditating else "結束打坐")
	_refresh_hud()

func _try_breakthrough() -> void:
	var r := CultivationManager.breakthrough(character)
	if not r.get("ok", false):
		_show_toast("修為未滿，無法突破")
	elif r.get("success", false):
		_show_toast("突破成功！晉升%s，壽元上限 %d 年" % [r["realm"], int(r["lifespan"])])
		player.build(character)
	else:
		_show_toast("突破失敗，修為損失 %d" % int(r.get("loss", 0)))
	_save_now()
	_refresh_hud()

func _save_now() -> void:
	GameState.current_character = character
	SaveManager.save_character(GameState.current_slot, character)

func _process(delta: float) -> void:
	apply_move(input_direction(), delta)
	CultivationManager.gain(character, delta, meditating)
	_save_timer += delta
	if _save_timer >= 5.0:
		_save_timer = 0.0
		_save_now()
	_refresh_hud()
	for i in range(_waterfalls.size()):
		var f: MeshInstance3D = _waterfalls[i]
		f.position.y = 5.5 + sin(Time.get_ticks_msec() * 0.004 + i * 1.7) * 0.35
	_update_camera(delta)

func _update_camera(delta: float) -> void:
	if camera == null or player == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var mult := 1.0
	if aspect < 1.0:
		mult = clampf(1.22 / aspect, 1.9, 2.65)
		camera.fov = 62.0
	else:
		camera.fov = 50.0
	var target := player.position + _cam_offset * mult
	camera.position = camera.position.lerp(target, minf(1.0, delta * 6.0)) if delta < 1.0 else target
	camera.look_at(player.position + Vector3(0, 1.0, 0), Vector3.UP)
