class_name Launcher
extends Control
## HG 로고 사분원 런처 (엔트리판 614). 왼쪽 아래 버튼을 누르면 사분원 메뉴가 커지며 열리고, 길게(0.5초) 누르면
## 열린 앱만 안쪽 고리부터 차례로 놓는 창 전환 메뉴. 아이콘을 누르면 그 앱을 열고 메뉴를 닫는다.

const LOGO := 68.0
const DISC := 292.0
const ICON := 54.0
const LONG_PRESS := 0.5

var wm: WindowManager
var is_open := false
var switch_mode := false
var _disc: Control
var _icons := {}
var _press_time := -1.0
var _logo: Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc = Control.new()
	_disc.name = "Disc"
	_disc.size = Vector2(DISC, DISC)
	_disc.position = Vector2(0, UI.STAGE.y - DISC)
	_disc.pivot_offset = Vector2(0, DISC)
	_disc.scale = Vector2.ZERO
	_disc.visible = false
	_disc.mouse_filter = Control.MOUSE_FILTER_STOP
	_disc.draw.connect(_draw_disc)
	add_child(_disc)
	for ring in Apps.RINGS:
		for id in ring[1]:
			var ic := AppIcon.new()
			ic.setup(id, ICON, true)
			ic.tapped.connect(_on_icon)
			_disc.add_child(ic)
			_icons[id] = ic
	_logo = Control.new()
	_logo.name = "LauncherButton"
	_logo.size = Vector2(LOGO, LOGO)
	_logo.position = Vector2(0, UI.STAGE.y - LOGO)
	_logo.mouse_filter = Control.MOUSE_FILTER_STOP
	_logo.draw.connect(_draw_logo)
	_logo.gui_input.connect(_on_logo_input)
	add_child(_logo)
	_layout(false)


func _process(_d: float) -> void:
	if _press_time >= 0 and Time.get_ticks_msec() / 1000.0 - _press_time >= LONG_PRESS:
		_press_time = -1.0
		open_menu(true)


func _on_logo_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_time = Time.get_ticks_msec() / 1000.0
		elif _press_time >= 0:
			_press_time = -1.0
			if is_open:
				close_menu()
			else:
				open_menu(false)


func _input(event: InputEvent) -> void:
	# 메뉴 바깥을 누르면 닫기
	if is_open and event is InputEventMouseButton and event.pressed:
		var p: Vector2 = event.position
		var corner := Vector2(0, UI.STAGE.y)
		if p.distance_to(corner) > DISC and not _logo.get_global_rect().has_point(p):
			close_menu()


func open_menu(switching: bool) -> void:
	switch_mode = switching
	_layout(switching)
	is_open = true
	_disc.visible = true
	move_to_front()
	var t := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_disc, "scale", Vector2.ONE, 0.22 if UI.anim_enabled else 0.0)


func close_menu() -> void:
	is_open = false
	var t := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.tween_property(_disc, "scale", Vector2.ZERO, 0.16 if UI.anim_enabled else 0.0)
	t.tween_callback(func(): _disc.visible = is_open)


func _on_icon(id: int) -> void:
	close_menu()
	UI.request_open.emit(id)


## 고리 위 자리. 창 전환이면 열린 앱만 안쪽 고리부터 빈칸 없이 놓는다(엔트리판 614 layout).
func _layout(switching: bool) -> void:
	var shown: Array = []
	for ring in Apps.RINGS:
		for id in ring[1]:
			if not switching or (wm and wm.is_open(id)):
				shown.append(id)
	var slots: Array = []
	for ring in Apps.RINGS:
		var n: int = ring[1].size()
		for k in n:
			var a := deg_to_rad(8.0 + (74.0 * (k + 0.5) / n))
			slots.append(Vector2(cos(a), -sin(a)) * float(ring[0]) + Vector2(0, DISC))
	for id in _icons:
		var ic: AppIcon = _icons[id]
		var i := shown.find(id)
		ic.visible = i >= 0
		if i >= 0:
			var target: Vector2 = (slots[i] if switching else slots[_home_slot(id)]) - Vector2(ICON, ICON) / 2.0
			if is_open and UI.anim_enabled:
				create_tween().tween_property(ic, "position", target, 0.2)
			else:
				ic.position = target


func _home_slot(id: int) -> int:
	var i := 0
	for ring in Apps.RINGS:
		for x in ring[1]:
			if x == id:
				return i
			i += 1
	return 0


func icon_center(id: int) -> Vector2:
	return Vector2(LOGO / 2.0, UI.STAGE.y - LOGO / 2.0)


func _draw_logo() -> void:
	# 엔트리판 HG 로고(assets/entry/hg_logo.png, 사분원 무지개)
	_logo.draw_texture_rect(preload("res://assets/entry/hg_logo.png"), Rect2(Vector2.ZERO, _logo.size), false)


func _draw_disc() -> void:
	# 엔트리판 런처 판(assets/entry/launcher_disc.png)
	_disc.draw_texture_rect(preload("res://assets/entry/launcher_disc.png"), Rect2(Vector2.ZERO, _disc.size), false)
