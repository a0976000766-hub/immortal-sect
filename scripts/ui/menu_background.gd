class_name MenuBackground
extends Control
## 修仙風格主選單背景：漸層天空、遠山、雲海、宗門剪影、櫻花瓣（全程式繪製）

var _t := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0
	offset_top = 0
	offset_right = 0
	offset_bottom = 0

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _draw() -> void:
	var r := get_rect()
	var w := r.size.x
	var h := r.size.y
	if w <= 0.0 or h <= 0.0: return
	# 漸層天空（深藍→青→暖金地平線）
	var bands := 72
	for i in range(bands):
		var t := float(i) / float(bands - 1)
		var col: Color
		if t < 0.55:
			col = Color(0.16, 0.34, 0.68).lerp(Color(0.38, 0.72, 0.88), t / 0.55)
		else:
			col = Color(0.38, 0.72, 0.88).lerp(Color(0.99, 0.84, 0.58), (t - 0.55) / 0.45)
		draw_rect(Rect2(0, h * t, w, h / bands + 2.0), col)
	# 太陽/月暈
	var sun := Vector2(w * 0.78, h * 0.20)
	draw_circle(sun, h * 0.11, Color(1, 0.92, 0.65, 0.25))
	draw_circle(sun, h * 0.065, Color(1, 0.95, 0.78, 0.95))
	# 遠山三層
	_mountain_row(h * 0.62, h * 0.20, Color(0.42, 0.60, 0.80, 0.80), 7, 0.0)
	_mountain_row(h * 0.74, h * 0.24, Color(0.28, 0.55, 0.62, 0.92), 6, 0.37)
	_mountain_row(h * 0.88, h * 0.22, Color(0.18, 0.45, 0.42), 5, 0.71)
	# 宗門剪影（中央高台建築群）
	_sect_silhouette(Vector2(w * 0.5, h * 0.86), minf(w, h) * 0.0011)
	# 雲海
	for i in range(14):
		var cx := fmod(float(i) * w * 0.173 + _t * (6.0 + float(i % 4) * 3.0), w * 1.3) - w * 0.15
		var cy := h * (0.52 + 0.035 * float(i % 5))
		var s := w * (0.05 + 0.012 * float(i % 3))
		for j in range(3):
			draw_circle(Vector2(cx + float(j - 1) * s * 0.9, cy + sin(_t * 0.5 + float(i)) * 3.0), s * (0.62 - 0.1 * absf(float(j - 1))), Color(1, 1, 1, 0.55))
	# 櫻花瓣飄落
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for i in range(46):
		var px := fmod(rng.randf() * w + _t * (14.0 + rng.randf() * 22.0), w)
		var py := fmod(rng.randf() * h + _t * (20.0 + rng.randf() * 30.0), h)
		draw_circle(Vector2(px, py), 3.0 + rng.randf() * 4.0, Color(1.0, 0.72, 0.85, 0.8))
	# 底部暗角讓按鈕清楚
	for i in range(10):
		var t := float(i) / 9.0
		draw_rect(Rect2(0, h * (0.78 + 0.022 * i), w, h * 0.024), Color(0.02, 0.05, 0.08, 0.05 + t * 0.30))

func _mountain_row(base_y: float, amp: float, col: Color, peaks: int, phase: float) -> void:
	var w := get_rect().size.x
	var pts := PackedVector2Array()
	pts.append(Vector2(-10, get_rect().size.y + 10))
	for i in range(peaks + 1):
		var x := w * float(i) / float(peaks)
		var peak := base_y - amp * (0.55 + 0.45 * absf(sin(phase * 6.28 + float(i) * 2.1)))
		pts.append(Vector2(x, peak))
		if i < peaks:
			pts.append(Vector2(x + w / float(peaks) * 0.5, base_y - amp * 0.25))
	pts.append(Vector2(w + 10, get_rect().size.y + 10))
	draw_colored_polygon(pts, col)

func _sect_silhouette(center: Vector2, s: float) -> void:
	var dark := Color(0.08, 0.20, 0.26, 0.95)
	var roof := Color(0.05, 0.35, 0.32, 0.98)
	var gold := Color(0.95, 0.78, 0.40, 0.95)
	# 高台
	draw_rect(Rect2(center + Vector2(-330, 30) * s * 100.0 * 0.01 * 100.0 / 100.0, Vector2(660, 26) * s * 100.0 * 0.01), dark)
	for spec in [[0.0, 0.0, 150.0, 120.0], [-190.0, 26.0, 105.0, 88.0], [190.0, 26.0, 105.0, 88.0], [-320.0, 48.0, 78.0, 64.0], [320.0, 48.0, 78.0, 64.0]]:
		var bx: float = spec[0]
		var by: float = spec[1]
		var bw: float = spec[2]
		var bh: float = spec[3]
		var base := center + Vector2(bx, by) * s * 100.0 * 0.01
		var size := Vector2(bw, bh) * s * 100.0 * 0.01
		draw_rect(Rect2(base - Vector2(size.x * 0.5, size.y), size), dark)
		var roof_pts := PackedVector2Array([
			base + Vector2(-size.x * 0.72, -size.y),
			base + Vector2(-size.x * 0.28, -size.y * 1.42),
			base + Vector2(size.x * 0.28, -size.y * 1.42),
			base + Vector2(size.x * 0.72, -size.y),
		])
		draw_colored_polygon(roof_pts, roof)
		# 窗光
		for k in range(3):
			draw_rect(Rect2(base + Vector2(-size.x * 0.3 + float(k) * size.x * 0.24, -size.y * 0.62), Vector2(size.x * 0.11, size.y * 0.2)), gold)
