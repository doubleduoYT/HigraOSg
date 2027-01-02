class_name OSWindow
extends Control
## 떠 있는 창 하나: 둥근 틀(그림자), 제목 표시줄(끌기, 두 번 누르면 최대화, 화면 끝으로 끌면 반쪽에 붙이기),
## 최소화·닫기 단추, 가장자리·모서리로 크기 바꾸기, 내용 칸.
## 엔트리판 WINDOW_SPEC §2–§6과 같은 모양 (title_h 20 → 40, 둥근 반지름 8 → 16).

signal close_requested(win: OSWindow)
signal minimize_requested(win: OSWindow)
signal maximize_requested(win: OSWindow)
## 끌거나 크기를 바꾼 뒤 (창 자리 기억)
signal moved(win: OSWindow)
signal snap_requested(win: OSWindow, side: String)
signal snap_preview(side: String)
signal focus_requested(win: OSWindow)
signal state_changed
signal window_action(win: OSWindow, action: String)   # v1.4.0g ⋯ 메뉴: "top" · "split" · "desk_next" (v1.5.0g "group" · "mini")
const MENU_ACTIONS := ["top", "split", "desk_next", "group", "mini"]

var GRIP := 16.0 if (OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()) else 8.0   # 터치는 가장자리를 넓게 (v1.1.0g)
const SNAP_EDGE := 6.0

var app_id := 0
var content: Control
var float_rect := Rect2()
var maximized := false
var minimized := false
var snapped := ""           # "" · "left" · "right" · 귀퉁이 "tl" "tr" "bl" "br"
var desk := 0               # 가상 데스크톱 번호 (v1.2.0g)
var on_top := false         # 항상 위에 (v1.4.0g)
var _menu: PopupMenu
var active := false
var _drag_from := Vector2.ZERO
var _dragging := false
var _resize := ""           # 끄는 가장자리: "l" "r" "b" "bl" "br"
var _resize_from := Rect2()
var _resize_mouse := Vector2.ZERO
var _title: Label
var _bar_style: StyleBoxFlat
var _frame_style: StyleBoxFlat
var _grips: Array[Control] = []


