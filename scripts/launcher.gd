class_name Launcher
extends Control
## HG 로고 사분원 런처 (엔트리판 614). 왼쪽 아래 버튼을 누르면 사분원 메뉴가 커지며 열리고, 길게(0.5초) 누르면
## 열린 앱만 안쪽 고리부터 차례로 놓는 창 전환 메뉴. 아이콘을 누르면 그 앱을 열고 메뉴를 닫는다.
## v1.3.0g: 앱이 고리 밖으로 넘치면 휠·끌기로 스크롤 (바깥 고리가 안으로 들어온다), 위 "앱 찾기" 칸으로 거르기.

const LOGO := 68.0
const DISC := 354.0
const ICON := 54.0

var wm: WindowManager
var is_open := false
var switch_mode := false
var _disc: Control
var _icons := {}
var _press_time := -1.0
var _logo: Control
## 스크롤: 고리 반지름을 이만큼 안으로 당긴다 (0 ~ max_scroll())
var scroll := 0.0
## 아이콘 자리 움직임 (v1.3.0g): 자리가 바뀌면 고리를 따라 부드럽게 옮긴다. {id: [반지름, 각, 보임 0..1]}
var _cur := {}
var _from := {}
var _to := {}
var _move_tw: Tween
var _scroll_tw: Tween
var _scroll_goal := 0.0
var filter := ""
var search: LineEdit
var _drag_from := Vector2.INF
var _dragged := false
const RING_GAP := 64.0
const R_MIN := 112.0
const R_MAX := DISC - 26.0

## 찾기 칸에서 앱이 없을 때 Enter (main이 전체 찾기를 연다)
signal search_requested(text: String)


## 아이콘 길게 누르기 (main이 메뉴를 띄움)
signal menu_requested(id: int, at: Vector2)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc = Control.new()
	_disc.name = "Disc"
	_disc.size = Vector2(DISC, DISC)
	_disc.position = Vector2(0, UI.stage.y - DISC)
	_disc.pivot_offset = Vector2(0, DISC)
	_disc.scale = Vector2.ZERO
	_disc.visible = false
	_disc.mouse_filter = Control.MOUSE_FILTER_STOP
	_disc.draw.connect(_draw_disc)
	_disc.gui_input.connect(_on_disc_input)
	add_child(_disc)
	search = LineEdit.new()
	search.name = "AppSearch"
	search.placeholder_text = tr("앱 찾기")
	search.clear_button_enabled = true
	search.size = Vector2(250, 36)
	search.position = Vector2(10, UI.stage.y - DISC - 46)
	search.visible = false
	search.add_theme_stylebox_override("normal", UI.box(Color(0.08, 0.11, 0.2, 0.92), 18, Color(1, 1, 1, 0.3), 1))
	search.add_theme_stylebox_override("focus", UI.box(Color(0.08, 0.11, 0.2, 0.95), 18, UI.ACCENT, 2))
	search.add_theme_color_override("font_color", UI.ON_DARK)
	search.text_changed.connect(set_filter)
	search.text_submitted.connect(func(_t): open_first())
	search.gui_input.connect(func(e):
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			close_menu()
			accept_event())
	add_child(search)
	for ring in Apps.RINGS:
		for id in ring[1]:
			var ic := AppIcon.new()
			ic.setup(id, ICON, true)
			ic.tapped.connect(_on_icon)
			ic.menu_requested.connect(func(x: int, at: Vector2): menu_requested.emit(x, at))
			ic.band = _icons.size()
			_disc.add_child(ic)
			_icons[id] = ic
	_logo = Control.new()
	_logo.name = "LauncherButton"
	_logo.size = Vector2(LOGO, LOGO)
	_logo.position = Vector2(0, UI.stage.y - LOGO)
	_logo.mouse_filter = Control.MOUSE_FILTER_STOP
	_logo.draw.connect(_draw_logo)
	_logo.gui_input.connect(_on_logo_input)
	add_child(_logo)
	_layout(false)


func _process(_d: float) -> void:
	if _press_time >= 0 and Time.get_ticks_msec() / 1000.0 - _press_time >= UI.long_press_ms / 1000.0:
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
	if not is_open:
		return
	var corner := Vector2(0, UI.stage.y)
	# 메뉴 바깥을 누르면 닫기 (찾기 칸은 빼고)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = event.position
		if p.distance_to(corner) > DISC and not _logo.get_global_rect().has_point(p) and not search.get_global_rect().has_point(p):
			close_menu()
			return
		_drag_from = p if p.distance_to(corner) <= DISC else Vector2.INF
		_dragged = false
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_drag_from = Vector2.INF
	elif event is InputEventMouseMotion and _drag_from != Vector2.INF and max_scroll() > 0:
		# 판 위를 끌면 스크롤: 모서리 쪽으로 끌면 바깥 고리가 들어온다
		var out: Vector2 = (event.position - corner).normalized()
		if event.position.distance_to(_drag_from) > 10:
			_dragged = true
		if _dragged:
			if _scroll_tw and _scroll_tw.is_valid():
				_scroll_tw.kill()
			scroll_by(-event.relative.dot(out))


