class_name IntroDeclaration
extends Control
## 開頭古風宣告：雲霧/雷電/櫻花光粒/遠山宗門/卷軸展開，逐句淡入放大、金光掃過，
## 「逆天改命」特寫；逐字變速（標點停頓、關鍵詞慢速、句間呼吸），可跳過。

signal finished

const SETTINGS_PATH := "user://settings.cfg"
const KEYWORDS := ["逆天改命", "長生不老", "生老病死", "凡人順天", "修士逆天", "唯爭渡"]

var _label: Label
var _full_text := ""
var _sentences: Array = []
var _sentence_labels: Array = []
var _sentence_starts: Array = []
var _shown := 0
var _timer := 0.0
var _next_interval := 0.08
var _hold := 0.0
var _done := false
var _elapsed := 0.0
var _panel: PanelContainer
var _keyword_label: Label
var _keyword_shown := false
var _keyword_time := -1.0
var _clouds: Array = []
var _particles: Array = []
var _lightning: Line2D
var _lightning_timer := 0.4
var _silhouette: Control
var _dark_overlay: ColorRect
var _scroll_rods: Array = []
var intro_anim_state := "scroll_opening"
var intro_anim_history: Array = ["scroll_opening"]
var current_sentence := 0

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

## 自然節奏：不是等速打字機。標點/句末停頓，關鍵詞慢速，字間帶呼吸感微變速。
static func char_interval(text: String, index: int) -> float:
	if index < 0 or index >= text.length():
		return 0.55
	var ch := text.substr(index, 1)
	var prev := text.substr(index - 1, 1) if index > 0 else ""
	if prev in ["。", "！", "？"]:
		return 0.72
	if prev == "\n":
		return 0.85
	if prev in ["，", "、", "：", "；"]:
		return 0.34
	if prev in ["—", "「", "」"]:
		return 0.22
	for kw in KEYWORDS:
		var at := text.find(kw)
		while at >= 0:
			if index >= at and index < at + kw.length():
				return 0.19
			at = text.find(kw, at + 1)
	if ch in ["，", "。", "、", "：", "；", "！", "？"]:
		return 0.13
	# 確定性微變速，避免機械等速
	return 0.052 + float((index * 37) % 5) * 0.009

func _set_state(state: String) -> void:
	if intro_anim_state != state:
		intro_anim_state = state
		intro_anim_history.append(state)

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0
	offset_top = 0
	offset_right = 0
	offset_bottom = 0
	mouse_filter = Control.MOUSE_FILTER_STOP
	_full_text = declaration_text()
	_sentences = _full_text.split("\n")
	var start := 0
	for sentence in _sentences:
		_sentence_starts.append(start)
		start += str(sentence).length() + 1
	_build_background()
	_build_panel()
	_build_keyword_closeup()
	_next_interval = char_interval(_full_text, 0)
	_update_sentence_labels()

func _rect(parent: Control, rect: Rect2, color: Color, name := "") -> ColorRect:
	var r := ColorRect.new()
	if name != "":
		r.name = name
	r.position = rect.position
	r.size = rect.size
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r

func _poly(parent: Control, points: PackedVector2Array, color: Color, name := "") -> Polygon2D:
	var p := Polygon2D.new()
	if name != "":
		p.name = name
	p.polygon = points
	p.color = color
	parent.add_child(p)
	return p

