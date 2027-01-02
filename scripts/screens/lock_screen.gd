class_name LockScreen
extends Control
## 잠금 화면 (엔트리판 lock 장면): 홈과 같은 바탕화면을 흐리게, 큰 시각·날짜, 아래 고리. 화면 어디서든 고리 반지름만큼 끌면 풀린다(손잡이가 따라 움직임).
## 잠글 때·풀 때 엔트리판 소리. Space·Enter로도 풀림.

signal unlocked
signal locked_now

const WEEK := "일월화수목금토"
const RING_R := 78.0
## 쉬는 동안 고리 크기 (누르면 1로 커짐)
const REST := 0.5
const KNOB := 54.0

var _time: Label
var _date: Label
var _ring: TextureRect
var _knob: TextureRect
var _center := Vector2.ZERO
var _dragging := false
var _ring_tween: Tween
## 지금 고리 가운데 (누른 곳)
var _ring_at := Vector2.ZERO


## 고리·손잡이를 c를 가운데로 (크기는 그대로)
func _place_ring(c: Vector2) -> void:
	_ring_at = c
	_ring.position = c - _ring.size / 2.0
	_knob.position = c - _knob.size / 2.0


func _set_ring_scale(k: float) -> void:
	_ring.scale = Vector2.ONE * k
	_knob.scale = Vector2.ONE * lerpf(0.7, 1.0, (k - REST) / (1.0 - REST))


## 누른 곳으로 옮겨 커지기 (화면 가장자리에서는 고리가 다 보이게 안쪽으로)
func _grow_at(p: Vector2) -> void:
	var m := RING_R + 6
	var c := Vector2(clampf(p.x, m, UI.stage.x - m), clampf(p.y, m, UI.stage.y - m))
	if _ring_tween and _ring_tween.is_valid():
		_ring_tween.kill()
	if not UI.fancy():
		_place_ring(c)
		_set_ring_scale(1.0)
		return
	var from := _ring_at
	_ring_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_ring_tween.tween_method(func(t: float):
		_ring.position = from.lerp(c, t) - _ring.size / 2.0
		_ring_at = from.lerp(c, t)
		if not _dragging or _knob_off == Vector2.ZERO:
			_knob.position = _ring_at - _knob.size / 2.0, 0.0, 1.0, 0.16)
	_ring_tween.tween_method(_set_ring_scale, _ring.scale.x, 1.0, 0.18)
	_ring_at = c


