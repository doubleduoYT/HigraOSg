extends Control
## 연락처 (앱 22, v1.5.0g): 가상 연락처와 내가 더한 사람. 누르면 자세히 (전화·문자·지우기),
## 아래에서 이름·번호·생일(MM-DD)·메모로 더한다. 생일은 달력에 매년 일정으로 들어간다. 데이터는 Contacts.

var find: LineEdit
var list: VBoxContainer
var detail: VBoxContainer
var name_edit: LineEdit
var number_edit: LineEdit
var birthday_edit: LineEdit
var memo_edit: LineEdit
var open_key := ""


func _ready() -> void:
	var v := UI.app_root(self, 10, 6)
	find = LineEdit.new()
	find.name = "Find"
	find.placeholder_text = tr("이름·번호 찾기")
	find.text_changed.connect(func(_t): refresh())
	v.add_child(find)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(body)
	list = VBoxContainer.new()
	list.name = "List"
	list.add_theme_constant_override("separation", 3)
	body.add_child(list)
	detail = VBoxContainer.new()
	detail.name = "Detail"
	detail.visible = false
	detail.add_theme_constant_override("separation", 6)
	body.add_child(detail)
	var add := HFlowContainer.new()
	add.name = "AddRow"
	add.add_theme_constant_override("h_separation", 4)
	add.add_theme_constant_override("v_separation", 4)
	v.add_child(add)
	name_edit = _edit(add, "Name", "이름", 110)
	number_edit = _edit(add, "Number", "번호", 120)
	birthday_edit = _edit(add, "Birthday", "생일 (MM-DD)", 100)
	memo_edit = _edit(add, "Memo", "메모", 110)
	var ab := UI.button("더하기", UI.BUTTON_OP, 14, 10)
	ab.name = "Add"
	ab.pressed.connect(add_from_input)
	add.add_child(ab)
	refresh()


func _edit(parent: Control, n: String, ph: String, w: float) -> LineEdit:
	var e := LineEdit.new()
	e.name = n
	e.placeholder_text = tr(ph)
	e.custom_minimum_size.x = w
	e.text_submitted.connect(func(_t): add_from_input())
	parent.add_child(e)
	return e


func add_from_input() -> Dictionary:
	if UI.guest:
		UI.notify.emit("연락처", "손님 모드에서는 연락처를 더할 수 없어요", 22)
		return {}
	var bd := birthday_edit.text.strip_edges()
	if bd != "" and Contacts.norm_birthday(bd) == "":
		UI.notify.emit("연락처", "생일은 3-15처럼 월-일로 적어 주세요", 22)
		return {}
	var c := Contacts.add(name_edit.text, number_edit.text, bd, memo_edit.text)
	if c.is_empty():
		UI.notify.emit("연락처", "이름과 번호를 적어 주세요", 22)
		return {}
	for e in [name_edit, number_edit, birthday_edit, memo_edit]:
		e.clear()
	UI.notify_ex.emit("연락처", tr("더했어요: %s") % c.name, 22, {"quiet": true})
	refresh()
	return c


func refresh() -> void:
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	var q := find.text.strip_edges().to_lower()
	var i := 0
	for c in Comm.all_contacts():
		var shown := tr(c.name)
		if q != "" and not shown.to_lower().contains(q) and not c.number.contains(q):
			continue
		var b := UI.button("%s%s\n%s" % [("● " if c.get("user", false) else "◆ "), shown, c.number], UI.DISPLAY, 15, 10)
		b.name = "C%d" % i
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 50
		var key: String = c.key
		b.pressed.connect(func(): show_contact(key))
		list.add_child(b)
		i += 1
	if i == 0:
		list.add_child(UI.label("연락처가 없어요", 14, UI.DIM))
	var bds := Contacts.upcoming_birthdays(Cal.today(), 30)
	if not bds.is_empty():
		var t := UI.label(tr("다가오는 생일") + ": " + ", ".join(bds.map(func(x): return "%s (%s)" % [x[1].name, x[0].substr(5)])), 13, UI.DIM)
		t.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(t)


func show_contact(key: String) -> void:
	var c := Comm.contact(key)
	if c.is_empty():
		return
	open_key = key
	list.visible = false
	detail.visible = true
	for x in detail.get_children():
		detail.remove_child(x)
		x.queue_free()
	var h := UI.label(tr(c.name), 22)
	h.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	detail.add_child(h)
	for line in [c.number, (tr("생일") + " " + c.birthday) if c.get("birthday", "") != "" else "", c.get("memo", ""),
			tr("가상 연락처 (답장을 해요)") if not c.get("user", false) else ""]:
		if line != "":
			var l := UI.label(line, 15, UI.DIM)
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			detail.add_child(l)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	detail.add_child(row)
	var acts := [["전화", func(): call_contact(key), "Call"], ["문자", func(): UI.request_chat.emit(key), "Message"], ["◀ 목록", close_detail, "Back"]]
	if c.get("user", false):
		acts.insert(2, ["지우기", func(): delete_contact(key), "Delete"])
	for a in acts:
		var b := UI.button(a[0], UI.BUTTON_CLEAR if a[2] == "Delete" else UI.BUTTON, 14, 10)
		b.name = a[2]
		b.pressed.connect(a[1])
		row.add_child(b)


func call_contact(key: String) -> void:
	var c := Comm.contact(key)
	UI.request_open.emit(3)
	Comm.dial(Contacts.digits(c.number))


func delete_contact(key: String) -> bool:
	var ok := Contacts.remove(key)
	if ok:
		UI.notify.emit("연락처", "지웠어요", 22)
	close_detail()
	return ok


func close_detail() -> void:
	open_key = ""
	detail.visible = false
	list.visible = true
	refresh()


func go_back() -> bool:
	if detail.visible:
		close_detail()
		return true
	return false