func _build_background() -> void:
	var vp := get_viewport_rect().size
	if vp.x < 10:
		vp = Vector2(1280, 720)
	var bg := ColorRect.new()
	bg.name = "IntroBackground"
	bg.color = Color(0.015, 0.035, 0.09, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	# 天空漸層帶（漸亮）
	for i in range(8):
		var t := float(i) / 7.0
		_rect(self, Rect2(0, vp.y * t, vp.x, vp.y / 7.0 + 2),
			Color(lerpf(0.03, 0.20, t), lerpf(0.07, 0.34, t), lerpf(0.20, 0.48, t), 0.72))
	_silhouette = Control.new()
	_silhouette.name = "MountainSectSilhouette"
	_silhouette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_silhouette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_silhouette.modulate = Color(0.45, 0.55, 0.75, 0.55)
	add_child(_silhouette)
	# 三層遠山
	_poly(_silhouette, PackedVector2Array([Vector2(0, vp.y), Vector2(0, vp.y * 0.62),
		Vector2(vp.x * 0.18, vp.y * 0.34), Vector2(vp.x * 0.38, vp.y * 0.66),
		Vector2(vp.x * 0.58, vp.y * 0.28), Vector2(vp.x * 0.80, vp.y * 0.62),
		Vector2(vp.x, vp.y * 0.42), Vector2(vp.x, vp.y)]), Color(0.10, 0.22, 0.42, 0.88), "FarMountains")
	_poly(_silhouette, PackedVector2Array([Vector2(0, vp.y), Vector2(0, vp.y * 0.78),
		Vector2(vp.x * 0.24, vp.y * 0.50), Vector2(vp.x * 0.48, vp.y * 0.82),
		Vector2(vp.x * 0.72, vp.y * 0.46), Vector2(vp.x, vp.y * 0.76),
		Vector2(vp.x, vp.y)]), Color(0.05, 0.14, 0.28, 0.96), "NearMountains")
	# 宗門剪影：大殿/側殿/牌坊/窗光
	var base_y := vp.y * 0.82
	for spec in [[0.50, 0.30, 0.16], [0.30, 0.20, 0.11], [0.70, 0.20, 0.11]]:
		var cx := vp.x * float(spec[0])
		var w := vp.x * float(spec[1])
		var h := vp.y * float(spec[2])
		_rect(_silhouette, Rect2(cx - w / 2, base_y - h, w, h), Color(0.03, 0.08, 0.16, 1))
		_poly(_silhouette, PackedVector2Array([Vector2(cx - w * 0.62, base_y - h),
			Vector2(cx, base_y - h * 1.55), Vector2(cx + w * 0.62, base_y - h)]),
			Color(0.02, 0.18, 0.20, 1))
		for i in range(5):
			_rect(_silhouette, Rect2(cx - w * 0.36 + i * w * 0.17, base_y - h * 0.68, w * 0.07, h * 0.28),
				Color(1.0, 0.78, 0.35, 0.95))
	# 流動雲霧
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261213
	for i in range(18):
		var cloud := PanelContainer.new()
		cloud.name = "IntroCloud"
		var cw := rng.randf_range(vp.x * 0.22, vp.x * 0.48)
		cloud.size = Vector2(cw, rng.randf_range(42, 96))
		cloud.position = Vector2(rng.randf_range(-cw, vp.x), rng.randf_range(vp.y * 0.04, vp.y * 0.72))
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.82, 0.90, 1.0, rng.randf_range(0.10, 0.24))
		st.set_corner_radius_all(48)
		cloud.add_theme_stylebox_override("panel", st)
		cloud.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(cloud)
		_clouds.append({"node": cloud, "speed": rng.randf_range(14, 42) * (1 if i % 2 == 0 else -1)})
	# 雷電（折線，隨機閃爍）
	_lightning = Line2D.new()
	_lightning.name = "IntroLightning"
	_lightning.width = 7
	_lightning.default_color = Color(0.78, 0.88, 1.0, 0.0)
	_lightning.points = PackedVector2Array([Vector2(vp.x * 0.78, 0), Vector2(vp.x * 0.72, vp.y * 0.18),
		Vector2(vp.x * 0.79, vp.y * 0.20), Vector2(vp.x * 0.68, vp.y * 0.42),
		Vector2(vp.x * 0.74, vp.y * 0.44), Vector2(vp.x * 0.64, vp.y * 0.66)])
	add_child(_lightning)
	# 櫻花瓣 + 金色光粒
	for i in range(76):
		var petal := i % 3 != 0
		var node := Polygon2D.new()
		node.name = "IntroPetal" if petal else "IntroLightParticle"
		var r := rng.randf_range(5, 11) if petal else rng.randf_range(2.5, 5.5)
		node.polygon = PackedVector2Array([Vector2(0, -r), Vector2(r, 0), Vector2(0, r), Vector2(-r, 0)])
		node.color = Color(1.0, 0.62, 0.78, rng.randf_range(0.45, 0.9)) if petal else Color(1.0, 0.84, 0.38, rng.randf_range(0.55, 1.0))
		node.position = Vector2(rng.randf_range(0, vp.x), rng.randf_range(-vp.y, vp.y))
		add_child(node)
		_particles.append({"node": node, "speed": rng.randf_range(34, 92),
			"sway": rng.randf_range(0.7, 2.2), "phase": rng.randf_range(0, TAU), "petal": petal})
	_dark_overlay = ColorRect.new()
	_dark_overlay.name = "IntroDarkOverlay"
	_dark_overlay.color = Color(0, 0, 0, 0.58)
	_dark_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dark_overlay)

