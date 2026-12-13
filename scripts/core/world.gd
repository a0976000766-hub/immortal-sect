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
var cam_yaw := 0.0
var cam_pitch := 0.66  # 俯角弧度（約38度）
var cam_dist_mult := 1.0
var _touches := {}  # index -> Vector2（右半螢幕旋轉/雙指縮放）
var _pinch_dist := 0.0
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
var _sky_mat: ProceduralSkyMaterial
var _env: Environment
var _sun: DirectionalLight3D
var _time_label: Label
var _race_label: Label
var _demonize_btn: Button
var _demon_vignette: ColorRect
var _was_demonized := false
var _death_overlay: PanelContainer
var _toast_timer := 0.0
var _pending_offline: Dictionary = {}
var _trib_overlay: PanelContainer
var _trib_active := false
var _trib_timer := 0.0
var _trib_wave := 0
var _trib_waves_total := 0
var _trib_fx: Node3D
var _trib_kinds: Array = []
var _trib_tier: Dictionary = {}
var _trib_lightning: Dictionary = {}
var _trib_announce: PanelContainer
var _trib_announcing := false
var _sect_overlay: PanelContainer
var _explore_overlay: PanelContainer
var _sect_nodes := {}
var _resource_label: Label
var _combat_overlay: PanelContainer
var _inventory_overlay: PanelContainer
var _battle: Dictionary = {}
var _enemy_node: Node3D
var _damage_labels: Array = []
var _doll_preview: ChibiCharacter
var _last_combat_zone := "wild"
var _combat_result_text := ""
var combat_animating := false
var combat_anim_state := "idle"
var combat_anim_history: Array = []
var _combat_settlement_ready := false
var _pet_node: Node3D
var _player_combat_home := Vector3.ZERO
var _enemy_combat_home := Vector3.ZERO
var _pet_combat_home := Vector3.ZERO
var _hud_controls: Array = []
var _open_panels := 0
func _register_hud(c: Control) -> void:
	_hud_controls.append(c)
func _panel_visibility_changed(panel: PanelContainer) -> void:
	_open_panels = 0
	for p in [_sect_overlay,_explore_overlay,_combat_overlay,_inventory_overlay]:
		if p != null and p.visible: _open_panels += 1
	for c in _hud_controls:
		if is_instance_valid(c): (c as Control).visible = _open_panels == 0
	if _toast and _open_panels > 0: _toast.visible = false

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

func _block(pos: Vector3, radius: float, height := 3.0) -> void:
	blockers.append({"pos": Vector2(pos.x, pos.z), "radius": radius, "height": height})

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
	GameTimeManager.ensure_fields(character)
	SectManager.ensure_fields(character)
	ExplorationManager.ensure_fields(character)
	CombatManager.ensure_fields(character)
	var offline := GameTimeManager.settle_offline(character)
	_pending_offline = offline
	_build_environment()
	_build_plaza()
	player = ChibiCharacter.new()
	player.name = "Player"
	add_child(player)
	player.build(character)
	player.position = Vector3(0, 0.12, 4)
	player.scale = Vector3.ONE * 1.69  # Phase 5 細節：角色放大 1.3 倍（原 1.3）
	camera = Camera3D.new()
	camera.fov = 50.0
	add_child(camera)
	_update_camera(1.0)
	_spawn_sect_buildings()
	_build_hud()

func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	_sky_mat = mat
	_env = e
	mat.sky_top_color = Color(0.05, 0.38, 0.92)
	mat.sky_horizon_color = Color(0.62, 0.84, 1.0)
	mat.ground_bottom_color = Color(0.25, 0.42, 0.35)
	mat.ground_horizon_color = Color(0.62, 0.84, 1.0)
	sky.sky_material = mat
	e.sky = sky
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.92, 0.97, 1.0)
	e.ambient_light_energy = 0.6
	e.fog_enabled = true
	e.fog_light_color = Color(0.68, 0.86, 1.0)
	e.fog_density = 0.0025
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	_sun = sun
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 0.7
	add_child(sun)

func _building(pos: Vector3, w: float, h: float, wall: Color, roof: Color, rot_y := 0.0) -> void:
	_block(pos, w * 0.60, pos.y + h * 1.75)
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
	# 屋頂瓦紋：前後坡分段橫帶 + 豎向瓦溝，避免大片純綠
	for row in range(4):
		var t := float(row) / 3.0
		var band_w := lerpf(w * 1.18, w * 0.62, t)
		var band_y := h + 0.10 + t * h * 0.48
		var band_z := lerpf(w * 0.54, w * 0.20, t)
		var band_c := roof.lightened(0.10) if row % 2 == 0 else roof.darkened(0.14)
		for side in [-1.0, 1.0]:
			_add(b, _box(Vector3(band_w, 0.075, 0.10)), band_c, Vector3(0, band_y, band_z * side), Vector3.ONE, Vector3(-0.62 * side, 0, 0))
	for col in range(-4, 5):
		var tile_c := roof.darkened(0.20) if col % 2 == 0 else roof.lightened(0.16)
		for side in [-1.0, 1.0]:
			_add(b, _box(Vector3(0.055, h * 0.52, 0.07)), tile_c, Vector3(float(col) * w * 0.115, h + h * 0.27, w * 0.36 * side), Vector3.ONE, Vector3(-0.62 * side, 0, 0))
	# 台基 + 屋簷 + 脊飾
	_add(b, _box(Vector3(w * 1.12, 0.35, w * 0.84)), Color(0.62, 0.60, 0.56), Vector3(0, 0.17, 0))
	_add(b, _box(Vector3(w * 1.34, 0.16, w * 1.02)), roof.darkened(0.18), Vector3(0, h + 0.02, 0))
	_add(b, _box(Vector3(w * 0.55, 0.22, 0.30)), roof.darkened(0.25), Vector3(0, h * 1.62, 0))
	for side in [-1.0, 1.0]:
		_add(b, _sphere(0.17), Color(0.90, 0.72, 0.35), Vector3(w * 0.30 * side, h * 1.66, 0))
		# 翹角
		_add(b, _box(Vector3(0.55, 0.13, 0.30)), roof.darkened(0.12), Vector3(w * 0.66 * side, h + 0.22, w * 0.46), Vector3.ONE, Vector3(0, 0, -0.5 * side))
	# 匾額 + 門（門框/門板/門環）+ 台階
	_add(b, _box(Vector3(w * 0.34, h * 0.14, 0.10)), Color(0.16, 0.30, 0.34), Vector3(0, h * 0.86, w * 0.38))
	_add(b, _box(Vector3(w * 0.30, h * 0.10, 0.12)), Color(0.90, 0.74, 0.40), Vector3(0, h * 0.86, w * 0.39))
	_add(b, _box(Vector3(w * 0.28, h * 0.62, 0.10)), Color(0.42, 0.26, 0.16), Vector3(0, h * 0.31, w * 0.37))
	_add(b, _box(Vector3(w * 0.22, h * 0.55, 0.12)), Color(0.30, 0.18, 0.12), Vector3(0, h * 0.28, w * 0.38))
	for side in [-1.0, 1.0]:
		_add(b, _sphere(0.07), Color(0.92, 0.76, 0.38), Vector3(w * 0.05 * side, h * 0.34, w * 0.45))
	_add(b, _box(Vector3(w * 0.4, 0.16, 0.7)), Color(0.70, 0.68, 0.62), Vector3(0, 0.08, w * 0.55))
	# 窗框格柵 + 柱子（前排四柱 + 柱礎）
	for side in [-1.0, 1.0]:
		var wx: float = w * 0.31 * side
		_add(b, _box(Vector3(w * 0.22, h * 0.36, 0.09)), Color(0.42, 0.26, 0.16), Vector3(wx, h * 0.55, w * 0.37))
		_add(b, _box(Vector3(w * 0.18, h * 0.30, 0.11)), Color(1.0, 0.86, 0.58), Vector3(wx, h * 0.55, w * 0.38))
		for k in range(3):
			_add(b, _box(Vector3(0.045, h * 0.30, 0.13)), Color(0.42, 0.26, 0.16), Vector3(wx + (float(k) - 1.0) * w * 0.055, h * 0.55, w * 0.39))
		_add(b, _box(Vector3(w * 0.18, 0.045, 0.13)), Color(0.42, 0.26, 0.16), Vector3(wx, h * 0.55, w * 0.39))
	for fx in [-0.46, -0.16, 0.16, 0.46]:
		_add(b, _cyl(0.20, 0.23, 0.30), Color(0.62, 0.60, 0.56), Vector3(w * fx, 0.15, w * 0.42))
		_add(b, _cyl(0.14, 0.16, h), Color(0.72, 0.25, 0.22), Vector3(w * fx, h * 0.5, w * 0.42))
		_add(b, _box(Vector3(0.42, 0.18, 0.42)), Color(0.55, 0.36, 0.22), Vector3(w * fx, h - 0.05, w * 0.42))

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
	# 固定建築槽位空地標記（建造依序落入，非隨機）
	for slot in GameTables.load_tables().get("sect", {}).get("placement_slots", []):
		var sp := Vector3(float(slot[0]), 0.16, float(slot[1]))
		var pad := _add(self, _box(Vector3(8.4, 0.10, 6.8)), Color(0.88, 0.82, 0.62, 0.55), sp)
		pad.name = "BuildSlotPad"
		var pm := pad.material_override as StandardMaterial3D
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# 山門牌坊（南）
	for side in [-1.0, 1.0]:
		_block(Vector3(3.4 * side, 0, 24.5), 0.55, 7.0)
		_add(self, _cyl(0.32, 0.38, 5.6), Color(0.72, 0.25, 0.22), Vector3(3.4 * side, 2.8, 24.5))
	var gate_roof := PrismMesh.new()
	gate_roof.size = Vector3(9.5, 0.9, 1.6)
	_add(self, gate_roof, Color(0.10, 0.55, 0.42), Vector3(0, 6.5, 24.5), Vector3.ONE)
	_add(self, _box(Vector3(7.6, 0.55, 0.35)), Color(0.45, 0.30, 0.18), Vector3(0, 5.5, 24.5))
	# 燈籠柱 + 松樹 + 靈石
	for i in range(8):
		var a := TAU * i / 8.0 + 0.39
		var p := Vector3(cos(a) * 14.5, 0, sin(a) * 14.5)
		_block(p, 0.35, 3.2)
		_add(self, _cyl(0.09, 0.11, 2.6), Color(0.40, 0.28, 0.18), p + Vector3(0, 1.3, 0))
		_add(self, _sphere(0.34), Color(1.0, 0.55, 0.30), p + Vector3(0, 2.75, 0), Vector3(1, 0.85, 1))
	for i in range(14):
		var a := TAU * i / 14.0 + 0.2
		var r := 21.0 + (i % 3) * 3.0
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		_block(p, 0.65, 4.6)
		_add(self, _cyl(0.22, 0.34, 1.8), Color(0.42, 0.30, 0.20), p + Vector3(0, 0.9, 0))
		_add(self, _sphere(1.5), Color(0.24, 0.58, 0.36), p + Vector3(0, 2.7, 0), Vector3(1.25, 0.72, 1.25))
		_add(self, _sphere(1.0), Color(0.30, 0.66, 0.40), p + Vector3(0.5, 3.4, 0.2), Vector3(1.2, 0.7, 1.2))
	for i in range(10):
		var a := TAU * i / 10.0 + 0.7
		var p := Vector3(cos(a) * 19.5, 0, sin(a) * 19.5)
		_block(p, 0.55, 2.0)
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
		_block(p, 0.6, 4.4)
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

func _hud_panel_style(alpha := 0.72) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.content_margin_left = 36
	st.content_margin_right = 36
	st.content_margin_top = 28
	st.content_margin_bottom = 28
	st.bg_color = Color(0.04, 0.10, 0.16, alpha)
	st.border_color = Color(0.85, 0.68, 0.35, 0.9)
	st.set_border_width_all(2)
	st.set_corner_radius_all(16)
	return st

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	# 魔化螢幕邊緣暗紅暈影（shader 徑向漸層，中央透明不擋操作）
	_demon_vignette = ColorRect.new()
	_demon_vignette.name = "DemonVignette"
	_demon_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_demon_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; uniform vec4 edge_color : source_color = vec4(0.45, 0.02, 0.18, 0.62); uniform float strength = 1.0; void fragment() { vec2 d = UV - vec2(0.5); float dist = length(d * vec2(1.15, 1.45)); float a = smoothstep(0.34, 0.78, dist) * strength; COLOR = vec4(edge_color.rgb, edge_color.a * a); }"
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_demon_vignette.material = sm
	_demon_vignette.visible = false
	layer.add_child(_demon_vignette)
	# 左上資訊面板（角色+修為+時間壽元同一區，不與訊息重疊）
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _hud_panel_style())
	panel.position = Vector2(20, 20)
	panel.custom_minimum_size = Vector2(620, 0)
	layer.add_child(panel)
	_register_hud(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 36)
	_info.add_theme_color_override("font_color", Color(1, 0.96, 0.85))
	vbox.add_child(_info)
	_bar = ProgressBar.new()
	_bar.min_value = 0
	_bar.max_value = 100
	_bar.custom_minimum_size = Vector2(580, 58)
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.03, 0.08, 0.14, 0.95)
	bar_bg.border_color = Color(0.95, 0.78, 0.35)
	bar_bg.set_border_width_all(3)
	bar_bg.set_corner_radius_all(14)
	_bar.add_theme_stylebox_override("background", bar_bg)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color(0.15, 0.95, 0.85)
	bar_fill.border_color = Color(1.0, 0.92, 0.45)
	bar_fill.set_border_width_all(2)
	bar_fill.set_corner_radius_all(14)
	_bar.add_theme_stylebox_override("fill", bar_fill)
	_bar.show_percentage = false
	vbox.add_child(_bar)
	_bar_label = Label.new()
	_bar_label.add_theme_font_size_override("font_size", 28)
	_bar_label.add_theme_color_override("font_color", Color(1, 0.97, 0.88))
	vbox.add_child(_bar_label)
	_time_label = Label.new()
	_time_label.add_theme_font_size_override("font_size", 28)
	_time_label.add_theme_color_override("font_color", Color(0.85, 0.93, 1.0))
	vbox.add_child(_time_label)
	_race_label = Label.new()
	_race_label.add_theme_font_size_override("font_size", 28)
	_race_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	vbox.add_child(_race_label)
	_resource_label = Label.new()
	_resource_label.add_theme_font_size_override("font_size", 28)
	_resource_label.add_theme_color_override("font_color", Color(0.65, 1.0, 0.80))
	vbox.add_child(_resource_label)
	# 訊息區：面板下方置中，獨立分區
	_toast = Label.new()
	_toast.add_theme_font_size_override("font_size", 34)
	_toast.add_theme_color_override("font_color", Color(1, 0.90, 0.45))
	_toast.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_toast.add_theme_constant_override("shadow_offset_x", 2)
	_toast.add_theme_constant_override("shadow_offset_y", 2)
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.offset_left = -420
	_toast.offset_right = 420
	_toast.offset_top = -470
	_toast.offset_bottom = -390
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layer.add_child(_toast)
	_register_hud(_toast)
	_meditate_btn = Button.new()
	_meditate_btn.text = "打坐修煉"
	_meditate_btn.custom_minimum_size = Vector2(260, 92)
	_meditate_btn.add_theme_font_size_override("font_size", 36)
	_meditate_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_meditate_btn.position = Vector2(-288, -228)
	_meditate_btn.pressed.connect(_toggle_meditate)
	layer.add_child(_meditate_btn)
	_register_hud(_meditate_btn)
	_break_btn = Button.new()
	_break_btn.text = "突破境界"
	_break_btn.custom_minimum_size = Vector2(260, 92)
	_break_btn.add_theme_font_size_override("font_size", 36)
	_break_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_break_btn.position = Vector2(-288, -120)
	_break_btn.pressed.connect(_try_breakthrough)
	layer.add_child(_break_btn)
	_register_hud(_break_btn)
	_demonize_btn = Button.new()
	_demonize_btn.text = "魔化"
	_demonize_btn.custom_minimum_size = Vector2(260, 92)
	_demonize_btn.add_theme_font_size_override("font_size", 36)
	_demonize_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_demonize_btn.position = Vector2(-288, -336)
	_demonize_btn.visible = character.get("race", "") == "demon"
	_demonize_btn.pressed.connect(_activate_demonization)
	layer.add_child(_demonize_btn)
	_register_hud(_demonize_btn)
	var hint := Label.new()
	hint.text = "搖桿移動・右半螢幕拖曳旋轉視角・雙指縮放"
	hint.add_theme_font_size_override("font_size", 24)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.position = Vector2(-260, -52)
	layer.add_child(hint)
	_register_hud(hint)
	var back := Button.new()
	back.text = "返回主選單"
	back.custom_minimum_size = Vector2(220, 64)
	back.add_theme_font_size_override("font_size", 28)
	back.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	back.position = Vector2(-248, 20)
	back.pressed.connect(func() -> void:
		_save_now()
		get_tree().change_scene_to_file("res://scenes/main.tscn"))
	layer.add_child(back)
	_register_hud(back)
	var sect_btn := Button.new()
	sect_btn.name = "SectEntryButton"
	sect_btn.text = "宗門建設"
	sect_btn.custom_minimum_size = Vector2(240, 80)
	sect_btn.add_theme_font_size_override("font_size", 32)
	sect_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	sect_btn.position = Vector2(24, -452)
	sect_btn.pressed.connect(func() -> void:
		if _sect_overlay.visible:
			_sect_overlay.visible = false
		else:
			_refresh_sect_overlay()
			_sect_overlay.visible = true)
	layer.add_child(sect_btn)
	_register_hud(sect_btn)
	var explore_btn := Button.new()
	explore_btn.name = "ExploreEntryButton"
	explore_btn.text = "外出探索"
	explore_btn.custom_minimum_size = Vector2(240, 80)
	explore_btn.add_theme_font_size_override("font_size", 32)
	explore_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	explore_btn.position = Vector2(24, -544)
	explore_btn.pressed.connect(func() -> void:
		if _explore_overlay.visible:
			_explore_overlay.visible = false
		else:
			_refresh_explore_overlay()
			_explore_overlay.visible = true)
	layer.add_child(explore_btn)
	_register_hud(explore_btn)
	var combat_btn := Button.new()
	combat_btn.name = "CombatEntryButton"
	combat_btn.text = "挑戰妖獸"
	combat_btn.custom_minimum_size = Vector2(240, 80)
	combat_btn.add_theme_font_size_override("font_size", 32)
	combat_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	combat_btn.position = Vector2(24, -636)
	combat_btn.pressed.connect(func() -> void:
		if _combat_overlay.visible:
			_combat_overlay.visible = false
		elif not _battle.is_empty():
			_refresh_combat_overlay()
			_combat_overlay.visible = true
		else:
			_start_combat(str(ExplorationManager.ensure_fields(character).get("zone", "wild"))))
	layer.add_child(combat_btn)
	_register_hud(combat_btn)
	var inv_btn := Button.new()
	inv_btn.name = "InventoryEntryButton"
	inv_btn.text = "背包裝備"
	inv_btn.custom_minimum_size = Vector2(240, 80)
	inv_btn.add_theme_font_size_override("font_size", 32)
	inv_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	inv_btn.position = Vector2(24, -728)
	inv_btn.pressed.connect(func() -> void:
		if _inventory_overlay.visible:
			_inventory_overlay.visible = false
		else:
			_refresh_inventory_overlay()
			_inventory_overlay.visible = true)
	layer.add_child(inv_btn)
	_register_hud(inv_btn)
	joystick = SectJoystick.new()
	layer.add_child(joystick)
	_register_hud(joystick)
	_build_death_overlay(layer)
	_build_trib_overlay(layer)
	_build_trib_announcement(layer)
	_build_sect_overlay(layer)
	_build_explore_overlay(layer)
	_build_combat_overlay(layer)
	_build_inventory_overlay(layer)
	_refresh_hud()
	_apply_day_night()
	if float(_pending_offline.get("offline_real_seconds", 0)) >= 60.0:
		_show_toast("離線修煉：遊戲時間 +%d 小時，修為 +%d" % [int(_pending_offline["game_hours"]), int(_pending_offline["cultivation_gained"])])
	if DeathManager.is_dead(character):
		_show_death()

