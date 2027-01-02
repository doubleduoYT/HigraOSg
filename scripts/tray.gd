class_name Tray
extends Control
## 트레이 (엔트리판 616): 음악 이전·재생·다음, 시계(오전/오후 또는 24시간)와 날짜, 안 읽은 알림 수.
## 음악 단추는 음악 앱이 열렸거나 음악이 재생 중일 때 미끄러져 나온다.

var _time: Label
var _date: Label
var _play: Button
var _music: Array[Button] = []
var _badge: Label
var _music_shown := false
var _last_time := ""
var _bg: Panel
signal tapped


func _ready() -> void:
	size = Vector2(278, 58)
	position = UI.portrait_pick(Vector2(672, 465), Vector2(UI.stage.x - 288, UI.stage.y - 148))
	clip_contents = false
	var bg := Panel.new()
	_bg = bg
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.settings_changed.connect(_on_setting)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var x := 18.0
	for item in [["◀◀", Audio.prev, "Prev"], ["▶", Audio.toggle, "Play"], ["▶▶", Audio.next, "Next"]]:
		var b := Button.new()
		b.name = item[2]
		b.text = item[0]
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(x, 9)
		b.size = Vector2(40, 40)
		b.modulate.a = 0.0
		b.visible = false
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(item[1])
		add_child(b)
		_music.append(b)
		if item[2] == "Play":
			_play = b
		x += 40
	_time = _label(Vector2(130, 3), 22)
	_date = _label(Vector2(130, 31), 15)
	_badge = Label.new()
	_badge.name = "Badge"
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge.add_theme_font_size_override("font_size", 13)
	_badge.add_theme_stylebox_override("normal", UI.box(UI.CLOSE, 11))
	_badge.size = Vector2(22, 22)
	_badge.position = Vector2(size.x - 16, -8)
	_badge.visible = false
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.add_theme_color_override("font_color", UI.text_on(UI.CLOSE))
	add_child(_badge)
	_on_setting("theme")
	Audio.music_changed.connect(_on_music)
	_tick()
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	t.timeout.connect(_tick)
	add_child(t)


## 시계 쪽을 누르면 알림 센터
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and e.position.x > 124:
		tapped.emit()
		accept_event()


func _label(at: Vector2, px: int) -> Label:
	var l := Label.new()
	l.position = at
	l.size = Vector2(132, px + 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_size_override("font_size", px)
	add_child(l)
	return l


func _on_setting(k: String) -> void:
	if k == "theme":
		# 반투명 판은 글자와 같은 색의 바탕화면에서 대비가 가장 낮다.
		var ink := UI.text_on(UI.DOCK)
		var backdrop := Color.WHITE if ink == Color.WHITE else Color.BLACK
		var panel := UI.DOCK
		while panel.a < 1.0 and UI.text_on(backdrop.blend(panel)) != ink:
			panel.a = minf(1.0, panel.a + 0.02)
		_bg.add_theme_stylebox_override("panel", UI.box(panel, 29))
		for l in [_time, _date]:
			l.add_theme_color_override("font_color", ink)
		for b in _music:
			for state in ["normal", "hover", "pressed", "hover_pressed"]:
				b.add_theme_stylebox_override(state, UI.box(Color(backdrop.inverted(), 0.08 if state != "normal" else 0.0), 20))
				b.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", ink)


var _app_open := false


## 음악 단추: 음악 앱이 열려 있거나 재생 중일 때만 (멈추면 숨김, v1.3.0g)
func show_music(app_open: bool) -> void:
	_app_open = app_open
	var v := app_open or Audio.playing
	if v == _music_shown:
		return
	_music_shown = v
	for i in _music.size():
		var b := _music[i]
		if not UI.anim_enabled:
			b.visible = v
			b.modulate.a = 1.0 if v else 0.0
			continue
		b.visible = true
		var t := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var base_x := 18.0 + 40 * i
		if v:
			b.position.x = base_x + 30
		t.tween_interval(0.04 * i)
		t.tween_property(b, "position:x", base_x, 0.22)
		t.parallel().tween_property(b, "modulate:a", 1.0 if v else 0.0, 0.18)
		if not v:
			t.tween_callback(b.hide)


func music_visible() -> bool:
	return _music_shown


func _on_music() -> void:
	_play.text = "Ⅱ" if Audio.playing else "▶"
	show_music(_app_open)


func set_unread(n: int) -> void:
	_badge.visible = n > 0
	_badge.text = str(mini(n, 9)) + ("+" if n > 9 else "")


func _tick() -> void:
	var t := Time.get_datetime_dict_from_system()
	var s := UI.clock_text(t)
	if s != _last_time:
		if _last_time != "" and UI.anim_enabled:
			# 분이 바뀌면 살짝 위로 밀며 바뀜
			_time.modulate.a = 0.0
			_time.position.y = 11
			var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(_time, "position:y", 3.0, 0.3)
			tw.tween_property(_time, "modulate:a", 1.0, 0.3)
		_last_time = s
		_time.text = s
	_date.text = I18n.date_text(t, false)
