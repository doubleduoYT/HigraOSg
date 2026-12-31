extends Control
## 시계 (앱 9, 엔트리판 618): 지금 시각(오전/오후 h:mm:ss)·날짜, 스톱워치(시작/정지·초기화), 타이머(+1분·+10초·시작/취소).
## 스톱워치·타이머는 창을 닫아도 계속 간다(타이머는 UI에, 끝나면 알림 "타이머 / 시간이 다 됐어요").

const WEEK := "일월화수목금토"
static var sw_start_ms := 0       # 스톱워치: 달리는 중이면 시작 시각
static var sw_acc_ms := 0         # 멈춘 동안 쌓인 시간
static var timer_set_s := 0       # 타이머에 맞춘 초 (시작 전)

var now_label: Label
var date_label: Label
var sw_label: Label
var sw_btn: Button
var timer_label: Label
var timer_btn: Button
## 알람 (v1.4.0g)
var alarm_list: VBoxContainer
var alarm_time: LineEdit
var alarm_repeat: OptionButton


func _ready() -> void:
	var v := UI.app_root(self, 12, 4)
	now_label = UI.label("", 34, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	date_label = UI.label("", 16, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(now_label)
	v.add_child(date_label)
	v.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	# 스톱워치
	var a := _section(row, "스톱워치")
	sw_label = UI.label("00:00.0", 28, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	a.add_child(sw_label)
	var ab := HBoxContainer.new()
	ab.add_theme_constant_override("separation", 4)
	a.add_child(ab)
	sw_btn = _btn(ab, "시작", UI.SWITCH_ON, _sw_toggle)
	_btn(ab, "초기화", UI.BUTTON, _sw_reset)
	# 타이머
	var t := _section(row, "타이머")
	timer_label = UI.label("00:00", 28, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	t.add_child(timer_label)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 4)
	t.add_child(tb)
	_btn(tb, "+1분", UI.BUTTON, func(): _timer_add(60))
	_btn(tb, "+10초", UI.BUTTON, func(): _timer_add(10))
	timer_btn = _btn(tb, "시작", UI.SWITCH_ON, _timer_toggle)
	# 알람
	var al := PanelContainer.new()
	al.name = "Alarms"
	al.add_theme_stylebox_override("panel", UI.box(UI.DISPLAY, 12))
	v.add_child(al)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 4)
	al.add_child(av)
	var ah := HBoxContainer.new()
	ah.add_theme_constant_override("separation", 4)
	av.add_child(ah)
	var at := UI.label("알람", 14, UI.DIM)
	at.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ah.add_child(at)
	alarm_time = LineEdit.new()
	alarm_time.name = "AlarmTime"
	alarm_time.placeholder_text = "07:00"
	alarm_time.max_length = 5
	alarm_time.custom_minimum_size.x = 64
	alarm_time.text_submitted.connect(func(_t): add_alarm_from_input())
	ah.add_child(alarm_time)
	alarm_repeat = OptionButton.new()
	alarm_repeat.name = "AlarmRepeat"
	for r in Alarm.REPEATS:
		alarm_repeat.add_item(Alarm.repeat_name(r))
	ah.add_child(alarm_repeat)
	var ab2 := UI.button("+", UI.BUTTON_OP, 15, 8)
	ab2.name = "AddAlarm"
	ab2.custom_minimum_size = Vector2(34, 30)
	ab2.pressed.connect(add_alarm_from_input)
	ah.add_child(ab2)
	var asc := ScrollContainer.new()
	asc.custom_minimum_size.y = 64
	asc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	av.add_child(asc)
	alarm_list = VBoxContainer.new()
	alarm_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	asc.add_child(alarm_list)
	refresh_alarms()
	UI.settings_changed.connect(func(k: String):
		if k in ["alarms", ""]:
			refresh_alarms())
	_tick()


## "7:30", "07:30", "730" → "07:30"
static func norm_time(s: String) -> String:
	s = s.strip_edges().replace(" ", "")
	if s.is_valid_int() and s.length() in [3, 4]:
		s = s.substr(0, s.length() - 2) + ":" + s.substr(s.length() - 2)
	var p := s.split(":")
	if p.size() != 2 or not p[0].is_valid_int() or not p[1].is_valid_int():
		return ""
	var h := int(p[0])
	var m := int(p[1])
	if h < 0 or h > 23 or m < 0 or m > 59:
		return ""
	return "%02d:%02d" % [h, m]


func add_alarm_from_input() -> void:
	var t := norm_time(alarm_time.text)
	if t == "":
		alarm_time.placeholder_text = "07:00"
		alarm_time.clear()
		return
	Alarm.add(t, "", Alarm.REPEATS[alarm_repeat.selected])
	alarm_time.clear()


func refresh_alarms() -> void:
	if alarm_list == null:
		return
	for c in alarm_list.get_children():
		alarm_list.remove_child(c)
		c.queue_free()
	var l: Array = UI.alarms
	for i in l.size():
		var a: Dictionary = l[i]
		var row := HBoxContainer.new()
		row.name = "Alarm%d" % i
		row.add_theme_constant_override("separation", 6)
		var on := CheckButton.new()
		on.name = "On"
		on.button_pressed = a.get("on", true)
		on.toggled.connect(func(b: bool): Alarm.set_on(i, b))
		row.add_child(on)
		var lb := UI.label(Alarm.describe(a), 15, UI.TEXT if a.get("on", true) else UI.DIM)
		lb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.clip_text = true
		lb.custom_minimum_size.x = 40
		row.add_child(lb)
		var del := UI.button("×", UI.BUTTON_CLEAR, 13, 6)
		del.name = "Del"
		del.custom_minimum_size = Vector2(28, 26)
		del.pressed.connect(func(): Alarm.remove(i))
		row.add_child(del)
		alarm_list.add_child(row)
	if l.is_empty():
		alarm_list.add_child(UI.label("맞춘 알람이 없어요", 13, UI.DIM))


func _section(parent: Control, title: String) -> VBoxContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", UI.box(UI.DISPLAY, 12))
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	v.add_child(UI.label(title, 14, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	return v


func _btn(parent: Control, text: String, col: Color, cb: Callable) -> Button:
	var b := UI.button(text, col, 14)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 32)
	b.clip_text = true
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _process(_d: float) -> void:
	_tick()


func _tick() -> void:
	var t := Time.get_datetime_dict_from_system()
	now_label.text = UI.clock_text(t, true)
	date_label.text = I18n.date_text(t, true, true)
	var ms := stopwatch_ms()
	sw_label.text = "%02d:%02d.%d" % [ms / 60000, (ms / 1000) % 60, (ms / 100) % 10]
	sw_btn.text = "정지" if sw_start_ms > 0 else "시작"
	var left := timer_left_s()
	timer_label.text = "%02d:%02d" % [left / 60, left % 60]
	timer_btn.text = "취소" if UI.timer_end_ms > 0 else "시작"


static func stopwatch_ms() -> int:
	return sw_acc_ms + (Time.get_ticks_msec() - sw_start_ms if sw_start_ms > 0 else 0)


static func timer_left_s() -> int:
	if UI.timer_end_ms > 0:
		return ceili(maxf(0, UI.timer_end_ms - Time.get_ticks_msec()) / 1000.0)
	return timer_set_s


func _sw_toggle() -> void:
	Audio.sfx("tap")
	if sw_start_ms > 0:
		sw_acc_ms = stopwatch_ms()
		sw_start_ms = 0
	else:
		sw_start_ms = Time.get_ticks_msec()


func _sw_reset() -> void:
	Audio.sfx("tap")
	sw_acc_ms = 0
	sw_start_ms = Time.get_ticks_msec() if sw_start_ms > 0 else 0


func _timer_add(s: int) -> void:
	Audio.sfx("tap")
	if UI.timer_end_ms > 0:
		UI.timer_end_ms += s * 1000
	else:
		timer_set_s = mini(timer_set_s + s, 99 * 60 + 59)


func _timer_toggle() -> void:
	Audio.sfx("tap")
	if UI.timer_end_ms > 0:
		timer_set_s = 0
		UI.timer_end_ms = 0
	elif timer_set_s > 0:
		UI.timer_end_ms = Time.get_ticks_msec() + timer_set_s * 1000
		timer_set_s = 0