## 놓았는데 안 풀리면: 손잡이가 돌아오고 고리는 제자리로 가서 줄어든다
func _rest_ring() -> void:
	if _ring_tween and _ring_tween.is_valid():
		_ring_tween.kill()
	if not UI.fancy():
		_place_ring(_center)
		_set_ring_scale(REST)
		return
	var from := _ring_at
	_ring_tween = create_tween()
	_ring_tween.tween_property(_knob, "position", from - _knob.size / 2.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ring_tween.tween_interval(0.15)
	_ring_tween.tween_method(func(t: float):
		_place_ring(from.lerp(_center, t)), 0.0, 1.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_ring_tween.parallel().tween_method(_set_ring_scale, 1.0, REST, 0.3)


var _knob_off := Vector2.ZERO
var _bg: TextureRect
var locked := false
var _press := Vector2.ZERO
var toasts: Toasts
var _music: PanelContainer
var _m_title: Label
var _m_play: Button
var _notes: VBoxContainer
var _agenda: Label
var _seen := 0
## PIN·패턴 묻는 판 (밀어서 넘긴 뒤)
var _auth: Control
var _pin: PinPad
var _pattern: PatternPad
var _auth_msg: Label
var fails := 0
var _wait_until := 0
const MAX_FAILS := 5
const WAIT_MS := 30000
var _waiting := false
var _hidden: Array[CanvasItem] = []     # 잠글 때의 알림 수 (그 뒤 온 알림만 보임)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	visible = false
	var night := ColorRect.new()
	night.color = UI.NIGHT
	night.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	night.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(night)
	var bg := TextureRect.new()
	bg.name = "Background"
	_bg = bg
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.06, 0.16, 0.28)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_time = UI.wlabel("", 76, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_center = Vector2(UI.stage.x / 2.0, UI.stage.y - 120)
	var top: float = UI.portrait_pick(90.0, 240.0)
	_time.position = Vector2(0, top)
	_time.size = Vector2(UI.stage.x, 90)
	add_child(_time)
	_date = UI.wlabel("", 22, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_date.position = Vector2(0, top + 96)
	_date.size = Vector2(UI.stage.x, 30)
	add_child(_date)
	_ring = TextureRect.new()
	_ring.texture = preload("res://assets/entry/lock_ring.png")
	_ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ring.size = Vector2(RING_R * 2, RING_R * 2)
	_ring.position = _center - _ring.size / 2.0
	_ring.pivot_offset = _ring.size / 2.0
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ring)
	_knob = TextureRect.new()
	_knob.name = "Knob"
	_knob.texture = preload("res://assets/entry/lock_knob.png")
	_knob.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_knob.size = Vector2(KNOB, KNOB)
	_knob.position = _center - _knob.size / 2.0
	_knob.pivot_offset = _knob.size / 2.0
	_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_knob)
	var hint := UI.wlabel("아무 곳이나 밀어서 잠금 풀기", 15, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	hint.position = Vector2(0, UI.stage.y - 35)
	hint.size = Vector2(UI.stage.x, 24)
	add_child(hint)
	# 음악 (재생한 적 있으면): 제목과 이전·재생·다음
	_music = PanelContainer.new()
	_music.name = "Music"
	var ms := UI.box(Color(0.08, 0.11, 0.19, 0.55), 20, Color(1, 1, 1, 0.18), 1)
	for side in ["left", "right"]:
		ms.set("content_margin_" + side, 14)
	ms.content_margin_top = 6
	ms.content_margin_bottom = 6
	_music.add_theme_stylebox_override("panel", ms)
	_music.size = Vector2(380, 52)
	_music.position = Vector2((UI.stage.x - 380) / 2.0, top + 146)
	var mh := HBoxContainer.new()
	_music.add_child(mh)
	_m_title = UI.wlabel("", 15)
	_m_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_m_title.clip_text = true
	_m_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mh.add_child(_m_title)
	for item in [["prev", Audio.prev], ["play", Audio.toggle], ["next", Audio.next]]:
		var b := UI.button("", Color(1, 1, 1, 0.12), 16, 12)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(40, 36)
		b.add_theme_font_size_override("font_size", 16)
		ControlIcon.apply(b, item[0], {"prev": tr("이전 곡"), "next": tr("다음 곡"), "play": tr("재생")}[item[0]])
		b.pressed.connect(item[1])
		mh.add_child(b)
		if item[0] == "play":
			_m_play = b
	add_child(_music)
	Audio.music_changed.connect(_refresh_music)
	_build_ask()
	# 오늘 일정·할 일 개수 (v1.2.0g, 내용은 잠금을 풀어야)
	_agenda = UI.wlabel("", 15, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_agenda.name = "Agenda"
	_agenda.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	add_child(_agenda)
	# 잠근 뒤 온 알림 (왼쪽 위, 최근 3개)
	_notes = VBoxContainer.new()
	_notes.name = "Notes"
	_notes.position = Vector2(16, 16)
	_notes.custom_minimum_size.x = 270
	_notes.add_theme_constant_override("separation", 6)
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_notes)
	for l in [_time, _date, hint]:
		l.add_theme_color_override("font_shadow_color", Color(0, 0.08, 0.25, 0.55))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 2)
		l.add_theme_constant_override("shadow_outline_size", 6)


func lock(fade := true) -> void:
	locked_now.emit()
	locked = true
	_dragging = false
	# 홈과 같은 바탕화면을 흐리게 (DoubDu 요청)
	_bg.texture = UI.wallpaper_blur()
	_bg.visible = _bg.texture != null
	_knob.modulate.a = 1.0
	# 고리: 가운데에서 원래 크기로 보였다가 작게 줄어 쉰다 (누르면 그 자리로 가서 커짐)
	_place_ring(_center)
	_set_ring_scale(1.0)
	if _ring_tween and _ring_tween.is_valid():
		_ring_tween.kill()
	if UI.fancy():
		_ring_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_ring_tween.tween_interval(0.7)
		_ring_tween.tween_method(_set_ring_scale, 1.0, REST, 0.45)
	else:
		_set_ring_scale(REST)
	apply_clock_style()
	_tick()
	_seen = toasts.history.size() if toasts else 0
	_refresh_music()
	_refresh_notes()
	_refresh_ask()
	_ask_panel.visible = false
	show()
	move_to_front()
	grab_focus()
	_hide_auth()
	if UI.lock_sound:
		Audio.play_file("res://assets/entry/sounds/lock.mp3")
	if UI.anim_enabled and fade:
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.3)
	else:
		modulate.a = 1.0