func _build_death_overlay(layer: CanvasLayer) -> void:
	_death_overlay = PanelContainer.new()
	_death_overlay.add_theme_stylebox_override("panel", _hud_panel_style(0.96))
	_death_overlay.set_anchors_preset(Control.PRESET_CENTER)
	_death_overlay.offset_left = -430
	_death_overlay.offset_right = 430
	_death_overlay.offset_top = -520
	_death_overlay.offset_bottom = 520
	_death_overlay.visible = false
	_death_overlay.z_index = 100
	layer.add_child(_death_overlay)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_death_overlay.add_child(vbox)
	var title := Label.new()
	title.name = "DeathTitle"
	title.text = "角色死亡・輪迴轉世"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.52))
	vbox.add_child(title)
	var desc := Label.new()
	desc.name = "DeathDesc"
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 30)
	desc.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
	vbox.add_child(desc)
	var inv := Label.new()
	inv.name = "ReincarnationInfo"
	inv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inv.add_theme_font_size_override("font_size", 28)
	inv.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	vbox.add_child(inv)
	var quest := Button.new()
	quest.name = "FreeQuestBtn"
	quest.text = "完成宗門輪迴任務（免費領材料）"
	quest.custom_minimum_size = Vector2(640, 72)
	quest.add_theme_font_size_override("font_size", 30)
	quest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	quest.pressed.connect(_claim_free_quest)
	vbox.add_child(quest)
	for item_name in ["普通轉世符", "高階轉世符", "傳說轉世符"]:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 18)
		vbox.add_child(row)
		var craft := Button.new()
		craft.name = "Craft_" + item_name
		craft.text = "合成" + item_name
		craft.custom_minimum_size = Vector2(330, 72)
		craft.add_theme_font_size_override("font_size", 28)
		craft.pressed.connect(_craft_reincarnation_item.bind(item_name))
		row.add_child(craft)
		var use_btn := Button.new()
		use_btn.name = "Use_" + item_name
		use_btn.text = "使用" + item_name + "轉世"
		use_btn.custom_minimum_size = Vector2(380, 72)
		use_btn.add_theme_font_size_override("font_size", 28)
		use_btn.pressed.connect(_do_reincarnate.bind(item_name))
		row.add_child(use_btn)
	var note := Label.new()
	note.text = "轉世後修為與境界重來、年齡壽元依新種族重算；付費不可復活或跳過修煉天劫。"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 24)
	note.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	vbox.add_child(note)
	var btn := Button.new()
	btn.text = "返回主選單"
	btn.custom_minimum_size = Vector2(360, 72)
	btn.add_theme_font_size_override("font_size", 30)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(func() -> void:
		_save_now()
		get_tree().change_scene_to_file("res://scenes/main.tscn"))
	vbox.add_child(btn)

func _refresh_death_overlay() -> void:
	if _death_overlay == null: return
	ReincarnationManager.ensure_fields(character)
	var rec: Dictionary = character.get("death_record", {})
	var desc := _death_overlay.find_child("DeathDesc", true, false) as Label
	if desc:
		desc.text = "%s 於 %s %s，享年 %d 歲（%s）。\n死亡紀錄與前世紀錄保留，不可復活原角色。" % [character.get("name", ""), rec.get("calendar", ""), rec.get("cause", "壽元耗盡"), int(rec.get("age_years", 0)), rec.get("realm", "")]
	var inv := _death_overlay.find_child("ReincarnationInfo", true, false) as Label
	if inv:
		var lines: Array = []
		lines.append("材料：輪迴碎片 %d・忘川水 %d・彼岸花 %d" % [ReincarnationManager.material_count(character, "輪迴碎片"), ReincarnationManager.material_count(character, "忘川水"), ReincarnationManager.material_count(character, "彼岸花")])
		for item_name in ["普通轉世符", "高階轉世符", "傳說轉世符"]:
			var pv := ReincarnationManager.preview(character, item_name)
			lines.append("%s ×%d（資質保底 %d・繼承天賦 %d・前世記憶 %d）" % [item_name, ReincarnationManager.item_count(character, item_name), int(pv.get("inherited_aptitude_floor", 0)), int(pv.get("inherit_talents", 0)), int(pv.get("past_memory_level", 0))])
		inv.text = "\n".join(lines)
	for item_name in ["普通轉世符", "高階轉世符", "傳說轉世符"]:
		var craft := _death_overlay.find_child("Craft_" + item_name, true, false) as Button
		if craft: craft.disabled = not ReincarnationManager.can_craft(character, item_name)
		var use_btn := _death_overlay.find_child("Use_" + item_name, true, false) as Button
		if use_btn: use_btn.disabled = ReincarnationManager.item_count(character, item_name) <= 0

func _claim_free_quest() -> void:
	var r := ReincarnationManager.claim_free_quest(character)
	_show_toast("宗門輪迴任務完成，獲得輪迴碎片" if r.get("ok", false) else str(r.get("reason", "")))
	_save_now()
	_refresh_death_overlay()

func _craft_reincarnation_item(item_name: String) -> void:
	var r := ReincarnationManager.craft_item(character, item_name)
	_show_toast("合成%s成功" % item_name if r.get("ok", false) else str(r.get("reason", "")))
	_save_now()
	_refresh_death_overlay()

func _do_reincarnate(item_name: String) -> void:
	var r := ReincarnationManager.reincarnate(character, item_name)
	if not r.get("ok", false):
		_show_toast(str(r.get("reason", "轉世失敗")))
		_refresh_death_overlay()
		return
	character = r["character"]
	meditating = false
	_death_overlay.visible = false
	if player:
		player.build(character)
		player.set_meditating(false)
		player.set_name_visible(true)
		player.position = Vector3(0, 0.12, 4)
		player.rotation = Vector3.ZERO
	_show_toast("轉世成功！新角色 %s・%s，修為重來" % [character.get("name", ""), character.get("race_name", "")])
	_save_now()
	_refresh_hud()

func _show_death() -> void:
	meditating = false
	if player:
		player.set_meditating(false)
		player.set_name_visible(false)
	if _toast: _toast.text = ""
	if _death_overlay:
		_refresh_death_overlay()
		_death_overlay.visible = true

func _apply_day_night() -> void:
	if _sky_mat == null: return
	var h := CalendarManager.hour(character)
	# 關鍵幀：0夜 6黎明 12正午 18黃昏 24夜
	var keys := [
		[0.0, Color(0.02, 0.05, 0.16), Color(0.10, 0.16, 0.32), 0.12],
		[6.0, Color(0.18, 0.42, 0.82), Color(0.78, 0.84, 0.98), 0.50],
		[12.0, Color(0.05, 0.38, 0.92), Color(0.62, 0.84, 1.0), 0.78],
		[18.0, Color(0.16, 0.32, 0.72), Color(0.82, 0.72, 0.82), 0.48],
		[24.0, Color(0.02, 0.05, 0.16), Color(0.10, 0.16, 0.32), 0.12],
	]
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if h >= float(a[0]) and h <= float(b[0]):
			var t := (h - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001)
			_sky_mat.sky_top_color = (a[1] as Color).lerp(b[1], t)
			_sky_mat.sky_horizon_color = (a[2] as Color).lerp(b[2], t)
			_sky_mat.ground_horizon_color = _sky_mat.sky_horizon_color
			if _env:
				_env.ambient_light_energy = lerpf(float(a[3]), float(b[3]), t)
				_env.fog_light_color = _sky_mat.sky_horizon_color
			if _sun:
				_sun.light_energy = lerpf(0.08, 0.7, clampf(sin(PI * clampf((h - 6.0) / 12.0, 0.0, 1.0)), 0.0, 1.0))
				_sun.rotation_degrees = Vector3(-15.0 - 55.0 * clampf((h - 6.0) / 12.0, 0.0, 1.0), -30, 0)
			return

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
	var dyn: Array = blockers.duplicate()
	for sb in SectManager.ensure_fields(character)["buildings"]:
		var app := SectManager.level_appearance(int(sb["level"]))
		dyn.append({"pos": Vector2(float(sb["x"]), float(sb["z"])), "radius": 2.1 * float(app.get("scale", 1.0)) * 1.6})
	for b in dyn:
		var bp: Vector2 = b["pos"]
		var min_d: float = float(b["radius"]) + PLAYER_RADIUS
		var d := flat - bp
		if d.length() < min_d:
			flat = bp + (d.normalized() if d.length() > 0.001 else Vector2(0, 1)) * min_d
	player.position.x = flat.x
	player.position.z = flat.y

## 輸入方向（x右, y下）依相機 yaw 換算為世界方向（x, z）
func camera_relative_direction(dir: Vector2) -> Vector2:
	var forward := Vector2(-sin(cam_yaw), -cos(cam_yaw))  # 相機前方（地面）
	var right := Vector2(cos(cam_yaw), -sin(cam_yaw))
	return (right * dir.x + forward * -dir.y).limit_length(1.0)

func rotate_camera(dyaw: float, dpitch: float) -> void:
	cam_yaw = wrapf(cam_yaw + dyaw, -PI, PI)
	cam_pitch = clampf(cam_pitch + dpitch, 0.25, 1.15)

func _unhandled_input(event: InputEvent) -> void:
	var vp := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and t.position.x > vp.x * 0.45:
			_touches[t.index] = t.position
			if _touches.size() == 2:
				var pts: Array = _touches.values()
				_pinch_dist = (pts[0] as Vector2).distance_to(pts[1])
		else:
			_touches.erase(t.index)
			_pinch_dist = 0.0
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _touches.has(d.index):
			_touches[d.index] = d.position
			if _touches.size() >= 2:
				var pts: Array = _touches.values()
				var dist := (pts[0] as Vector2).distance_to(pts[1])
				if _pinch_dist > 10.0 and dist > 10.0:
					cam_dist_mult = clampf(cam_dist_mult * _pinch_dist / dist, 0.55, 1.9)
				_pinch_dist = dist
			else:
				rotate_camera(-d.relative.x * 0.006, d.relative.y * 0.004)
	elif event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		if m.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			rotate_camera(-m.relative.x * 0.006, m.relative.y * 0.004)
	elif event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist_mult = clampf(cam_dist_mult * 0.9, 0.55, 1.9)
		elif b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist_mult = clampf(cam_dist_mult * 1.1, 0.55, 1.9)

func apply_move(dir: Vector2, delta: float) -> void:
	if meditating:
		player.move_speed = 0.0
		return
	var wdir := camera_relative_direction(dir)
	if dir.length() > 0.05:
		var step := Vector3(wdir.x, 0, wdir.y) * SPEED * delta
		player.position += step
		_resolve_blockers()
		var flat := Vector2(player.position.x, player.position.z)
		if flat.length() > BOUND_RADIUS:
			flat = flat.normalized() * BOUND_RADIUS
			player.position.x = flat.x
			player.position.z = flat.y
			_resolve_blockers()
		var target_yaw := atan2(wdir.x, wdir.y)
		player.rotation.y = lerp_angle(player.rotation.y, target_yaw, minf(1.0, delta * 10.0))
		player.move_speed = SPEED * dir.length()
	else:
		player.move_speed = 0.0