func setup(id: int, body: Control) -> void:
	app_id = id
	name = "Window%d" % id
	content = body
	mouse_filter = Control.MOUSE_FILTER_STOP

	_glass = Glass.make(UI.RADIUS)
	add_child(_glass)
	var frame := Panel.new()
	frame.name = "Frame"
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame_style = UI.box(_glassy(UI.BODY, 0.8), UI.RADIUS, UI.BORDER, 2)
	_frame_style.shadow_color = Color(0, 0, 0, 0.35)
	_frame_style.shadow_size = 14
	_frame_style.shadow_offset = Vector2(0, 5)
	frame.add_theme_stylebox_override("panel", _frame_style)
	UI.settings_changed.connect(_on_setting)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)

	var bar := Panel.new()
	bar.name = "TitleBar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = UI.TITLE_H
	_bar_style = UI.box(UI.TITLE, UI.RADIUS)
	_bar_style.corner_radius_bottom_left = 0
	_bar_style.corner_radius_bottom_right = 0
	bar.add_theme_stylebox_override("panel", _bar_style)
	bar.gui_input.connect(_on_bar_input)
	add_child(bar)

	_title = Label.new()
	_title.text = Apps.app_name(id)
	if id >= 100:
		_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_title.text = "%s %d" % [tr(Apps.app_name(id)), id / 100 + 1]
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.offset_right = -176
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 24)
	_title.add_theme_color_override("font_color", UI.TEXT)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(_title)

	var close := _button("CloseButton", "close", UI.CLOSE, -44)
	close.pressed.connect(func(): close_requested.emit(self))
	bar.add_child(close)
	var mini := _button("MinButton", "minimize", UI.MIN, -132)
	mini.pressed.connect(func(): minimize_requested.emit(self))
	bar.add_child(mini)
	var zoom := _button("MaxButton", "maximize", UI.TITLE.lightened(0.08), -88)
	zoom.pressed.connect(func(): maximize_requested.emit(self))
	bar.add_child(zoom)
	# ⋯ 창 메뉴 (v1.4.0g)
	var more := _button("MoreButton", "⋯", UI.TITLE.lightened(0.08), -176)
	more.add_theme_color_override("font_color", UI.TEXT)
	more.tooltip_text = tr("창 메뉴")
	more.pressed.connect(open_menu)
	bar.add_child(more)
	_menu = PopupMenu.new()
	_menu.name = "WindowMenu"
	_menu.id_pressed.connect(func(i: int): window_action.emit(self, MENU_ACTIONS[i]))
	add_child(_menu)

	# 창이 내용보다 작으면(세로 모드·좁은 창·긴 번역) 단추가 잘리지 않게 위아래로 스크롤
	var holder := ScrollContainer.new()
	holder.name = "Content"
	holder.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	holder.follow_focus = true
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.offset_top = UI.TITLE_H
	holder.offset_left = 2
	holder.offset_right = -2
	holder.offset_bottom = -2
	holder.clip_contents = true
	add_child(holder)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.add_child(body)

	for g in ["l", "r", "b", "bl", "br"]:
		var c := Control.new()
		c.name = "Grip_" + g
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		match g:
			"l":
				c.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
				c.offset_right = GRIP
				c.offset_top = UI.TITLE_H
				c.mouse_default_cursor_shape = Control.CURSOR_HSIZE
			"r":
				c.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
				c.offset_left = -GRIP
				c.offset_top = UI.TITLE_H
				c.mouse_default_cursor_shape = Control.CURSOR_HSIZE
			"b":
				c.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
				c.offset_top = -GRIP
				c.mouse_default_cursor_shape = Control.CURSOR_VSIZE
			"bl":
				c.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
				c.offset_top = -GRIP * 2
				c.offset_right = GRIP * 2
				c.mouse_default_cursor_shape = Control.CURSOR_BDIAGSIZE
			"br":
				c.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
				c.offset_top = -GRIP * 2
				c.offset_left = -GRIP * 2
				c.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
		c.gui_input.connect(_on_grip_input.bind(g))
		add_child(c)
		_grips.append(c)


func open_menu() -> void:
	_menu.clear()
	_menu.add_check_item(tr("항상 위에 두기"), 0)
	_menu.set_item_checked(0, on_top)
	_menu.add_item(tr("화면 나누기"), 1)
	_menu.add_item(tr("다음 데스크톱으로"), 2)
	if snapped in ["left", "right"]:
		_menu.add_item(tr("이 둘을 묶음으로 저장"), 3)
	if Apps.base(app_id) in [2, 9]:
		_menu.add_item(tr("작은 창으로"), 4)
	var b: Control = get_node("TitleBar/MoreButton")
	_menu.position = Vector2i(b.get_screen_position() + Vector2(0, UI.TITLE_H))
	_menu.popup()


func set_on_top(on: bool) -> void:
	on_top = on
	_title.text = ("◆ " if on else "") + (tr(Apps.app_name(app_id)) if app_id < 100 else "%s %d" % [tr(Apps.app_name(app_id)), app_id / 100 + 1])
	_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED if on or app_id >= 100 else Node.AUTO_TRANSLATE_MODE_INHERIT
	if not on and app_id < 100:
		_title.text = Apps.app_name(app_id)


func _button(node_name: String, label: String, color: Color, x: float) -> Button:
	var b := Button.new()
	b.name = node_name
	if label == "⋯":
		b.text = label
	else:
		b.add_theme_color_override("font_color", UI.text_on(color))
		ControlIcon.apply(b, label, {"close": tr("닫기"), "minimize": tr("최소화"), "maximize": tr("최대화 / 복원")}[label])
	b.focus_mode = Control.FOCUS_NONE
	b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	b.offset_left = x
	b.offset_right = x + 40
	b.offset_top = 0
	b.offset_bottom = UI.TITLE_H
	b.add_theme_font_size_override("font_size", 26)
	for state in ["normal", "hover", "pressed"]:
		var c := color if state == "normal" else (color.lightened(0.15) if state == "hover" else color.darkened(0.15))
		var s := UI.box(c, 12)
		if node_name == "CloseButton":
			s.corner_radius_top_right = UI.RADIUS
		b.add_theme_stylebox_override(state, s)
	return b


