class_name MiniWindow
extends PanelContainer
## 작은 창 (v1.5.0g): 음악·시계를 작게 띄워 다른 창 위에 둔다. 끌어서 옮기고, ⤢는 앱으로 크게, ×는 닫기.
## kind: "music" (곡 이름·◀◀ ▶ ▶▶) · "clock" (시각, 타이머가 돌면 남은 시간)

signal closed(kind: String)

const KINDS := {"music": 2, "clock": 9}

var kind := "music"
var _text: Label
var _sub: Label
var _play: Button
var _drag := false
var _from := Vector2.ZERO


static func app_for(k: String) -> int:
	return int(KINDS.get(k, 0))


func _ready() -> void:
	name = "Mini_" + kind
	mouse_filter = Control.MOUSE_FILTER_STOP
	var st := UI.box(Color(0.08, 0.1, 0.18, 0.94), 14, Color(1, 1, 1, 0.25), 1)
	for side in ["left", "right", "top", "bottom"]:
		st.set("content_margin_" + side, 8)
	st.shadow_color = Color(0, 0, 0, 0.35)
	st.shadow_size = 10
	add_theme_stylebox_override("panel", st)
	custom_minimum_size = Vector2(210, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	_text = UI.wlabel("", 15)
	_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.clip_text = true
	_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_text)
	for b in [["⤢", "Expand", expand], ["×", "Close", close]]:
		var x := UI.button(b[0], UI.BUTTON_CLEAR if b[1] == "Close" else UI.BUTTON, 13, 6)
		x.name = b[1]
		x.custom_minimum_size = Vector2(28, 26)
		x.pressed.connect(b[2])
		top.add_child(x)
	_sub = UI.wlabel("", 12, UI.ON_DARK_DIM)
	_sub.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_sub)
	if kind == "music":
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(row)
		for it in [["◀◀", Audio.prev, "Prev"], ["▶", Audio.toggle, "Play"], ["▶▶", Audio.next, "Next"]]:
			var mb := UI.button(it[0], UI.BUTTON, 13, 6)
			mb.name = it[2]
			mb.custom_minimum_size = Vector2(44, 28)
			mb.pressed.connect(it[1])
			row.add_child(mb)
			if it[2] == "Play":
				_play = mb
	gui_input.connect(_on_input)
	refresh()


func _process(_d: float) -> void:
	refresh()


func refresh() -> void:
	if kind == "music":
		_text.text = "♪ " + Audio.title()
		_sub.text = TranslationServer.translate("재생 중") if Audio.playing else TranslationServer.translate("멈춤")
		if _play:
			_play.text = "■" if Audio.playing else "▶"
	else:
		var t := Time.get_time_dict_from_system()
		_text.text = "%02d:%02d:%02d" % [t.hour, t.minute, t.second]
		if UI.timer_end_ms > 0:
			var left := maxi(0, (UI.timer_end_ms - Time.get_ticks_msec()) / 1000)
			_sub.text = TranslationServer.translate("타이머") + " %d:%02d" % [left / 60, left % 60]
		else:
			_sub.text = Cal.today()


func _on_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
		_from = e.global_position - global_position
	elif e is InputEventMouseMotion and _drag:
		position = (e.global_position - _from).clamp(Vector2.ZERO, UI.stage - size)


func expand() -> void:
	UI.request_open.emit(app_for(kind))
	close()


func close() -> void:
	closed.emit(kind)
	queue_free()