func _refresh_hud() -> void:
	if _info == null: return
	_info.text = "%s・%s・%s\n%s・%s・資質%d" % [character.get("name", ""), character.get("race_name", ""), character.get("realm", ""), character.get("sect", ""), character.get("spirit_root", ""), int(character.get("aptitude", 0))]
	_bar.value = CultivationManager.progress(character) * 100.0
	_bar_label.text = "修為 %d / %d（效率 %.2f%s）" % [int(character.get("cultivation", 0)), int(CultivationManager.required(character)), CultivationManager.efficiency(character), "・打坐中" if meditating else ""]
	if _time_label:
		_time_label.text = "%s\n%s" % [CalendarManager.format(character), LifespanManager.format(character)]
	if _race_label:
		_race_label.text = RaceTraitManager.status_text(character)
	if _resource_label:
		_resource_label.text = SectManager.resources_text(character)
	if _demon_vignette:
		var demonized_now := RaceTraitManager.is_demonized(character)
		var backlash_now := RaceTraitManager.is_backlash(character)
		_demon_vignette.visible = demonized_now or backlash_now
		var sm2 := _demon_vignette.material as ShaderMaterial
		if sm2:
			sm2.set_shader_parameter("edge_color", Color(0.48, 0.02, 0.20, 0.66) if demonized_now else Color(0.22, 0.22, 0.26, 0.48))
			sm2.set_shader_parameter("strength", (0.88 + 0.18 * sin(Time.get_ticks_msec() * 0.006)) if demonized_now else 0.72)
	if _demonize_btn:
		_demonize_btn.visible = character.get("race", "") == "demon"
		var cd := float(character.get("race_state", {}).get("demonize_cooldown", 0.0))
		_demonize_btn.disabled = RaceTraitManager.is_demonized(character) or cd > 0.0 or DeathManager.is_dead(character)
		_demonize_btn.text = "魔化中" if RaceTraitManager.is_demonized(character) else ("魔化冷卻 %d" % ceili(cd) if cd > 0.0 else "魔化")
	_break_btn.disabled = not CultivationManager.can_breakthrough(character) or DeathManager.is_dead(character)
	_meditate_btn.text = "停止打坐" if meditating else "打坐修煉"

func _show_toast(msg: String) -> void:
	if _toast:
		_toast.text = msg
		_toast_timer = 4.0

func _toggle_meditate() -> void:
	if _trib_active: return
	meditating = not meditating
	player.set_meditating(meditating)
	_show_toast("打坐修煉中，修煉速度提升" if meditating else "結束打坐")
	_refresh_hud()

func _try_breakthrough() -> void:
	if _trib_active: return
	if not CultivationManager.can_breakthrough(character):
		_show_toast("修為未滿，無法突破")
		return
	var p := TribulationManager.preview(character)
	var desc := _trib_overlay.find_child("TribDesc", true, false) as Label
	if desc:
		desc.text = "突破%s將引來【%s】共 %d 道【%s】：%s\n天劫強度 %.0f（基礎 %.0f × 種族 %.2f × 資質 %.2f × 天命 %.2f × 劫級 %.1f × 雷種 %.2f）\n渡劫成功率約 %d%%\n渡劫失敗角色將死亡，不可復活，只能輪迴轉世。\n確定要渡劫嗎？" % [p["next_realm"], p["tier_name"], int(p["bolts"]), p["lightning_name"], "、".join(p["kinds"]), float(p["strength"]), float(p["base_strength"]), float(p["race_multiplier"]), float(p["aptitude_multiplier"]), float(p["destiny_multiplier"]), float(p["tier"].get("strength_multiplier", 1.0)), float(p["lightning"].get("strength_multiplier", 1.0)), int(round(float(p["chance"]) * 100.0))]
	if player: player.set_name_visible(false)
	if _toast: _toast.text = ""
	_trib_overlay.visible = true

func _build_trib_overlay(layer: CanvasLayer) -> void:
	_trib_overlay = PanelContainer.new()
	_trib_overlay.add_theme_stylebox_override("panel", _hud_panel_style(0.96))
	_trib_overlay.set_anchors_preset(Control.PRESET_CENTER)
	_trib_overlay.offset_left = -400
	_trib_overlay.offset_right = 400
	_trib_overlay.offset_top = -300
	_trib_overlay.offset_bottom = 300
	_trib_overlay.visible = false
	_trib_overlay.z_index = 100
	layer.add_child(_trib_overlay)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	_trib_overlay.add_child(vbox)
	var title := Label.new()
	title.text = "天劫警告"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.40))
	vbox.add_child(title)
	var desc := Label.new()
	desc.name = "TribDesc"
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 32)
	desc.add_theme_color_override("font_color", Color(0.97, 0.95, 0.90))
	vbox.add_child(desc)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 28)
	vbox.add_child(row)
	var confirm := Button.new()
	confirm.text = "開始渡劫"
	confirm.custom_minimum_size = Vector2(300, 84)
	confirm.add_theme_font_size_override("font_size", 36)
	confirm.pressed.connect(_start_tribulation)
	row.add_child(confirm)
	var cancel := Button.new()
	cancel.text = "再準備一下"
	cancel.custom_minimum_size = Vector2(300, 84)
	cancel.add_theme_font_size_override("font_size", 36)
	cancel.pressed.connect(func() -> void:
		_trib_overlay.visible = false
		if player: player.set_name_visible(true))
	row.add_child(cancel)

func _start_tribulation() -> void:
	_trib_overlay.visible = false
	if player: player.set_name_visible(true)
	_trib_active = true
	meditating = true
	player.set_meditating(true)
	_trib_wave = 0
	_trib_timer = float(GameTables.load_tables().get("tribulation", {}).get("announcement", {}).get("duration_seconds", 3.5))
	_trib_tier = TribulationManager.pending_tier(character)
	_trib_lightning = TribulationManager.pending_lightning(character)
	_trib_waves_total = int(_trib_tier.get("bolts", 27))
	_trib_kinds = TribulationManager.kinds(character)
	_show_trib_announcement()
	_refresh_hud()

func _spawn_trib_wave() -> void:
	_trib_wave += 1
	if _trib_fx: _trib_fx.queue_free()
	_trib_fx = Node3D.new()
	_trib_fx.name = "TribulationFX"
	add_child(_trib_fx)
	var base := player.position
	# 雷雲面積依劫級：三九小雲 / 六九中雲 / 九重巨雲覆蓋全場
	var cloud_count := int(_trib_tier.get("cloud_count", 7))
	var cloud_radius := float(_trib_tier.get("cloud_radius", 2.6))
	var cc: Array = _trib_tier.get("cloud_color", [0.16, 0.17, 0.24])
	var cloud_c := Color(float(cc[0]), float(cc[1]), float(cc[2]))
	for i in range(cloud_count):
		var a := TAU * i / float(cloud_count)
		var rr := cloud_radius * (0.45 + 0.55 * float(i % 3) / 2.0)
		_add(_trib_fx, _sphere(1.6 + cloud_radius * 0.12), cloud_c, base + Vector3(cos(a) * rr, 13.0 + (i % 3) * 0.5, sin(a) * rr), Vector3(1.4, 0.42, 1.1))
	_add(_trib_fx, _sphere(2.1 + cloud_radius * 0.25), cloud_c.darkened(0.35), base + Vector3(0, 13.6, 0), Vector3(1.5, 0.45, 1.2))
	# 雷電劈擊（鋸齒光柱）+ 地面光圈
	# 雷電顏色依雷種：五行五色輪替 / 紫霄深紫 / 混沌灰黑金 / 滅世血紅黑
	var colors: Array = _trib_lightning.get("colors", [_trib_tier.get("bolt_color", [0.75, 0.90, 1.0])])
	var bc: Array = colors[(_trib_wave - 1) % colors.size()]
	var bolt_c := Color(float(bc[0]), float(bc[1]), float(bc[2]))
	var rng := RandomNumberGenerator.new()
	rng.seed = _trib_wave * 7919
	var bolts_per_wave := int(_trib_tier.get("bolts_per_wave", 1))
	for bolt_idx in range(bolts_per_wave):
		_spawn_bolt(base, bolt_c, rng, bolt_idx)
	var ring2 := TorusMesh.new()
	ring2.inner_radius = 1.5
	ring2.outer_radius = 1.85
	ring2.rings = 36
	ring2.ring_segments = 6
	_add(_trib_fx, ring2, bolt_c, base + Vector3(0, 0.18, 0))
	var kind: String = _trib_kinds[(_trib_wave - 1) % _trib_kinds.size()]
	_show_toast("%s・%s 第 %d/%d 道・%s" % [_trib_tier.get("name", "天劫"), _trib_lightning.get("name", "凡雷"), _trib_wave, _trib_waves_total, kind])

func _spawn_bolt(base: Vector3, bolt_c: Color, rng: RandomNumberGenerator, bolt_idx: int) -> void:
	var spread := 0.7 + float(bolt_idx) * 1.1
	var pts: Array = []
	for i in range(6):
		pts.append(base + Vector3(rng.randf_range(-spread, spread), 12.6 - i * 2.2, rng.randf_range(-spread, spread)))
	pts.append(base + Vector3(rng.randf_range(-0.4, 0.4) * float(bolt_idx), 0.4, rng.randf_range(-0.4, 0.4) * float(bolt_idx)))
	for i in range(pts.size() - 1):
		var a3: Vector3 = pts[i]
		var b3: Vector3 = pts[i + 1]
		var glow := _add(_trib_fx, _cyl(0.26, 0.32, a3.distance_to(b3), 8), Color(bolt_c.r, bolt_c.g, bolt_c.b, 0.30), (a3 + b3) * 0.5)
		(glow.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.look_at_from_position((a3 + b3) * 0.5, b3, Vector3.RIGHT)
		glow.rotate_object_local(Vector3.RIGHT, PI / 2.0)
		var seg := _add(_trib_fx, _cyl(0.12, 0.17, a3.distance_to(b3), 8), bolt_c, (a3 + b3) * 0.5)
		seg.look_at_from_position((a3 + b3) * 0.5, b3, Vector3.RIGHT)
		seg.rotate_object_local(Vector3.RIGHT, PI / 2.0)


func _finish_tribulation() -> void:
	_trib_active = false
	_trib_announcing = false
	if _trib_announce: _trib_announce.visible = false
	if player: player.set_name_visible(true)
	if _trib_fx: _trib_fx.queue_free(); _trib_fx = null
	meditating = false
	player.set_meditating(false)
	player.set_name_visible(false)
	var r := TribulationManager.resolve(character)
	if r.get("success", false):
		var quench: Dictionary = r.get("quench", {})
		_show_toast("渡劫成功！晉升%s，壽元上限 %d 年%s" % [r["realm"], int(r["lifespan"]), "，獲得" + str(quench.get("name", "")) if not quench.is_empty() else ""])
		player.build(character)
		player.set_meditating(false)
	else:
		_show_toast("渡劫失敗，角色死亡")
		_show_death()
	_save_now()
	_refresh_hud()

## 雷劫公告：雷劫出現前天空天幕卷軸橫幅 + 烏雲聚集前奏，停留數秒後才落雷。
func _build_trib_announcement(layer: CanvasLayer) -> void:
	_trib_announce = PanelContainer.new()
	_trib_announce.name = "TribAnnouncement"
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.05, 0.04, 0.12, 0.88)
	st.border_color = Color(0.95, 0.78, 0.35)
	st.set_border_width_all(4)
	st.set_corner_radius_all(24)
	_trib_announce.add_theme_stylebox_override("panel", st)
	_trib_announce.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_trib_announce.offset_left = -520
	_trib_announce.offset_right = 520
	_trib_announce.offset_top = 90
	_trib_announce.offset_bottom = 430
	_trib_announce.visible = false
	_trib_announce.z_index = 120
	layer.add_child(_trib_announce)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_trib_announce.add_child(vbox)
	var title := Label.new()
	title.name = "AnnounceTitle"
	title.text = "雷 劫 公 告"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 84)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.40))
	vbox.add_child(title)
	var body := Label.new()
	body.name = "AnnounceBody"
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 40)
	body.add_theme_color_override("font_color", Color(0.97, 0.95, 0.90))
	vbox.add_child(body)

func announcement_text() -> String:
	return "%s・%s\n渡劫者 %s（%s・%s）將突破%s\n共 %d 道雷劫：%s\n天道示警，烏雲聚集……" % [
		_trib_tier.get("name", "天劫"), _trib_lightning.get("name", "凡雷"),
		character.get("name", ""), character.get("race_name", ""), character.get("realm", ""),
		TribulationManager.next_realm(character), _trib_waves_total, "、".join(_trib_kinds)]

func _show_trib_announcement() -> void:
	_trib_announcing = true
	var body := _trib_announce.find_child("AnnounceBody", true, false) as Label
	if body: body.text = announcement_text()
	_trib_announce.visible = true
	if player: player.set_name_visible(false)
	if _toast: _toast.text = ""
	_spawn_gathering_clouds()

## 烏雲聚集前奏：公告期間雷雲先在天空聚集（尚無雷電）。
func _spawn_gathering_clouds() -> void:
	if _trib_fx: _trib_fx.queue_free()
	_trib_fx = Node3D.new()
	_trib_fx.name = "TribulationClouds"
	add_child(_trib_fx)
	var base := player.position
	var cloud_count := int(_trib_tier.get("cloud_count", 7))
	var cloud_radius := float(_trib_tier.get("cloud_radius", 2.6))
	var cc: Array = _trib_tier.get("cloud_color", [0.16, 0.17, 0.24])
	var cloud_c := Color(float(cc[0]), float(cc[1]), float(cc[2]))
	for i in range(cloud_count):
		var a := TAU * i / float(cloud_count)
		var rr := cloud_radius * (0.45 + 0.55 * float(i % 3) / 2.0)
		_add(_trib_fx, _sphere(1.6 + cloud_radius * 0.12), cloud_c, base + Vector3(cos(a) * rr, 13.0 + (i % 3) * 0.5, sin(a) * rr), Vector3(1.4, 0.42, 1.1))
	_add(_trib_fx, _sphere(2.1 + cloud_radius * 0.25), cloud_c.darkened(0.35), base + Vector3(0, 13.6, 0), Vector3(1.5, 0.45, 1.2))