## 앞 창이 아니면 제목 표시줄을 어둡게
func _on_setting(k: String) -> void:
	if k == "theme" or k == "glass" or k == "reduce_motion" or k == "":
		_frame_style.bg_color = _glassy(UI.BODY, 0.8)
		_frame_style.border_color = UI.BORDER
		_title.add_theme_color_override("font_color", UI.TEXT)
		set_active(active)


var _glass: Glass


## 유리 효과가 켜져 있으면 판을 조금 비치게
static func _glassy(c: Color, a: float) -> Color:
	return Color(c, minf(c.a, a)) if UI.glass_on() else c


func set_active(on: bool) -> void:
	active = on
	_bar_style.bg_color = _glassy(UI.TITLE if on else UI.TITLE_INACTIVE, 0.72)
	_title.modulate = Color(1, 1, 1, 1.0 if on else 0.6)


## 최대화하면 둥근 모서리·그림자를 없앤다
func set_full_style(full: bool) -> void:
	var r := 0 if full else UI.RADIUS
	_frame_style.set_corner_radius_all(r)
	if _glass:
		_glass.set_radius(r)
	_frame_style.shadow_size = 0 if full else 14
	_bar_style.corner_radius_top_left = r
	_bar_style.corner_radius_top_right = r
	for g in _grips:
		g.visible = not full


func _on_bar_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			_dragging = false
			maximize_requested.emit(self)
		elif event.pressed:
			focus_requested.emit(self)
			_stop_anim()
			_dragging = true
			_drag_from = event.global_position - global_position
			if UI.drag_fade:
				modulate.a = 0.82
		elif _dragging:
			_dragging = false
			modulate.a = 1.0
			snap_preview.emit("")
			moved.emit(self)
			var side := _snap_side(event.global_position)
			if side != "":
				snap_requested.emit(self, side)
	elif event is InputEventMouseMotion and _dragging:
		if maximized or snapped != "":
			# 붙은 창을 끌면 원래 크기로 돌아와 손가락 밑에 온다
			var ratio := _drag_from.x / size.x
			maximized = false
			snapped = ""
			set_full_style(false)
			size = float_rect.size
			_drag_from.x = size.x * ratio
			state_changed.emit()
		position = (event.global_position - _drag_from).clamp(Vector2(-size.x + 80, 0), UI.stage - Vector2(80, UI.TITLE_H))
		float_rect.position = position
		snap_preview.emit(_snap_side(event.global_position))


func _snap_side(p: Vector2) -> String:
	if not UI.snap_windows:
		return ""
	var corner := UI.stage.y * 0.18   # 위·아래 끝 가까이에서 옆 끝에 대면 1/4
	var left := p.x <= SNAP_EDGE
	var right := p.x >= UI.stage.x - SNAP_EDGE
	if (left or right) and p.y <= corner:
		return "tl" if left else "tr"
	if (left or right) and p.y >= UI.stage.y - corner:
		return "bl" if left else "br"
	if p.y <= SNAP_EDGE:
		return "max"
	if left:
		return "left"
	if right:
		return "right"
	return ""