func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.name = "DeclarationScroll"
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -520
	_panel.offset_right = 520
	_panel.offset_top = -470
	_panel.offset_bottom = 470
	_panel.pivot_offset = Vector2(520, 470)
	_panel.scale = Vector2(0.08, 0.92)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.06, 0.04, 0.88)
	style.border_color = Color(0.92, 0.72, 0.35)
	style.set_border_width_all(4)
	style.set_corner_radius_all(28)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	# 卷軸兩端軸桿（不可作 PanelContainer 子節點，否則會被容器拉滿）
	for side in [-1.0, 1.0]:
		var rod := ColorRect.new()
		rod.name = "ScrollRod"
		rod.color = Color(0.48, 0.30, 0.14)
		rod.size = Vector2(24, 976)
		rod.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(rod)
		_scroll_rods.append(rod)
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 64)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_bottom", 42)
	_panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 24)
	margin.add_child(vbox)
	var title := Label.new()
	title.text = "◆ 天 道 宣 告 ◆"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.52))
	vbox.add_child(title)
	# 隱藏全文標籤保留完整文字/逐字狀態；畫面以逐句標籤呈現，避免重排
	_label = Label.new()
	_label.name = "DeclarationText"
	_label.text = _full_text
	_label.visible_characters = 0
	_label.visible = false
	vbox.add_child(_label)
	for i in range(_sentences.size()):
		var sentence := Label.new()
		sentence.name = "DeclarationSentence_%d" % i
		sentence.text = str(_sentences[i])
		sentence.visible_characters = 0
		sentence.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sentence.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sentence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sentence.custom_minimum_size = Vector2(800, 236)
		sentence.pivot_offset = Vector2(400, 118)
		sentence.clip_text = true
		sentence.modulate = Color(1, 1, 1, 0.14)
		sentence.add_theme_font_size_override("font_size", 50)
		sentence.add_theme_color_override("font_color", Color(0.97, 0.93, 0.82))
		sentence.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		sentence.add_theme_constant_override("shadow_offset_x", 3)
		sentence.add_theme_constant_override("shadow_offset_y", 3)
		vbox.add_child(sentence)
		var sweep := ColorRect.new()
		sweep.name = "GoldSweep"
		sweep.color = Color(1.0, 0.80, 0.30, 0.0)
		sweep.size = Vector2(70, 150)
		sweep.position = Vector2(-120, 0)
		sweep.rotation = 0.28
		sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sentence.add_child(sweep)
		_sentence_labels.append(sentence)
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
	hint.add_theme_color_override("font_color", Color(0.78, 0.75, 0.68))
	vbox.add_child(hint)

func _build_keyword_closeup() -> void:
	_keyword_label = Label.new()
	_keyword_label.name = "KeywordCloseup"
	_keyword_label.text = "逆天改命"
	_keyword_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_keyword_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_keyword_label.anchor_left = 0.5
	_keyword_label.anchor_right = 0.5
	_keyword_label.anchor_top = 0.5
	_keyword_label.anchor_bottom = 0.5
	_keyword_label.offset_left = -500
	_keyword_label.offset_right = 500
	_keyword_label.offset_top = -170
	_keyword_label.offset_bottom = 170
	_keyword_label.pivot_offset = Vector2(500, 170)
	_keyword_label.scale = Vector2.ONE * 0.55
	_keyword_label.modulate = Color(1, 1, 1, 0)
	_keyword_label.add_theme_font_size_override("font_size", 196)
	_keyword_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.32))
	_keyword_label.add_theme_color_override("font_outline_color", Color(0.45, 0.08, 0.02))
	_keyword_label.add_theme_constant_override("outline_size", 18)
	_keyword_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	_keyword_label.add_theme_constant_override("shadow_offset_x", 6)
	_keyword_label.add_theme_constant_override("shadow_offset_y", 6)
	_keyword_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_keyword_label)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		finish()
	elif event is InputEventScreenTouch and event.pressed:
		finish()

func _update_sentence_labels() -> void:
	if _label:
		_label.visible_characters = _shown
	for i in range(_sentence_labels.size()):
		var label := _sentence_labels[i] as Label
		var start := int(_sentence_starts[i])
		var length := str(_sentences[i]).length()
		var local_shown := clampi(_shown - start, 0, length)
		label.visible_characters = local_shown
		var progress := float(local_shown) / maxf(float(length), 1.0)
		if local_shown <= 0:
			label.modulate.a = 0.14
			label.scale = Vector2.ONE * 0.96
		elif local_shown < length:
			current_sentence = i
			# 淡入 + 緩慢放大，句中呼吸感
			label.modulate.a = lerpf(0.35, 1.0, progress)
			var breathe := 1.0 + sin(_elapsed * 2.4) * 0.008
			label.scale = Vector2.ONE * lerpf(0.97, 1.0, progress) * breathe
		else:
			label.modulate.a = 1.0
			label.scale = Vector2.ONE
		var sweep := label.find_child("GoldSweep", true, false) as ColorRect
		if sweep:
			sweep.position.x = lerpf(-120.0, 820.0, progress)
			sweep.color.a = 0.16 * sin(progress * PI) if local_shown > 0 and local_shown < length else 0.0