## Phase 8/9 宗門建築實體：等級外觀階梯 Lv1茅草屋→Lv5仙宮，升級即時換外觀大小。
func _spawn_sect_buildings() -> void:
	for bid in _sect_nodes:
		var old := _sect_nodes[bid] as Node
		remove_child(old)
		old.free()
	_sect_nodes.clear()
	for b in SectManager.ensure_fields(character)["buildings"]:
		var cfg := SectManager.building_cfg(str(b["type"]))
		var lv := int(b["level"])
		var app := SectManager.level_appearance(lv)
		var node := Node3D.new()
		node.name = "SectBuilding_%d_Lv%d" % [int(b["id"]), lv]
		node.position = Vector3(float(b["x"]), 0, float(b["z"]))
		node.rotation.y = float(b.get("rot", 0.0))
		add_child(node)
		var sc := float(app.get("scale", 1.0))
		var w := 4.2 * sc * float(GameTables.load_tables().get("sect", {}).get("house_scale", 1.6))
		var story_h := 2.1 * sc * float(GameTables.load_tables().get("sect", {}).get("house_scale", 1.6))
		var stories := int(app.get("stories", 1))
		var wall := Color.html(str(app.get("wall", "#f2ead8")))
		var roof_c := Color.html(str(app.get("roof", "#1e7a5a")))
		var trim := Color.html(str(app.get("trim", "#c93a3a")))
		var features: Array = app.get("features", [])
		var base_y := 0.0
		if "floating_island" in features:
			base_y = 0.85
			var island := _add(node, _cyl(w * 0.72, w * 0.30, 0.9, 24), Color(0.45, 0.55, 0.48), Vector3(0, 0.42, 0))
			island.name = "FloatingIsland"
			var glow_ring := TorusMesh.new()
			glow_ring.inner_radius = w * 0.62
			glow_ring.outer_radius = w * 0.70
			glow_ring.rings = 40
			glow_ring.ring_segments = 8
			var ring := _add(node, glow_ring, Color(0.55, 0.90, 1.0), Vector3(0, 0.88, 0))
			ring.name = "PalaceGlowRing"
			var rm := ring.material_override as StandardMaterial3D
			rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			rm.albedo_color.a = 0.75
			rm.emission_enabled = true
			rm.emission = Color(0.55, 0.90, 1.0)
		for story in range(stories):
			var sw := w * (1.0 - float(story) * 0.18)
			var sy := base_y + story_h * (float(story) + 0.5)
			var walls := _add(node, _box(Vector3(sw, story_h, sw * 0.75)), wall, Vector3(0, sy, 0))
			walls.name = "Walls_Lv%d_%d" % [lv, story]
			if "brick_wall" in features:
				for row in range(3):
					_add(node, _box(Vector3(sw * 1.01, 0.07, sw * 0.76)), trim.darkened(0.1),
						Vector3(0, base_y + story_h * (0.25 + float(row) * 0.25), 0))
			if "wood_wall" in features:
				for col in range(-2, 3):
					_add(node, _box(Vector3(0.10, story_h * 0.95, 0.08)), trim.darkened(0.25),
						Vector3(float(col) * sw * 0.18, sy, sw * 0.39))
			# 每層屋簷/屋頂
			var roof := PrismMesh.new()
			roof.size = Vector3(sw * 1.28, story_h * 0.48, sw * 0.98)
			var roof_node := _add(node, roof, roof_c, Vector3(0, base_y + story_h * (float(story) + 1.0) + story_h * 0.22, 0))
			roof_node.name = "Roof_Lv%d_%d" % [lv, story]
			if "thatch" in features:
				for i in range(7):
					_add(node, _box(Vector3(0.09, story_h * 0.55, 0.09)), roof_c.darkened(0.18),
						Vector3((float(i) - 3.0) * sw * 0.15, base_y + story_h * 1.18, sw * 0.40), Vector3.ONE, Vector3(0.65, 0, 0))
			if "eaves" in features or lv >= 4:
				for side in [-1.0, 1.0]:
					_add(node, _box(Vector3(0.65, 0.14, 0.36)), roof_c.darkened(0.15),
						Vector3(sw * 0.68 * side, base_y + story_h * (float(story) + 1.05), sw * 0.46),
						Vector3.ONE, Vector3(0, 0, -0.55 * side))
			if "window" in features or lv >= 3:
				for side in [-1.0, 1.0]:
					_add(node, _box(Vector3(sw * 0.20, story_h * 0.34, 0.09)), Color(1.0, 0.86, 0.58),
						Vector3(sw * 0.30 * side, sy, sw * 0.39))
		var top_y := base_y + story_h * float(stories) + story_h * 0.55
		if "pillars" in features or "jade_pillars" in features:
			var pillar_c := Color(0.75, 0.98, 0.92) if "jade_pillars" in features else trim
			for side in [-1.0, 1.0]:
				for depth in [-1.0, 1.0]:
					var pillar := _add(node, _cyl(0.13, 0.15, story_h * float(stories), 14), pillar_c,
						Vector3(w * 0.48 * side, base_y + story_h * float(stories) * 0.5, w * 0.40 * depth))
					pillar.name = "JadePillar" if "jade_pillars" in features else "Pillar"
					if "jade_pillars" in features:
						var pm := pillar.material_override as StandardMaterial3D
						pm.emission_enabled = true
						pm.emission = Color(0.55, 0.95, 0.85)
						pm.emission_energy_multiplier = 0.8
		if "lanterns" in features:
			for side in [-1.0, 1.0]:
				var lantern := _add(node, _sphere(0.24), Color(0.95, 0.30, 0.25),
					Vector3(w * 0.56 * side, base_y + story_h * 0.92, w * 0.48), Vector3(1, 1.2, 1))
				lantern.name = "Lantern"
				var lm := lantern.material_override as StandardMaterial3D
				lm.emission_enabled = true
				lm.emission = Color(1.0, 0.45, 0.25)
				lm.emission_energy_multiplier = 1.1
		if "particles" in features:
			var pp := CPUParticles3D.new()
			pp.name = "PalaceParticles"
			pp.amount = 36
			pp.lifetime = 2.2
			pp.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
			pp.emission_ring_radius = w * 0.55
			pp.emission_ring_height = 0.4
			pp.direction = Vector3.UP
			pp.spread = 18.0
			pp.initial_velocity_min = 0.35
			pp.initial_velocity_max = 0.8
			pp.gravity = Vector3.ZERO
			pp.scale_amount_min = 0.03
			pp.scale_amount_max = 0.06
			pp.color = Color(1.0, 0.88, 0.45)
			pp.position = Vector3(0, base_y + 0.3, 0)
			node.add_child(pp)
		# 各建築招牌（名稱匾額）+ 門
		var sign := _add(node, _box(Vector3(w * 0.56, 0.52, 0.12)), Color(0.16, 0.30, 0.34),
			Vector3(0, base_y + story_h * 0.88, w * 0.42))
		sign.name = "Signboard_" + str(b["type"])
		_add(node, _box(Vector3(w * 0.26, story_h * 0.62, 0.10)), trim.darkened(0.35),
			Vector3(0, base_y + story_h * 0.31, w * 0.39))
		var label := Label3D.new()
		label.name = "BuildingLabel"
		label.text = "%s Lv.%d・%s" % [b["name"], lv, app.get("name", "")]
		label.font_size = 56
		label.pixel_size = 0.005
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = Color(1, 0.95, 0.80)
		label.outline_size = 14
		label.position = Vector3(0, top_y + 0.55, 0)
		node.add_child(label)
		_sect_nodes[int(b["id"])] = node

func _panel_overlay(layer: CanvasLayer, title_text: String) -> VBoxContainer:
	# 全屏背景遮罩：點面板外背景即可關閉，層級在 HUD 之上、面板之下
	var dim := ColorRect.new()
	dim.name = "PanelDim_" + title_text
	dim.color = Color(0.0, 0.0, 0.0, 0.28)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.visible = false
	dim.z_index = 190
	layer.add_child(dim)
	var panel := PanelContainer.new()
	panel.name = "PanelOverlay"
	panel.add_theme_stylebox_override("panel", _hud_panel_style(0.98))
	# 固定安全邊距：標題/關閉永遠在畫面內，不被 HUD 或頂部遮住（直式/橫式皆然）
	panel.anchor_left = 0.035
	panel.anchor_right = 0.965
	panel.anchor_top = 0.035
	panel.anchor_bottom = 0.965
	panel.offset_left = 0
	panel.offset_right = 0
	panel.offset_top = 0
	panel.offset_bottom = 0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.visible = false
	panel.z_index = 200
	layer.add_child(panel)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
			panel.visible = false)
	panel.visibility_changed.connect(func() -> void:
		dim.visible = panel.visible
		_panel_visibility_changed(panel))
	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 12)
	panel.add_child(root_box)
	var header := HBoxContainer.new()
	header.name = "PanelHeader"
	header.custom_minimum_size = Vector2(0, 92)
	header.add_theme_constant_override("separation", 18)
	root_box.add_child(header)
	var title := Label.new()
	title.name = "PanelTitle"
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.52))
	header.add_child(title)
	var close := Button.new()
	close.name = "PanelCloseButton"
	close.text = "關閉"
	close.custom_minimum_size = Vector2(220, 88)
	close.add_theme_font_size_override("font_size", 36)
	close.pressed.connect(func() -> void: panel.visible = false)
	header.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.name = "PanelScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_box.add_child(scroll)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)
	vbox.set_meta("panel", panel)
	return vbox

func _build_sect_overlay(layer: CanvasLayer) -> void:
	var vbox := _panel_overlay(layer, "宗門建設")
	_sect_overlay = vbox.get_meta("panel") as PanelContainer
	var info := Label.new()
	info.name = "SectInfo"
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 30)
	info.add_theme_color_override("font_color", Color(0.65, 1.0, 0.80))
	vbox.add_child(info)
	for cfg in SectManager.catalog():
		var type_id := str(cfg["id"])
		var row := HBoxContainer.new()
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)
		vbox.add_child(row)
		var label := Label.new()
		label.name = "SectLabel_" + type_id
		label.custom_minimum_size = Vector2(300, 84)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 27)
		label.add_theme_color_override("font_color", Color(0.97, 0.95, 0.90))
		row.add_child(label)
		for action in [["建造", "build"], ["升級", "upgrade"], ["功能", "function"], ["拆除", "demolish"]]:
			var btn := Button.new()
			btn.text = action[0]
			btn.custom_minimum_size = Vector2(118, 84)
			btn.add_theme_font_size_override("font_size", 26)
			btn.pressed.connect(_sect_action.bind(action[1], type_id))
			row.add_child(btn)

	_refresh_sect_overlay()

func _refresh_sect_overlay() -> void:
	if _sect_overlay == null: return
	var info := _sect_overlay.find_child("SectInfo", true, false) as Label
	if info:
		var ss := SectManager.ensure_fields(character)
		info.text = "宗門 Lv.%d・%s（大殿 Lv.%d）・弟子 %d/%d\n%s（上限 %d）\n固定槽位建造・同類限蓋・升級大殿解鎖更多建築" % [SectManager.sect_level(character), SectManager.sect_level_name(character), SectManager.hall_level(character), ss["disciples"].size(), SectManager.disciple_cap(character), SectManager.resources_text(character), SectManager.resource_cap(character)]
	for cfg in SectManager.catalog():
		var type_id := str(cfg["id"])
		var label := _sect_overlay.find_child("SectLabel_" + type_id, true, false) as Label
		if label:
			var latest := SectManager.latest_of(character, type_id)
			var locked := SectManager.sect_level(character) < int(cfg.get("unlock_hall_level", 1))
			label.text = "%s %d/%d%s%s\n%s" % [cfg["name"], SectManager.count_of(character, type_id), SectManager.max_count(character, type_id),
				" Lv.%d" % int(latest["level"]) if not latest.is_empty() else "",
				"（大殿Lv.%d解鎖）" % int(cfg.get("unlock_hall_level", 1)) if locked else "",
				cfg.get("function", "")]

func _sect_action(action: String, type_id: String) -> void:
	var r := {}
	if action == "function":
		r = SectManager.use_function(character, type_id)
		if r.get("ok", false): _show_toast(str(r.get("message", "完成")))
	elif action == "build":
		r = SectManager.build(character, type_id)
		if r.get("ok", false): _show_toast("建造%s完成" % r["building"]["name"])
	else:
		var latest := SectManager.latest_of(character, type_id)
		if latest.is_empty():
			_show_toast("尚未建造此建築")
			return
		var bid := int(latest["id"])
		if action == "upgrade": r = SectManager.upgrade(character, bid)
		elif action == "rotate": r = SectManager.rotate_building(character, bid)
		elif action == "demolish": r = SectManager.demolish(character, bid)
		if r.get("ok", false):
			_show_toast({"upgrade": "升級完成", "rotate": "已旋轉建築", "demolish": "已拆除，返還部分資源"}[action])
	if not r.get("ok", false) and r.has("reason"):
		_show_toast(str(r["reason"]))
	_spawn_sect_buildings()
	_save_now()
	_refresh_sect_overlay()
	_refresh_hud()

func _build_explore_overlay(layer: CanvasLayer) -> void:
	var vbox := _panel_overlay(layer, "外出探索")
	_explore_overlay = vbox.get_meta("panel") as PanelContainer
	var info := Label.new()
	info.name = "ExploreInfo"
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 30)
	info.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	vbox.add_child(info)
	for z in ExplorationManager.zones():
		var btn := Button.new()
		btn.name = "Zone_" + str(z["id"])
		btn.text = "前往" + str(z["name"])
		btn.custom_minimum_size = Vector2(0, 96)
		btn.add_theme_font_size_override("font_size", 30)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_travel_zone.bind(str(z["id"])))
		vbox.add_child(btn)
	var go := Button.new()
	go.name = "ExploreBtn"
	go.text = "開始探索"
	go.custom_minimum_size = Vector2(0, 110)
	go.add_theme_font_size_override("font_size", 34)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.pressed.connect(_do_explore)
	vbox.add_child(go)
	var result := Label.new()
	result.name = "ExploreResult"
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.add_theme_font_size_override("font_size", 30)
	result.add_theme_color_override("font_color", Color(1.0, 0.90, 0.50))
	vbox.add_child(result)

	_refresh_explore_overlay()

func _refresh_explore_overlay() -> void:
	if _explore_overlay == null: return
	var ex := ExplorationManager.ensure_fields(character)
	var z := ExplorationManager.zone_by_id(str(ex.get("zone", "wild")))
	var info := _explore_overlay.find_child("ExploreInfo", true, false) as Label
	if info:
		info.text = "目前區域：%s\n探索 %d 次・擊敗世界BOSS %d 次\n%s\n材料：忘川水 %d・彼岸花 %d・輪迴碎片 %d" % [
			z.get("name", ""), int(ex.get("explorations", 0)), int(ex.get("boss_defeated", 0)),
			SectManager.resources_text(character),
			ReincarnationManager.material_count(character, "忘川水"),
			ReincarnationManager.material_count(character, "彼岸花"),
			ReincarnationManager.material_count(character, "輪迴碎片")]

func _travel_zone(zone_id: String) -> void:
	var r := ExplorationManager.travel(character, zone_id)
	_show_toast("已前往%s" % r["zone"]["name"] if r.get("ok", false) else str(r.get("reason", "")))
	_save_now()
	_refresh_explore_overlay()

func _do_explore() -> void:
	var zone_id := str(ExplorationManager.ensure_fields(character).get("zone", "wild"))
	if zone_id == "boss":
		_explore_overlay.visible = false
		_start_combat("boss")
		return
	var r := ExplorationManager.explore(character)
	if r.get("ok", false) and str(r.get("event", {}).get("id", "")) == "monster":
		_explore_overlay.visible = false
		_show_toast("探索遭遇妖獸，進入戰鬥！")
		_start_combat(zone_id)
		return
	var result := _explore_overlay.find_child("ExploreResult", true, false) as Label
	if not r.get("ok", false):
		if result: result.text = str(r.get("reason", "探索失敗"))
		return
	var lines: Array = [str(r["event_name"])]
	if int(r.get("cultivation", 0)) > 0: lines.append("修為 +%d" % int(r["cultivation"]))
	if int(r.get("cultivation_loss", 0)) > 0: lines.append("修為損失 %d" % int(r["cultivation_loss"]))
	for k in r.get("resources", {}): lines.append("%s +%d" % [k, int(r["resources"][k])])
	for k in r.get("materials", {}): lines.append("獲得材料 %s ×%d" % [k, int(r["materials"][k])])
	if not r.get("backpack", {}).is_empty():
		lines.append("尋得背包【%s】！空間 %d" % [r["backpack"].get("name", ""), int(r["backpack"].get("capacity_after", 0))])
	if result: result.text = "\n".join(lines)
	_show_toast(str(r["event_name"]))
	_save_now()
	_refresh_explore_overlay()
	_refresh_hud()


func _activate_demonization() -> void:
	var r := RaceTraitManager.activate_demonization(character)
	if r.get("ok", false):
		_was_demonized = true
		player.build(character)
		player.play_demon_burst()
		_show_toast("魔化啟動！修煉大幅提升，結束後將受心魔反噬")
	else:
		_show_toast(str(r.get("reason", "無法魔化")))
	_save_now()
	_refresh_hud()

func _save_now() -> void:
	GameState.current_character = character
	SaveManager.save_character(GameState.current_slot, character)

func _process(delta: float) -> void:
	if DeathManager.is_dead(character):
		_refresh_hud()
		_update_camera(delta)
		return
	if _trib_active:
		_trib_timer -= delta
		if _trib_timer <= 0.0:
			if _trib_announcing:
				_trib_announcing = false
				if _trib_announce: _trib_announce.visible = false
				_show_toast("%s降臨！共 %d 道%s・%s" % [_trib_tier.get("name", "天劫"), _trib_waves_total, _trib_lightning.get("name", "凡雷"), "、".join(_trib_kinds)])
				_spawn_trib_wave()
				_trib_timer = float(_trib_tier.get("wave_interval_seconds", 0.2))
			elif _trib_wave < _trib_waves_total:
				_spawn_trib_wave()
				_trib_timer = float(_trib_tier.get("wave_interval_seconds", 0.2))
			else:
				_finish_tribulation()
	if _combat_overlay == null or not _combat_overlay.visible:
		apply_move(input_direction(), delta)
	var race_event := RaceTraitManager.tick(character, delta)
	if bool(race_event.get("backlash", false)):
		_was_demonized = false
		player.build(character)
		_show_toast("心魔反噬！修為損失 %d，修煉暫時下降" % int(race_event.get("cultivation_loss", 0)))
	CultivationManager.gain(character, delta, meditating)
	var sect_tick := SectManager.tick_production(character, delta / 60.0)  # 現實1分鐘=遊戲1小時
	if sect_tick.has("event"): _show_toast(str(sect_tick["event"]))
	var adv := GameTimeManager.advance_real_seconds(character, delta)
	if bool(adv.get("died", false)):
		_show_death()
		_save_now()
	_apply_day_night()
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast: _toast.text = ""
	_save_timer += delta
	if _save_timer >= 5.0:
		_save_timer = 0.0
		_save_now()
	_refresh_hud()
	var ring_pulse := 1.0 + sin(Time.get_ticks_msec() * 0.006) * 0.07
	for ring_owner in [_enemy_node, _pet_node, player]:
		if is_instance_valid(ring_owner):
			for rn in ["EnemyTargetRing", "PetTargetRing", "PlayerTargetRing"]:
				var ring := ring_owner.find_child(rn, false, false) as MeshInstance3D
				if ring:
					ring.scale = Vector3(ring_pulse, 1, ring_pulse)
	for i in range(_waterfalls.size()):
		var f: MeshInstance3D = _waterfalls[i]
		f.position.y = 5.5 + sin(Time.get_ticks_msec() * 0.004 + i * 1.7) * 0.35
	_update_camera(delta)

