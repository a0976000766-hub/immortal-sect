class_name IntroDeclaration
extends Control
## 開頭古風宣告：全屏黑幕卷軸，逐字浮現修仙本質，可跳過，設定可關閉。

signal finished

const SETTINGS_PATH := "user://settings.cfg"

var _label: Label
var _full_text := ""
var _shown := 0
var _timer := 0.0
var _hold := 0.0
var _done := false

static func intro_enabled() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		return bool(cfg.get_value("intro", "show_declaration", true))
	return bool(GameTables.load_tables().get("intro", {}).get("enabled_default", true))

static func set_intro_enabled(enabled: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("intro", "show_declaration", enabled)
	cfg.save(SETTINGS_PATH)

static func declaration_text() -> String:
	return str(GameTables.load_tables().get("intro", {}).get("text",
		"修仙的本質，從來不是長生不老，而是「逆天改命」。\n向內打破生老病死的鐵律，向外奪取天地萬物的造化。\n凡人順天，修士逆天——這條路，唯爭渡而已。"))

func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0
	offset_top = 0
	offset_right = 0
	offset_bottom = 0
	mouse_filter = Control.MOUSE_FILTER_STOP
	_full_text = declaration_text()
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.03, 1.0)
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	bg.offset_right = 0
	bg.offset_bottom = 0
	add_child(bg)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -500
	panel.offset_right = 500
	panel.offset_top = -430
	panel.offset_bottom = 430
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.06, 0.04, 0.96)
	style.border_color = Color(0.85, 0.68, 0.35)
	style.set_border_width_all(4)
	style.set_corner_radius_all(28)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 64)
	margin.add_theme_constant_override("margin_top", 56)
	margin.add_theme_constant_override("margin_bottom", 56)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 36)
	margin.add_child(vbox)
	var title := Label.new()
	title.text = "◆ 天 道 宣 告 ◆"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.52))
	vbox.add_child(title)
	_label = Label.new()
	_label.name = "DeclarationText"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(760, 460)
	_label.add_theme_font_size_override("font_size", 54)
	_label.add_theme_color_override("font_color", Color(0.97, 0.93, 0.82))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("shadow_offset_x", 3)
	_label.add_theme_constant_override("shadow_offset_y", 3)
	vbox.add_child(_label)
	var skip := Button.new()
	skip.name = "SkipButton"
	skip.text = "跳過宣告"
	skip.custom_minimum_size = Vector2(360, 84)
	skip.add_theme_font_size_override("font_size", 36)
	skip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skip.pressed.connect(finish)
	vbox.add_child(skip)
	var hint := Label.new()
	hint.text = "點擊畫面也可跳過・主選單可關閉宣告"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 26)
	hint.add_theme_color_override("font_color", Color(0.75, 0.72, 0.65))
	vbox.add_child(hint)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		finish()
	elif event is InputEventScreenTouch and event.pressed:
		finish()

func _process(delta: float) -> void:
	if _done:
		return
	var cfg: Dictionary = GameTables.load_tables().get("intro", {})
	if _shown < _full_text.length():
		_timer += delta
		var interval := float(cfg.get("char_interval_seconds", 0.09))
		while _timer >= interval and _shown < _full_text.length():
			_timer -= interval
			_shown += 1
		_label.text = _full_text.substr(0, _shown)
	else:
		_label.text = _full_text
		_hold += delta
		if _hold >= float(cfg.get("hold_seconds", 1.6)):
			finish()

func reveal_all() -> void:
	_shown = _full_text.length()
	if _label:
		_label.text = _full_text

func finish() -> void:
	if _done:
		return
	_done = true
	reveal_all()
	finished.emit()
	queue_free()
