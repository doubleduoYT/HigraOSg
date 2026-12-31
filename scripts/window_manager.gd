class_name WindowManager
extends Control
## 창 관리자 (엔트리판 windowManager, WINDOW_SPEC §5). 창 열기·앞으로·최소화·되돌리기·최대화·닫기와 애니메이션,
## Godot판에서 더한 것: 누른 아이콘 자리에서 커지며 열리고 그 자리로 줄며 닫힘, 반쪽 붙이기, 창 돌려 보기(Ctrl+Tab).
## 엔트리판에서 층 올리기·창 세대·잠금이 하던 일은 Godot 노드 순서와 트윈이 한다.

signal opened(id: int)
signal closed(id: int)
signal changed                     # 열림·최소화·최대화·앞 창이 바뀜 (독 표시점, 독 숨기기)

const OPEN_TIME := 0.38
const CLOSE_TIME := 0.26
const MOVE_TIME := 0.24
const SNAP_H := 456.0              # 반쪽 붙인 창은 독·트레이 위까지

var windows := {}                  # id → OSWindow
## 가상 데스크톱 (v1.2.0g): 창마다 desk 번호, 지금 데스크톱의 창만 보인다
const DESKS := 3
var desk := 0
signal desk_changed(i: int)
var active := 0
## 아이콘 자리 (main이 독·런처 위치를 알려 줌): 열기·닫기·최소화가 이곳에서 시작하고 끝난다
var icon_position: Callable = func(_id: int) -> Vector2: return Vector2(UI.stage.x / 2.0, UI.stage.y - 20)
var _preview: Panel
## 화면 나누기 (v1.4.0g): 왼쪽(세로는 위) 창이 차지하는 몫, 가운데 막대로 바꾼다
var split_ratio := 0.5
signal mini_requested(kind: String)   # v1.5.0g 작은 창
var divider: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview = Panel.new()
	_preview.name = "SnapPreview"
	var ps := UI.box(Color(1, 1, 1, 0.14), UI.RADIUS, Color(1, 1, 1, 0.5), 2)
	_preview.add_theme_stylebox_override("panel", ps)
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.visible = false
	add_child(_preview)
	divider = Control.new()
	divider.name = "SplitDivider"
	divider.mouse_filter = Control.MOUSE_FILTER_STOP
	divider.visible = false
	divider.draw.connect(func():
		var bs := Vector2(4, 44) if not UI.portrait else Vector2(44, 4)
		divider.draw_rect(Rect2(divider.size / 2.0 - bs / 2.0, bs), Color(1, 1, 1, 0.85)))
	divider.gui_input.connect(_on_divider_input)
	add_child(divider)
	changed.connect(_update_divider)


func _input(event: InputEvent) -> void:
	# 창의 어디든 누르면 앞으로 (엔트리판 `창 앞으로`)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in range(get_child_count() - 1, -1, -1):
			var w := get_child(i) as OSWindow
			if w and w.visible and not w.minimized and windows.has(w.app_id) and w.get_global_rect().has_point(event.position):
				if active != w.app_id:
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


func _tween(w: OSWindow = null) -> Tween:
	# 창마다 트윈은 하나: 새 움직임이 앞 움직임(열기 애니메이션 등)을 끊는다
	if w and w.has_meta("tw"):
		var old: Tween = w.get_meta("tw")
		if old and old.is_valid():
			old.kill()
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if w:
		w.set_meta("tw", t)
	return t


func _settle(w: OSWindow) -> void:
	# 끊긴 열기·되돌리기 애니메이션이 남긴 배율·투명도·모양을 바로잡는다
	w.scale = Vector2.ONE
	w.modulate.a = 1.0
	_drop_morph(w)