## 밀어서 넘겼을 때: PIN·패턴이 있으면 묻고, 없으면 바로 풀림
func unlock() -> void:
	if not locked:
		return
	if needs_code():
		_show_auth()
		return
	open_now()


func needs_code() -> bool:
	return UI.lock_mode != "swipe" and UI.lock_hash != ""


## 코드 확인 (잠금 판·시험이 부름). 맞으면 풀림
func try_code(code: String) -> bool:
	if Time.get_ticks_msec() < _wait_until:
		return false
	if UI.check_lock(code):
		fails = 0
		open_now()
		return true
	fails += 1
	UI.buzz(90)
	Audio.sfx("error")
	if fails >= MAX_FAILS:
		fails = 0
		_wait_until = Time.get_ticks_msec() + WAIT_MS
	if _auth:
		_auth_msg.text = tr("틀렸어요") if _wait_until <= Time.get_ticks_msec() else ""
		var box: Control = _auth.get_node_or_null("Box")
		if box == null or box.is_queued_for_deletion():
			return false
		var x := box.position.x
		var t := create_tween()
		for k in [14.0, -12.0, 8.0, -4.0, 0.0]:
			t.tween_property(box, "position:x", x + k, 0.05)
		if _pattern:
			_pattern.show_error()
	return false


func _show_auth() -> void:
	_hide_auth()
	_auth = Control.new()
	_auth.name = "Auth"
	_auth.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_auth.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.1, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_auth.add_child(dim)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	box.size = Vector2(320, UI.stage.y - 40)
	box.position = Vector2((UI.stage.x - 320) / 2.0, 20)
	_auth.add_child(box)
	var title := UI.wlabel("PIN을 입력하세요" if UI.lock_mode == "pin" else "패턴을 그리세요", 18, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(title)
	if UI.lock_mode == "pin":
		_pin = PinPad.new()
		_pin.entered.connect(func(c: String): try_code(c))
		box.add_child(_pin)
	else:
		_pattern = PatternPad.new()
		_pattern.custom_minimum_size = Vector2(240, 240)
		_pattern.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_pattern.entered.connect(func(c: String): try_code(c))
		box.add_child(_pattern)
	_auth_msg = UI.wlabel("", 14, Color("#ff8a8a"), HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_auth_msg)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	var cancel := UI.button("취소", UI.BUTTON, 14, 12)
	cancel.name = "Cancel"
	cancel.custom_minimum_size = Vector2(96, 36)
	cancel.pressed.connect(_cancel_auth)
	row.add_child(cancel)
	var forgot := UI.button("잊었어요", UI.BUTTON, 14, 12)
	forgot.custom_minimum_size = Vector2(96, 36)
	forgot.pressed.connect(func(): _auth_msg.text = tr("PIN·패턴을 잊었으면 HigraOSg 데이터를 지워야 해요 (앱 정보 › 저장공간 또는 브라우저 사이트 데이터)"))
	row.add_child(forgot)
	box.add_child(row)
	# 시계·고리·알림은 숨기고 바탕만 남긴다
	_hidden.clear()
	for c in get_children():
		if c is CanvasItem and c != _bg and not c is ColorRect and c.visible:
			c.visible = false
			_hidden.append(c)
	add_child(_auth)
	if UI.anim_enabled:
		_auth.modulate.a = 0.0
		create_tween().tween_property(_auth, "modulate:a", 1.0, 0.2)


func has_auth() -> bool:
	return _auth != null


func _cancel_auth() -> void:
	_hide_auth()
	_rest_ring()


func _hide_auth() -> void:
	for c in _hidden:
		if is_instance_valid(c):
			c.visible = true
	_hidden.clear()
	if _auth:
		_auth.queue_free()
	_auth = null
	_pin = null
	_pattern = null


func open_now() -> void:
	if not locked:
		return
	locked = false
	UI.buzz(20)
	_ask_panel.visible = false
	_hide_auth()
	if UI.lock_sound:
		Audio.play_file("res://assets/entry/sounds/unlock.mp3")
	var d := 0.35 if UI.anim_enabled else 0.0
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(_ring, "scale", Vector2(1.6, 1.6), d)
	t.tween_property(self, "modulate:a", 0.0, d)
	t.chain().tween_callback(func():
		hide()
		modulate.a = 1.0
		unlocked.emit())


func _process(_d: float) -> void:
	if visible:
		_tick()
		if _auth and _wait_until > Time.get_ticks_msec():
			_auth_msg.text = tr("너무 많이 틀렸어요. %d초 뒤에 다시 해 보세요") % ceili((_wait_until - Time.get_ticks_msec()) / 1000.0)
			_waiting = true
		elif _auth and _waiting:
			_waiting = false
			_auth_msg.text = ""
		if not _dragging and locked:
			_ring.rotation += 0.004


## ---- 잠금 화면에서 HGAI에 짧게 묻기 (시각·날짜·날씨·계산·간단 대화만) ----
var ask_button: Button
var _ask_panel: PanelContainer
var _ask_input: LineEdit
var _ask_answer: Label
var _ai: Control


func _build_ask() -> void:
	ask_button = UI.button("♥ HGAI", Color(0.05, 0.08, 0.18, 0.55), 14, 16)
	ask_button.name = "AskHGAI"
	ask_button.add_theme_color_override("font_color", UI.ON_DARK)
	ask_button.size = Vector2(96, 34)
	ask_button.position = Vector2(16, UI.stage.y - 50)
	ask_button.pressed.connect(toggle_ask)
	add_child(ask_button)
	_ask_panel = PanelContainer.new()
	_ask_panel.name = "AskPanel"
	var st := UI.box(Color(0.08, 0.11, 0.19, 0.85), 20, Color(1, 1, 1, 0.18), 1)
	for side in ["left", "right", "top", "bottom"]:
		st.set("content_margin_" + side, 10)
	_ask_panel.add_theme_stylebox_override("panel", st)
	_ask_panel.size = Vector2(minf(360, UI.stage.x - 32), 96)
	_ask_panel.position = Vector2(16, UI.stage.y - 156)
	_ask_panel.visible = false
	var v := VBoxContainer.new()
	_ask_panel.add_child(v)
	_ask_input = LineEdit.new()
	_ask_input.placeholder_text = tr("HGAI에게 물어보기 (지금 몇 시야?)")
	_ask_input.text_submitted.connect(func(t: String): ask(t))
	v.add_child(_ask_input)
	_ask_answer = UI.wlabel("", 14)
	_ask_answer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_ask_answer)
	add_child(_ask_panel)
	_refresh_ask()


