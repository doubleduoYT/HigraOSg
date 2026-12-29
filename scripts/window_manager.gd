class_name WindowManager
extends Control
## 창 관리자 (엔트리판 windowManager, WINDOW_SPEC §5). 창 열기·앞으로·최소화·되돌리기·최대화·닫기와 애니메이션.
## 엔트리판에서 층 올리기·창 세대·잠금이 하던 일은 Godot 노드 순서와 트윈이 한다.

signal opened(id: int)
signal closed(id: int)
signal changed                     # 열림·최소화·최대화·앞 창이 바뀜 (독 표시점, 독 숨기기)

const OPEN_TIME := 0.22
const CLOSE_TIME := 0.16
const MOVE_TIME := 0.24

var windows := {}                  # id → OSWindow
var active := 0
## 최소화할 때 창이 줄어드는 곳 (main이 독·런처 위치를 알려 줌)
var icon_position: Callable = func(_id: int) -> Vector2: return Vector2(480, 520)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
	# 창의 어디든 누르면 앞으로 (엔트리판 `창 앞으로`)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in range(get_child_count() - 1, -1, -1):
			var w := get_child(i) as OSWindow
			if w and w.visible and not w.minimized and w.get_global_rect().has_point(event.position):
				focus(w.app_id)
				return


func is_open(id: int) -> bool:
	return windows.has(id)


func state(id: int) -> int:
	## 엔트리판 `창 열림`: 0 닫힘, 1 열림, 2 최소화
	if not windows.has(id):
		return 0
	return 2 if windows[id].minimized else 1


func any_maximized() -> bool:
	for w in windows.values():
		if w.maximized and not w.minimized:
			return true
	return false


func open(id: int) -> void:
	if windows.has(id):
		var w: OSWindow = windows[id]
		if w.minimized:
			_restore(w)
		focus(id)
		return
	var win := OSWindow.new()
	win.setup(id, Apps.make_content(id))
	win.float_rect = Apps.float_rect(id)
	win.position = win.float_rect.position
	win.size = win.float_rect.size
	win.close_requested.connect(func(x: OSWindow): close(x.app_id))
	win.minimize_requested.connect(func(x: OSWindow): minimize(x.app_id))
	win.maximize_requested.connect(func(x: OSWindow): toggle_maximize(x.app_id))
	add_child(win)
	windows[id] = win
	win.pivot_offset = win.size / 2.0
	if UI.anim_enabled:
		win.scale = Vector2(0.86, 0.86)
		win.modulate.a = 0.0
		var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(win, "scale", Vector2.ONE, OPEN_TIME)
		t.tween_property(win, "modulate:a", 1.0, OPEN_TIME)
	focus(id)
	opened.emit(id)
	changed.emit()


func focus(id: int) -> void:
	if not windows.has(id):
		return
	var w: OSWindow = windows[id]
	move_child(w, -1)
	active = id
	if w.content and w.content.has_method("on_focus"):
		w.content.on_focus()
	changed.emit()


func close(id: int) -> void:
	if not windows.has(id):
		return
	var w: OSWindow = windows[id]
	windows.erase(id)
	if active == id:
		active = _top_id()
	closed.emit(id)
	changed.emit()
	if UI.anim_enabled and not w.minimized:
		w.pivot_offset = w.size / 2.0
		var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		t.tween_property(w, "scale", Vector2(0.9, 0.9), CLOSE_TIME)
		t.tween_property(w, "modulate:a", 0.0, CLOSE_TIME)
		t.chain().tween_callback(w.queue_free)
	else:
		w.queue_free()


func close_all() -> void:
	for id in windows.keys():
		var w: OSWindow = windows[id]
		windows.erase(id)
		w.queue_free()
		closed.emit(id)
	active = 0
	changed.emit()


func minimize(id: int) -> void:
	if not windows.has(id):
		return
	var w: OSWindow = windows[id]
	if w.minimized:
		return
	w.minimized = true
	if active == id:
		active = _top_id()
	changed.emit()
	if UI.anim_enabled:
		var target: Vector2 = icon_position.call(id)
		w.pivot_offset = Vector2.ZERO
		var s := 0.08
		var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		t.tween_property(w, "position", target - w.size * s / 2.0, MOVE_TIME)
		t.tween_property(w, "scale", Vector2(s, s), MOVE_TIME)
		t.tween_property(w, "modulate:a", 0.0, MOVE_TIME)
		t.chain().tween_callback(_hide_if_minimized.bind(w))
	else:
		w.hide()


func _restore(w: OSWindow) -> void:
	w.minimized = false
	var rect := Rect2(Vector2.ZERO, UI.STAGE) if w.maximized else w.float_rect
	w.show()
	w.size = rect.size
	if UI.anim_enabled:
		w.pivot_offset = Vector2.ZERO
		var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(w, "position", rect.position, MOVE_TIME)
		t.tween_property(w, "scale", Vector2.ONE, MOVE_TIME)
		t.tween_property(w, "modulate:a", 1.0, MOVE_TIME)
	else:
		w.position = rect.position
		w.scale = Vector2.ONE
		w.modulate.a = 1.0
	changed.emit()


func toggle_maximize(id: int) -> void:
	if not windows.has(id):
		return
	var w: OSWindow = windows[id]
	w.maximized = not w.maximized
	var rect := Rect2(Vector2.ZERO, UI.STAGE) if w.maximized else w.float_rect
	focus(id)
	if UI.anim_enabled:
		var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(w, "position", rect.position, MOVE_TIME)
		t.tween_property(w, "size", rect.size, MOVE_TIME)
	else:
		w.position = rect.position
		w.size = rect.size
	changed.emit()


func _hide_if_minimized(w: OSWindow) -> void:
	if is_instance_valid(w) and w.minimized:
		w.hide()


func _top_id() -> int:
	for i in range(get_child_count() - 1, -1, -1):
		var w := get_child(i) as OSWindow
		if w and windows.has(w.app_id) and not w.minimized:
			return w.app_id
	return 0
