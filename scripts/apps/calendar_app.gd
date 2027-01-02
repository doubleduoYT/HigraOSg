extends Control
## 달력 (앱 15, v1.0.0g): 월 보기, 날짜 행사, 내 일정(가상 파일 ~/calendar.txt). 시각을 넣은 일정은 그때 알림이 온다.

var year := 2026
var month := 1
var selected := ""
var title: Label
var grid: GridContainer
var day_title: Label
var list: VBoxContainer
var time_edit: LineEdit
var text_edit: LineEdit
var repeat_pick: OptionButton
var view_btn: Button
var week_box: VBoxContainer
var week_mode := false


func _ready() -> void:
	var t := Cal.parse_date(Cal.today())
	year = t.year
	month = t.month
	selected = Cal.today()
	var v := UI.app_root(self, 10, 6)
	var top := HBoxContainer.new()
	v.add_child(top)
	var prev := UI.button("", UI.BUTTON, 16, 12)
	ControlIcon.apply(prev, "left", tr("이전"))
	prev.name = "Prev"
	prev.pressed.connect(shift_month.bind(-1))
	top.add_child(prev)
	title = UI.label("", 18, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.custom_minimum_size.x = 20
	top.add_child(title)
	var today_b := UI.button("오늘", UI.BUTTON, 14, 10)
	today_b.name = "Today"
	today_b.pressed.connect(go_today)
	top.add_child(today_b)
	view_btn = UI.button("주", UI.BUTTON, 14, 10)
	view_btn.name = "View"
	view_btn.tooltip_text = tr("주 보기 / 달 보기")
	view_btn.pressed.connect(toggle_view)
	top.add_child(view_btn)
	var next := UI.button("", UI.BUTTON, 16, 12)
	ControlIcon.apply(next, "right", tr("다음"))
	next.name = "Next"
	next.pressed.connect(shift_month.bind(1))
	top.add_child(next)
	grid = GridContainer.new()
	grid.name = "Grid"
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	v.add_child(grid)
	week_box = VBoxContainer.new()
	week_box.name = "Week"
	week_box.visible = false
	v.add_child(week_box)
	day_title = UI.label("", 15, UI.DIM)
	day_title.clip_text = true
	day_title.custom_minimum_size.x = 20
	v.add_child(day_title)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.custom_minimum_size.y = 40
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	var add := HFlowContainer.new()   # 좁은 세로 창에서는 두 줄로
	add.add_theme_constant_override("h_separation", 4)
	add.add_theme_constant_override("v_separation", 4)
	v.add_child(add)
	time_edit = LineEdit.new()
	time_edit.name = "Time"
	time_edit.placeholder_text = "18:00"
	time_edit.custom_minimum_size.x = 64
	time_edit.max_length = 5
	add.add_child(time_edit)
	text_edit = LineEdit.new()
	text_edit.name = "Text"
	text_edit.placeholder_text = tr("일정 (시각은 비워도 돼요)")
	text_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_edit.custom_minimum_size.x = 150
	text_edit.text_submitted.connect(func(_t): add_from_input())
	add.add_child(text_edit)
	repeat_pick = OptionButton.new()
	repeat_pick.name = "Repeat"
	for r in Cal.REPEATS:
		repeat_pick.add_item(Cal.repeat_name(r))
	repeat_pick.tooltip_text = tr("되풀이")
	add.add_child(repeat_pick)
	var ab := UI.button("더하기", UI.BUTTON_OP, 14, 10)
	ab.name = "Add"
	ab.pressed.connect(add_from_input)
	add.add_child(ab)
	refresh()
	UI.fs.changed.connect(refresh)


func toggle_view() -> void:
	week_mode = not week_mode
	refresh()


func shift_month(n: int) -> void:
	if week_mode:
		var d := Cal.add_days(selected, 7 * n)
		var p := Cal.parse_date(d)
		year = p.year
		month = p.month
		selected = d
		refresh()
		return
	month += n
	while month < 1:
		month += 12
		year -= 1
	while month > 12:
		month -= 12
		year += 1
	refresh()


func go_today() -> void:
	var t := Cal.parse_date(Cal.today())
	year = t.year
	month = t.month
	selected = Cal.today()
	refresh()


func select(date: String) -> void:
	selected = date
	refresh()


func refresh() -> void:
	if not is_inside_tree():
		return
	title.text = tr("%d년 %d월") % [year, month]
	view_btn.text = tr("달") if week_mode else tr("주")
	grid.visible = not week_mode
	week_box.visible = week_mode
	var evs := Cal.all_events()
	var todos := Todo.all()
	if week_mode:
		_fill_week(evs, todos)
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	for i in 7:
		var h := UI.label(tr(Cal.WEEK[i]), 13, Color("#ff7a7a") if i == 0 else UI.DIM, HORIZONTAL_ALIGNMENT_CENTER)
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(h)
	var first := Cal.first_weekday(year, month)
	for i in first:
		grid.add_child(Control.new())
	var today := Cal.today()
	for d in range(1, Cal.days_in(year, month) + 1):
		var date := Cal.key(year, month, d)
		var color := UI.BUTTON_OP if date == selected else (UI.BUTTON if date == today else UI.DISPLAY)
		var label := str(d) + ("•" if not Cal.events_on(date, evs).is_empty() or Cal.holiday(date) != "" or not Todo.due_on(date, todos).is_empty() else "")
		var b := UI.button(label, color, 14, 2)
		b.name = "Day%d" % d
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(28, 28)
		if (first + d - 1) % 7 == 0 and date != selected:
			b.add_theme_color_override("font_color", Color("#ff7a7a"))
		b.pressed.connect(select.bind(date))
		grid.add_child(b)
	_fill_day()


## 고른 날이 든 주 (일요일부터 7일)
func _fill_week(evs: Array, todos: Array = []) -> void:
	for c in week_box.get_children():
		week_box.remove_child(c)
		c.queue_free()
	var d := Cal.parse_date(selected)
	var u := Time.get_unix_time_from_datetime_dict({"year": d.year, "month": d.month, "day": d.day, "hour": 12})
	var wd := int(Time.get_datetime_dict_from_unix_time(u).weekday)
	var start := Cal.add_days(selected, -wd)
	for i in 7:
		var date := Cal.add_days(start, i)
		var p := Cal.parse_date(date)
		var ev := Cal.events_on(date, evs)
		var h := Cal.holiday(date)
		var parts: Array = ev.map(func(e): return Cal.describe(e))
		if h != "":
			parts.push_front(tr(h))
		for it in Todo.due_on(date, todos):
			parts.append("□ " + str(it.text))
		var b := Button.new()
		b.name = "WeekDay%d" % i
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.clip_text = true
		b.custom_minimum_size = Vector2(60, 30)
		b.text = "%s %d/%d  %s" % [tr(Cal.WEEK[i]), p.month, p.day, ", ".join(parts) if not parts.is_empty() else "·"]
		b.add_theme_font_size_override("font_size", UI.font_px(14))
		var col := UI.BUTTON_OP if date == selected else (UI.BUTTON if date == Cal.today() else UI.DISPLAY)
		b.add_theme_stylebox_override("normal", UI.box(col, 8))
		b.add_theme_stylebox_override("hover", UI.box(col.lightened(0.1), 8))
		b.add_theme_color_override("font_color", UI.text_on(col))
		b.add_theme_color_override("font_hover_color", UI.text_on(col))
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(select.bind(date))
		week_box.add_child(b)


func _fill_day() -> void:
	for c in list.get_children():
		c.queue_free()
	var d := Cal.parse_date(selected)
	day_title.text = tr("%d월 %d일") % [d.month, d.day] if not d.is_empty() else selected
	var h := Cal.holiday(selected)
	if h != "":
		list.add_child(UI.label("◆ " + tr(h), 15, UI.ACCENT))
	var ev := Cal.events_on(selected)
	var todos := Todo.due_on(selected)
	if ev.is_empty() and h == "" and todos.is_empty():
		list.add_child(UI.label("일정 없음", 14, UI.DIM))
	for e in ev:
		var row := HBoxContainer.new()
		var l := UI.label(Cal.describe(e), 15)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 60
		row.add_child(l)
		var x := UI.button("×", UI.BUTTON_CLEAR, 14, 8)
		x.custom_minimum_size = Vector2(32, 30)
		x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		x.tooltip_text = tr("일정 지우기")
		var n: int = e.line
		x.pressed.connect(func(): Cal.remove_line(n))
		row.add_child(x)
		list.add_child(row)
	# 할 일 마감 (□ 누르면 끝냄)
	for it in todos:
		var b := UI.button("□ " + str(it.text), UI.DISPLAY, 15, 8)
		b.name = "Todo%d" % it.i
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text = tr("할 일 — 누르면 끝냈어요")
		var i: int = it.i
		b.pressed.connect(func(): Todo.set_done(i, true))
		list.add_child(b)


func add_from_input() -> String:
	var t := time_edit.text.strip_edges()
	if t.length() == 4 and t.is_valid_int():
		t = t.substr(0, 2) + ":" + t.substr(2)
	var line := Cal.add(selected, t, text_edit.text, Cal.REPEATS[repeat_pick.selected])
	if line == "":
		UI.notify.emit("달력", "시각은 18:00처럼, 일정은 글로 적어요" if text_edit.text.strip_edges() != "" else "일정을 적어 주세요", 15)
		return ""
	time_edit.text = ""
	text_edit.text = ""
	repeat_pick.select(0)
	Audio.sfx("tap")
	return line
