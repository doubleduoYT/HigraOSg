extends Control
## 일기 (앱 23, v1.5.0g): 날짜 ◀ ▶, 기분 다섯 가지, 글은 쓰는 대로 저장. 아래는 이 달에 쓴 날 (기분 색 점),
## "한 달 요약"과 ♥ 묻기 (이 달 일기로). 데이터는 Diary.

var date := ""
var mood := 2
var date_label: Label
var moods: HFlowContainer
var edit: TextEdit
var month_box: HFlowContainer
var summary: Label
var _dirty := 0.0


func _ready() -> void:
	date = Cal.today()
	var v := UI.app_root(self, 10, 6)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	v.add_child(top)
	var prev := UI.button("", UI.BUTTON, 14, 12)
	ControlIcon.apply(prev, "left", tr("이전"))
	prev.name = "Prev"
	prev.pressed.connect(func(): set_date(Cal.add_days(date, -1)))
	top.add_child(prev)
	date_label = UI.label("", 16)
	date_label.name = "Date"
	date_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	date_label.custom_minimum_size.x = 120
	top.add_child(date_label)
	var nxt := UI.button("", UI.BUTTON, 14, 12)
	ControlIcon.apply(nxt, "right", tr("다음"))
	nxt.name = "Next"
	nxt.pressed.connect(func(): set_date(Cal.add_days(date, 1)))
	top.add_child(nxt)
	var today := UI.button("오늘", UI.BUTTON, 13, 8)
	today.name = "Today"
	today.pressed.connect(func(): set_date(Cal.today()))
	top.add_child(today)
	moods = HFlowContainer.new()
	moods.name = "Moods"
	moods.add_theme_constant_override("h_separation", 4)
	moods.add_theme_constant_override("v_separation", 4)
	v.add_child(moods)
	for i in Diary.MOODS.size():
		var mb := UI.button(Diary.MOODS[i], UI.BUTTON, 13, 8)
		mb.name = "Mood%d" % i
		mb.pressed.connect(func(): set_mood(i))
		moods.add_child(mb)
	edit = TextEdit.new()
	edit.name = "Text"
	edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	edit.placeholder_text = tr("오늘 있었던 일을 적어요")
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.text_changed.connect(func(): _dirty = 0.6)
	v.add_child(edit)
	month_box = HFlowContainer.new()
	month_box.name = "Month"
	month_box.add_theme_constant_override("h_separation", 3)
	month_box.add_theme_constant_override("v_separation", 3)
	v.add_child(month_box)
	var row := HBoxContainer.new()
	v.add_child(row)
	var sb := UI.button("한 달 요약", UI.BUTTON, 13, 8)
	sb.name = "Summary"
	sb.pressed.connect(show_summary)
	row.add_child(sb)
	summary = UI.label("", 13, UI.DIM)
	summary.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.custom_minimum_size.x = 80
	row.add_child(summary)
	v.add_child(AskBar.make(23, func() -> String:
		return "\n".join(Diary.month(date.left(7)).map(func(e): return "%s %s" % [e.date, e.text]))))
	set_date(date)


func _process(d: float) -> void:
	if _dirty > 0.0:
		_dirty -= d
		if _dirty <= 0.0:
			save()


func save() -> void:
	_dirty = 0.0
	Diary.write(date, mood, edit.text)
	_fill_month()


func set_date(d: String) -> void:
	if _dirty > 0.0:
		save()
	date = d
	var e := Diary.get_entry(d)
	mood = int(e.get("mood", 2))
	edit.text = str(e.get("text", ""))
	date_label.text = d
	summary.text = ""
	_paint_moods()
	_fill_month()


func set_mood(i: int) -> void:
	mood = i
	_paint_moods()
	if edit.text.strip_edges() != "":
		save()


func _paint_moods() -> void:
	for i in moods.get_child_count():
		var b: Button = moods.get_child(i)
		b.add_theme_stylebox_override("normal", UI.box(Diary.MOOD_COLORS[i] if i == mood else UI.BUTTON, 8))


func _fill_month() -> void:
	for c in month_box.get_children():
		month_box.remove_child(c)
		c.queue_free()
	for e in Diary.month(date.left(7)):
		var b := Button.new()
		b.text = str(int(e.date.substr(8)))
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.custom_minimum_size = Vector2(30, 26)
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_stylebox_override("normal", UI.box(Diary.MOOD_COLORS[e.mood], 13, Color.WHITE if e.date == date else Color(0, 0, 0, 0), 2))
		b.tooltip_text = tr(Diary.MOODS[e.mood])
		var d: String = e.date
		b.pressed.connect(func(): set_date(d))
		month_box.add_child(b)


func show_summary() -> String:
	if _dirty > 0.0:
		save()
	summary.text = Diary.month_summary(date.left(7))
	return summary.text


func _exit_tree() -> void:
	if _dirty > 0.0:
		save()