## 相機避障：沿玩家頭部→期望相機位置採樣，遇建築/樹木阻擋圈（且低於其高度）
## 則縮短距離停在障礙前，並抬高至障礙上方，旋轉時不穿屋頂/樹。
func camera_avoid_position(desired: Vector3) -> Vector3:
	var origin := player.position + Vector3(0, 1.6, 0)
	var full := desired - origin
	var best_t := 1.0
	var dyn: Array = blockers.duplicate()
	for sb in SectManager.ensure_fields(character)["buildings"]:
		var app := SectManager.level_appearance(int(sb["level"]))
		dyn.append({"pos": Vector2(float(sb["x"]), float(sb["z"])), "radius": 2.1 * float(app.get("scale", 1.0)) * 1.6})
	for b in dyn:
		var bp: Vector2 = b["pos"]
		var radius := float(b["radius"]) + 0.8
		var height := float(b.get("height", 3.0)) + 0.6
		var steps := 24
		for i in range(1, steps + 1):
			var t := float(i) / float(steps)
			var pt := origin + full * t
			if pt.y < height and Vector2(pt.x, pt.z).distance_to(bp) < radius:
				best_t = minf(best_t, maxf(t - 1.0 / float(steps), 0.18))
				break
	var pos := origin + full * best_t
	if best_t < 1.0:
		# 停在障礙前仍可能貼近屋簷，適度抬高
		pos.y = maxf(pos.y, origin.y + 2.2)
	return pos

func _update_camera(delta: float) -> void:
	if camera == null or player == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var mult := 1.0
	if aspect < 1.0:
		mult = clampf(0.92 / aspect, 1.30, 1.80)
		camera.fov = 62.0
	else:
		camera.fov = 50.0
	var dist := 12.4 * mult * cam_dist_mult
	var offset := Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch)) * dist
	var focus := player.position
	if _combat_overlay != null and _combat_overlay.visible and is_instance_valid(_enemy_node):
		focus = (player.position + _enemy_node.position) * 0.5
	var in_combat := focus != player.position
	var desired := focus + offset * (1.08 if in_combat else 1.0)
	if in_combat:
		# 戰鬥角色往畫面上半部推，避免被下半部戰鬥面板遮住
		desired.y += 0.7
	var target := camera_avoid_position(desired)
	# 避障縮短距離時直接定位，避免 lerp 過程穿過屋頂/樹木
	if in_combat or target.distance_to(desired) > 0.05 or delta >= 1.0:
		camera.position = target
	else:
		camera.position = camera.position.lerp(target, minf(1.0, delta * 6.0))
	camera.look_at(focus + Vector3(0, 0.1 if in_combat else 1.0, 0), Vector3.UP)

# ---------- Phase 9：戰鬥 / 背包裝備寵物 ----------
## v1.2.0 軌跡風戰鬥畫面：右側頭像卡、頂部敵人資訊、左側行動順序、右下技能輪盤
func _combat_style(bg: Color, border: Color, radius := 18, bw := 3) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(bw)
	st.set_corner_radius_all(radius)
	st.content_margin_left = 20
	st.content_margin_right = 20
	st.content_margin_top = 14
	st.content_margin_bottom = 14
	return st

func _circle_button(text: String, size_px: float, bg: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(size_px, size_px)
	b.size = Vector2(size_px, size_px)
	b.add_theme_font_size_override("font_size", 40 if size_px >= 170 else 34)
	b.add_theme_color_override("font_color", Color(1, 0.97, 0.88))
	b.add_theme_color_override("font_disabled_color", Color(0.75, 0.75, 0.75, 0.7))
	b.add_theme_stylebox_override("normal", _combat_style(bg, Color(0.92, 0.74, 0.38, 0.95), int(size_px / 2.0), 4))
	b.add_theme_stylebox_override("hover", _combat_style(bg.lightened(0.18), Color(1, 0.88, 0.5), int(size_px / 2.0), 5))
	b.add_theme_stylebox_override("pressed", _combat_style(bg.darkened(0.2), Color(1, 0.9, 0.55), int(size_px / 2.0), 5))
	b.add_theme_stylebox_override("disabled", _combat_style(Color(0.16, 0.18, 0.20, 0.75), Color(0.55, 0.52, 0.45, 0.6), int(size_px / 2.0), 3))
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

func _avatar_chip(glyph: String, bg: Color, size_px := 96.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(size_px, size_px)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.add_theme_stylebox_override("panel", _combat_style(bg, Color(0.95, 0.80, 0.45), int(size_px / 2.0), 4))
	var l := Label.new()
	l.name = "AvatarGlyph"
	l.text = glyph
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", int(size_px * 0.44))
	l.add_theme_color_override("font_color", Color(1, 0.98, 0.92))
	p.add_child(l)
	return p

func _combat_bar(fill: Color, height := 30.0) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = 100
	bar.value = 100
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_theme_stylebox_override("background", _combat_style(Color(0.05, 0.07, 0.10, 0.9), Color(0.85, 0.70, 0.40, 0.8), 10, 2))
	bar.add_theme_stylebox_override("fill", _combat_style(fill, fill.lightened(0.25), 10, 1))
	return bar

func _party_card(card_name: String) -> Dictionary:
	var card := PanelContainer.new()
	card.name = card_name
	card.add_theme_stylebox_override("panel", _combat_style(Color(0.03, 0.10, 0.16, 0.88), Color(0.88, 0.70, 0.38, 0.95), 20, 3))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var avatar := _avatar_chip("人", Color(0.10, 0.45, 0.50), 104)
	avatar.name = "CardAvatar"
	row.add_child(avatar)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	row.add_child(col)
	var nm := Label.new()
	nm.name = "CardName"
	nm.add_theme_font_size_override("font_size", 36)
	nm.add_theme_color_override("font_color", Color(1, 0.95, 0.82))
	col.add_child(nm)
	var hp_bar := _combat_bar(Color(0.35, 0.85, 0.45))
	hp_bar.name = "CardHpBar"
	col.add_child(hp_bar)
	var hp_text := Label.new()
	hp_text.name = "CardHpText"
	hp_text.add_theme_font_size_override("font_size", 30)
	hp_text.add_theme_color_override("font_color", Color(0.85, 1, 0.88))
	col.add_child(hp_text)
	var mp_bar := _combat_bar(Color(0.30, 0.60, 1.0), 24)
	mp_bar.name = "CardMpBar"
	col.add_child(mp_bar)
	var mp_text := Label.new()
	mp_text.name = "CardMpText"
	mp_text.add_theme_font_size_override("font_size", 28)
	mp_text.add_theme_color_override("font_color", Color(0.78, 0.88, 1))
	col.add_child(mp_text)
	return {"card": card, "avatar": avatar, "name": nm, "hp_bar": hp_bar, "hp_text": hp_text, "mp_bar": mp_bar, "mp_text": mp_text}

func _build_combat_overlay(layer: CanvasLayer) -> void:
	# 全屏透明戰鬥層：3D 對峙畫面可見，UI 元件浮在四周（軌跡風）
	var panel := PanelContainer.new()
	panel.name = "CombatOverlay"
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", _combat_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	panel.z_index = 200
	layer.add_child(panel)
	_combat_overlay = panel
	panel.visibility_changed.connect(func() -> void: _panel_visibility_changed(panel))
	var root := Control.new()
	root.name = "CombatRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(root)
	# 關閉（暫離戰鬥畫面，入口可重開）
	var close := Button.new()
	close.name = "PanelCloseButton"
	close.text = "關閉"
	close.custom_minimum_size = Vector2(190, 84)
	close.position = Vector2(24, 24)
	close.add_theme_font_size_override("font_size", 36)
	close.add_theme_stylebox_override("normal", _combat_style(Color(0.05, 0.12, 0.20, 0.88), Color(0.88, 0.70, 0.38), 16, 3))
	close.pressed.connect(func() -> void: panel.visible = false)
	root.add_child(close)
	# 頂部敵人資訊：名稱 / HP / 弱點
	var enemy_panel := PanelContainer.new()
	enemy_panel.name = "EnemyInfoPanel"
	enemy_panel.anchor_left = 0.5
	enemy_panel.anchor_right = 0.5
	enemy_panel.offset_left = -300
	enemy_panel.offset_right = 200
	enemy_panel.offset_top = 24
	enemy_panel.add_theme_stylebox_override("panel", _combat_style(Color(0.10, 0.05, 0.08, 0.90), Color(0.95, 0.55, 0.40, 0.95), 18, 3))
	root.add_child(enemy_panel)
	var ebox := VBoxContainer.new()
	ebox.add_theme_constant_override("separation", 6)
	enemy_panel.add_child(ebox)
	var ename := Label.new()
	ename.name = "EnemyInfoName"
	ename.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ename.add_theme_font_size_override("font_size", 42)
	ename.add_theme_color_override("font_color", Color(1, 0.82, 0.72))
	ebox.add_child(ename)
	var ehp := _combat_bar(Color(0.92, 0.35, 0.30), 34)
	ehp.name = "EnemyHpBar"
	ebox.add_child(ehp)
	var ehp_text := Label.new()
	ehp_text.name = "EnemyHpText"
	ehp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ehp_text.add_theme_font_size_override("font_size", 32)
	ehp_text.add_theme_color_override("font_color", Color(1, 0.92, 0.88))
	ebox.add_child(ehp_text)
	var weak := Label.new()
	weak.name = "EnemyWeaknessLabel"
	weak.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	weak.add_theme_font_size_override("font_size", 32)
	weak.add_theme_color_override("font_color", Color(1, 0.88, 0.45))
	ebox.add_child(weak)
	# 左側行動順序頭像列
	var turn_box := VBoxContainer.new()
	turn_box.name = "TurnOrderBox"
	turn_box.position = Vector2(28, 300)
	turn_box.add_theme_constant_override("separation", 14)
	root.add_child(turn_box)
	var turn_title := Label.new()
	turn_title.name = "TurnOrderTitle"
	turn_title.text = "行動順序"
	turn_title.add_theme_font_size_override("font_size", 30)
	turn_title.add_theme_color_override("font_color", Color(1, 0.90, 0.65))
	turn_box.add_child(turn_title)
	# 右側角色頭像卡（主角 + 靈獸）
	var party := VBoxContainer.new()
	party.name = "PartyCards"
	party.anchor_left = 1.0
	party.anchor_right = 1.0
	party.offset_left = -452
	party.offset_right = -24
	party.offset_top = 24
	party.add_theme_constant_override("separation", 16)
	root.add_child(party)
	party.add_child(_party_card("PlayerCard")["card"])
	party.add_child(_party_card("PetCard")["card"])
	# 左下戰鬥紀錄
	var log_panel := PanelContainer.new()
	log_panel.name = "CombatLogPanel"
	log_panel.anchor_top = 1.0
	log_panel.anchor_bottom = 1.0
	log_panel.offset_left = 24
	log_panel.offset_right = 600
	log_panel.offset_top = -300
	log_panel.offset_bottom = -24
	log_panel.add_theme_stylebox_override("panel", _combat_style(Color(0.03, 0.08, 0.14, 0.82), Color(0.88, 0.70, 0.38, 0.85), 18, 3))
	root.add_child(log_panel)
	var info := Label.new()
	info.name = "CombatInfo"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	info.add_theme_font_size_override("font_size", 32)
	info.add_theme_color_override("font_color", Color(1.0, 0.94, 0.82))
	log_panel.add_child(info)
	# 技能 / 道具子選單（輪盤上方彈出）
	for menu_name in ["SkillMenu", "ItemMenu"]:
		var menu := PanelContainer.new()
		menu.name = menu_name
		menu.anchor_left = 0.5
		menu.anchor_right = 0.5
		menu.anchor_top = 1.0
		menu.anchor_bottom = 1.0
		menu.offset_left = -470
		menu.offset_right = 270
		menu.offset_top = -1080
		menu.offset_bottom = -640
		menu.visible = false
		menu.add_theme_stylebox_override("panel", _combat_style(Color(0.03, 0.09, 0.16, 0.94), Color(0.90, 0.72, 0.40), 20, 3))
		root.add_child(menu)
		var grid := GridContainer.new()
		grid.name = menu_name + "Grid"
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 14)
		grid.add_theme_constant_override("v_separation", 14)
		menu.add_child(grid)
	var skill_grid := root.find_child("SkillMenuGrid", true, false) as GridContainer
	for skill in CombatManager.skills():
		var sid := str(skill["id"])
		var btn := Button.new()
		btn.name = "Skill_" + sid
		btn.custom_minimum_size = Vector2(340, 92)
		btn.add_theme_font_size_override("font_size", 34)
		btn.add_theme_stylebox_override("normal", _combat_style(Color(0.06, 0.20, 0.30, 0.95), Color(0.88, 0.70, 0.38), 16, 3))
		btn.pressed.connect(_combat_skill.bind(sid))
		skill_grid.add_child(btn)
	var item_grid := root.find_child("ItemMenuGrid", true, false) as GridContainer
	for item in InventoryManager.item_catalog():
		var iid := str(item["id"])
		var btn := Button.new()
		btn.name = "Item_" + iid
		btn.custom_minimum_size = Vector2(340, 92)
		btn.add_theme_font_size_override("font_size", 34)
		btn.add_theme_stylebox_override("normal", _combat_style(Color(0.10, 0.24, 0.18, 0.95), Color(0.88, 0.70, 0.38), 16, 3))
		btn.pressed.connect(_combat_item.bind(iid))
		item_grid.add_child(btn)
	# 右下技能輪盤：中央攻擊，周圍技能/道具/捕捉/逃離
	var wheel := Control.new()
	wheel.name = "CombatWheel"
	wheel.anchor_left = 1.0
	wheel.anchor_right = 1.0
	wheel.anchor_top = 1.0
	wheel.anchor_bottom = 1.0
	wheel.offset_left = -624
	wheel.offset_right = -24
	wheel.offset_top = -624
	wheel.offset_bottom = -24
	wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(wheel)
	var attack_btn := _circle_button("攻擊", 196, Color(0.55, 0.16, 0.14, 0.95))
	attack_btn.name = "AttackButton"
	attack_btn.position = Vector2(202, 202)
	attack_btn.pressed.connect(_combat_skill.bind("sword_qi"))
	wheel.add_child(attack_btn)
	var skill_btn := _circle_button("技能", 156, Color(0.08, 0.32, 0.48, 0.95))
	skill_btn.name = "SkillWheelButton"
	skill_btn.position = Vector2(222, 8)
	skill_btn.pressed.connect(func() -> void: _toggle_combat_menu("SkillMenu"))
	wheel.add_child(skill_btn)
	var item_btn := _circle_button("道具", 156, Color(0.10, 0.42, 0.28, 0.95))
	item_btn.name = "ItemWheelButton"
	item_btn.position = Vector2(8, 222)
	item_btn.pressed.connect(func() -> void: _toggle_combat_menu("ItemMenu"))
	wheel.add_child(item_btn)
	var capture_btn := _circle_button("捕捉", 156, Color(0.48, 0.32, 0.10, 0.95))
	capture_btn.name = "CaptureBtn"
	capture_btn.position = Vector2(436, 222)
	capture_btn.pressed.connect(_combat_capture)
	wheel.add_child(capture_btn)
	var flee_btn := _circle_button("逃離", 156, Color(0.30, 0.30, 0.38, 0.95))
	flee_btn.name = "FleeButton"
	flee_btn.position = Vector2(222, 436)
	flee_btn.pressed.connect(_combat_flee)
	wheel.add_child(flee_btn)
	# 結算獨立區塊（畫面中央）
	var settle_panel := PanelContainer.new()
	settle_panel.name = "CombatSettlementPanel"
	settle_panel.anchor_left = 0.5
	settle_panel.anchor_right = 0.5
	settle_panel.anchor_top = 0.5
	settle_panel.anchor_bottom = 0.5
	settle_panel.offset_left = -470
	settle_panel.offset_right = 470
	settle_panel.offset_top = -420
	settle_panel.offset_bottom = 420
	settle_panel.add_theme_stylebox_override("panel", _hud_panel_style(0.97))
	settle_panel.visible = false
	root.add_child(settle_panel)
	var settle_box := VBoxContainer.new()
	settle_box.add_theme_constant_override("separation", 24)
	settle_panel.add_child(settle_box)
	var result := Label.new()
	result.name = "CombatResult"
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.size_flags_vertical = Control.SIZE_EXPAND_FILL
	result.add_theme_font_size_override("font_size", 44)
	result.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45))
	result.visible = false
	settle_box.add_child(result)
	var settle_row := HBoxContainer.new()
	settle_row.name = "CombatSettlementRow"
	settle_row.alignment = BoxContainer.ALIGNMENT_CENTER
	settle_row.add_theme_constant_override("separation", 24)
	settle_row.visible = false
	settle_box.add_child(settle_row)
	var rematch_btn := Button.new()
	rematch_btn.name = "CombatRematchButton"
	rematch_btn.text = "再戰一場"
	rematch_btn.custom_minimum_size = Vector2(360, 100)
	rematch_btn.add_theme_font_size_override("font_size", 40)
	rematch_btn.pressed.connect(_combat_rematch)
	settle_row.add_child(rematch_btn)
	var settle_close := Button.new()
	settle_close.name = "CombatCloseButton"
	settle_close.text = "關閉結算"
	settle_close.custom_minimum_size = Vector2(360, 100)
	settle_close.add_theme_font_size_override("font_size", 40)
	settle_close.pressed.connect(_close_combat_settlement)
	settle_row.add_child(settle_close)

