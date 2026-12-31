extends Control
## 할 일 (앱 19, v1.2.0g): 할 일 더하기(마감일·되풀이), □ 눌러 끝내기, 오늘·모두·끝낸 것 보기.
## 데이터는 가상 파일 ~/todo.txt (Todo). 마감일은 달력에도, HGAI "할 일 더해 줘"로도.

const FILTERS := [["open", "할 일"], ["today", "오늘까지"], ["done", "끝낸 것"]]

var filter := "open"
var list: VBoxContainer
var input: LineEdit
var due_edit: LineEdit
var repeat_pick: OptionButton
var status: Label
var _tabs := {}


func _ready() -> void:
	var v := UI.app_root(self, 10, 6)
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 6)
	top.add_theme_constant_override("v_separation", 4)
	v.add_child(top)
	for f in FILTERS:
		var b := UI.button(f[1], UI.BUTTON, 14, 10)
		b.name = "Tab_" + f[0]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.pressed.connect(set_filter.bind(f[0]))
		top.add_child(b)
		_tabs[f[0]] = b
	var clr := UI.button("끝낸 것 지우기", UI.BUTTON_CLEAR, 13, 10)
	clr.name = "ClearDone"
	clr.pressed.connect(func():
		var n := Todo.clear_done()
		status.text = tr("%d개를 지웠어요") % n)
	top.add_child(clr)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	list = VBoxContainer.new()
	list.name = "List"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	sc.add_child(list)
	status = UI.label("", 13, UI.DIM)
	status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	v.add_child(status)
	var add := HFlowContainer.new()
	add.add_theme_constant_override("h_separation", 4)
	add.add_theme_constant_override("v_separation", 4)
	v.add_child(add)
	input = LineEdit.new()
	input.name = "Text"
	input.placeholder_text = tr("할 일 (예: 내일까지 보고서)")
	input.custom_minimum_size.x = 160
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.text_submitted.connect(func(_t): add_from_input())
	add.add_child(input)
	due_edit = LineEdit.new()
	due_edit.name = "Due"
	due_edit.placeholder_text = tr("마감일")
	due_edit.tooltip_text = tr("2027-01-05 또는 2027-01-05 09:00 (시각을 적으면 그때 알려요)")
	due_edit.custom_minimum_size.x = 104
	due_edit.max_length = 16
	add.add_child(due_edit)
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
	v.add_child(AskBar.make(19, func() -> String: return "\n".join(Todo.open_items().map(func(x): return Todo.describe(x)))))
	refresh()
	UI.fs.changed.connect(refresh)


func on_focus() -> void:
	input.call_deferred("grab_focus")


func set_filter(f: String) -> void:
	filter = f
	refresh()


func shown() -> Array:
	match filter:
		"today":
			var t := Cal.today()
			return Todo.open_items().filter(func(x): return x.due != "" and x.due <= t)
		"done":
			return Todo.all().filter(func(x): return x.done)
	return Todo.open_items()


func refresh() -> void:
	if not is_inside_tree():
		return
	if _tabs.is_empty():
		return
	for f in FILTERS:
		# 색만으로 구분하지 않게 고른 칸 앞에 ● (색약 배려)
		_tabs[f[0]].text = ("● " if f[0] == filter else "") + tr(f[1])
		_tabs[f[0]].add_theme_stylebox_override("normal", UI.box(UI.ACCENT_SOFT if f[0] == filter else UI.BUTTON, 10))
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	var items := shown()
	var t := Cal.today()
	for it in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var chk := UI.button("▣" if it.done else "□", UI.BUTTON, 16, 8)
		chk.name = "Check%d" % it.i
		chk.custom_minimum_size = Vector2(36, 32)
		chk.tooltip_text = tr("끝냈어요") if not it.done else tr("다시 할 일로")
		chk.pressed.connect(toggle.bind(it.i, not it.done))
		row.add_child(chk)
		var l := Label.new()
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.text = Todo.describe(it, t).substr(2)
		l.add_theme_font_size_override("font_size", UI.font_px(15))
		var late: bool = it.due != "" and it.due < t and not it.done
		l.add_theme_color_override("font_color", UI.CLOSE if late else (UI.DIM if it.done else UI.TEXT))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 60
		row.add_child(l)
		var del := UI.button("×", UI.BUTTON_CLEAR, 14, 6)
		del.name = "Del%d" % it.i
		del.custom_minimum_size = Vector2(32, 30)
		del.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		del.pressed.connect(func(): Todo.remove(it.i))
		row.add_child(del)
		list.add_child(row)
	if items.is_empty():
		var e := UI.label({"open": "할 일이 없어요", "today": "오늘까지 할 일이 없어요", "done": "끝낸 것이 없어요"}[filter], 15, UI.DIM)
		list.add_child(e)
	var od := Todo.overdue(t).size()
	status.text = tr("남은 할 일 %d개") % Todo.open_items().size() + ("  · " + tr("지난 것 %d개") % od if od > 0 else "")


func toggle(i: int, on: bool) -> void:
	var it := Todo.set_done(i, on)
	if on and not it.is_empty():
		Audio.sfx("tap")
		if it.repeat != "":
			var d := Cal.parse_date(it.due)
			status.text = tr("다음은 %s") % (tr("%d월 %d일") % [d.month, d.day])


func add_from_input() -> void:
	var text := input.text.strip_edges()
	if text == "":
		return
	var due := due_edit.text.strip_edges()
	var time := ""
	if due.contains(" "):
		time = due.get_slice(" ", 1).strip_edges()
		due = due.get_slice(" ", 0)
		if not Cal._is_time(time):
			status.text = tr("마감일은 2027-01-05처럼 적어 주세요")
			return
	var rep: String = Cal.REPEATS[repeat_pick.selected]
	if due == "":
		# 글에 날짜가 있으면 알아듣기 ("내일까지 보고서")
		var p := Todo.parse_add(text)
		if not p.is_empty() and p.due != "":
			due = p.due
			text = p.text
			time = p.get("time", "")
			if rep == "":
				rep = p.repeat
	if due == "" and rep != "":
		due = Cal.today()
	if due != "" and Cal.parse_date(due).is_empty():
		status.text = tr("마감일은 2027-01-05처럼 적어 주세요")
		return
	if Todo.add(text, due, rep, time).is_empty():
		return
	input.clear()
	due_edit.clear()
	repeat_pick.select(0)
	if filter == "done":
		set_filter("open")