func open(id: int) -> void:
	if windows.has(id):
		var w: OSWindow = windows[id]
		if w.desk != desk:
			switch_desk(w.desk)
		if w.minimized:
			_restore(w)
		focus(id)
		return
	var win := OSWindow.new()
	win.desk = desk
	win.setup(id, Apps.make_content(id))
	win.float_rect = remembered_rect(id)
	win.position = win.float_rect.position
	win.size = win.float_rect.size
	win.close_requested.connect(func(x: OSWindow): close(x.app_id))
	win.minimize_requested.connect(func(x: OSWindow): minimize(x.app_id))
	win.maximize_requested.connect(func(x: OSWindow): toggle_maximize(x.app_id))
	win.snap_requested.connect(func(x: OSWindow, side: String): snap(x.app_id, side))
	win.snap_preview.connect(_show_preview)
	win.focus_requested.connect(func(x: OSWindow): focus(x.app_id))
	win.state_changed.connect(func(): changed.emit())
	win.moved.connect(remember)
	win.window_action.connect(_on_window_action)
	add_child(win)
	windows[id] = win
	Audio.sfx("open")
	focus(id)
	if UI.anim_enabled:
		# 누른 아이콘이 커지며 그대로 창이 된다
		_grow_from_icon(win, win.float_rect)
		if should_splash(Apps.base(id)):
			win.play_splash(OPEN_TIME * 0.6)   # 창이 된 뒤 앱 앞에서 입장 애니메이션
		_splashed[Apps.base(id)] = true
	opened.emit(id)
	changed.emit()


var _splashed := {}


## 같은 앱 창을 하나 더 (셸·메모). 새 창 번호를 돌려준다 (여러 창이 안 되는 앱은 그냥 열기)
func open_new(id: int) -> int:
	id = Apps.base(id)
	if not id in Apps.MULTI or not windows.has(id):
		open(id)
		return id
	var k := 1
	while windows.has(id + 100 * k):
		k += 1
	if k > 8:
		return 0
	var key := id + 100 * k
	open(key)
	var w: OSWindow = windows[key]
	w.float_rect.position += Vector2(28, 28) * k
	w.position = w.float_rect.position
	return key


## 앱 인트로를 보일지: 애니메이션·앱 인트로가 켜져 있고, "처음 열 때만"이면 이번 실행에서 처음일 때
func should_splash(id: int) -> bool:
	return UI.anim_enabled and UI.app_splash and not (UI.splash_first_only and _splashed.has(id))


func focus(id: int) -> void:
	if not windows.has(id):
		return
	var w: OSWindow = windows[id]
	move_child(w, -1)
	_raise_on_top()
	move_child(divider, -1)
	move_child(_preview, -1)
	active = id
	for x in windows.values():
		x.set_active(x == w)
	if w.content and w.content.has_method("on_focus"):
		w.content.on_focus()
	changed.emit()


func close(id: int) -> void:
	if not windows.has(id):
		return
	var w: OSWindow = windows[id]
	remember(w)
	windows.erase(id)
	Audio.sfx("close")
	if active == id:
		active = _top_id()
		if active:
			focus(active)
	closed.emit(id)
	changed.emit()
	if UI.anim_enabled and not w.minimized:
		_shrink_to_icon(w, CLOSE_TIME, w.queue_free)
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
	Audio.sfx("minimize")
	if active == id:
		active = _top_id()
		if active:
			focus(active)
	changed.emit()
	if UI.anim_enabled:
		_shrink_to_icon(w, MOVE_TIME + 0.04, _hide_if_minimized.bind(w))
	else:
		w.hide()


## 데스크톱 바꾸기: 그 데스크톱의 창만 보이고 맨 위 창이 앞으로
func switch_desk(i: int) -> void:
	i = posmod(i, DESKS)
	if i == desk:
		return
	desk = i
	for w: OSWindow in windows.values():
		w.visible = w.desk == desk and not w.minimized
	active = _top_id()
	for x: OSWindow in windows.values():
		x.set_active(x.app_id == active)
	desk_changed.emit(desk)
	changed.emit()


## 창을 다른 데스크톱으로 보내기
func move_to_desk(id: int, i: int) -> void:
	if not windows.has(id):
		return
	var w: OSWindow = windows[id]
	w.desk = posmod(i, DESKS)
	w.visible = w.desk == desk and not w.minimized
	if w.desk != desk and active == id:
		active = _top_id()
		if active:
			focus(active)
	changed.emit()


## 그 데스크톱에 있는 창 번호들
func on_desk(i: int) -> Array:
	return windows.keys().filter(func(k): return windows[k].desk == i)


