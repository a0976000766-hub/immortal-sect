extends Control
## 仙門問道：主選單 / 創角 / 存檔槽 / 角色概覽（修仙風格美化）

var screen: VBoxContainer
var pending: Dictionary = {}
var pending_race := ""
var pending_faction := ""
const VERSION := "v1.2.1"
var _showcase_char: ChibiCharacter
var _showcase_time := 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(MenuBackground.new())
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	margin.add_child(panel)
	var inner := MarginContainer.new()
	for side in ["left", "right"]:
		inner.add_theme_constant_override("margin_" + side, 36)
	inner.add_theme_constant_override("margin_top", 28)
	inner.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(inner)
	screen = VBoxContainer.new()
	screen.add_theme_constant_override("separation", 16)
	inner.add_child(screen)
	show_menu()
	# 開頭古風宣告：每次進入主選單前播放（設定可關閉），可跳過
	if IntroDeclaration.intro_enabled():
		var intro := IntroDeclaration.new()
		intro.name = "IntroDeclaration"
		add_child(intro)

func _panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.04, 0.10, 0.16, 0.0)
	s.border_color = Color(0.85, 0.68, 0.35)
	s.set_border_width_all(3)
	s.set_corner_radius_all(24)
	s.draw_center = false
	return s

func _button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(18)
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s

func _clear() -> void:
	_showcase_char = null
	_showcase_time = 0.0
	for c in screen.get_children():
		c.queue_free()

func _spacer(h: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(1, h)
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.add_child(c)

func _title(text: String, size: int = 72) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.98, 0.86, 0.52))
	l.add_theme_color_override("font_shadow_color", Color(0.25, 0.12, 0.02))
	l.add_theme_constant_override("shadow_offset_x", 3)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.add_theme_color_override("font_outline_color", Color(0.35, 0.20, 0.05))
	l.add_theme_constant_override("outline_size", 6)
	screen.add_child(l)
	return l

func _divider() -> void:
	var l := Label.new()
	l.text = "◆ ─── ◆ ─── ◆"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", Color(0.85, 0.68, 0.35))
	screen.add_child(l)

func _label(text: String, size: int = 28) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	screen.add_child(l)
	return l

func _portrait() -> bool:
	var vp := get_viewport_rect().size
	return vp.y > vp.x

func _button(text: String, cb: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(880, 136) if _portrait() else Vector2(460, 78)
	b.add_theme_font_size_override("font_size", 56 if _portrait() else 34)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_color_override("font_color", Color(1, 0.97, 0.88))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 0.92, 0.70))
	var normal := Color(0.10, 0.42, 0.40, 0.95) if primary else Color(0.08, 0.20, 0.32, 0.92)
	var hover := Color(0.14, 0.55, 0.50, 0.98) if primary else Color(0.12, 0.30, 0.46, 0.95)
	b.add_theme_stylebox_override("normal", _button_style(normal, Color(0.85, 0.68, 0.35)))
	b.add_theme_stylebox_override("hover", _button_style(hover, Color(1.0, 0.85, 0.50)))
	b.add_theme_stylebox_override("pressed", _button_style(Color(0.06, 0.28, 0.30, 0.98), Color(1.0, 0.85, 0.50)))
	b.add_theme_stylebox_override("focus", _button_style(Color(0, 0, 0, 0), Color(1.0, 0.90, 0.55)))
	b.pressed.connect(cb)
	screen.add_child(b)
	return b

