extends Control
## 사용 시간 (앱 16, v1.0.0g · Overuse Controller 첫 판): 오늘 앱별 시간과 최근 7일, 앱마다 하루 제한.
## 제한을 넘으면 알림이 오고 그 앱 창이 내려간다 ("5분 더"로 늘릴 수 있음).

const LIMITS := [0, 15, 30, 60, 120]

var total_label: Label
var today_box: VBoxContainer
var week: Control
var limit_box: VBoxContainer
var _last := -1.0
var focus_btn: Button
var focus_len: OptionButton
var focus_label: Label
var focus_box: HFlowContainer
const FOCUS_MIN := [25, 50, 90]


func _ready() -> void:
	var v := UI.app_root(self, 12, 8)
	total_label = UI.label("", 22)
	v.add_child(total_label)
	week = Control.new()
	week.name = "Week"
	week.custom_minimum_size.y = 90
	week.draw.connect(_draw_week)
	v.add_child(week)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(inner)
	inner.add_child(UI.label("오늘 많이 쓴 앱", 15, UI.DIM))
	today_box = VBoxContainer.new()
	inner.add_child(today_box)
	# 집중 모드
	inner.add_child(UI.label("집중 모드", 15, UI.DIM))
	var fr := HFlowContainer.new()
	fr.add_theme_constant_override("h_separation", 6)
	fr.add_theme_constant_override("v_separation", 4)
	inner.add_child(fr)
	focus_len = OptionButton.new()
	focus_len.name = "FocusLen"
	for m in FOCUS_MIN:
		focus_len.add_item(tr("%d분") % m)
	fr.add_child(focus_len)
	focus_btn = UI.button("시작", UI.BUTTON_OP, 14, 10)
	focus_btn.name = "Focus"
	focus_btn.pressed.connect(toggle_focus)
	fr.add_child(focus_btn)
	focus_label = UI.label("", 13, UI.DIM)
	fr.add_child(focus_label)
	var fd := UI.label("집중하는 동안 고른 앱만 열리고 알림은 조용해요", 13, UI.DIM)
	fd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fd.custom_minimum_size.x = 100
	inner.add_child(fd)
	focus_box = HFlowContainer.new()
	focus_box.add_theme_constant_override("h_separation", 4)
	focus_box.add_theme_constant_override("v_separation", 4)
	inner.add_child(focus_box)
	_fill_focus_apps()
	var br := HBoxContainer.new()
	var bl := UI.label("쉬는 시간 알림", 15)
	bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bl.clip_text = true
	bl.custom_minimum_size.x = 60
	br.add_child(bl)
	var bo := OptionButton.new()
	bo.name = "Break"
	for m in [0, 30, 60]:
		bo.add_item(tr("끔") if m == 0 else tr("%d분마다") % m)
	bo.select([0, 30, 60].find(UI.break_every_min))
	bo.item_selected.connect(func(i: int): UI.break_every_min = [0, 30, 60][i])
	br.add_child(bo)
	inner.add_child(br)
	Usage.focus_changed.connect(func(_on): _focus_ui())
	_focus_ui()
	inner.add_child(UI.label("하루 제한", 15, UI.DIM))
	limit_box = VBoxContainer.new()
	inner.add_child(limit_box)
	_fill_limits()
	refresh()


func _process(_d: float) -> void:
	if Engine.get_process_frames() % 60 == 0:
		refresh()
		if Usage.focusing():
			_focus_ui()


func toggle_focus() -> void:
	if Usage.focusing():
		Usage.stop_focus()
	else:
		Usage.start_focus(FOCUS_MIN[focus_len.selected])


func _focus_ui() -> void:
	if not is_instance_valid(focus_btn):
		return
	var on := Usage.focusing()
	focus_btn.text = tr("끝내기") if on else tr("시작")
	focus_len.disabled = on
	focus_label.text = (tr("%s 남음") % Usage.fmt(Usage.focus_left_sec())) if on else ""