func _on_disc_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
		scroll_smooth(48.0 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -48.0)
		_disc.accept_event()


## 휠: 목표까지 부드럽게 굴린다
func scroll_smooth(d: float) -> void:
	if not UI.fancy():
		scroll_by(d)
		return
	if not (_scroll_tw and _scroll_tw.is_valid()):
		_scroll_goal = scroll
	_scroll_goal = clampf(_scroll_goal + d, 0.0, max_scroll())
	if _scroll_tw and _scroll_tw.is_valid():
		_scroll_tw.kill()
	_scroll_tw = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_scroll_tw.tween_method(func(v: float): scroll_by(v - scroll), scroll, _scroll_goal, 0.22)


func scroll_by(d: float) -> void:
	var s := clampf(scroll + d, 0.0, max_scroll())
	if not is_equal_approx(s, scroll):
		scroll = s
		if _cur.size() == _icons.size():
			for id in _icons:
				_apply_icon(id, _cur[id])   # 움직이는 중이어도 끊지 않고 스크롤만 반영
		else:
			_place(false)
		_disc.queue_redraw()


## 찾기 칸 글로 거르기 (앱 이름·영어 이름)
func set_filter(t: String) -> void:
	filter = t.strip_edges().to_lower()
	scroll = 0.0
	_layout(switch_mode)
	_disc.queue_redraw()


func matches(id: int) -> bool:
	if filter == "":
		return true
	if TranslationServer.translate(Apps.app_name(id)).to_lower().contains(filter) or Apps.app_name(id).to_lower().contains(filter):
		return true
	for k in Apps.OPEN_NAMES:
		if Apps.OPEN_NAMES[k] == id and k.contains(filter):
			return true
	return false


## Enter: 맞는 앱이 있으면 첫 앱, 없으면 전체 찾기로
func open_first() -> void:
	var ids := _shown_ids()
	if filter != "" and not ids.is_empty():
		_on_icon(ids[0])
	elif filter != "":
		var t := search.text
		close_menu()
		search_requested.emit(t)


func open_menu(switching: bool) -> void:
	switch_mode = switching
	filter = ""
	search.text = ""
	scroll = 0.0
	_layout(switching)
	is_open = true
	_disc.visible = true
	search.visible = not switching
	search.position = Vector2(10, UI.stage.y - DISC - 46)
	_disc.position = Vector2(0, UI.stage.y - DISC)
	move_to_front()
	if not switching and not DisplayServer.is_touchscreen_available():
		search.call_deferred("grab_focus")
	var t := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_disc, "scale", Vector2.ONE, 0.22 if UI.anim_enabled else 0.0)
	if UI.anim_enabled:
		# 아이콘이 안쪽 고리부터 하나씩 튀어나온다
		var k := 0
		for ring in Apps.RINGS:
			for id in ring[1]:
				var ic: AppIcon = _icons[id]
				if not ic.visible:
					continue
				ic.pivot_offset = ic.size / 2.0
				var keep_a := ic.modulate.a
				ic.scale = Vector2.ZERO
				ic.modulate.a = keep_a
				var it := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				it.tween_interval(0.06 + 0.03 * k)
				it.tween_property(ic, "scale", Vector2.ONE, 0.24)
				k += 1
	else:
		for ic in _icons.values():
			ic.scale = Vector2.ONE


func close_menu() -> void:
	is_open = false
	search.visible = false
	search.release_focus()
	var t := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.tween_property(_disc, "scale", Vector2.ZERO, 0.16 if UI.anim_enabled else 0.0)
	t.tween_callback(func(): _disc.visible = is_open)


func _on_icon(id: int) -> void:
	if _dragged:
		_dragged = false
		return   # 끌어서 스크롤한 것은 누른 것이 아님
	UI.request_open.emit(id)   # 메뉴가 열린 채로 열어야 창이 그 아이콘 자리에서 커진다
	close_menu()


## 고리 위 자리. 창 전환이면 열린 앱만, 찾기 글이 있으면 맞는 앱만 안쪽 고리부터 빈칸 없이 놓는다(엔트리판 614 layout).
## 앱이 많으면 바깥 고리(반지름 RING_GAP씩)로 넘치고 스크롤로 들어온다.
func _layout(switching: bool) -> void:
	switch_mode = switching
	_place(true)


func _shown_ids() -> Array:
	var out: Array = []
	for ring in Apps.RINGS:
		for id in ring[1]:
			if (not switch_mode or (wm and wm.is_open(id))) and matches(id):
				out.append(id)
	return out


## 고리 [[반지름, 자리 수], …]: Apps.RINGS 다음은 6자리씩
func _rings(count: int) -> Array:
	var out: Array = []
	var total := 0
	var r := 0.0
	for ring in Apps.RINGS:
		out.append([float(ring[0]), ring[1].size()])
		total += ring[1].size()
		r = float(ring[0])
	while total < count:
		r += RING_GAP
		out.append([r, 6])
		total += 6
	return out


