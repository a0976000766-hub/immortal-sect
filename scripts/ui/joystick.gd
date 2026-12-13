class_name SectJoystick
extends Control
## 虛擬搖桿：mouse_filter=IGNORE + _input 接收觸控（Control 預設 STOP 會吃掉觸控）
## 長壓中心靜止 1.2 秒（進度環提示）進入移動模式（金色），拖曳以手指位移移動位置，放開存檔。

const RADIUS := 130.0
const KNOB := 56.0
const TOUCH_RADIUS := 220.0
const MAX_OFFSET := 100.0
const SAVE_PATH := "user://touch_layout.cfg"

var vector := Vector2.ZERO
var move_mode := false

var _touch_id := -1
var _press_time := 0.0
var _press_pos := Vector2.ZERO
var _moved := 0.0
var _still_time := 0.0
const LONG_PRESS_SECONDS := 1.2
const LONG_PRESS_MAX_MOVE := 28.0
const LONG_PRESS_MAX_VECTOR := 0.18
const LONG_PRESS_CENTER_RADIUS := 70.0
var _knob_offset := Vector2.ZERO

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(RADIUS * 2, RADIUS * 2)
	size = Vector2(RADIUS * 2, RADIUS * 2)
	_load_position()
	set_process(true)

func center() -> Vector2:
	return global_position + size * 0.5

func _load_position() -> void:
	var vp := get_viewport_rect().size
	# 預設左下
	position = Vector2(36, vp.y - size.y - 36)
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		var saved: Vector2 = cfg.get_value("joystick", "position", position)
		# 自我修復：存檔位置超出畫面則丟棄
		if saved.x >= -40 and saved.y >= -40 and saved.x < vp.x - 80 and saved.y < vp.y - 80:
			position = saved

func _save_position() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("joystick", "position", position)
	cfg.save(SAVE_PATH)

func _process(delta: float) -> void:
	if _touch_id != -1 and not move_mode:
		_press_time += delta
		if _moved <= LONG_PRESS_MAX_MOVE and vector.length() <= LONG_PRESS_MAX_VECTOR and _press_pos.distance_to(center()) <= LONG_PRESS_CENTER_RADIUS:
			_still_time += delta
		else:
			_still_time = 0.0
		queue_redraw()
		if _still_time >= LONG_PRESS_SECONDS:
			move_mode = true
			vector = Vector2.ZERO
			_knob_offset = Vector2.ZERO
			queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _touch_id == -1 and t.position.distance_to(center()) <= TOUCH_RADIUS:
			_touch_id = t.index
			_press_time = 0.0
			_press_pos = t.position
			_moved = 0.0
			_still_time = 0.0
			_update_vector(t.position)
		elif not t.pressed and t.index == _touch_id:
			_release()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch_id:
			_moved = d.position.distance_to(_press_pos)
			if move_mode:
				position += d.relative
				var vp := get_viewport_rect().size
				position.x = clampf(position.x, -60, vp.x - size.x + 60)
				position.y = clampf(position.y, -60, vp.y - size.y + 60)
			else:
				_update_vector(d.position)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and _touch_id == -1 and mb.position.distance_to(center()) <= TOUCH_RADIUS:
				_touch_id = 999
				_press_time = 0.0
				_press_pos = mb.position
				_moved = 0.0
				_still_time = 0.0
				_update_vector(mb.position)
			elif not mb.pressed and _touch_id == 999:
				_release()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _touch_id == 999:
			_moved = mm.position.distance_to(_press_pos)
			if move_mode:
				position += mm.relative
			else:
				_update_vector(mm.position)

func _update_vector(pos: Vector2) -> void:
	var offset := pos - center()
	if offset.length() > MAX_OFFSET:
		offset = offset.normalized() * MAX_OFFSET
	_knob_offset = offset
	vector = offset / MAX_OFFSET
	if vector.length() < 0.15:
		vector = Vector2.ZERO
	queue_redraw()

func _release() -> void:
	if move_mode:
		_save_position()
	_touch_id = -1
	_still_time = 0.0
	move_mode = false
	vector = Vector2.ZERO
	_knob_offset = Vector2.ZERO
	queue_redraw()

func _draw() -> void:
	var c := size * 0.5
	var base_c := Color(1.0, 0.80, 0.25, 0.45) if move_mode else Color(0.15, 0.25, 0.40, 0.45)
	var ring_c := Color(1.0, 0.85, 0.30, 0.95) if move_mode else Color(0.85, 0.90, 1.0, 0.75)
	draw_circle(c, RADIUS, base_c)
	draw_arc(c, RADIUS, 0, TAU, 48, ring_c, 5.0)
	draw_arc(c, RADIUS * 0.55, 0, TAU, 40, Color(1, 1, 1, 0.25), 3.0)
	# 長壓進度環：靜止累積時顯示，滿 1.2 秒才進移動模式，避免誤觸無預警
	if _touch_id != -1 and not move_mode and _still_time > 0.12:
		var frac := clampf(_still_time / LONG_PRESS_SECONDS, 0.0, 1.0)
		draw_arc(c, RADIUS + 14.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 48, Color(1.0, 0.82, 0.30, 0.95), 9.0)
	draw_circle(c + _knob_offset, KNOB, Color(0.95, 0.85, 0.55, 0.90) if move_mode else Color(0.90, 0.93, 1.0, 0.85))
	draw_arc(c + _knob_offset, KNOB, 0, TAU, 40, ring_c, 4.0)