func _on_grip_input(event: InputEvent, g: String) -> void:
	if maximized:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			focus_requested.emit(self)
			_stop_anim()
			_resize = g
			_resize_from = Rect2(position, size)
			_resize_mouse = event.global_position
		else:
			if _resize != "":
				moved.emit(self)
			_resize = ""
	elif event is InputEventMouseMotion and _resize != "":
		var d: Vector2 = event.global_position - _resize_mouse
		var r := _resize_from
		var min_size := Apps.MIN_SIZE
		if _resize.contains("r"):
			r.size.x = maxf(min_size.x, _resize_from.size.x + d.x)
		if _resize.contains("l"):
			var w := maxf(min_size.x, _resize_from.size.x - d.x)
			r.position.x = _resize_from.end.x - w
			r.size.x = w
		if _resize.contains("b"):
			r.size.y = maxf(min_size.y, _resize_from.size.y + d.y)
		r.size = r.size.min(UI.stage)
		position = r.position
		size = r.size
		snapped = ""
		float_rect = r


func _stop_anim() -> void:
	if has_meta("tw"):
		var t: Tween = get_meta("tw")
		if t and t.is_valid():
			t.kill()
	scale = Vector2.ONE
	modulate.a = 1.0
	if has_meta("morph"):
		var m = get_meta("morph")
		if is_instance_valid(m):
			m.queue_free()
		remove_meta("morph")
	if not maximized and snapped == "":
		size = float_rect.size


## 앱 입장 애니메이션: 창 안을 덮은 판 가운데에서 앱 아이콘이 떠올랐다가, 커지며 사라지고 판이 걷혀 앱이 보인다.
func play_splash(delay := 0.0) -> void:
	var cover := Panel.new()
	cover.name = "Splash"
	var st := UI.box(UI.BODY, 0)
	st.corner_radius_bottom_left = UI.RADIUS
	st.corner_radius_bottom_right = UI.RADIUS
	cover.add_theme_stylebox_override("panel", st)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.offset_top = UI.TITLE_H
	cover.offset_left = 2
	cover.offset_right = -2
	cover.offset_bottom = -2
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cover)
	var glow := Panel.new()
	glow.add_theme_stylebox_override("panel", UI.box(Color(UI.ACCENT, 0.18), 60))
	glow.size = Vector2(120, 120)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(glow)
	var ic := TextureRect.new()
	ic.texture = AppIcon.texture_for(app_id)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size = Vector2(72, 72)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(ic)
	var name_l := UI.label(tr(Apps.app_name(app_id)), 16, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(name_l)
	var place := func():
		var c := cover.size / 2.0
		ic.position = c - ic.size / 2.0 - Vector2(0, 10)
		ic.pivot_offset = ic.size / 2.0
		glow.position = c - glow.size / 2.0 - Vector2(0, 10)
		glow.pivot_offset = glow.size / 2.0
		name_l.size = Vector2(cover.size.x, 24)
		name_l.position = Vector2(0, c.y + 34)
	cover.resized.connect(place)
	place.call()
	ic.scale = Vector2.ONE * 0.5
	ic.modulate.a = 0.0
	glow.scale = Vector2.ONE * 0.3
	name_l.modulate.a = 0.0
	var t := create_tween().set_parallel()
	t.set_speed_scale(1.8 if UI.splash_len == "short" else 1.0)   # 짧게: 약 0.6초
	t.tween_property(ic, "scale", Vector2.ONE, 0.32).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(ic, "modulate:a", 1.0, 0.2).set_delay(delay)
	t.tween_property(glow, "scale", Vector2.ONE * 1.15, 0.5).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(name_l, "modulate:a", 1.0, 0.25).set_delay(delay + 0.1)
	var out := delay + 0.55
	t.tween_property(ic, "scale", Vector2.ONE * 1.7, 0.3).set_delay(out).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.tween_property(ic, "modulate:a", 0.0, 0.25).set_delay(out + 0.05)
	t.tween_property(glow, "modulate:a", 0.0, 0.2).set_delay(out)
	t.tween_property(name_l, "modulate:a", 0.0, 0.15).set_delay(out)
	t.tween_property(cover, "modulate:a", 0.0, 0.28).set_delay(out + 0.12)
	t.chain().tween_callback(cover.queue_free)


func title_text() -> String:
	return _title.text
