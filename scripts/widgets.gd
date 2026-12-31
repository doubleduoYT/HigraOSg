class_name HomeWidgets
extends Control
## 홈 위젯 (엔트리판 619): 오른쪽 위 시계(오전/오후 h:mm, M월 D일 요일)와 날씨(서울 하늘, 최저/최고).
## 카드 그림은 엔트리판 build.py가 그린 widget_clock·widget_weather. 모든 창 뒤에 있다.
## 날씨: 엔트리판은 엔트리 날씨 블록을 썼다. Godot에는 그런 블록이 없어서 Open-Meteo(키 없음, 서울 좌표만 보냄)에서
## 오늘 최저·최고·날씨 코드를 받아 엔트리판과 같은 한국어 하늘(맑음·구름조금·흐림·비·눈비·눈)로 바꾼다.

const WEEK := "일월화수목금토"
const SEOUL := 0

var time_label: Label
var date_label: Label
var sky_label: Label
var temp_label: Label
## 화면 찍기·시험에서 보기 값을 넣을 때만 씀. 비어 있으면 날씨 서비스 값
var weather := {}
var _glass: Array[Control] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 엔트리판 theme.json widgets: clock (150, 88, 150×62), weather (150, 34, 150×40) — 가운데 기준
	var back := BackBufferCopy.new()
	back.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(back)
	var clock := _card(preload("res://assets/icons/widget_clock.png"), UI.portrait_pick(UI.entry(150, 88), UI.entry(0, 195)))
	time_label = _text(clock, Vector2(0, 10), 48, UI.ON_DARK, true)
	date_label = _text(clock, Vector2(0, 76), 20, UI.ON_DARK_DIM, true)
	var wcard := _card(preload("res://assets/icons/widget_weather.png"), UI.portrait_pick(UI.entry(150, 34), UI.entry(0, 141)))
	sky_label = _text(wcard, Vector2(0, 8), 22, UI.ON_DARK, true)
	temp_label = _text(wcard, Vector2(0, 42), 20, UI.ON_DARK_DIM, false)
	sky_label.text = "서울 날씨"
	_tick()
	_show_weather()
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	t.timeout.connect(_tick)
	add_child(t)
	Weather.updated.connect(_on_weather_updated)
	Weather.fetch(SEOUL)
	visible = UI.widgets_enabled
	UI.widgets_toggled.connect(_on_toggle)


func _card(tex: Texture2D, center: Vector2) -> TextureRect:
	# 카드 뒤 바탕을 흐리게 (반투명 유리, ROADMAP UI 다듬기)
	var glass := ColorRect.new()
	glass.size = tex.get_size() - Vector2(4, 4)
	glass.position = center - glass.size / 2.0
	glass.material = preload("res://scripts/glass.tres")
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glass)
	_glass.append(glass)
	var c := TextureRect.new()
	c.texture = tex
	c.size = tex.get_size()
	c.position = center - c.size / 2.0
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


func _text(parent: Control, at: Vector2, px: int, col: Color, bold: bool) -> Label:
	var l := Label.new()
	l.position = at
	l.size = Vector2(parent.size.x, px + 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	if bold:
		var f := FontVariation.new()
		f.base_font = get_theme_default_font()
		f.variation_embolden = 0.6
		l.add_theme_font_override("font", f)
	parent.add_child(l)
	return l


func _tick() -> void:
	var t := Time.get_datetime_dict_from_system()
	time_label.text = UI.clock_text(t)
	date_label.text = I18n.date_text(t)
	_show_weather()


func _show_weather() -> void:
	var w := weather
	if w.is_empty() and not Weather.days(SEOUL).is_empty():
		w = Weather.days(SEOUL)[0]
	if w.is_empty():
		sky_label.text = "날씨 정보 없음"
		temp_label.text = "인터넷에 연결되면 보여요"
	else:
		sky_label.text = "%s · %s" % [tr("서울"), tr(w.sky)]
		temp_label.text = tr("최저 %d° / 최고 %d°") % [w.min, w.max]


func _on_toggle(on: bool) -> void:
	# 켜고 끌 때 서서히 (엔트리판 8단계 ≈ 0.13초)
	if not UI.anim_enabled:
		visible = on
		modulate.a = 1.0
		return
	if on:
		visible = true
		modulate.a = 0.0
	var t := create_tween()
	t.tween_property(self, "modulate:a", 1.0 if on else 0.0, 0.13)
	if not on:
		t.tween_callback(hide)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and sky_label:
		_show_weather()


func _on_weather_updated(city: int) -> void:
	if city == SEOUL:
		_show_weather()
