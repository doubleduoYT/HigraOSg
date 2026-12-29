class_name Tray
extends Control
## 트레이 (엔트리판 616): 음악 이전·재생·다음, 시계(오전/오후 또는 24시간)와 날짜.

var _time: Label
var _date: Label
var playing := false
var _play: Button
var _music: Array[Button] = []


func _ready() -> void:
	# 엔트리판 화면에서 잰 자리. 음악 단추는 음악 앱이 열렸을 때만 보인다(616).
	size = Vector2(278, 58)
	position = Vector2(672, 465)
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", UI.box(UI.DOCK, 29))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var x := 18.0
	for label in ["⏮", "⏯", "⏭"]:
		var b := Button.new()
		b.text = {"⏮": "◀◀", "⏯": "▶", "⏭": "▶▶"}[label]
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(x, 9)
		b.visible = false
		_music.append(b)
		b.size = Vector2(40, 40)
		b.add_theme_color_override("font_color", Color("#123a7a"))
		b.add_theme_font_size_override("font_size", 18)
		add_child(b)
		if label == "⏯":
			_play = b
			b.pressed.connect(_toggle)
		x += 40
	_time = _label(Vector2(130, 3), 22)
	_date = _label(Vector2(130, 31), 15)
	_tick()
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	t.timeout.connect(_tick)
	add_child(t)


func _label(at: Vector2, px: int) -> Label:
	var l := Label.new()
	l.position = at
	l.size = Vector2(132, px + 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_size_override("font_size", px)
	add_child(l)
	return l


func show_music(v: bool) -> void:
	for b in _music:
		b.visible = v


func _toggle() -> void:
	playing = not playing
	_play.text = "Ⅱ" if playing else "▶"


func _tick() -> void:
	var t := Time.get_datetime_dict_from_system()
	_time.text = UI.clock_text(t)
	_date.text = "%d월 %d일" % [t.month, t.day]
