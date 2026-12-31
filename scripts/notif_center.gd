class_name NotifCenter
extends Control
## 알림 센터 (트레이를 누르면 열림): 빠른 설정 단추, 음악, 지난 알림 목록.
## 바깥을 누르거나 Esc, 다시 트레이를 누르면 닫힌다. 열면 안 읽은 알림 수가 0이 된다.

signal action(name: String)    # switcher · lock

var toasts: Toasts
var is_open := false
var _panel: PanelContainer
var _quick: GridContainer
var _list: VBoxContainer
var _scroll: ScrollContainer
var _outer: ScrollContainer
var _clip: HFlowContainer
var _body: VBoxContainer
var _music: HBoxContainer
var _music_title: Label
var _music_play: Button
var _date: Label
const W := 340.0
const QUICK := [["sound_enabled", "효과음", "♪"], ["anim_enabled", "애니메이션", "★"], ["widgets_enabled", "홈 위젯", "▦"],
	["clock_24h", "24시간 시계", "24"], ["app_splash", "앱 인트로", "▶"], ["hgai_model", "HGAIM", "♥"], ["@language", "언어", "A文"],
	["dnd", "방해 금지", "◑"], ["@switcher", "창 모아 보기", "▤"], ["@fullscreen", "전체 화면", "□"], ["@lock", "잠금", "◐"], ["@settings", "설정", "◆"],
	["@search", "찾기", "◎"], ["haptics", "진동", "≈"], ["@usage", "사용 시간", "▲"], ["@taskman", "작업 관리자", "≡"]]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.25)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	var st := UI.box(Color(0.08, 0.11, 0.19, 0.96), 20, Color(1, 1, 1, 0.18), 1)
	st.shadow_color = Color(0, 0, 0, 0.4)
	st.shadow_size = 12
	for side in ["left", "right", "top", "bottom"]:
		st.set("content_margin_" + side, 14)
	_panel.add_theme_stylebox_override("panel", st)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 화면이 낮으면 판 전체가 위아래로 스크롤된다 (v1.3.0g)
	_outer = ScrollContainer.new()
	_outer.name = "Outer"
	_outer.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_outer)
	_outer.add_child(v)
	_body = v
	var head := HBoxContainer.new()
	var title := UI.wlabel("알림 센터", 18)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_date = UI.wlabel("", 14, UI.ON_DARK_DIM)
	head.add_child(_date)
	v.add_child(head)
	_quick = GridContainer.new()
	_quick.columns = 4
	_quick.add_theme_constant_override("h_separation", 6)
	_quick.add_theme_constant_override("v_separation", 6)
	v.add_child(_quick)
	for q in QUICK:
		var b := Button.new()
		b.name = "Q_" + q[0].trim_prefix("@")
		b.custom_minimum_size = Vector2(74, 46)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 13)
		b.clip_text = true
		b.pressed.connect(_on_quick.bind(q[0]))
		b.set_meta("q", q)
		_quick.add_child(b)
	_music = HBoxContainer.new()
	_music.name = "Music"
	_music_title = UI.wlabel("", 14)
	_music_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_music_title.clip_text = true
	_music_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_music.add_child(_music_title)
	for item in [["◀◀", Audio.prev], ["▶", Audio.toggle], ["▶▶", Audio.next]]:
		var mb := UI.button(item[0], UI.BUTTON, 14, 8)
		mb.custom_minimum_size = Vector2(40, 34)
		mb.pressed.connect(item[1])
		_music.add_child(mb)
		if item[0] == "▶":
			_music_play = mb
	v.add_child(_music)
	# 클립보드 기록 (v1.4.0g): 최근 3개, 누르면 다시 복사
	_clip = HFlowContainer.new()
	_clip.name = "Clip"
	_clip.add_theme_constant_override("h_separation", 4)
	_clip.add_theme_constant_override("v_separation", 4)
	v.add_child(_clip)
	var lh := HBoxContainer.new()
	var lt := UI.wlabel("알림", 15, UI.ON_DARK_DIM)
	lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lh.add_child(lt)
	var clear := UI.button("모두 지우기", UI.BUTTON, 13, 8)
	clear.name = "Clear"
	clear.pressed.connect(func():
		toasts.history.clear()
		_fill())
	lh.add_child(clear)
	v.add_child(lh)
	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.custom_minimum_size = Vector2(0, 150)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	UI.settings_changed.connect(_refresh_quick.unbind(1))
	Audio.music_changed.connect(_refresh_music)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and not _panel.get_global_rect().has_point(e.global_position):
		close()
		accept_event()