func _target_rect(w: OSWindow) -> Rect2:
	if w.maximized:
		return Rect2(Vector2.ZERO, UI.stage)
	if w.snapped != "":
		return snap_rect(w.snapped)
	return w.float_rect


## 붙인 창 자리: 가로 화면은 왼쪽·오른쪽 반, 세로 화면은 위·아래 반 (독 위까지)
func snap_rect(side: String) -> Rect2:
	if side == "max":
		return Rect2(Vector2.ZERO, UI.stage)
	var avail := UI.stage.y - (UI.STAGE.y - SNAP_H)
	if side.length() == 2:
		# 네 귀퉁이 (v1.2.0g): tl·tr·bl·br = 화면 1/4
		var half := Vector2(UI.stage.x / 2.0, avail / 2.0)
		return Rect2(Vector2(0.0 if side[1] == "l" else half.x, 0.0 if side[0] == "t" else half.y), half)
	if UI.portrait:
		var h := avail * split_ratio
		return Rect2(Vector2(0, 0), Vector2(UI.stage.x, h)) if side == "left" else Rect2(Vector2(0, h), Vector2(UI.stage.x, avail - h))
	var w := UI.stage.x * split_ratio
	return Rect2(Vector2.ZERO, Vector2(w, avail)) if side == "left" else Rect2(Vector2(w, 0), Vector2(UI.stage.x - w, avail))


## ---- 앱마다 마지막 창 자리·크기 기억 (가로·세로 따로, user://windows.cfg) ----
const RECTS_PATH := "user://windows.cfg"
var _rects := {}
var _rects_loaded := false


func _rect_key(id: int) -> String:
	return "%d_%s" % [id, "p" if UI.portrait else "l"]


func remember(w: OSWindow) -> void:
	if w.maximized or w.snapped != "" or w.float_rect.size == Vector2.ZERO:
		return
	_load_rects()
	_rects[_rect_key(w.app_id)] = w.float_rect
	if UI.persist:
		var c := ConfigFile.new()
		for k in _rects:
			c.set_value("rects", k, _rects[k])
		c.save(RECTS_PATH)


func remembered_rect(id: int) -> Rect2:
	_load_rects()
	var r = _rects.get(_rect_key(id))
	if r is Rect2:
		# 화면 안에 제목 줄이 보이게, 너무 크면 줄임
		r.size = r.size.clamp(Apps.MIN_SIZE, UI.stage)
		r.position = r.position.clamp(Vector2(-r.size.x + 80, 0), UI.stage - Vector2(80, UI.TITLE_H))
		return r
	return Apps.float_rect(id)


func _load_rects() -> void:
	if _rects_loaded:
		return
	_rects_loaded = true
	if not UI.persist:
		return
	var c := ConfigFile.new()
	if c.load(RECTS_PATH) == OK and c.has_section("rects"):
		for k in c.get_section_keys("rects"):
			_rects[k] = c.get_value("rects", k)


func forget_rects() -> void:
	_rects.clear()
	if FileAccess.file_exists(RECTS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RECTS_PATH))


func _restore(w: OSWindow) -> void:
	w.minimized = false
	var rect := _target_rect(w)
	w.show()
	w.size = rect.size
	w.position = rect.position
	w.scale = Vector2.ONE
	if UI.anim_enabled:
		_grow_from_icon(w, rect)
	else:
		w.modulate.a = 1.0
	changed.emit()


## 아이콘 → 창: 아이콘 모양(WindowMorph)이 창 자리까지 커지며 창이 되고, 끝 무렵 진짜 창이 그 위로 나타난다
func _grow_from_icon(w: OSWindow, rect: Rect2) -> void:
	var m := WindowMorph.new()
	m.setup(w.app_id, icon_position.call(Apps.base(w.app_id)), rect)
	add_child(m)
	move_child(m, w.get_index())          # 창 바로 아래 (창이 나타나며 덮는다)
	w.modulate.a = 0.0
	var t := _tween(w)
	t.tween_method(m.set_t, 0.0, 1.0, OPEN_TIME).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.tween_property(w, "modulate:a", 1.0, OPEN_TIME * 0.35).set_delay(OPEN_TIME * 0.55)
	t.tween_property(m, "modulate:a", 0.0, OPEN_TIME * 0.3).set_delay(OPEN_TIME * 0.7)
	t.chain().tween_callback(m.queue_free)
	w.set_meta("morph", m)


