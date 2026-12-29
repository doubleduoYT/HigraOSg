class_name HomeWidgets
extends Control
## 홈 위젯 (엔트리판 619): 오른쪽 위 시계(오전/오후 h:mm, M월 D일 요일)와 날씨(서울 하늘, 최저/최고).
## 카드 그림은 엔트리판 build.py가 그린 widget_clock·widget_weather. 모든 창 뒤에 있다.
## 날씨: 엔트리판은 엔트리 날씨 블록을 썼다. Godot에는 그런 블록이 없어서 Open-Meteo(키 없음, 서울 좌표만 보냄)에서
## 오늘 최저·최고·날씨 코드를 받아 엔트리판과 같은 한국어 하늘(맑음·구름조금·흐림·비·눈비·눈)로 바꾼다.

const WEEK := "일월화수목금토"
const CITY := "서울"
const URL := "https://api.open-meteo.com/v1/forecast?latitude=37.5665&longitude=126.978&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=Asia%2FSeoul&forecast_days=1"
const REFRESH := 600.0

var time_label: Label
var date_label: Label
var sky_label: Label
var temp_label: Label
var weather := {}            # {"sky", "min", "max"}, 비면 정보 없음
var _http: HTTPRequest


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 엔트리판 theme.json widgets: clock (150, 88, 150×62), weather (150, 34, 150×40) — 가운데 기준
	var clock := _card(preload("res://assets/icons/widget_clock.png"), UI.entry(150, 88))
	time_label = _text(clock, Vector2(0, 10), 48, UI.TEXT, true)
	date_label = _text(clock, Vector2(0, 76), 20, UI.DIM, true)
	var wcard := _card(preload("res://assets/icons/widget_weather.png"), UI.entry(150, 34))
	sky_label = _text(wcard, Vector2(0, 8), 22, UI.TEXT, true)
	temp_label = _text(wcard, Vector2(0, 42), 20, UI.DIM, false)
	sky_label.text = CITY + " 날씨"
	_tick()
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	t.timeout.connect(_tick)
	add_child(t)
	_http = HTTPRequest.new()
	_http.timeout = 10.0
	_http.request_completed.connect(_on_weather)
	add_child(_http)
	var wt := Timer.new()
	wt.wait_time = REFRESH
	wt.autostart = true
	wt.timeout.connect(fetch_weather)
	add_child(wt)
	fetch_weather()
	visible = UI.widgets_enabled
	UI.widgets_toggled.connect(_on_toggle)


func _card(tex: Texture2D, center: Vector2) -> TextureRect:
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
	date_label.text = "%d월 %d일 %s요일" % [t.month, t.day, WEEK[t.weekday]]
	_show_weather()


func fetch_weather() -> void:
	if _http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		if _http.request(URL) != OK:
			weather = {}


func _on_weather(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	weather = {}
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var data = JSON.parse_string(body.get_string_from_utf8())
		if data is Dictionary and data.has("daily"):
			var d: Dictionary = data["daily"]
			weather = {"sky": sky_from_code(int(d["weather_code"][0])),
				"min": roundi(d["temperature_2m_min"][0]), "max": roundi(d["temperature_2m_max"][0])}
	_show_weather()


func _show_weather() -> void:
	if weather.is_empty():
		sky_label.text = "날씨 정보 없음"
		temp_label.text = "인터넷에 연결되면 보여요"
	else:
		sky_label.text = "%s · %s" % [CITY, weather.sky]
		temp_label.text = "최저 %d° / 최고 %d°" % [weather.min, weather.max]


## WMO 날씨 코드 → 엔트리판 하늘 글
static func sky_from_code(c: int) -> String:
	if c == 0:
		return "맑음"
	if c <= 2:
		return "구름조금"
	if c == 3 or c == 45 or c == 48:
		return "흐림"
	if c in [56, 57, 66, 67]:
		return "눈비"
	if (c >= 71 and c <= 77) or c == 85 or c == 86:
		return "눈"
	return "비"   # 51–65 이슬비·비, 80–82 소나기, 95–99 뇌우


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
