extends Node3D
## Phase 2：宗門廣場 3D 場景 + Q版角色操作（WASD/方向鍵 + 虛擬搖桿）+ 相機跟隨
## 場景全程式建模、unshaded 平面色；創角/讀檔後由 GameState 帶入角色。

const SPEED := 5.2
const BOUND_RADIUS := 16.5

var player: ChibiCharacter
var camera: Camera3D
var joystick: SectJoystick
var character: Dictionary = {}
var _cam_offset := Vector3(0, 6.2, 8.2)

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

func _ready() -> void:
	character = GameState.current_character
	if character.is_empty():
		character = CharacterData.generate()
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
	_add(self, _cyl(60, 60, 0.1, 48), Color(0.38, 0.68, 0.42), Vector3(0, -0.06, 0))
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
	_building(Vector3(0, 0, -17), 11, 5.2, Color(0.94, 0.90, 0.82), Color(0.25, 0.42, 0.62))
	_building(Vector3(-13.5, 0, -10), 6.5, 3.6, Color(0.92, 0.86, 0.76), Color(0.55, 0.30, 0.28), 0.5)
	_building(Vector3(13.5, 0, -10), 6.5, 3.6, Color(0.92, 0.86, 0.76), Color(0.30, 0.50, 0.42), -0.5)
	_building(Vector3(-16, 0, 3), 5.5, 3.2, Color(0.90, 0.84, 0.74), Color(0.40, 0.38, 0.58), 1.1)
	_building(Vector3(16, 0, 3), 5.5, 3.2, Color(0.90, 0.84, 0.74), Color(0.62, 0.42, 0.26), -1.1)
	# 山門牌坊（南）
	for side in [-1.0, 1.0]:
		_add(self, _cyl(0.32, 0.38, 5.6), Color(0.72, 0.25, 0.22), Vector3(3.4 * side, 2.8, 15.5))
	var gate_roof := PrismMesh.new()
	gate_roof.size = Vector3(9.5, 1.3, 2.0)
	_add(self, gate_roof, Color(0.25, 0.42, 0.62), Vector3(0, 6.1, 15.5), Vector3.ONE)
	_add(self, _box(Vector3(7.6, 0.55, 0.35)), Color(0.45, 0.30, 0.18), Vector3(0, 5.1, 15.5))
	# 燈籠柱 + 松樹 + 靈石
	for i in range(8):
		var a := TAU * i / 8.0 + 0.39
		var p := Vector3(cos(a) * 14.5, 0, sin(a) * 14.5)
		_add(self, _cyl(0.09, 0.11, 2.6), Color(0.40, 0.28, 0.18), p + Vector3(0, 1.3, 0))
		_add(self, _sphere(0.34), Color(1.0, 0.55, 0.30), p + Vector3(0, 2.75, 0), Vector3(1, 0.85, 1))
	for i in range(14):
		var a := TAU * i / 14.0 + 0.2
		var r := 21.0 + (i % 3) * 3.0
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		_add(self, _cyl(0.22, 0.34, 1.8), Color(0.42, 0.30, 0.20), p + Vector3(0, 0.9, 0))
		_add(self, _sphere(1.5), Color(0.24, 0.58, 0.36), p + Vector3(0, 2.7, 0), Vector3(1.25, 0.72, 1.25))
		_add(self, _sphere(1.0), Color(0.30, 0.66, 0.40), p + Vector3(0.5, 3.4, 0.2), Vector3(1.2, 0.7, 1.2))
	for i in range(10):
		var a := TAU * i / 10.0 + 0.7
		var p := Vector3(cos(a) * 19.5, 0, sin(a) * 19.5)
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

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var info := Label.new()
	info.text = "%s・%s・%s\n%s・%s" % [character.get("name", ""), character.get("race_name", ""), character.get("realm", ""), character.get("sect", ""), character.get("spirit_root", "")]
	info.add_theme_font_size_override("font_size", 30)
	info.add_theme_color_override("font_color", Color(1, 0.96, 0.85))
	info.add_theme_color_override("font_shadow_color", Color(0.05, 0.08, 0.15))
	info.add_theme_constant_override("shadow_offset_x", 2)
	info.add_theme_constant_override("shadow_offset_y", 2)
	info.position = Vector2(28, 20)
	layer.add_child(info)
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

func apply_move(dir: Vector2, delta: float) -> void:
	if dir.length() > 0.05:
		var step := Vector3(dir.x, 0, dir.y) * SPEED * delta
		player.position += step
		var flat := Vector2(player.position.x, player.position.z)
		if flat.length() > BOUND_RADIUS:
			flat = flat.normalized() * BOUND_RADIUS
			player.position.x = flat.x
			player.position.z = flat.y
		var target_yaw := atan2(dir.x, dir.y)
		player.rotation.y = lerp_angle(player.rotation.y, target_yaw, minf(1.0, delta * 10.0))
		player.move_speed = SPEED * dir.length()
	else:
		player.move_speed = 0.0

func _process(delta: float) -> void:
	apply_move(input_direction(), delta)
	_update_camera(delta)

func _update_camera(delta: float) -> void:
	if camera == null or player == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var mult := 1.0
	if aspect < 1.0:
		mult = clampf(1.05 / aspect, 1.5, 2.2)
		camera.fov = 58.0
	else:
		camera.fov = 50.0
	var target := player.position + _cam_offset * mult
	camera.position = camera.position.lerp(target, minf(1.0, delta * 6.0)) if delta < 1.0 else target
	camera.look_at(player.position + Vector3(0, 1.0, 0), Vector3.UP)