## 3D 角色展示（SubViewport 內 Q版角色緩慢旋轉）
func _showcase(c: Dictionary, height: float = 340.0) -> void:
	if _portrait(): height = maxf(height, 780.0)
	var width := 900.0 if _portrait() else 520.0
	var container := SubViewportContainer.new()
	container.custom_minimum_size = Vector2(width, height)
	container.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	container.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	container.stretch = true
	screen.add_child(container)
	var vp := SubViewport.new()
	vp.size = Vector2i(int(width), int(height))
	vp.transparent_bg = true
	vp.own_world_3d = true
	container.add_child(vp)
	var root3d := Node3D.new()
	vp.add_child(root3d)
	var cam := Camera3D.new()
	root3d.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.7, 3.4), Vector3(0, 1.05, 0), Vector3.UP)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, -25, 0)
	root3d.add_child(light)
	# 展示台
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.15
	cyl.bottom_radius = 1.35
	cyl.height = 0.18
	disc.mesh = cyl
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.75, 0.72, 0.65)
	disc.material_override = m
	disc.position = Vector3(0, -0.09, 0)
	root3d.add_child(disc)
	_showcase_char = ChibiCharacter.new()
	root3d.add_child(_showcase_char)
	_showcase_char.build(c)
	_showcase_char.scale = Vector3.ONE * 2.0
	for n in _showcase_char.find_children("*", "Label3D", true, false):
		(n as Label3D).visible = false

func _process(delta: float) -> void:
	if is_instance_valid(_showcase_char):
		_showcase_time += delta
		# 面向鏡頭左右微擺，不再長時間背對玩家
		_showcase_char.rotation.y = sin(_showcase_time * 0.8) * 0.38

func show_menu() -> void:
	_clear()
	_spacer(10)
	_title("仙門問道", 168 if _portrait() else 84)
	_label("Immortal Sect Online", 40 if _portrait() else 26)
	_divider()
	var sample := CharacterData.generate()
	_showcase(sample, 360)
	_label("人族・妖族・魔族　正派・邪派\n渡劫飛升，輪迴轉世", 42 if _portrait() else 26)
	_spacer(10)
	_button("開始修仙", func() -> void: show_create(), true)
	_button("讀取存檔", func() -> void: show_slots())
	_button("開頭宣告：" + ("開啟" if IntroDeclaration.intro_enabled() else "關閉"), func() -> void:
		IntroDeclaration.set_intro_enabled(not IntroDeclaration.intro_enabled())
		show_menu())
	_label("版本 " + VERSION, 34 if _portrait() else 22)
	_spacer(10)

func show_create() -> void:
	_clear()
	pending = CharacterData.generate(null, pending_race, pending_faction)
	GameTimeManager.ensure_fields(pending)
	_title("創建角色", 96 if _portrait() else 52)
	_divider()
	_showcase(pending, 320)
	_label(_describe(pending), 44 if _portrait() else 30)
	_button("隨機生成", func() -> void: show_create())
	_button("種族：" + (CharacterData.RACE_NAMES[pending_race] if pending_race != "" else "隨機"), func() -> void:
		var order := ["", "human", "demon_beast", "demon"]
		pending_race = order[(order.find(pending_race) + 1) % order.size()]
		show_create())
	_button("派別：" + (pending_faction if pending_faction != "" else "隨機"), func() -> void:
		var order := ["", "正派", "邪派"]
		pending_faction = order[(order.find(pending_faction) + 1) % order.size()]
		show_create())
	_button("確認創建，進入宗門", func() -> void:
		SaveManager.save_character(0, pending)
		_enter_world(pending, 0), true)
	_button("返回主選單", func() -> void: show_menu())

