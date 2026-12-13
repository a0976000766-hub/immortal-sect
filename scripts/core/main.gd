extends Control
## 仙門問道 Phase 1：主選單 / 創角 / 存檔槽 / 角色概覽

var screen: VBoxContainer
var pending: Dictionary = {}
var pending_race := ""
var pending_faction := ""

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.09, 0.14)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	add_child(margin)
	screen = VBoxContainer.new()
	screen.add_theme_constant_override("separation", 18)
	margin.add_child(screen)
	show_menu()

func _clear() -> void:
	for c in screen.get_children():
		c.queue_free()

func _title(text: String, size: int = 56) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.95, 0.85, 0.55))
	screen.add_child(l)
	return l

func _label(text: String, size: int = 28) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	screen.add_child(l)
	return l

func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(420, 72)
	b.add_theme_font_size_override("font_size", 32)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	screen.add_child(b)
	return b

func show_menu() -> void:
	_clear()
	_title("仙門問道")
	_label("Immortal Sect Online", 24)
	_button("開始修仙", func() -> void: show_create())
	_button("讀取存檔", func() -> void: show_slots())
	_label("人族・妖族・魔族　正派・邪派　渡劫飛升，輪迴轉世", 22)

func show_create() -> void:
	_clear()
	pending = CharacterData.generate(null, pending_race, pending_faction)
	_title("創建角色", 44)
	_label(_describe(pending), 30)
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
		_enter_world(pending, 0))
	_button("返回主選單", func() -> void: show_menu())

func show_slots() -> void:
	_clear()
	_title("存檔槽位", 44)
	for slot in range(SaveManager.MAX_SLOTS):
		var c := SaveManager.load_character(slot)
		if c.is_empty():
			_label("槽位 %d：空" % (slot + 1), 28)
		else:
			_button("槽位 %d：%s（%s・%s）" % [slot + 1, c["name"], c["race_name"], c["realm"]],
				func() -> void: show_overview(c, slot))
	_button("返回主選單", func() -> void: show_menu())

func show_overview(c: Dictionary, slot: int = 0) -> void:
	_clear()
	_title(c["name"], 48)
	_label(_describe(c), 30)
	var life := GameTables.lifespan(c["race"], int(c["realm_index"]))
	_label("境界：%s　修為：%d/%d　年齡：%d 歲　壽元上限：%d 年" % [c["realm"], int(c.get("cultivation", 0)), int(CultivationManager.required(c)), int(c["age_years"]), life], 28)
	_button("進入宗門", func() -> void: _enter_world(c, slot))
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
