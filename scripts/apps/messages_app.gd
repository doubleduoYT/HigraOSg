extends Control
## 문자 (앱 4): 대화 목록(안 읽은 수) → 대화 화면(말풍선, 보내기). 가상 연락처가 답한다.
## 창이 앞에 없을 때 답이 오면 알림(엔트리판 616 `문자 도착`).

var open_key := ""
var list_box: VBoxContainer
var chat: VBoxContainer
var chat_scroll: ScrollContainer
var title: Label
var back: Button
var input: LineEdit
var list_view: Control
var chat_view: Control


func _ready() -> void:
	var v := UI.app_root(self, 10, 8)
	var top := HBoxContainer.new()
	v.add_child(top)
	back = UI.button("◀", UI.BUTTON, 16)
	back.name = "Back"
	back.custom_minimum_size = Vector2(44, 32)
	back.pressed.connect(func(): show_list())
	top.add_child(back)
	title = UI.label("문자", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(title)
	# 목록
	var ls := ScrollContainer.new()
	ls.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ls.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(ls)
	list_view = ls
	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 6)
	ls.add_child(list_box)
	# 대화
	var cv := VBoxContainer.new()
	cv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cv)
	chat_view = cv
	chat_scroll = ScrollContainer.new()
	chat_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cv.add_child(chat_scroll)
	chat = VBoxContainer.new()
	chat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat.add_theme_constant_override("separation", 6)
	chat_scroll.add_child(chat)
	var row := HBoxContainer.new()
	cv.add_child(row)
	input = LineEdit.new()
	input.name = "Input"
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.placeholder_text = "문자 입력 (100자까지)"
	input.max_length = 100
	input.add_theme_font_size_override("font_size", 16)
	input.text_submitted.connect(func(_t: String): _send())
	row.add_child(input)
	var send := UI.button("보내기", UI.BUTTON_OP, 15)
	send.pressed.connect(_send)
	row.add_child(send)
	Comm.messages_changed.connect(_on_changed)
	UI.settings_changed.connect(func(k: String): if k == "language": (show_list() if open_key == "" else _fill_chat()))
	show_list()


func show_list() -> void:
	open_key = ""
	title.text = "문자"
	back.visible = false
	list_view.visible = true
	chat_view.visible = false
	for c in list_box.get_children():
		c.queue_free()
	for ct in Comm.all_contacts():
		var msgs: Array = Comm.messages.get(ct.key, [])
		var last: String = tr(msgs[-1].text) if msgs.size() > 0 else tr("대화가 없어요")
		var n := Comm.unread(ct.key)
		var b := UI.button("%s%s\n%s" % [tr(ct.name), ("   ● %d" % n) if n > 0 else "", last.left(40)], UI.DISPLAY, 15, 10)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 56
		b.pressed.connect(open_chat.bind(ct.key))
		list_box.add_child(b)


func open_chat(key: String) -> void:
	Audio.sfx("tap")
	open_key = key
	title.text = tr(Comm.contact(key).name)
	back.visible = true
	list_view.visible = false
	chat_view.visible = true
	Comm.mark_read(key)
	_fill_chat()
	input.call_deferred("grab_focus")


func _fill_chat() -> void:
	for c in chat.get_children():
		c.queue_free()
	var msgs: Array = Comm.messages.get(open_key, [])
	if msgs.is_empty():
		chat.add_child(UI.label("대화가 없어요", 14, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	for m in msgs:
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_END if m.me else BoxContainer.ALIGNMENT_BEGIN
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _bubble(UI.BUTTON_OP if m.me else UI.BUTTON))
		var l := UI.label("%s\n" % m.text, 15)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var shown_text: String = tr(m.text) if not m.me else m.text
		l.custom_minimum_size.x = mini(320, 24 + shown_text.length() * 12)
		var tl := UI.label(m.time, 11, UI.DIM)
		var pv := VBoxContainer.new()
		l.text = shown_text
		pv.add_child(l)
		pv.add_child(tl)
		p.add_child(pv)
		h.add_child(p)
		chat.add_child(h)
	await get_tree().process_frame
	chat_scroll.scroll_vertical = int(chat_scroll.get_v_scroll_bar().max_value)


static func _bubble(c: Color) -> StyleBoxFlat:
	var s := UI.box(c, 12)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


func _send() -> void:
	if open_key == "" or input.text.strip_edges() == "":
		return
	Comm.send(open_key, input.text)
	input.clear()


func _on_changed(key: String) -> void:
	if not is_inside_tree():
		return
	if open_key == "":
		show_list()
	elif key == open_key:
		if is_visible_in_tree():
			for m in Comm.messages.get(key, []):
				m.read = true
		_fill_chat()


func on_focus() -> void:
	if open_key != "":
		Comm.mark_read(open_key)
