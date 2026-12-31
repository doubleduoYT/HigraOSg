class_name PatternPad
extends Control
## 3×3 점 잇기 잠금. 점 번호 1–9를 이은 순서가 code ("1235"), 4점 이상이어야 entered.
## 끌면서 지나가는 점을 잇고(같은 점은 한 번), 손을 떼면 끝.

signal entered(code: String)

const MIN_DOTS := 4
var dots: Array[int] = []
var _cursor := Vector2.INF
var _dragging := false
var error := false


func _ready() -> void:
	custom_minimum_size = Vector2(210, 210)
	mouse_filter = Control.MOUSE_FILTER_STOP


func dot_pos(i: int) -> Vector2:
	var cell := minf(size.x, size.y) / 3.0
	var origin := (size - Vector2(cell, cell) * 3.0) / 2.0
	return origin + Vector2((i % 3) + 0.5, (i / 3) + 0.5) * cell


func _hit(p: Vector2) -> int:
	var r := minf(size.x, size.y) / 9.0
	for i in 9:
		if p.distance_to(dot_pos(i)) <= r:
			return i
	return -1


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			dots.clear()
			error = false
			_dragging = true
			touch(e.position)
		else:
			_dragging = false
			finish()
		accept_event()
	elif e is InputEventMouseMotion and _dragging:
		touch(e.position)
		accept_event()


## 지나가는 자리 (시험에서도 부름)
func touch(p: Vector2) -> void:
	_cursor = p
	var i := _hit(p)
	if i >= 0 and not dots.has(i):
		dots.append(i)
		Audio.sfx("tap")
	queue_redraw()


func finish() -> void:
	_cursor = Vector2.INF
	var ok := dots.size() >= MIN_DOTS
	var code := "".join(dots.map(func(d): return str(d + 1)))
	if ok:
		entered.emit(code)
	else:
		show_error()
	queue_redraw()


func show_error() -> void:
	error = true
	queue_redraw()
	get_tree().create_timer(0.6).timeout.connect(func():
		if is_instance_valid(self):
			dots.clear()
			error = false
			queue_redraw())


func clear() -> void:
	dots.clear()
	error = false
	queue_redraw()


func _draw() -> void:
	var col := Color("#e5484d") if error else UI.ACCENT
	for k in range(1, dots.size()):
		draw_line(dot_pos(dots[k - 1]), dot_pos(dots[k]), col, 5.0, true)
	if _dragging and dots.size() > 0 and _cursor != Vector2.INF:
		draw_line(dot_pos(dots[-1]), _cursor, Color(col, 0.5), 4.0, true)
	var r := minf(size.x, size.y) / 22.0
	for i in 9:
		var on := dots.has(i)
		draw_circle(dot_pos(i), r * (1.5 if on else 1.0), col if on else Color(1, 1, 1, 0.7))