func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	var vp := get_viewport_rect().size
	# 卷軸展開 + 背景漸亮
	var open_t := clampf(_elapsed / 0.85, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - open_t, 3.0)
	_panel.scale = Vector2(lerpf(0.08, 1.0, eased), lerpf(0.92, 1.0, eased))
	for i in range(_scroll_rods.size()):
		var rod := _scroll_rods[i] as ColorRect
		var side := -1.0 if i == 0 else 1.0
		rod.position = Vector2(vp.x * 0.5 + side * 520.0 * _panel.scale.x - 12.0, vp.y * 0.5 - 488.0 * _panel.scale.y)
		rod.size = Vector2(24, 976.0 * _panel.scale.y)
	if open_t >= 1.0 and intro_anim_state == "scroll_opening":
		_set_state("declaring")
	_dark_overlay.color.a = lerpf(0.58, 0.18, clampf(_elapsed / 4.5, 0.0, 1.0))
	_silhouette.modulate = Color(1, 1, 1, 1).lerp(Color(1.25, 1.18, 1.05, 1), clampf(_elapsed / 5.0, 0.0, 1.0))
	# 雲霧流動
	for c in _clouds:
		var node := c["node"] as Control
		node.position.x += float(c["speed"]) * delta
		if node.position.x > vp.x + 40:
			node.position.x = -node.size.x - 40
		elif node.position.x + node.size.x < -40:
			node.position.x = vp.x + 40
	# 櫻花/光粒飄落
	for pdata in _particles:
		var node := pdata["node"] as Polygon2D
		node.position.y += float(pdata["speed"]) * delta
		node.position.x += sin(_elapsed * float(pdata["sway"]) + float(pdata["phase"])) * 34.0 * delta
		node.rotation += delta * (1.4 if pdata["petal"] else 0.5)
		if node.position.y > vp.y + 24:
			node.position.y = -24
			node.position.x = randf_range(0, vp.x)
	# 雷電閃爍
	_lightning_timer -= delta
	if _lightning_timer <= 0.0:
		_lightning_timer = randf_range(0.7, 2.4)
		_lightning.default_color.a = randf_range(0.55, 1.0)
		_lightning.position.x = randf_range(-vp.x * 0.45, vp.x * 0.05)
	else:
		_lightning.default_color.a = maxf(0.0, _lightning.default_color.a - delta * 5.5)
	# 關鍵詞特寫期間暫停逐字，震撼停留
	if _keyword_time >= 0.0:
		_keyword_time += delta
		var kt := _keyword_time
		if kt < 0.38:
			var t := kt / 0.38
			_keyword_label.modulate.a = t
			_keyword_label.scale = Vector2.ONE * lerpf(0.55, 1.28, 1.0 - pow(1.0 - t, 3.0))
			_keyword_label.rotation = sin(kt * 55.0) * 0.012 * (1.0 - t)
			_lightning.default_color.a = 1.0
		elif kt < 1.25:
			_keyword_label.modulate.a = 1.0
			_keyword_label.scale = Vector2.ONE * (1.28 + sin(kt * 7.0) * 0.025)
			_keyword_label.rotation = 0
		elif kt < 1.75:
			var t := (kt - 1.25) / 0.5
			_keyword_label.modulate.a = 1.0 - t
			_keyword_label.scale = Vector2.ONE * lerpf(1.28, 0.92, t)
		else:
			_keyword_label.modulate.a = 0
			_keyword_time = -1.0
			_set_state("declaring")
		_update_sentence_labels()
		return
	if _shown < _full_text.length():
		_timer += delta
		while _timer >= _next_interval and _shown < _full_text.length():
			_timer -= _next_interval
			_shown += 1
			_next_interval = char_interval(_full_text, _shown)
			# 「逆天改命」完整浮現瞬間進入特寫
			var kw_at := _full_text.find("逆天改命")
			if not _keyword_shown and kw_at >= 0 and _shown >= kw_at + 4:
				_keyword_shown = true
				_keyword_time = 0.0
				_set_state("keyword_closeup")
				break
	else:
		_hold += delta
		var cfg: Dictionary = GameTables.load_tables().get("intro", {})
		if _hold >= float(cfg.get("hold_seconds", 1.6)):
			finish()
			return
	_update_sentence_labels()

func reveal_all() -> void:
	_shown = _full_text.length()
	_keyword_shown = true
	_keyword_time = -1.0
	if _keyword_label:
		_keyword_label.modulate.a = 0
	if _panel:
		_panel.scale = Vector2.ONE
	_update_sentence_labels()

func finish() -> void:
	if _done:
		return
	_done = true
	reveal_all()
	_set_state("finished")
	finished.emit()
	queue_free()
