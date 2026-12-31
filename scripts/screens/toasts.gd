class_name Toasts
extends Control
## 알림 (엔트리판 616 알림 + 트레이 빨간 수): 오른쪽 위에서 미끄러져 들어와 3초 뒤 나간다. 누르면 그 앱을 연다.
## 날짜 행사: 1월 1일 새해, 6월 25일 개발자 생일, 12월 25일 크리스마스 — 홈이 켜지고 2초 뒤, 그 뒤 1분마다 보고
## 하루에 한 번만 (엔트리판 date events).

signal unread_changed(n: int)
signal history_changed

const W := 300.0
const H := 70.0
const SHOW_TIME := 3.0
const EVENTS := {"1-1": ["새해", "새해 복 많이 받으세요!"], "6-25": ["생일", "오늘은 개발자의 생일입니다!"],
	"12-25": ["크리스마스", "메리 크리스마스!"]}

var unread := 0
## 지난 알림 (알림 센터): {title, body, app, time}, 50개까지
var history: Array = []
var _stack: Array[Control] = []
var _event_day := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.notify.connect(push)
	UI.notify_ex.connect(push)


func start_events() -> void:
	get_tree().create_timer(2.0).timeout.connect(check_events)
	var t := Timer.new()
	t.wait_time = 60.0
	t.autostart = true
	t.timeout.connect(check_events)
	add_child(t)


func check_events(date := {}) -> void:
	var t: Dictionary = date if not date.is_empty() else Time.get_datetime_dict_from_system()
	var key := "%d-%d" % [t.month, t.day]
	var day := "%d-%s" % [t.year, key]
	if EVENTS.has(key) and _event_day != day:
		_event_day = day
		push(EVENTS[key][0], EVENTS[key][1], 0)


## 알림 하나. 알림을 끈 앱이면 버리고, 방해 금지면 소리·띄움 없이 알림 센터에만 쌓는다
## opts: "quiet" = 알림 센터에 남기지 않는 잠깐 안내, "actions" = [[단추 글, Callable], …] (답장·5분 더 등)
func push(title: String, body: String, app_id: int, opts := {}) -> void:
	if app_id > 0 and UI.app_muted(app_id):
		return
	var quiet: bool = opts.get("quiet", false)
	var actions: Array = opts.get("actions", [])
	if not quiet:
		var now := Time.get_datetime_dict_from_system()
		history.append({"title": title, "body": body, "app": app_id, "time": UI.clock_text(now)})
		if history.size() > 50:
			history.pop_front()
		unread += 1
		unread_changed.emit(unread)
		history_changed.emit()
		if UI.dnd_now() or (app_id > 0 and UI.app_silent(app_id)):
			return
		Audio.sfx("notify")
	var card := PanelContainer.new()
	card.name = "Toast"
	var st := UI.box(Color(0.1, 0.13, 0.22, 0.92), 14, Color(1, 1, 1, 0.25), 1)
	st.shadow_color = Color(0, 0, 0, 0.35)
	st.shadow_size = 8
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", st)
	var h := H + (38 if actions.size() > 0 else 0)
	card.size = Vector2(W, h)
	card.custom_minimum_size = Vector2(W, h)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	var tl := UI.wlabel(tr(title), 16, UI.ACCENT)
	var bl := UI.wlabel(tr(body), 15)
	bl.clip_text = true
	bl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for l in [tl, bl]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
	if actions.size() > 0:
		var row := HBoxContainer.new()
		row.name = "Actions"
		row.alignment = BoxContainer.ALIGNMENT_END
		v.add_child(row)
		for a in actions:
			var ab := UI.button(a[0], Color(1, 1, 1, 0.18), 14, 10)
			ab.add_theme_color_override("font_color", UI.ON_DARK)
			ab.custom_minimum_size.y = 30
			var cb: Callable = a[1]
			ab.pressed.connect(func():
				cb.call()
				_dismiss(card))
			row.add_child(ab)
	card.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			if app_id > 0:
				UI.request_open.emit(app_id)
			clear_unread()
			_dismiss(card))
	add_child(card)
	_stack.push_front(card)
	var y := 12.0
	card.position = Vector2(UI.stage.x + 10, y)
	_relayout()
	get_tree().create_timer(SHOW_TIME * (2.0 if actions.size() > 0 else 1.0)).timeout.connect(_dismiss.bind(card))


func _relayout() -> void:
	var y := 12.0 + UI.safe_insets().y
	for c in _stack:
		var target := Vector2(UI.stage.x - W - 12, y)
		if UI.anim_enabled:
			create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(c, "position", target, 0.3)
		else:
			c.position = target
		y += c.size.y + 8


func _dismiss(card: Control) -> void:
	if not is_instance_valid(card) or not _stack.has(card):
		return
	_stack.erase(card)
	if UI.anim_enabled:
		var t := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		t.tween_property(card, "position:x", UI.stage.x + 10, 0.25)
		t.tween_callback(card.queue_free)
	else:
		card.queue_free()
	_relayout()


func dismiss_all() -> void:
	for c in _stack.duplicate():
		_dismiss(c)


func clear_unread() -> void:
	unread = 0
	unread_changed.emit(0)


func count() -> int:
	return _stack.size()