func _refresh_ask() -> void:
	ask_button.visible = UI.lock_hgai
	if not UI.lock_hgai:
		_ask_panel.visible = false


func toggle_ask() -> void:
	_ask_panel.visible = not _ask_panel.visible
	if _ask_panel.visible:
		_ask_answer.text = ""
		_ask_input.call_deferred("grab_focus")


## 묻고 답 (시험에서도 부름)
func ask(q: String) -> String:
	q = q.strip_edges()
	if q == "":
		return ""
	if _ai == null:
		_ai = load("res://scripts/apps/hgai_app.gd").new()
		_ai.safe_mode = true
	var a: String = _ai.answer(q)
	_ask_answer.text = a
	_ask_input.clear()
	return a


## 시계 모양: 0 가운데(기본) · 1 크게 · 2 왼쪽 아래 정렬
func apply_clock_style() -> void:
	var top: float = UI.portrait_pick(90.0, 240.0)
	var big := UI.lock_clock == 1
	var left := UI.lock_clock == 2
	var align := HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_CENTER
	var x := 40.0 if left else 0.0
	_time.add_theme_font_size_override("font_size", 120 if big else (64 if left else 76))
	_time.horizontal_alignment = align
	_date.horizontal_alignment = align
	_agenda.horizontal_alignment = align
	var th := 140.0 if big else 90.0
	if left and not UI.portrait:
		top = UI.stage.y - 340.0
	_time.position = Vector2(x, top - (30.0 if big else 0.0))
	_time.size = Vector2(UI.stage.x - x, th)
	_date.position = Vector2(x + (4.0 if left else 0.0), _time.position.y + th + 6.0)
	_date.size = Vector2(UI.stage.x - x, 30)
	_agenda.position = Vector2(x + (4.0 if left else 0.0), _date.position.y + 30.0)
	_agenda.size = Vector2(UI.stage.x - x, 22)
	_music.position = Vector2(((UI.stage.x - 380) / 2.0) if not left else x, _agenda.position.y + 28.0)
	_refresh_agenda()