func show_slots() -> void:
	_clear()
	_title("存檔槽位", 112 if _portrait() else 56)
	_divider()
	_label("選擇要讀取的角色存檔", 44 if _portrait() else 28)
	_spacer(12)
	for slot in range(SaveManager.MAX_SLOTS):
		var c := SaveManager.load_character(slot)
		var card := PanelContainer.new()
		card.name = "SaveSlotCard_%d" % slot
		card.custom_minimum_size = Vector2(940, 300) if _portrait() else Vector2(760, 170)
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var card_style := StyleBoxFlat.new()
		card_style.bg_color = Color(0.04, 0.12, 0.18, 0.94)
		card_style.border_color = Color(0.92, 0.72, 0.38)
		card_style.set_border_width_all(3)
		card_style.set_corner_radius_all(24)
		card_style.content_margin_left = 36
		card_style.content_margin_right = 36
		card_style.content_margin_top = 28
		card_style.content_margin_bottom = 28
		card.add_theme_stylebox_override("panel", card_style)
		screen.add_child(card)
		var card_box := VBoxContainer.new()
		card_box.alignment = BoxContainer.ALIGNMENT_CENTER
		card_box.add_theme_constant_override("separation", 14)
		card.add_child(card_box)
		var heading := Label.new()
		heading.name = "SaveSlotHeading_%d" % slot
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		heading.add_theme_font_size_override("font_size", 58 if _portrait() else 36)
		heading.add_theme_color_override("font_color", Color(0.98, 0.86, 0.52))
		card_box.add_child(heading)
		var detail := Label.new()
		detail.name = "SaveSlotDetail_%d" % slot
		detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.add_theme_font_size_override("font_size", 44 if _portrait() else 28)
		detail.add_theme_color_override("font_color", Color(0.96, 0.95, 0.90))
		card_box.add_child(detail)
		if c.is_empty():
			heading.text = "槽位 %d・空槽位" % (slot + 1)
			detail.text = "尚未創建角色\n開始修仙後將保存在此處"
		else:
			GameTimeManager.ensure_fields(c)
			var dead := "（已死亡・待輪迴）" if DeathManager.is_dead(c) else ""
			heading.text = "槽位 %d・%s%s" % [slot + 1, c["name"], dead]
			detail.text = "%s・%s・%s\n宗門：%s　修為：%d\n%s" % [c["race_name"], c["faction"], c["realm"], c["sect"], int(c.get("cultivation", 0)), LifespanManager.format(c)]
			var load_btn := Button.new()
			load_btn.name = "LoadSlotButton_%d" % slot
			load_btn.text = "讀取此存檔"
			load_btn.custom_minimum_size = Vector2(520, 92) if _portrait() else Vector2(360, 64)
			load_btn.add_theme_font_size_override("font_size", 44 if _portrait() else 30)
			load_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			load_btn.add_theme_stylebox_override("normal", _button_style(Color(0.10, 0.42, 0.40, 0.98), Color(0.92, 0.72, 0.38)))
			load_btn.add_theme_stylebox_override("hover", _button_style(Color(0.14, 0.55, 0.50, 0.98), Color(1.0, 0.85, 0.50)))
			load_btn.pressed.connect(func() -> void: show_overview(c, slot))
			card_box.add_child(load_btn)
	_spacer(12)
	_button("返回主選單", func() -> void: show_menu())

func show_overview(c: Dictionary, slot: int = 0) -> void:
	_clear()
	GameTimeManager.ensure_fields(c)
	_title(c["name"], 96 if _portrait() else 56)
	_divider()
	_showcase(c, 320)
	_label(_describe(c), 44 if _portrait() else 30)
	_label("境界：%s　修為：%d/%d\n%s\n%s" % [c["realm"], int(c.get("cultivation", 0)), int(CultivationManager.required(c)), CalendarManager.format(c), LifespanManager.format(c)], 28)
	if DeathManager.is_dead(c):
		_label("此角色已死亡，進入宗門後可輪迴轉世", 28)
	_spacer(10)
	_button("進入宗門", func() -> void: _enter_world(c, slot), true)
	_button("返回主選單", func() -> void: show_menu())

func _enter_world(c: Dictionary, slot: int = 0) -> void:
	GameState.current_character = c
	GameState.current_slot = slot
	get_tree().change_scene_to_file("res://scenes/world.tscn")

func _describe(c: Dictionary) -> String:
	var app: Dictionary = c["appearance"]
	return "%s（%s）・%s・%s\n靈根：%s　先天資質：%d（%s）\n天賦：%s\n宗門：%s　外觀：%s髮・%s" % [
		c["name"], c["gender"], c["race_name"], c["faction"],
		c["spirit_root"], int(c["aptitude"]), c["aptitude_grade"],
		"、".join(c["talents"]), c["sect"], app["hair_color"], app["outfit"]]
