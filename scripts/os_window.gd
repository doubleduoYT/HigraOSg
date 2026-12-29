class_name OSWindow
extends Control
## 떠 있는 창 하나: 둥근 틀, 제목 표시줄(끌기, 두 번 누르면 최대화), 최소화·닫기 단추, 내용 칸.
## 엔트리판 WINDOW_SPEC §2–§6과 같은 모양 (title_h 20 → 40, 둥근 반지름 8 → 16).

signal close_requested(win: OSWindow)
signal minimize_requested(win: OSWindow)
signal maximize_requested(win: OSWindow)

var app_id := 0
var content: Control
var float_rect := Rect2()
var maximized := false
var minimized := false
var _drag_from := Vector2.ZERO
var _dragging := false
var _title: Label


func setup(id: int, body: Control) -> void:
	app_id = id
	name = "Window%d" % id
	content = body
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var frame := Panel.new()
	frame.name = "Frame"
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_theme_stylebox_override("panel", UI.box(UI.BODY, UI.RADIUS, UI.BORDER, 2))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)

	var bar := Panel.new()
	bar.name = "TitleBar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = UI.TITLE_H
	var bs := UI.box(UI.TITLE, UI.RADIUS)
	bs.corner_radius_bottom_left = 0
	bs.corner_radius_bottom_right = 0
	bar.add_theme_stylebox_override("panel", bs)
	bar.gui_input.connect(_on_bar_input)
	add_child(bar)

	_title = Label.new()
	_title.text = Apps.app_name(id)
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 24)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(_title)

	var close := _button("CloseButton", "×", UI.CLOSE, -44)
	close.pressed.connect(func(): close_requested.emit(self))
	bar.add_child(close)
	var mini := _button("MinButton", "–", UI.MIN, -88)
	mini.pressed.connect(func(): minimize_requested.emit(self))
	bar.add_child(mini)

	var holder := Control.new()
	holder.name = "Content"
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.offset_top = UI.TITLE_H
	holder.offset_left = 2
	holder.offset_right = -2
	holder.offset_bottom = -2
	holder.clip_contents = true
	add_child(holder)
	body.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(body)


func _button(node_name: String, label: String, color: Color, x: float) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = label
	b.focus_mode = Control.FOCUS_NONE
	b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	b.offset_left = x
	b.offset_right = x + 40
	b.offset_top = 0
	b.offset_bottom = UI.TITLE_H
	b.add_theme_font_size_override("font_size", 26)
	for state in ["normal", "hover", "pressed"]:
		var c := color if state == "normal" else (color.lightened(0.15) if state == "hover" else color.darkened(0.15))
		var s := UI.box(c, 0)
		if node_name == "CloseButton":
			s.corner_radius_top_right = UI.RADIUS
		b.add_theme_stylebox_override(state, s)
	return b


func _on_bar_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			_dragging = false
			maximize_requested.emit(self)
		elif event.pressed and not maximized:
			_dragging = true
			_drag_from = event.global_position - global_position
		elif not event.pressed:
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		position = (event.global_position - _drag_from).clamp(Vector2(-size.x + 80, 0), UI.STAGE - Vector2(80, UI.TITLE_H))
		float_rect.position = position


func title_text() -> String:
	return _title.text