func _toggle_combat_menu(menu_name: String) -> void:
	for n in ["SkillMenu", "ItemMenu"]:
		var menu := _combat_overlay.find_child(n, true, false) as PanelContainer
		if menu:
			menu.visible = (n == menu_name) and not menu.visible

func _hide_combat_menus() -> void:
	for n in ["SkillMenu", "ItemMenu"]:
		var menu := _combat_overlay.find_child(n, true, false) as PanelContainer
		if menu: menu.visible = false

func _start_combat(zone_id: String) -> void:
	var r := CombatManager.start_battle(character, zone_id)
	if not r.get("ok", false):
		_show_toast(str(r.get("reason", "無法戰鬥")))
		return
	_battle = r
	_last_combat_zone = zone_id
	_combat_result_text = ""
	_combat_settlement_ready = false
	combat_animating = false
	_set_combat_anim_state("confrontation")
	meditating = false
	player.set_meditating(false)
	player.set_name_visible(false)
	player.rotation = Vector3.ZERO
	player.scale = Vector3.ONE * 1.69
	_player_combat_home = player.position
	_spawn_enemy_visual()
	_spawn_pet_visual()
	if player.find_child("PlayerTargetRing", false, false) == null:
		_target_ring(player, 0.95, Color(0.30, 0.95, 0.90, 0.9), "PlayerTargetRing")
	_face_actor(player, _enemy_node.position, true)
	_face_actor(_enemy_node, player.position)
	if is_instance_valid(_pet_node): _face_actor(_pet_node, _enemy_node.position)
	_refresh_combat_overlay()
	_combat_overlay.visible = true
	_show_toast("遭遇【%s】！" % _battle["monster"].get("name", "妖獸"))

func _spawn_enemy_visual() -> void:
	if is_instance_valid(_enemy_node):
		_enemy_node.queue_free()
	_enemy_node = Node3D.new()
	var cam_dir := Vector3(sin(cam_yaw), 0, cos(cam_yaw)).normalized()
	var side_dir := Vector3(cam_dir.z, 0, -cam_dir.x)
	_enemy_node.position = player.position - cam_dir * 5.4 + side_dir * 2.3
	_enemy_combat_home = _enemy_node.position
	add_child(_enemy_node)
	var boss := bool(_battle.get("monster", {}).get("boss", false))
	var body_c := Color(0.75, 0.25, 0.30) if boss else Color(0.45, 0.55, 0.35)
	var sc := 2.6 if boss else 1.9
	_add(_enemy_node, _sphere(0.62 * sc), body_c, Vector3(0, 0.75 * sc, 0))
	_add(_enemy_node, _sphere(0.40 * sc), body_c.lightened(0.18), Vector3(0, 1.45 * sc, 0))
	for sx in [-1.0, 1.0]:
		_add(_enemy_node, _cyl(0.02, 0.13, 0.55 * sc, 10), Color(0.95, 0.88, 0.70),
			Vector3(sx * 0.34 * sc, 1.92 * sc, 0), Vector3.ONE, Vector3(0, 0, sx * -0.5))
		_add(_enemy_node, _sphere(0.09), Color(1, 0.25, 0.2), Vector3(sx * 0.16 * sc, 1.52 * sc, -0.36 * sc))
	var name_label := Label3D.new()
	name_label.text = str(_battle.get("monster", {}).get("name", "妖獸"))
	name_label.name = "EnemyNameLabel"
	name_label.font_size = 96
	name_label.pixel_size = 0.0075
	name_label.modulate = Color(1, 0.55, 0.45)
	name_label.outline_size = 18
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.position = Vector3(0, 2.45 * sc, 0)
	_enemy_node.add_child(name_label)
	_target_ring(_enemy_node, 0.92 * sc, Color(1, 0.30, 0.22, 0.9), "EnemyTargetRing")

func _target_ring(parent: Node3D, radius: float, color: Color, ring_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = ring_name
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 0.88
	torus.outer_radius = radius
	mi.mesh = torus
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	mi.material_override = m
	mi.position = Vector3(0, 0.08, 0)
	parent.add_child(mi)
	return mi

func _spawn_damage_number(text: String, color: Color, at_enemy: bool) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 128
	l.pixel_size = 0.008
	l.modulate = color
	l.outline_size = 20
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var base := (_enemy_node.position if is_instance_valid(_enemy_node) else player.position) if at_enemy else player.position
	l.position = base + Vector3(randf_range(-0.5, 0.5), 2.6, 0)
	add_child(l)
	_damage_labels.append({"node": l, "life": 1.1})
	var tw := create_tween()
	tw.tween_property(l, "position:y", l.position.y + 1.3, 1.0)
	tw.tween_callback(l.queue_free)

func _refresh_combat_overlay() -> void:
	if _combat_overlay == null or _battle.is_empty():
		return
	var pet := InventoryManager.active_pet(character)
	var finished := bool(_battle.get("finished", false))
	var settling := finished and _combat_settlement_ready
	var monster: Dictionary = _battle.get("monster", {})
	var ename := _combat_overlay.find_child("EnemyInfoName", true, false) as Label
	if ename:
		ename.text = str(monster.get("name", "妖獸")) + (" BOSS" if bool(monster.get("boss", false)) else "")
	var ehp := _combat_overlay.find_child("EnemyHpBar", true, false) as ProgressBar
	if ehp:
		ehp.max_value = maxi(1, int(_battle["enemy_max_hp"]))
		ehp.value = clampi(int(_battle["enemy_hp"]), 0, int(_battle["enemy_max_hp"]))
	var ehp_text := _combat_overlay.find_child("EnemyHpText", true, false) as Label
	if ehp_text:
		ehp_text.text = "氣血 %d / %d" % [int(_battle["enemy_hp"]), int(_battle["enemy_max_hp"])]
	var weak := _combat_overlay.find_child("EnemyWeaknessLabel", true, false) as Label
	if weak:
		var w := str(monster.get("weakness", ""))
		weak.text = "弱點：" + (w if w != "" else "無")
	var race_glyph: String = {"human": "人", "demon_beast": "妖", "demon": "魔"}.get(str(character.get("race", "human")), "人")
	_fill_party_card("PlayerCard", race_glyph, Color(0.10, 0.45, 0.50),
		"%s・%s" % [character.get("name", ""), character.get("realm", "")],
		int(_battle["player_hp"]), int(_battle["player_max_hp"]),
		int(_battle["player_mp"]), int(_battle["player_max_mp"]),
		"護盾 %d" % int(_battle.get("shield", 0)) if int(_battle.get("shield", 0)) > 0 else "")
	var pet_card := _combat_overlay.find_child("PetCard", true, false) as PanelContainer
	if pet_card:
		pet_card.visible = not pet.is_empty()
		if not pet.is_empty():
			_fill_party_card("PetCard", "獸", Color(0.55, 0.38, 0.12),
				"%s Lv.%d" % [pet.get("name", "靈獸"), int(pet.get("level", 1))],
				int(pet.get("hp", 100)), maxi(1, int(pet.get("hp", 100))),
				0, 0, "助戰攻擊 %d" % int(pet.get("attack", 0)))
	var turn_box := _combat_overlay.find_child("TurnOrderBox", true, false) as VBoxContainer
	if turn_box:
		for child in turn_box.get_children():
			if child.name != "TurnOrderTitle":
				turn_box.remove_child(child)
				child.queue_free()
		var title := turn_box.find_child("TurnOrderTitle", false, false) as Label
		if title:
			title.text = "行動順序・回合 %d" % int(_battle.get("turn", 1))
		var actors: Array = [[race_glyph, Color(0.10, 0.45, 0.50), not combat_animating and not finished]]
		if not pet.is_empty():
			actors.append(["獸", Color(0.55, 0.38, 0.12), false])
		actors.append(["敵", Color(0.55, 0.18, 0.16), combat_animating and not finished])
		for a in actors:
			var chip := _avatar_chip(str(a[0]), a[1], 118.0 if bool(a[2]) else 92.0)
			chip.name = "TurnOrderChip"
			if bool(a[2]):
				chip.add_theme_stylebox_override("panel", _combat_style(a[1], Color(1, 0.85, 0.35), 59, 7))
			turn_box.add_child(chip)
	var info := _combat_overlay.find_child("CombatInfo", true, false) as Label
	if info:
		var log_lines: Array = _battle.get("log", []).slice(maxi(0, _battle.get("log", []).size() - 4))
		info.text = "\n".join(log_lines)
		info.visible = not settling
	var log_panel := _combat_overlay.find_child("CombatLogPanel", true, false) as PanelContainer
	if log_panel:
		log_panel.visible = not settling
	var result := _combat_overlay.find_child("CombatResult", true, false) as Label
	if result:
		result.visible = settling
		result.text = _combat_result_text if _combat_result_text != "" else ("戰鬥勝利！" if _battle.get("victory", false) else "戰鬥結束")
	var settle_row := _combat_overlay.find_child("CombatSettlementRow", true, false) as HBoxContainer
	if settle_row:
		settle_row.visible = settling
	var settle_panel := _combat_overlay.find_child("CombatSettlementPanel", true, false) as PanelContainer
	if settle_panel:
		settle_panel.visible = settling
	if settling:
		_hide_combat_menus()
	var wheel := _combat_overlay.find_child("CombatWheel", true, false) as Control
	if wheel:
		wheel.visible = not settling
	var busy := combat_animating or finished
	for bn in ["AttackButton", "SkillWheelButton", "ItemWheelButton"]:
		var wb := _combat_overlay.find_child(bn, true, false) as Button
		if wb:
			wb.disabled = busy
	var flee := _combat_overlay.find_child("FleeButton", true, false) as Button
	if flee:
		flee.disabled = busy
		flee.visible = not settling
	var header_close := _combat_overlay.find_child("PanelCloseButton", true, false) as Button
	if header_close:
		header_close.disabled = false
	for skill in CombatManager.skills():
		var btn := _combat_overlay.find_child("Skill_" + str(skill["id"]), true, false) as Button
		if btn:
			var cd := int(_battle.get("cooldowns", {}).get(str(skill["id"]), 0))
			var locked := int(character.get("realm_index", 0)) < int(skill.get("min_realm", 0))
			btn.text = "%s\n靈力%d%s%s" % [skill["name"], int(skill.get("mp_cost", 0)), "・冷卻%d" % cd if cd > 0 else "", "・未習得" if locked else ""]
			btn.disabled = busy or cd > 0 or locked or int(_battle["player_mp"]) < int(skill.get("mp_cost", 0))
			btn.visible = not settling
	for item in InventoryManager.item_catalog():
		var btn := _combat_overlay.find_child("Item_" + str(item["id"]), true, false) as Button
		if btn:
			btn.text = "%s ×%d" % [item["name"], InventoryManager.item_count(character, str(item["id"]))]
			btn.disabled = busy or InventoryManager.item_count(character, str(item["id"])) <= 0
			btn.visible = not settling
	var cap := _combat_overlay.find_child("CaptureBtn", true, false) as Button
	if cap:
		cap.text = "捕捉\n%d%%" % int(round(CombatManager.capture_chance(character, _battle) * 100.0))
		cap.disabled = busy
		cap.visible = not settling

func _fill_party_card(card_name: String, glyph: String, color: Color, title: String, hp: int, max_hp: int, mp: int, max_mp: int, extra: String) -> void:
	var card := _combat_overlay.find_child(card_name, true, false) as PanelContainer
	if card == null:
		return
	var avatar := card.find_child("CardAvatar", true, false) as PanelContainer
	if avatar:
		avatar.add_theme_stylebox_override("panel", _combat_style(color, Color(0.95, 0.80, 0.45), 52, 4))
		var g := avatar.find_child("AvatarGlyph", true, false) as Label
		if g:
			g.text = glyph
	var nm := card.find_child("CardName", true, false) as Label
	if nm:
		nm.text = title
	var hp_bar := card.find_child("CardHpBar", true, false) as ProgressBar
	if hp_bar:
		hp_bar.max_value = maxi(1, max_hp)
		hp_bar.value = clampi(hp, 0, maxi(1, max_hp))
	var hp_text := card.find_child("CardHpText", true, false) as Label
	if hp_text:
		hp_text.text = "氣血 %d / %d" % [hp, max_hp]
	var mp_bar := card.find_child("CardMpBar", true, false) as ProgressBar
	if mp_bar:
		mp_bar.visible = max_mp > 0
		mp_bar.max_value = maxi(1, max_mp)
		mp_bar.value = clampi(mp, 0, maxi(1, max_mp))
	var mp_text := card.find_child("CardMpText", true, false) as Label
	if mp_text:
		mp_text.visible = max_mp > 0 or extra != ""
		if max_mp > 0:
			mp_text.text = "靈力 %d / %d" % [mp, max_mp] + ("　" + extra if extra != "" else "")
		else:
			mp_text.text = extra

func _combat_events(r: Dictionary) -> void:
	if not r.get("ok", false):
		_show_toast(str(r.get("reason", "無法行動")))
		return
	if _battle.get("finished", false):
		var rewards: Dictionary = _battle.get("rewards", {})
		var lines: Array = []
		if _battle.get("victory", false):
			lines.append("戰鬥勝利！")
			if int(rewards.get("cultivation", 0)) > 0: lines.append("修為 +%d" % int(rewards["cultivation"]))
			for k in rewards.get("resources", {}): lines.append("%s +%d" % [k, int(rewards["resources"][k])])
			for k in rewards.get("materials", {}): lines.append("材料 %s ×%d" % [k, int(rewards["materials"][k])])
			for k in rewards.get("items", {}): lines.append("獲得%s" % InventoryManager.item_by_id(k).get("name", k))
			if rewards.get("equipment", {}).get("full", false):
				lines.append("背包已滿，裝備無法拾取！")
			elif not rewards.get("equipment", {}).is_empty():
				lines.append("掉落裝備：" + InventoryManager.equipment_text(rewards["equipment"]))
			if rewards.get("bag_full", false):
				lines.append("背包已滿，道具無法拾取！")
			if not rewards.get("backpack", {}).is_empty():
				lines.append("掉落背包【%s】！空間 %d" % [rewards["backpack"].get("name", ""), int(rewards["backpack"].get("capacity_after", 0))])
		else:
			lines.append("戰鬥失敗，修為損失 %d" % int(rewards.get("cultivation_loss", 0)))
		_combat_result_text = "\n".join(lines)
	# 回合邏輯已結算數值，但畫面依序播放動畫，播完才顯示結算
	_play_combat_animation(r.get("events", []))

func _combat_skill(skill_id: String) -> void:
	if combat_animating or _battle.is_empty() or _battle.get("finished", false): return
	_hide_combat_menus()
	_combat_events(CombatManager.use_skill(character, _battle, skill_id))

func _combat_item(item_id: String) -> void:
	if combat_animating or _battle.is_empty() or _battle.get("finished", false): return
	_hide_combat_menus()
	_combat_events(CombatManager.use_item(character, _battle, item_id))

func _combat_capture() -> void:
	if combat_animating or _battle.is_empty() or _battle.get("finished", false): return
	_combat_events(CombatManager.capture(character, _battle))

func _close_combat_settlement() -> void:
	if combat_animating: return
	var pring := player.find_child("PlayerTargetRing", false, false)
	if pring: pring.queue_free()
	_combat_overlay.visible = false
	_battle = {}
	_combat_result_text = ""
	_combat_settlement_ready = false
	_set_combat_anim_state("idle")
	player.rotation = Vector3.ZERO
	player.set_name_visible(true)
	player.position = _player_combat_home
	if is_instance_valid(_pet_node):
		_pet_node.queue_free()
		_pet_node = null
	_refresh_hud()

func _combat_rematch() -> void:
	_start_combat(_last_combat_zone)

func _combat_flee() -> void:
	if combat_animating or _battle.is_empty() or _battle.get("finished", false): return
	var r := CombatManager.flee(character, _battle)
	if r.get("ok", false):
		combat_animating = true
		_set_combat_anim_state("flee")
		_refresh_combat_overlay()
		_show_toast("成功逃離戰鬥")
		await _animate_dash(player, _player_combat_home, _player_combat_home + Vector3(2.5, 0, 2.5), 1.8)
		if is_instance_valid(_enemy_node):
			_enemy_node.queue_free()
			_enemy_node = null
		if is_instance_valid(_pet_node):
			_pet_node.queue_free()
			_pet_node = null
		player.rotation = Vector3.ZERO
		player.set_name_visible(true)
		_combat_overlay.visible = false
		_battle = {}
		combat_animating = false
		_set_combat_anim_state("idle")
		_save_now()
		_refresh_hud()

# ---------- 3D 戰鬥動畫（回合邏輯先算，動畫依序播放後才結算顯示） ----------
func _set_combat_anim_state(state: String) -> void:
	combat_anim_state = state
	combat_anim_history.append(state)

## 角色模型正面為 +Z，look_at 朝 -Z，需轉 PI；怪物/靈獸正面 -Z 不轉。
func _face_actor(actor: Node3D, target: Vector3, front_plus_z := false) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var look := Vector3(target.x, actor.position.y, target.z)
	if actor.position.distance_to(look) > 0.05:
		actor.look_at(look, Vector3.UP)
		if front_plus_z:
			actor.rotate_y(PI)

func _spawn_pet_visual() -> void:
	if is_instance_valid(_pet_node):
		_pet_node.queue_free()
		_pet_node = null
	var pet := InventoryManager.active_pet(character)
	if pet.is_empty():
		return
	_pet_node = Node3D.new()
	_pet_node.name = "CombatPet"
	var cam_dir := Vector3(sin(cam_yaw), 0, cos(cam_yaw)).normalized()
	var side_dir := Vector3(cam_dir.z, 0, -cam_dir.x)
	_pet_node.position = player.position + side_dir * 1.35 + cam_dir * 0.35
	_pet_combat_home = _pet_node.position
	add_child(_pet_node)
	_add(_pet_node, _sphere(0.42), Color(0.95, 0.72, 0.35), Vector3(0, 0.55, 0))
	_add(_pet_node, _sphere(0.30), Color(1.0, 0.85, 0.50), Vector3(0, 1.02, 0))
	for sx in [-1.0, 1.0]:
		_add(_pet_node, _cyl(0.02, 0.11, 0.42, 8), Color(0.95, 0.72, 0.35),
			Vector3(sx * 0.20, 1.38, 0), Vector3.ONE, Vector3(0, 0, sx * -0.35))
		_add(_pet_node, _sphere(0.055), Color(0.10, 0.10, 0.12), Vector3(sx * 0.11, 1.06, -0.27))
	var label := Label3D.new()
	label.text = str(pet.get("name", "靈獸"))
	label.font_size = 80
	label.pixel_size = 0.005
	label.modulate = Color(1.0, 0.88, 0.45)
	label.outline_size = 16
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 1.85, 0)
	_pet_node.add_child(label)
	_target_ring(_pet_node, 1.05, Color(1, 0.80, 0.30, 0.9), "PetTargetRing")