func max_scroll() -> float:
	var n := _shown_ids().size()
	var packed := switch_mode or filter != ""
	var rings := _rings(n if packed else _icons.size())
	var used := 0
	var last := 0.0
	for rg in rings:
		if used >= n and packed:
			break
		last = rg[0]
		used += rg[1]
	return maxf(0.0, last - (R_MAX - 10.0))


func _place(animate: bool) -> void:
	var shown := _shown_ids()
	var packed := switch_mode or filter != ""
	var rings := _rings(_icons.size())
	var slots: Array = []   # [반지름, 각]
	for rg in rings:
		var n: int = rg[1]
		for k in n:
			slots.append([rg[0], deg_to_rad(8.0 + (74.0 * (k + 0.5) / n))])
	var targets := {}
	for id in _icons:
		var i := shown.find(id)
		if i < 0:
			continue
		var sl: Array = slots[i] if packed else slots[_home_slot(id)]
		targets[id] = [float(sl[0]), float(sl[1]), 1.0]
	for id in _icons:
		if not targets.has(id):
			# 걸러져 빠지는 아이콘은 제자리에서 흐려진다
			var c: Array = _cur.get(id, [R_MAX, 0.8, 0.0])
			targets[id] = [c[0], c[1], 0.0]
	if _move_tw and _move_tw.is_valid():
		_move_tw.kill()
	if not (animate and is_open and UI.fancy()):
		_cur = targets
		for id in _icons:
			_apply_icon(id, targets[id])
		return
	_from = {}
	for id in _icons:
		var c: Array = _cur.get(id, targets[id])
		if not _cur.has(id) or float(c[2]) <= 0.01:
			# 새로 보이는 아이콘은 목표 자리에서 커지듯 나타난다
			c = [targets[id][0], targets[id][1], 0.0]
		_from[id] = c
	_to = targets
	_move_tw = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_move_tw.tween_method(_step_icons, 0.0, 1.0, 0.32)


func _step_icons(t: float) -> void:
	for id in _icons:
		if not _from.has(id) or not _to.has(id):
			continue
		var f: Array = _from[id]
		var g: Array = _to[id]
		var st := [lerpf(f[0], g[0], t), lerp_angle(f[1], g[1], t), lerpf(f[2], g[2], t)]
		_cur[id] = st
		_apply_icon(id, st)


## [고리 반지름, 각, 보임]을 실제 자리·투명도로 (스크롤만큼 안쪽으로)
func _apply_icon(id: int, st: Array) -> void:
	var ic: AppIcon = _icons[id]
	var r: float = float(st[0]) - scroll
	var a: float = st[1]
	# 안쪽 로고 근처·판 밖이면 감춤, 가장자리는 흐리게
	var edge := clampf(minf((r - (R_MIN - 20)) / 30.0, ((R_MAX + 20) - r) / 30.0), 0.0, 1.0)
	ic.modulate.a = edge * float(st[2])
	ic.visible = ic.modulate.a > 0.01
	ic.mouse_filter = Control.MOUSE_FILTER_STOP if ic.modulate.a > 0.5 and float(st[2]) > 0.99 else Control.MOUSE_FILTER_IGNORE
	ic.position = Vector2(cos(a), -sin(a)) * r + Vector2(0, DISC) - Vector2(ICON, ICON) / 2.0


func _home_slot(id: int) -> int:
	var i := 0
	for ring in Apps.RINGS:
		for x in ring[1]:
			if x == id:
				return i
			i += 1
	return 0


## 홈 시작 애니메이션: 왼쪽 아래 로고가 모서리에서 커진다
func set_logo_scale(t: float) -> void:
	if _logo:
		_logo.pivot_offset = Vector2(0, LOGO)
		_logo.scale = Vector2.ONE * clampf(t, 0.0, 1.0)


func icon_center(id: int) -> Vector2:
	if is_open and _icons.has(id) and _icons[id].visible:
		return _icons[id].global_position + _icons[id].size / 2.0
	return Vector2(LOGO / 2.0, UI.stage.y - LOGO / 2.0)


func _draw_logo() -> void:
	# 엔트리판 HG 로고(assets/entry/hg_logo.png, 사분원 무지개)
	_logo.draw_texture_rect(preload("res://assets/entry/hg_logo.png"), Rect2(Vector2.ZERO, _logo.size), false)


func _draw_disc() -> void:
	# 엔트리판 런처 판(assets/entry/launcher_disc.png)
	_disc.draw_texture_rect(preload("res://assets/entry/launcher_disc.png"), Rect2(Vector2.ZERO, _disc.size), false)
	# 스크롤할 게 있으면 바깥 가장자리에 막대 (얼마나 내렸는지)
	var m := max_scroll()
	if m > 0:
		var c := Vector2(0, DISC)
		_disc.draw_arc(c, DISC - 8, deg_to_rad(-88), deg_to_rad(-2), 24, Color(1, 1, 1, 0.15), 4, true)
		var f := scroll / m
		var a0 := deg_to_rad(-88 + 66 * f)
		_disc.draw_arc(c, DISC - 8, a0, a0 + deg_to_rad(20), 8, Color(1, 1, 1, 0.7), 4, true)
