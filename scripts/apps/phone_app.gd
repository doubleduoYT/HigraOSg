extends Control
## 전화 (앱 3): 키패드(12자) + 연락처 + 통화 기록. 가상 연락처만 받는다. 통화 중에는 음악이 멈췄다가 끝나면 다시.

var number := ""
var number_label: Label
var status_label: Label
var call_btn: Button
var side: VBoxContainer


func _ready() -> void:
	var root := HBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 10
	root.offset_top = 10
	root.offset_right = -10
	root.offset_bottom = -10
	root.add_theme_constant_override("separation", 12)
	add_child(root)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.3
	left.add_theme_constant_override("separation", 6)
	root.add_child(left)
	number_label = UI.label("", 26, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	status_label = UI.label("번호를 누르거나 연락처를 고르세요", 13, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	left.add_child(number_label)
	left.add_child(status_label)
	var g := GridContainer.new()
	g.columns = 3
	g.size_flags_vertical = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	left.add_child(g)
	for k in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#"]:
		var b := UI.button(k, UI.BUTTON, 20)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): key(k))
		g.add_child(b)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	left.add_child(row)
	var del := UI.button("지우기", UI.BUTTON, 15)
	del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	del.pressed.connect(func():
		number = number.substr(0, number.length() - 1)
		_update())
	row.add_child(del)
	call_btn = UI.button("통화", UI.SWITCH_ON, 17)
	call_btn.name = "Call"
	call_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	call_btn.size_flags_stretch_ratio = 2
	call_btn.custom_minimum_size.y = 40
	call_btn.pressed.connect(_call)
	row.add_child(call_btn)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	side = VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(side)
	Comm.call_changed.connect(_update)
	UI.settings_changed.connect(func(k: String): if k == "language": _update())
	_update()


func key(k: String) -> void:
	if Comm.call_state != "idle" or number.length() >= 12:
		return
	Audio.sfx("tap")
	number += k
	_update()


func _call() -> void:
	if Comm.call_state == "idle":
		Comm.dial(number)
	else:
		Comm.hang_up()


func _process(_d: float) -> void:
	if Comm.call_state == "connected":
		var s := Comm.call_seconds()
		status_label.text = tr("통화 중 %02d:%02d") % [s / 60, s % 60]


func _update() -> void:
	var shown := Comm.call_number if Comm.call_state != "idle" else number
	var c := Comm.by_number(shown)
	number_label.text = (tr(c.name) + "  " if not c.is_empty() else "") + shown
	match Comm.call_state:
		"idle":
			status_label.text = "번호를 누르거나 연락처를 고르세요"
			call_btn.text = "통화"
			call_btn.add_theme_stylebox_override("normal", UI.box(UI.SWITCH_ON, 10))
		"outgoing":
			status_label.text = "연결 중…"
			call_btn.text = "취소"
			call_btn.add_theme_stylebox_override("normal", UI.box(UI.CLOSE, 10))
		"connected":
			call_btn.text = "종료"
			call_btn.add_theme_stylebox_override("normal", UI.box(UI.CLOSE, 10))
	for ch in side.get_children():
		ch.queue_free()
	side.add_child(UI.label("연락처", 14, UI.DIM))
	for ct in Comm.all_contacts():
		var b := UI.button("%s\n%s" % [tr(ct.name), ct.number], UI.DISPLAY, 14, 8)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func():
			if Comm.call_state == "idle":
				number = ct.number.replace("-", "")
				_update())
		side.add_child(b)
	side.add_child(UI.label("최근 기록", 14, UI.DIM))
	if Comm.call_log.is_empty():
		side.add_child(UI.label("기록이 없어요", 13, UI.DIM))
	for e in Comm.call_log:
		var who: String = tr(Comm.contact(e.key).get("name", e.number))
		var res: String = {"ended": tr("%d초") % e.secs, "cancelled": tr("취소"), "no_answer": tr("연결 안 됨")}.get(e.result, e.result)
		side.add_child(UI.label("↗ %s · %s" % [who, res], 13))