func _refresh_agenda() -> void:
	var ev := Cal.events_on(Cal.today()).size()
	var t := Cal.today()
	var td := Todo.open_items().filter(func(x): return x.due != "" and x.due <= t).size()
	_agenda.visible = UI.lock_agenda and (ev > 0 or td > 0)
	var parts: Array = []
	if ev > 0:
		parts.append(tr("오늘 일정 %d개") % ev)
	if td > 0:
		parts.append(tr("할 일 %d개") % td)
	_agenda.text = " · ".join(parts)


func _refresh_music() -> void:
	_music.visible = UI.lock_music and Audio.playing
	_m_title.text = "♪ %s · %s" % [Audio.title(), Audio.artist()]
	ControlIcon.apply(_m_play, "pause" if Audio.playing else "play", tr("일시 정지") if Audio.playing else tr("재생"))


func _refresh_notes() -> void:
	for c in _notes.get_children():
		c.queue_free()
	if not toasts or UI.lock_notes == "off":
		return
	var new: Array = toasts.history.slice(_seen)
	for i in range(new.size() - 1, maxi(-1, new.size() - 4), -1):
		var n: Dictionary = new[i]
		var p := PanelContainer.new()
		var st := UI.box(Color(0.08, 0.11, 0.19, 0.6), 20, Color(1, 1, 1, 0.18), 1)
		for side in ["left", "right", "top", "bottom"]:
			st.set("content_margin_" + side, 8)
		p.add_theme_stylebox_override("panel", st)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var body: String = tr(n.body) if UI.lock_notes == "show" else tr("내용 숨김")
		var l := UI.wlabel("%s · %s\n%s" % [tr(n.title), n.time, body], 13)
		l.custom_minimum_size.x = 254
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p.add_child(l)
		_notes.add_child(p)


func _tick() -> void:
	var t := Time.get_datetime_dict_from_system()
	_time.text = UI.clock_text(t)
	_date.text = I18n.date_text(t)


func _gui_input(event: InputEvent) -> void:
	if not locked or _auth:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# 화면 어디서든 눌러 끌면 손잡이가 그만큼 움직이고, 고리 밖까지 끌면 풀린다
		if event.pressed:
			_dragging = true
			_press = event.position
			_knob_off = Vector2.ZERO
			_grow_at(event.position)
		elif _dragging:
			_dragging = false
			if (event.position - _press).length() >= RING_R:
				unlock()
				if locked:
					_rest_ring()   # PIN·패턴을 물으면 고리는 쉰다
			else:
				_rest_ring()
	elif event is InputEventMouseMotion and _dragging:
		var off: Vector2 = (event.position - _press).limit_length(RING_R + 20)
		_knob_off = off
		_knob.position = _ring_at + off - _knob.size / 2.0
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		unlock()
		accept_event()


func _exit_tree() -> void:
	if _ai:
		_ai.free()