func _combat_particles(pos: Vector3, color: Color, amount := 28, speed := 2.4) -> void:
	var pp := CPUParticles3D.new()
	pp.name = "CombatFxParticles"
	pp.amount = amount
	pp.lifetime = 0.75
	pp.one_shot = true
	pp.explosiveness = 0.92
	pp.direction = Vector3.UP
	pp.spread = 72.0
	pp.initial_velocity_min = speed * 0.55
	pp.initial_velocity_max = speed
	pp.gravity = Vector3(0, -1.2, 0)
	pp.scale_amount_min = 0.035
	pp.scale_amount_max = 0.085
	pp.color = color
	pp.position = pos
	add_child(pp)
	pp.emitting = true
	var tw := create_tween()
	tw.tween_interval(1.0)
	tw.tween_callback(pp.queue_free)

func _flash_actor(actor: Node3D, color: Color) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var meshes: Array = []
	for n in actor.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var mat := mi.material_override as StandardMaterial3D
		if mat == null:
			continue
		if not mi.has_meta("combat_orig_color"):
			mi.set_meta("combat_orig_color", mat.albedo_color)
		meshes.append(mi)
		mat.albedo_color = color
	var tw := create_tween()
	tw.tween_interval(0.16)
	tw.tween_callback(func() -> void:
		for mi in meshes:
			if is_instance_valid(mi):
				var mat := (mi as MeshInstance3D).material_override as StandardMaterial3D
				if mat:
					mat.albedo_color = mi.get_meta("combat_orig_color"))

func _animate_dash(actor: Node3D, home: Vector3, toward: Vector3, distance := 1.55) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var dir := toward - home
	dir.y = 0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	_face_actor(actor, toward, actor == player)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(actor, "position", home + dir * distance + Vector3(0, 0.22, 0), 0.20)
	tw.tween_property(actor, "position", home, 0.24)
	await tw.finished

func _animate_hit(actor: Node3D, home: Vector3, away_from: Vector3, damage: int, color: Color, at_enemy: bool) -> void:
	_set_combat_anim_state("hit_reaction")
	if actor == null or not is_instance_valid(actor):
		return
	_flash_actor(actor, Color(1, 0.28, 0.22))
	_spawn_damage_number("-%d" % damage, color, at_enemy)
	_combat_particles(actor.position + Vector3(0, 1.15, 0), color, 22, 2.0)
	var dir := home - away_from
	dir.y = 0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.BACK
	var base_scale := actor.scale
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(actor, "position", home + dir * 0.48, 0.13)
	tw.tween_property(actor, "scale", base_scale * 1.10, 0.13)
	await tw.finished
	var back := create_tween()
	back.set_parallel(true)
	back.tween_property(actor, "position", home, 0.22)
	back.tween_property(actor, "scale", base_scale, 0.22)
	await back.finished

func _spawn_projectile(kind: String, color: Color, from_pos: Vector3, to_pos: Vector3) -> void:
	_set_combat_anim_state("skill_fx")
	var fx := Node3D.new()
	fx.name = "CombatProjectile_" + kind
	fx.position = from_pos + Vector3(0, 1.25, 0)
	add_child(fx)
	if kind == "sword_qi":
		_add(fx, _box(Vector3(0.10, 0.10, 1.55)), color, Vector3.ZERO)
		_add(fx, _cyl(0.01, 0.13, 0.55, 10), Color(1, 1, 1), Vector3(0, 0, -1.0), Vector3.ONE, Vector3(PI / 2, 0, 0))
		for sx in [-1.0, 1.0]:
			_add(fx, _box(Vector3(0.07, 0.07, 1.05)), color.lightened(0.25), Vector3(sx * 0.38, 0.18, 0.22))
	elif kind == "frost":
		for i in range(5):
			_add(fx, _cyl(0.01, 0.16, 0.85, 6), color,
				Vector3((float(i) - 2.0) * 0.22, absf(float(i) - 2.0) * -0.08, 0),
				Vector3.ONE, Vector3(PI / 2, 0, (float(i) - 2.0) * 0.16))
	elif kind in ["fire_talisman", "thunder_talisman", "talisman"]:
		_add(fx, _box(Vector3(0.42, 0.72, 0.05)), Color(1.0, 0.82, 0.35), Vector3.ZERO)
		_add(fx, _box(Vector3(0.28, 0.52, 0.06)), color, Vector3(0, 0, -0.01))
	else:
		_add(fx, _sphere(0.34), color, Vector3.ZERO)
		_add(fx, _sphere(0.22), Color(1, 0.92, 0.55), Vector3(0, 0, -0.18))
	var target := to_pos + Vector3(0, 1.05, 0)
	fx.look_at(target, Vector3.UP)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(fx, "position", target, 0.34)
	tw.parallel().tween_property(fx, "rotation:z", TAU * 2.0, 0.34)
	await tw.finished
	_combat_particles(target, color, 36, 3.0)
	fx.queue_free()

func _animate_thunder(color: Color) -> void:
	_set_combat_anim_state("skill_fx")
	if not is_instance_valid(_enemy_node):
		return
	var bolts: Array = []
	for i in range(5):
		var bolt := Node3D.new()
		bolt.name = "CombatThunderBolt"
		bolt.position = _enemy_node.position + Vector3((float(i) - 2.0) * 0.28, 4.6, (i % 2) * 0.18 - 0.09)
		add_child(bolt)
		bolts.append(bolt)
		for j in range(5):
			_add(bolt, _box(Vector3(0.13, 1.05, 0.13)), color,
				Vector3(sin(float(j) * 1.7 + i) * 0.22, -float(j) * 0.92, 0),
				Vector3.ONE, Vector3(0, 0, sin(float(j) + i) * 0.42))
	_flash_actor(_enemy_node, Color(1, 0.95, 1))
	_combat_particles(_enemy_node.position + Vector3(0, 1.2, 0), color, 44, 3.4)
	await get_tree().create_timer(0.38).timeout
	for b in bolts:
		if is_instance_valid(b):
			b.queue_free()

func _animate_aura(color: Color, shield: bool) -> void:
	_set_combat_anim_state("skill_fx")
	var ring := MeshInstance3D.new()
	ring.name = "CombatAura"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 0.96
	torus.rings = 40
	torus.ring_segments = 8
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.82)
	mat.emission_enabled = true
	mat.emission = color
	ring.material_override = mat
	ring.position = player.position + Vector3(0, 1.0 if shield else 0.28, 0)
	if shield:
		ring.rotation.x = PI / 2
	add_child(ring)
	_combat_particles(player.position + Vector3(0, 0.8, 0), color, 30, 1.8)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 1.75, 0.48)
	tw.tween_property(ring, "position:y", ring.position.y + (0.15 if shield else 1.35), 0.48)
	await tw.finished
	ring.queue_free()

func _animate_enemy_death(captured: bool) -> void:
	_set_combat_anim_state("capture" if captured else "enemy_death")
	if not is_instance_valid(_enemy_node):
		return
	_combat_particles(_enemy_node.position + Vector3(0, 1.1, 0),
		Color(0.65, 0.95, 1.0) if captured else Color(1.0, 0.72, 0.35), 52, 3.2)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_enemy_node, "scale", Vector3.ONE * 0.03, 0.62)
	tw.tween_property(_enemy_node, "position", player.position + Vector3(0, 1.45, 0) if captured else _enemy_combat_home + Vector3(0, 1.25, 0), 0.62)
	tw.tween_property(_enemy_node, "rotation:y", _enemy_node.rotation.y + TAU * 2.0, 0.62)
	await tw.finished
	if is_instance_valid(_enemy_node):
		_enemy_node.queue_free()
		_enemy_node = null

func _animate_victory_celebration() -> void:
	_set_combat_anim_state("victory_celebration")
	if is_instance_valid(_pet_node):
		var pet_tw := create_tween()
		pet_tw.tween_property(_pet_node, "position:y", _pet_combat_home.y + 0.75, 0.28)
		pet_tw.tween_property(_pet_node, "position:y", _pet_combat_home.y, 0.30)
	_combat_particles(player.position + Vector3(0, 2.3, 0), Color(1.0, 0.82, 0.30), 56, 3.4)
	_combat_particles(player.position + Vector3(0, 1.7, 0), Color(0.45, 0.95, 0.85), 40, 2.8)
	var start_y := _player_combat_home.y
	var start_rot := player.rotation.y
	var tw := create_tween()
	tw.tween_property(player, "position:y", start_y + 0.95, 0.30)
	tw.parallel().tween_property(player, "rotation:y", start_rot + TAU, 0.62)
	tw.tween_property(player, "position:y", start_y, 0.32)
	await tw.finished
	player.position = _player_combat_home
	player.rotation = Vector3(0, start_rot, 0)

func _animate_event(e: Dictionary) -> void:
	var typ := str(e.get("type", ""))
	_show_toast(str(e.get("text", "")))
	var color := Color.html(str(e.get("color", "#ffdd55"))) if e.has("color") else Color(1, 0.85, 0.35)
	if typ == "skill":
		_set_combat_anim_state("player_attack")
		var sid := str(e.get("skill_id", ""))
		if sid == "sword_qi":
			await _animate_dash(player, _player_combat_home, _enemy_combat_home, 1.25)
			await _spawn_projectile(sid, color, player.position, _enemy_combat_home)
		elif sid == "thunder":
			await _animate_thunder(color)
		else:
			await _spawn_projectile(sid, color, player.position, _enemy_combat_home)
		await _animate_hit(_enemy_node, _enemy_combat_home, _player_combat_home, int(e.get("damage", 0)), color, true)
	elif typ == "talisman":
		_set_combat_anim_state("player_attack")
		var iid := str(e.get("item_id", "talisman"))
		if iid == "thunder_talisman":
			await _animate_thunder(color)
		else:
			await _spawn_projectile(iid, color, player.position, _enemy_combat_home)
		await _animate_hit(_enemy_node, _enemy_combat_home, _player_combat_home, int(e.get("damage", 0)), color, true)
	elif typ in ["heal", "shield", "mp", "cultivation"]:
		await _animate_aura(color if e.has("color") else Color(0.55, 1, 0.65), typ == "shield")
		if int(e.get("amount", 0)) > 0:
			_spawn_damage_number("+%d" % int(e["amount"]), Color(0.55, 1, 0.65), false)
	elif typ == "pet_attack":
		_set_combat_anim_state("pet_attack")
		if not is_instance_valid(_pet_node):
			_spawn_pet_visual()
		if is_instance_valid(_pet_node):
			await _animate_dash(_pet_node, _pet_combat_home, _enemy_combat_home, 1.85)
		await _animate_hit(_enemy_node, _enemy_combat_home, _pet_combat_home, int(e.get("damage", 0)), Color(1.0, 0.78, 0.35), true)
	elif typ == "enemy_attack":
		_set_combat_anim_state("enemy_attack")
		if is_instance_valid(_enemy_node):
			await _animate_dash(_enemy_node, _enemy_combat_home, _player_combat_home, 1.75)
		await _animate_hit(player, _player_combat_home, _enemy_combat_home, int(e.get("damage", 0)), Color(1, 0.42, 0.35), false)
	elif typ == "capture":
		await _animate_enemy_death(true)
		if not is_instance_valid(_pet_node):
			_spawn_pet_visual()
	elif typ == "capture_fail":
		_set_combat_anim_state("capture_fail")
		await _animate_aura(Color(1.0, 0.82, 0.35), true)
		if is_instance_valid(_enemy_node):
			await _animate_dash(_enemy_node, _enemy_combat_home, _player_combat_home, 0.75)
	elif typ == "victory":
		await _animate_enemy_death(false)
	elif typ == "defeat":
		_set_combat_anim_state("defeat")
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(player, "rotation:x", -1.15, 0.45)
		tw.tween_property(player, "position:y", _player_combat_home.y + 0.28, 0.45)
		await tw.finished
	else:
		await get_tree().create_timer(0.22).timeout

