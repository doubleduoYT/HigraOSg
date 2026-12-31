extends Control
## 날씨 (앱 12, 엔트리판 624): ◀ 도시 ▶ (서울·부산·대구·인천·광주·대전·울산·세종·강원·제주),
## 가운데 오늘 하늘(크게) + 최저/최고, 아래 내일·모레. 못 받으면 "정보 없음" (가짜 날씨를 보이지 않음).

static var city := 0
var city_label: Label
var sky: Label
var temp: Label
var cards: Array[Label] = []


func _ready() -> void:
	var v := UI.app_root(self, 12, 8)
	var top := HBoxContainer.new()
	v.add_child(top)
	var prev := UI.button("◀", UI.BUTTON, 18)
	prev.custom_minimum_size = Vector2(48, 36)
	prev.pressed.connect(func(): set_city(city - 1))
	top.add_child(prev)
	city_label = UI.label("", 22, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	city_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(city_label)
	var nxt := UI.button("▶", UI.BUTTON, 18)
	nxt.custom_minimum_size = Vector2(48, 36)
	nxt.pressed.connect(func(): set_city(city + 1))
	top.add_child(nxt)
	var today := PanelContainer.new()
	today.size_flags_vertical = Control.SIZE_EXPAND_FILL
	today.add_theme_stylebox_override("panel", UI.box(UI.DISPLAY, 14))
	v.add_child(today)
	var tv := VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	today.add_child(tv)
	tv.add_child(UI.label("오늘", 14, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	sky = UI.label("", 34, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	temp = UI.label("", 18, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	tv.add_child(sky)
	tv.add_child(temp)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	for day in ["내일", "모레"]:
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel", UI.box(UI.BUTTON, 12))
		row.add_child(p)
		var l := UI.label("", 15, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		p.add_child(l)
		cards.append(l)
	Weather.updated.connect(func(_c: int): show_city())
	UI.settings_changed.connect(func(k: String): if k == "language": show_city())
	set_city(city)


func set_city(i: int) -> void:
	city = posmod(i, Weather.CITIES.size())
	Weather.fetch(city)
	show_city()


func show_city() -> void:
	city_label.text = tr(Weather.CITIES[city][0])
	var d: Array = Weather.days(city)
	if d.is_empty():
		sky.text = "정보 없음"
		temp.text = "인터넷에 연결되면 보여요"
		for i in 2:
			cards[i].text = "%s\n%s" % [tr(["내일", "모레"][i]), tr("정보 없음")]
		return
	sky.text = d[0].sky
	temp.text = tr("최저 %d° / 최고 %d°") % [d[0].min, d[0].max]
	for i in 2:
		if d.size() > i + 1:
			cards[i].text = "%s\n%s  %d° / %d°" % [tr(["내일", "모레"][i]), tr(d[i + 1].sky), d[i + 1].min, d[i + 1].max]