func _fill_focus_apps() -> void:
	for c in focus_box.get_children():
		focus_box.remove_child(c)
		c.queue_free()
	for id in Apps.LIST:
		if id in Usage.ALWAYS:
			continue
		var on: bool = UI.focus_apps.has(id)
		var b := UI.button(("● " if on else "○ ") + tr(Apps.app_name(id)), UI.SWITCH_ON if on else UI.SWITCH_OFF, 13, 10)
		b.name = "FocusApp_%d" % id
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.pressed.connect(func():
			var a: Array = UI.focus_apps.duplicate()
			if a.has(id):
				a.erase(id)
			else:
				a.append(id)
			UI.focus_apps = a
			_fill_focus_apps())
		focus_box.add_child(b)


func refresh() -> void:
	var tot := Usage.total()
	if absf(tot - _last) < 1.0 and today_box.get_child_count() > 0:
		return
	_last = tot
	total_label.text = tr("오늘 %s") % Usage.fmt(tot)
	for c in today_box.get_children():
		c.queue_free()
	var rank := Usage.ranking()
	if rank.is_empty():
		today_box.add_child(UI.label("아직 쓴 앱이 없어요", 14, UI.DIM))
	var top := float(rank[0][1]) if not rank.is_empty() else 1.0
	for r in rank.slice(0, 8):
		if not Apps.LIST.has(int(r[0])):
			continue
		var row := HBoxContainer.new()
		var n := UI.label(Apps.app_name(int(r[0])), 15)
		n.custom_minimum_size.x = 90
		n.clip_text = true
		row.add_child(n)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = top
		bar.value = r[1]
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(40, 10)
		bar.add_theme_stylebox_override("background", UI.box(UI.DISPLAY, 5))
		bar.add_theme_stylebox_override("fill", UI.box(UI.ACCENT, 5))
		row.add_child(bar)
		var t := UI.label(Usage.fmt(r[1]), 13, UI.DIM)
		t.custom_minimum_size.x = 70
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(t)
		today_box.add_child(row)
	week.queue_redraw()


func _draw_week() -> void:
	var days := Usage.last_days()
	var mx := 60.0
	for d in days:
		mx = maxf(mx, Usage.total(d))
	var w := week.size.x / days.size()
	var font := ThemeDB.fallback_font if week.get_theme_default_font() == null else week.get_theme_default_font()
	for i in days.size():
		var h := (week.size.y - 22) * Usage.total(days[i]) / mx
		var x := i * w + w * 0.2
		var c := UI.ACCENT if i == days.size() - 1 else Color(UI.ACCENT, 0.45)
		week.draw_rect(Rect2(x, week.size.y - 18 - h, w * 0.6, maxf(h, 2)), c)
		var dd := Cal.parse_date(days[i])
		if not dd.is_empty():
			week.draw_string(font, Vector2(i * w, week.size.y - 2), str(dd.day), HORIZONTAL_ALIGNMENT_CENTER, w, 12, UI.DIM)


func _fill_limits() -> void:
	for id in Apps.LIST:
		if id in [6, 7, 16]:
			continue
		var row := HBoxContainer.new()
		var n := UI.label(Apps.app_name(id), 15)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.clip_text = true
		n.custom_minimum_size.x = 60
		row.add_child(n)
		var o := OptionButton.new()
		o.name = "Limit_%d" % id
		for m in LIMITS:
			o.add_item(tr("제한 없음") if m == 0 else tr("%d분") % m)
		var cur := int(UI.usage_limits.get(str(id), 0))
		o.select(maxi(0, LIMITS.find(cur)))
		o.item_selected.connect(set_limit.bind(id))
		row.add_child(o)
		limit_box.add_child(row)


func set_limit(i: int, id: int) -> void:
	var d: Dictionary = UI.usage_limits.duplicate()
	if LIMITS[i] == 0:
		d.erase(str(id))
	else:
		d[str(id)] = LIMITS[i]
	UI.usage_limits = d