## 창 → 아이콘: 창이 금세 사라지며 같은 모양이 아이콘 자리로 줄어 아이콘이 된다
func _shrink_to_icon(w: OSWindow, time: float, done: Callable) -> void:
	_drop_morph(w)
	var m := WindowMorph.new()
	m.setup(w.app_id, icon_position.call(Apps.base(w.app_id)), Rect2(w.position, w.size))
	m.set_t(1.0)
	add_child(m)
	move_child(m, w.get_index() + 1)      # 창 바로 위
	var t := _tween(w)
	t.tween_property(w, "modulate:a", 0.0, time * 0.3)
	t.tween_method(m.set_t, 1.0, 0.0, time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	t.chain().tween_callback(m.queue_free)
	t.tween_callback(done)


func _drop_morph(w: OSWindow) -> void:
	if w.has_meta("morph"):
		var m = w.get_meta("morph")
		if is_instance_valid(m):
			m.queue_free()
		w.remove_meta("morph")


func _move_to(w: OSWindow, rect: Rect2) -> void:
	w.set_full_style(w.maximized)
	_tween(w).kill()
	_settle(w)
	if UI.anim_enabled:
		var t := _tween(w)
		t.tween_property(w, "position", rect.position, MOVE_TIME)
		t.tween_property(w, "size", rect.size, MOVE_TIME)
	else:
		w.position = rect.position
		w.size = rect.size


func toggle_maximize(id: int) -> void:
	if not windows.has(id):
		return
	var w: OSWindow = windows[id]
	w.maximized = not w.maximized
	if not w.maximized:
		w.snapped = ""
	focus(id)
	_move_to(w, _target_rect(w))
	changed.emit()


## 화면 끝으로 끌어 놓기: "left"·"right" 반쪽, "max" 최대화
func snap(id: int, side: String) -> void:
	if not windows.has(id):
		return
	var w: OSWindow = windows[id]
	if side == "max":
		w.maximized = true
	else:
		w.maximized = false
		w.snapped = side
	focus(id)
	_move_to(w, _target_rect(w))
	changed.emit()


## ---- v1.4.0g: 항상 위 · 화면 나누기 · 창 메뉴 ----
func _on_window_action(w: OSWindow, action: String) -> void:
	match action:
		"top":
			set_on_top(w.app_id, not w.on_top)
		"split":
			split(w.app_id)
		"desk_next":
			move_to_desk(w.app_id, w.desk + 1)
		"group":
			if save_group() >= 0:
				UI.notify_ex.emit("창", "묶음으로 저장했어요. 명령 막대(Ctrl+/)에서 열 수 있어요", 0, {"quiet": true})
		"mini":
			mini_requested.emit("music" if Apps.base(w.app_id) == 2 else "clock")


func set_on_top(id: int, on: bool) -> void:
	if not windows.has(id):
		return
	windows[id].set_on_top(on)
	focus(id)
	changed.emit()


## 항상 위 창들을 맨 앞으로 (앞 창이 바뀔 때마다)
func _raise_on_top() -> void:
	for w: OSWindow in windows.values():
		if w.on_top:
			move_child(w, -1)


## 이 창은 왼쪽(위), 그 아래 맨 앞 창은 오른쪽(아래)으로. 짝 창 번호 (없으면 0)
func split(id: int) -> int:
	if not windows.has(id):
		return 0
	split_ratio = 0.5
	var partner := 0
	for i in range(get_child_count() - 1, -1, -1):
		var x := get_child(i) as OSWindow
		if x and x.app_id != id and windows.has(x.app_id) and not x.minimized and x.desk == desk:
			partner = x.app_id
			break
	snap(id, "left")
	if partner:
		snap(partner, "right")
		focus(id)
	return partner


## ---- v1.5.0g: 창 묶음 ----
## 지금 나눈 두 창을 묶음으로 저장. 그 번호 (없으면 -1)
func save_group() -> int:
	var pair := split_pair()
	if pair.is_empty():
		return -1
	var apps := [Apps.base(pair[0]), Apps.base(pair[1])]
	var gs: Array = UI.window_groups.duplicate(true)
	gs = gs.filter(func(g): return g.apps != apps)
	gs.append({"apps": apps, "ratio": split_ratio})
	if gs.size() > 6:
		gs = gs.slice(gs.size() - 6)
	UI.window_groups = gs
	return UI.window_groups.size() - 1


static func group_name(g: Dictionary) -> String:
	var t := TranslationServer
	return t.translate(Apps.app_name(g.apps[0])) + " + " + t.translate(Apps.app_name(g.apps[1]))


## 묶음 열기: 두 앱을 열어 나란히
func open_group(i: int) -> bool:
	if i < 0 or i >= UI.window_groups.size():
		return false
	var g: Dictionary = UI.window_groups[i]
	for a in g.apps:
		open(a)
	if not windows.has(g.apps[0]) or not windows.has(g.apps[1]):
		return false
	split_ratio = g.ratio
	snap(g.apps[0], "left")
	snap(g.apps[1], "right")
	focus(g.apps[0])
	return true


func remove_group(i: int) -> void:
	var gs: Array = UI.window_groups.duplicate(true)
	if i >= 0 and i < gs.size():
		gs.remove_at(i)
		UI.window_groups = gs


## 왼쪽·오른쪽으로 붙은 창이 둘 다 보이면 [왼, 오] (아니면 빈 배열)
func split_pair() -> Array:
	var l := 0
	var r := 0
	for w: OSWindow in windows.values():
		if w.desk != desk or w.minimized or w.maximized:
			continue
		if w.snapped == "left":
			l = w.app_id
		elif w.snapped == "right":
			r = w.app_id
	return [l, r] if l and r else []


func _update_divider() -> void:
	if divider == null:
		return
	var pair := split_pair()
	divider.visible = not pair.is_empty()
	if not divider.visible:
		return
	var avail := UI.stage.y - (UI.STAGE.y - SNAP_H)
	if UI.portrait:
		divider.position = Vector2(0, avail * split_ratio - 12)
		divider.size = Vector2(UI.stage.x, 24)
		divider.mouse_default_cursor_shape = Control.CURSOR_VSIZE
	else:
		divider.position = Vector2(UI.stage.x * split_ratio - 12, 0)
		divider.size = Vector2(24, avail)
		divider.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	move_child(divider, -1)
	divider.queue_redraw()


func _on_divider_input(e: InputEvent) -> void:
	var drag: bool = (e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT) or e is InputEventScreenDrag
	if drag:
		var avail := UI.stage.y - (UI.STAGE.y - SNAP_H)
		var p: Vector2 = divider.position + e.position
		set_split_ratio(p.y / avail if UI.portrait else p.x / UI.stage.x)


## 막대를 끌 때: 두 창 크기를 바로 바꾼다
func set_split_ratio(k: float) -> void:
	split_ratio = clampf(k, 0.25, 0.75)
	for id in split_pair():
		var w: OSWindow = windows[id]
		var r := snap_rect(w.snapped)
		_tween(w).kill()
		w.position = r.position
		w.size = r.size
	_update_divider()


func _show_preview(side: String) -> void:
	if side == "":
		_preview.visible = false
		return
	var r := snap_rect(side)
	_preview.position = r.position + Vector2(6, 6)
	_preview.size = r.size - Vector2(12, 12)
	_preview.visible = true
	move_child(_preview, -1)


## Ctrl+Tab: 다음 창 (최소화된 창도 되돌려 앞으로)
func cycle() -> void:
	var ids: Array = on_desk(desk)
	if ids.is_empty():
		return
	ids.sort()
	var i := ids.find(active)
	var next: int = ids[(i + 1) % ids.size()]
	open(next)


func _hide_if_minimized(w: OSWindow) -> void:
	if is_instance_valid(w) and w.minimized:
		w.hide()


func _top_id() -> int:
	for i in range(get_child_count() - 1, -1, -1):
		var w := get_child(i) as OSWindow
		if w and windows.has(w.app_id) and not w.minimized and w.desk == desk:
			return w.app_id
	return 0