func _unhandled_key_input(e: InputEvent) -> void:
	if is_open and e.pressed and e.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func open() -> void:
	if is_open:
		return
	is_open = true
	expanded.clear()
	move_to_front()
	_refresh_quick()
	_refresh_music()
	_refresh_clip()
	_fill()
	_date.text = I18n.date_text(Time.get_datetime_dict_from_system())
	toasts.clear_unread()
	toasts.dismiss_all()
	visible = true
	var target := _fit()
	if UI.anim_enabled:
		_panel.position = target + Vector2(0, 30)
		_panel.modulate.a = 0.0
		modulate.a = 1.0
		var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(_panel, "position", target, 0.25)
		t.tween_property(_panel, "modulate:a", 1.0, 0.2)
	else:
		_panel.position = target
		_panel.modulate.a = 1.0


func close() -> void:
	if not is_open:
		return
	is_open = false
	if UI.anim_enabled:
		var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		t.tween_property(_panel, "position:y", _panel.position.y + 30, 0.18)
		t.tween_property(_panel, "modulate:a", 0.0, 0.18)
		t.chain().tween_callback(hide)
	else:
		hide()


func _on_quick(key: String) -> void:
	match key:
		"@language":
			var langs := I18n.LANGUAGES.map(func(l): return l[0])
			UI.language = langs[(langs.find(UI.language) + 1) % langs.size()]
		"@switcher", "@lock", "@search":
			close()
			action.emit(key.trim_prefix("@"))
		"@usage", "@taskman":
			close()
			UI.request_open.emit(16 if key == "@usage" else 17)
		"@settings":
			close()
			UI.request_open.emit(6)
		"@fullscreen":
			UI.toggle_fullscreen()
		_:
			UI.set(key, not UI.get(key))
	Audio.sfx("tap")


func _refresh_quick() -> void:
	for b: Button in _quick.get_children():
		var q: Array = b.get_meta("q")
		var on: bool = q[0].begins_with("@") or bool(UI.get(q[0]))
		var label: String = tr(q[1])
		if q[0] == "@language":
			for l in I18n.LANGUAGES:
				if l[0] == UI.language:
					label = l[1]
		b.text = "%s\n%s" % [q[2], label]
		# 알림 센터는 테마와 상관없이 어두운 판
		var c: Color = UI.ACCENT.darkened(0.45) if on and not q[0].begins_with("@") else Color(1, 1, 1, 0.1)
		b.add_theme_color_override("font_color", UI.ON_DARK)
		b.add_theme_color_override("font_hover_color", UI.ON_DARK)
		b.add_theme_stylebox_override("normal", UI.box(c, 12))
		b.add_theme_stylebox_override("hover", UI.box(c.lightened(0.1), 12))
		b.add_theme_stylebox_override("pressed", UI.box(c.darkened(0.15), 12))