func _play_combat_animation(events: Array) -> void:
	combat_animating = true
	_combat_settlement_ready = false
	_refresh_combat_overlay()
	for e in events:
		await _animate_event(e)
	if _battle.get("finished", false) and _battle.get("victory", false):
		await _animate_victory_celebration()
	combat_animating = false
	if _battle.get("finished", false):
		_combat_settlement_ready = true
		_set_combat_anim_state("settlement")
	else:
		_set_combat_anim_state("confrontation")
	_save_now()
	_refresh_combat_overlay()
	_refresh_hud()


func _build_inventory_overlay(layer: CanvasLayer) -> void:
	var vbox := _panel_overlay(layer, "背包・裝備・靈獸")
	_inventory_overlay = vbox.get_meta("panel") as PanelContainer
	var info := Label.new()
	info.name = "InventoryInfo"
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 30)
	info.add_theme_color_override("font_color", Color(0.92, 0.97, 0.90))
	vbox.add_child(info)
	# 紙娃娃預覽（SubViewport 角色，穿戴即時更換）
	var doll_container := SubViewportContainer.new()
	doll_container.name = "DollPreview"
	doll_container.custom_minimum_size = Vector2(520, 520)
	doll_container.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	doll_container.stretch = true
	vbox.add_child(doll_container)
	var doll_vp := SubViewport.new()
	doll_vp.size = Vector2i(520, 520)
	doll_vp.transparent_bg = true
	doll_vp.own_world_3d = true
	doll_container.add_child(doll_vp)
	var doll_root := Node3D.new()
	doll_vp.add_child(doll_root)
	var doll_cam := Camera3D.new()
	doll_root.add_child(doll_cam)
	doll_cam.look_at_from_position(Vector3(0, 1.5, 4.2), Vector3(0, 0.95, 0), Vector3.UP)
	var doll_light := DirectionalLight3D.new()
	doll_light.rotation_degrees = Vector3(-40, -25, 0)
	doll_root.add_child(doll_light)
	_doll_preview = ChibiCharacter.new()
	doll_root.add_child(_doll_preview)
	var cap_label := Label.new()
	cap_label.name = "CapacityLabel"
	cap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap_label.add_theme_font_size_override("font_size", 34)
	cap_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45))
	vbox.add_child(cap_label)
	var grid := GridContainer.new()
	grid.name = "BagGrid"
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(grid)
	var bp_box := VBoxContainer.new()
	bp_box.name = "BackpackBox"
	vbox.add_child(bp_box)
	var slot_box := VBoxContainer.new()
	slot_box.name = "EquipmentSlots"
	vbox.add_child(slot_box)
	var bag_title := Label.new()
	bag_title.text = "— 背包裝備（點按穿戴）—"
	bag_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bag_title.add_theme_font_size_override("font_size", 30)
	vbox.add_child(bag_title)
	var bag_box := VBoxContainer.new()
	bag_box.name = "EquipmentBag"
	vbox.add_child(bag_box)
	var pet_title := Label.new()
	pet_title.text = "— 靈獸（出戰/餵養）—"
	pet_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pet_title.add_theme_font_size_override("font_size", 30)
	vbox.add_child(pet_title)
	var pet_box := VBoxContainer.new()
	pet_box.name = "PetBox"
	vbox.add_child(pet_box)

func _refresh_inventory_overlay() -> void:
	if _inventory_overlay == null:
		return
	CombatManager.ensure_fields(character)
	var s := CombatManager.stats(character)
	var inv := InventoryManager.ensure_fields(character)
	var info := _inventory_overlay.find_child("InventoryInfo", true, false) as Label
	if info:
		var lines: Array = ["氣血 %d/%d　靈力 %d/%d　攻擊 %d　防禦 %d" % [
			int(s["hp"]), int(s["max_hp"]), int(s["mp"]), int(s["max_mp"]), int(s["attack"]), int(s["defense"])]]
		for slot in ["weapon", "armor", "head", "shoes", "artifact"]:
			lines.append("%s：%s" % [InventoryManager.slot_name(slot),
				InventoryManager.equipment_text(inv["equipped"].get(slot, {}))])
		var item_parts: Array = []
		for item in InventoryManager.item_catalog():
			item_parts.append("%s×%d" % [item["name"], InventoryManager.item_count(character, str(item["id"]))])
		lines.append("道具：" + "　".join(item_parts))
		lines.append("戰績：勝 %d・敗 %d・捕捉 %d" % [int(character["combat"].get("wins", 0)),
			int(character["combat"].get("losses", 0)), int(character["combat"].get("captures", 0))])
		info.text = "\n".join(lines)
	if is_instance_valid(_doll_preview):
		_doll_preview.build(character)
		_doll_preview.scale = Vector3.ONE * 1.55
		for n in _doll_preview.find_children("*", "Label3D", true, false):
			(n as Label3D).visible = false
	var slot_box := _inventory_overlay.find_child("EquipmentSlots", true, false) as VBoxContainer
	if slot_box:
		for ch in slot_box.get_children(): ch.queue_free()
		for slot in ["weapon", "armor", "head", "shoes", "artifact"]:
			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			slot_box.add_child(row)
			var label := Label.new()
			label.name = "Slot_" + slot
			label.text = "%s：%s" % [InventoryManager.slot_name(slot),
				InventoryManager.equipment_text(inv["equipped"].get(slot, {}))]
			label.custom_minimum_size = Vector2(620, 0)
			label.add_theme_font_size_override("font_size", 28)
			row.add_child(label)
			var un_btn := Button.new()
			un_btn.text = "卸下"
			un_btn.custom_minimum_size = Vector2(130, 60)
			un_btn.add_theme_font_size_override("font_size", 28)
			un_btn.disabled = inv["equipped"].get(slot, {}).is_empty()
			un_btn.pressed.connect(_unequip_slot.bind(slot))
			row.add_child(un_btn)
	var bag_box := _inventory_overlay.find_child("EquipmentBag", true, false) as VBoxContainer
	if bag_box:
		for ch in bag_box.get_children(): ch.queue_free()
		if inv["equipment_bag"].is_empty():
			var empty := Label.new()
			empty.text = "（背包無裝備，戰鬥勝利有機會掉落）"
			empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty.add_theme_font_size_override("font_size", 28)
			bag_box.add_child(empty)
		for eq in inv["equipment_bag"]:
			var btn := Button.new()
			btn.text = "穿戴 " + InventoryManager.equipment_text(eq)
			btn.custom_minimum_size = Vector2(760, 68)
			btn.add_theme_font_size_override("font_size", 28)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.pressed.connect(_equip_from_bag.bind(int(eq.get("uid", -1))))
			bag_box.add_child(btn)
	var cap_label := _inventory_overlay.find_child("CapacityLabel", true, false) as Label
	if cap_label:
		cap_label.text = "背包空間 %d/%d%s" % [InventoryManager.used_slots(character),
			InventoryManager.capacity(character), "（已滿！）" if InventoryManager.is_full(character) else ""]
	var grid := _inventory_overlay.find_child("BagGrid", true, false) as GridContainer
	if grid:
		for ch in grid.get_children(): ch.queue_free()
		var cells: Array = []
		for item in InventoryManager.item_catalog():
			var n := InventoryManager.item_count(character, str(item["id"]))
			if n > 0: cells.append("%s\n×%d" % [item["name"], n])
		for mat in character.get("materials", {}):
			if int(character["materials"][mat]) > 0:
				cells.append("%s\n×%d" % [mat, int(character["materials"][mat])])
		for eq in inv["equipment_bag"]:
			cells.append("【%s】\n%s" % [eq.get("quality", ""), eq.get("name", "")])
		var total := InventoryManager.capacity(character)
		for i in range(mini(total, 60)):
			var cell := Label.new()
			cell.custom_minimum_size = Vector2(150, 96)
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cell.add_theme_font_size_override("font_size", 24)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.10, 0.16, 0.20, 0.92) if i < cells.size() else Color(0.06, 0.09, 0.12, 0.65)
			sb.border_color = Color(0.85, 0.70, 0.35)
			sb.set_border_width_all(2)
			sb.set_corner_radius_all(10)
			cell.add_theme_stylebox_override("normal", sb)
			cell.text = str(cells[i]) if i < cells.size() else "空"
			grid.add_child(cell)
		if total > 60:
			var more := Label.new()
			more.text = "…共 %d 格" % total
			more.add_theme_font_size_override("font_size", 26)
			grid.add_child(more)
	var bp_box := _inventory_overlay.find_child("BackpackBox", true, false) as VBoxContainer
	if bp_box:
		for ch in bp_box.get_children(): ch.queue_free()
		var bp_title := Label.new()
		bp_title.text = "— 背包（空間最大生效）%s —" % InventoryManager.capacity_text(character)
		bp_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bp_title.add_theme_font_size_override("font_size", 30)
		bp_box.add_child(bp_title)
		for bp in inv["backpacks"]:
			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			bp_box.add_child(row)
			var l := Label.new()
			l.text = "%s 空間%d%s" % [InventoryManager.backpack_tier(str(bp.get("id", ""))).get("name", ""),
				InventoryManager.backpack_capacity_of(bp),
				"（生效中）" if bp == InventoryManager.active_backpack(character) else ""]
			l.custom_minimum_size = Vector2(480, 0)
			l.add_theme_font_size_override("font_size", 28)
			row.add_child(l)
			var dec := Button.new()
			dec.text = "分解"
			dec.custom_minimum_size = Vector2(130, 60)
			dec.add_theme_font_size_override("font_size", 28)
			dec.disabled = inv["backpacks"].size() <= 1
			dec.pressed.connect(_decompose_backpack.bind(int(bp.get("uid", -1))))
			row.add_child(dec)
		for tier in InventoryManager.backpack_tiers():
			if int(tier.get("price", 0)) <= 0: continue
			var buy := Button.new()
			buy.text = "購買【%s】空間%d・靈石%d" % [tier["name"], int(tier["capacity"]), int(tier["price"])]
			buy.custom_minimum_size = Vector2(760, 64)
			buy.add_theme_font_size_override("font_size", 28)
			buy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			buy.pressed.connect(_buy_backpack.bind(str(tier["id"])))
			bp_box.add_child(buy)
		var cost := InventoryManager.upgrade_cost(character)
		var up_btn := Button.new()
		up_btn.text = "擴容升級 +%d格（靈石%d・%s×%d）%s" % [int(cost["slots"]), int(cost["spirit_stones"]),
			cost["material"], int(cost["material_count"]), "・已達上限" if cost["maxed"] else ""]
		up_btn.custom_minimum_size = Vector2(760, 64)
		up_btn.add_theme_font_size_override("font_size", 28)
		up_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		up_btn.disabled = bool(cost["maxed"])
		up_btn.pressed.connect(_upgrade_backpack)
		bp_box.add_child(up_btn)
		var sort_btn := Button.new()
		sort_btn.text = "整理背包（品質排序）"
		sort_btn.custom_minimum_size = Vector2(760, 64)
		sort_btn.add_theme_font_size_override("font_size", 28)
		sort_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sort_btn.pressed.connect(_sort_bag)
		bp_box.add_child(sort_btn)
	var pet_box := _inventory_overlay.find_child("PetBox", true, false) as VBoxContainer
	if pet_box:
		for ch in pet_box.get_children(): ch.queue_free()
		if inv["pets"].is_empty():
			var empty := Label.new()
			empty.text = "（尚無靈獸，戰鬥中捕捉妖獸）"
			empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty.add_theme_font_size_override("font_size", 28)
			pet_box.add_child(empty)
		for i in range(inv["pets"].size()):
			var pet: Dictionary = inv["pets"][i]
			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			pet_box.add_child(row)
			var label := Label.new()
			label.text = "%s Lv.%d 攻%d 血%d%s" % [pet["name"], int(pet["level"]), int(pet["attack"]), int(pet["hp"]),
				"（出戰中）" if int(inv["active_pet"]) == i else ""]
			label.add_theme_font_size_override("font_size", 28)
			row.add_child(label)
			var use_btn := Button.new()
			use_btn.text = "出戰"
			use_btn.custom_minimum_size = Vector2(130, 60)
			use_btn.add_theme_font_size_override("font_size", 28)
			use_btn.pressed.connect(_set_active_pet.bind(i))
			row.add_child(use_btn)
			var feed_btn := Button.new()
			feed_btn.text = "餵養"
			feed_btn.custom_minimum_size = Vector2(130, 60)
			feed_btn.add_theme_font_size_override("font_size", 28)
			feed_btn.pressed.connect(_feed_pet.bind(i))
			row.add_child(feed_btn)

func _unequip_slot(slot: String) -> void:
	var r := InventoryManager.unequip(character, slot)
	_show_toast("已卸下" + str(r["unequipped"]["name"]) if r.get("ok", false) else str(r.get("reason", "")))
	player.build(character)
	_save_now()
	_refresh_inventory_overlay()
	_refresh_hud()

func _equip_from_bag(uid: int) -> void:
	var r := InventoryManager.equip(character, uid)
	if r.get("ok", false):
		player.build(character)
	_show_toast("已穿戴" + str(r["equipped"]["name"]) if r.get("ok", false) else str(r.get("reason", "")))
	_save_now()
	_refresh_inventory_overlay()
	_refresh_hud()

func _set_active_pet(idx: int) -> void:
	if InventoryManager.set_active_pet(character, idx):
		_show_toast("靈獸出戰：" + str(InventoryManager.active_pet(character).get("name", "")))
	_save_now()
	_refresh_inventory_overlay()

func _buy_backpack(tier_id: String) -> void:
	var r := InventoryManager.buy_backpack(character, tier_id)
	_show_toast("購得【%s】！空間 %d" % [r.get("name", ""), int(r.get("capacity_after", 0))] if r.get("ok", false) else str(r.get("reason", "")))
	_save_now()
	_refresh_inventory_overlay()
	_refresh_hud()

func _upgrade_backpack() -> void:
	var r := InventoryManager.upgrade_backpack(character)
	_show_toast("背包擴容成功！空間 %d" % int(r.get("capacity", 0)) if r.get("ok", false) else str(r.get("reason", "")))
	_save_now()
	_refresh_inventory_overlay()
	_refresh_hud()

func _decompose_backpack(uid: int) -> void:
	var r := InventoryManager.decompose_backpack(character, uid)
	if r.get("ok", false):
		var parts: Array = []
		for k in r.get("gains", {}): parts.append("%s+%d" % [k, int(r["gains"][k])])
		_show_toast("分解【%s】：%s" % [r.get("name", ""), "　".join(parts)])
	else:
		_show_toast(str(r.get("reason", "")))
	_save_now()
	_refresh_inventory_overlay()
	_refresh_hud()

func _sort_bag() -> void:
	InventoryManager.sort_bag(character, "quality")
	_show_toast("背包整理完成")
	_save_now()
	_refresh_inventory_overlay()

func _feed_pet(idx: int) -> void:
	var r := InventoryManager.feed_pet(character, idx)
	if r.get("ok", false):
		_show_toast("餵養%s%s" % [r["pet"]["name"], "，升級了！" if r.get("leveled", false) else ""])
	else:
		_show_toast(str(r.get("reason", "")))
	_save_now()
	_refresh_inventory_overlay()
	_refresh_hud()