## 화면 안에 들어오게: 알림 목록 높이를 줄여서 맞추고 위치를 정한다 (v1.3.0g, 음악 줄이 보이면 위가 잘리던 것)
func _fit() -> Vector2:
	var inset := UI.safe_insets()
	var portrait := UI.stage.x < UI.stage.y
	var top := (70.0 if portrait else 10.0) + inset.y
	var bottom := UI.stage.y - (82.0 if not portrait else 90.0) - inset.w
	var avail := bottom - top - 28.0   # 판 안쪽 여백 위아래 14씩
	_scroll.custom_minimum_size.y = 150
	var need := _body.get_combined_minimum_size().y
	if need > avail:
		# 먼저 알림 목록을 줄이고, 그래도 넘치면 판 전체를 스크롤
		_scroll.custom_minimum_size.y = maxf(90.0, 150.0 - (need - avail))
		need = _body.get_combined_minimum_size().y
	_outer.custom_minimum_size.y = minf(need, avail)
	_panel.reset_size()
	_panel.size.x = W
	if portrait:
		return Vector2((UI.stage.x - W) / 2.0, top)
	return Vector2(UI.stage.x - W - 10, maxf(top, bottom - _panel.size.y))


func _refresh_clip() -> void:
	for c in _clip.get_children():
		_clip.remove_child(c)
		c.queue_free()
	_clip.visible = not Clip.history.is_empty()
	if Clip.history.is_empty():
		return
	var l := UI.wlabel("클립보드", 13, UI.ON_DARK_DIM)
	_clip.add_child(l)
	for i in mini(3, Clip.history.size()):
		var t: String = Clip.history[i]
		var b := UI.button(Clip.short(t, 14), UI.BUTTON, 12, 8)
		b.name = "Clip%d" % i
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.tooltip_text = t.left(200)
		b.pressed.connect(func():
			Clip.copy(t)
			toasts.push("클립보드", TranslationServer.translate("복사했어요: %s") % Clip.short(t, 20), 0, {"quiet": true}))
		_clip.add_child(b)


func _refresh_music() -> void:
	# 음악이 멈추면 음악 줄을 숨긴다 (v1.3.0g)
	var was := _music.visible
	_music.visible = Audio.playing
	if is_open and was != _music.visible:
		var t := _fit()
		_panel.position = t
	_music_title.text = "♪ " + Audio.title()
	_music_play.text = "Ⅱ" if Audio.playing else "▶"


func _fill() -> void:
	for c in _list.get_children():
		c.queue_free()
	if toasts.history.is_empty():
		_list.add_child(UI.wlabel("새 알림이 없어요", 14, UI.ON_DARK_DIM))
		return
	# 같은 앱 알림은 묶는다: 가장 새 것 하나와 "+N개", 누르면 펼침
	for g in groups():
		var app: int = g.app
		var items: Array = g.items
		var shown: Array = items if expanded.has(app) else items.slice(0, 1)
		for k in shown.size():
			var n: Dictionary = shown[k]
			var more := "" if k > 0 or items.size() == 1 or expanded.has(app) else "   +%d" % (items.size() - 1)
			var head := (tr(Apps.app_name(app)) + " · ") if app > 0 and k == 0 else ""
			var b := UI.button("%s%s  ·  %s%s\n%s" % [head, tr(n.title), n.time, more, tr(n.body)], Color(1, 1, 1, 0.08), 13, 10)
			b.add_theme_color_override("font_color", UI.ON_DARK)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.clip_text = true
			b.custom_minimum_size = Vector2(W - 40, 48)
			if k > 0:
				b.custom_minimum_size.x -= 16
				b.size_flags_horizontal = Control.SIZE_SHRINK_END
			b.pressed.connect(func():
				if k == 0 and items.size() > 1 and not expanded.has(app):
					expanded[app] = true
					_fill()
					return
				close()
				if app > 0:
					UI.request_open.emit(app))
			_list.add_child(b)


## 펼친 묶음 (앱 번호)
var expanded := {}


## 알림을 앱별로 묶음, 가장 최근 묶음부터: [{app, items(새 것부터)}]
func groups() -> Array:
	var out: Array = []
	var idx := {}
	for i in range(toasts.history.size() - 1, -1, -1):
		var n: Dictionary = toasts.history[i]
		var a: int = n.app
		if not idx.has(a):
			idx[a] = out.size()
			out.append({"app": a, "items": []})
		out[idx[a]].items.append(n)
	return out
