class_name Desktop
extends Control
## 바탕화면 (v1.0.0g): 바로 가기(앱·가상 파일, 8개까지)와 더 놓는 위젯(음악·메모·달력·사용 시간, 2개까지).
## 바로 가기·위젯을 길게 누르거나 오른쪽 단추로 누르면 메뉴(위로·아래로·빼기). 모든 창 뒤에 있다.

signal open_file(path: String)

const CELL := Vector2(92, 96)
const CARD := Vector2(300, 80)

var _items: Array[Control] = []
var _cards := {}
var _menu: PopupMenu


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.settings_changed.connect(func(k: String):
		if k in ["shortcuts", "extra_widgets", "widgets_enabled", "portrait", "theme", "widget_size", "guest", ""]:
			rebuild())
	UI.stage_changed.connect(rebuild)
	rebuild()
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(_tick)
	add_child(t)


func rebuild() -> void:
	for c in _items:
		if is_instance_valid(c):
			c.queue_free()
	_items.clear()
	_cards.clear()
	# 바로 가기: 가로는 충전 아이콘 아래 왼쪽 두 줄, 세로는 위젯 아래 네 칸씩
	var cols := 4 if UI.portrait else 2
	var origin := Vector2(24, 520) if UI.portrait else Vector2(24, 250)
	if UI.guest:
		return   # 손님 모드: 내 바로 가기·위젯은 숨김
	for i in UI.shortcuts.size():
		var s: Dictionary = UI.shortcuts[i]
		var at := origin + Vector2(i % cols, i / cols) * CELL
		_items.append(_shortcut(s, at, i))
	# 위젯 카드: 시계·날씨 아래
	# 가로: 시계·날씨 카드 바로 아래 같은 줄. 세로: 충전 아이콘을 피해 오른쪽에 붙임
	var top: Vector2 = UI.portrait_pick(Vector2(UI.entry(150, 0).x - CARD.x / 2.0, 250), Vector2(UI.stage.x - CARD.x - 24, 248))
	for i in UI.extra_widgets.size():
		var w: String = UI.extra_widgets[i]
		var c := _card(w, top + Vector2(0, (card_size().y + 8) * i), i)
		c.visible = UI.widgets_enabled
		_items.append(c)
		_cards[w] = c
	_tick()


func _shortcut(s: Dictionary, at: Vector2, i: int) -> Control:
	var b := Button.new()
	b.name = "Short_%d" % i
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.position = at
	b.size = CELL - Vector2(8, 8)
	b.flat = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 48)
	b.add_theme_font_size_override("font_size", UI.font_px(13))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, UI.ON_DARK)
	b.add_theme_constant_override("outline_size", 4)
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.45))
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.clip_text = true
	if s.kind == "app":
		b.icon = AppIcon.texture_for(int(s.target))
		b.text = tr(Apps.app_name(int(s.target)))
	else:
		b.icon = load("res://assets/icons/icon_memo.png" if not UI.fs.is_dir(s.target) else "res://assets/icons/icon_files.png")
		b.text = str(s.target).get_file()
		if not UI.fs.exists(s.target):
			b.modulate.a = 0.5
	b.pressed.connect(activate.bind(i))
	_long_menu(b, "short", i)
	add_child(b)
	return b


func activate(i: int) -> void:
	if i < 0 or i >= UI.shortcuts.size():
		return
	var s: Dictionary = UI.shortcuts[i]
	Audio.sfx("tap")
	if s.kind == "app":
		UI.request_open.emit(int(s.target))
	else:
		open_file.emit(str(s.target))


## 위젯 크기: 작게 300×80, 크게 300×100 (두째 줄이 세 줄까지)
static func card_size() -> Vector2:
	return Vector2(300, 100) if UI.widget_size == 1 else CARD


func _card(kind: String, at: Vector2, i: int) -> Control:
	var p := PanelContainer.new()
	p.name = "Card_" + kind
	p.position = at
	p.size = card_size()
	p.custom_minimum_size = card_size()
	var st := UI.box(Color(0.12, 0.16, 0.28, 0.72), 18)
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", st)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var a := UI.wlabel("", 18)
	var b := UI.wlabel("", 14, UI.ON_DARK_DIM)
	for l in [a, b]:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
	if UI.widget_size == 1:
		b.max_lines_visible = 3
		b.clip_text = false
		b.custom_minimum_size.y = 50
	p.set_meta("labels", [a, b])
	p.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and not p.get_meta("long", false):
			UI.request_open.emit({"music": 2, "memo": 10, "calendar": 15, "usage": 16, "todo": 19, "budget": 21}[kind])
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			p.set_meta("long", false))
	_long_menu(p, "widget", i)
	add_child(p)
	return p


## 카드 글 (1초마다)
func _tick() -> void:
	for kind in _cards:
		var labels: Array = _cards[kind].get_meta("labels")
		var t := card_text(kind, UI.widget_size == 1)
		labels[0].text = t[0]
		labels[1].text = t[1]


static func card_text(kind: String, large := false) -> Array:
	var ts := TranslationServer
	if large:
		var more := _card_lines(kind)
		if not more.is_empty():
			return [card_text(kind)[0], "\n".join(more.slice(0, 3))]
	match kind:
		"music":
			return ["♪ " + ts.translate(Audio.title()), Audio.artist() + ("  ▶" if Audio.playing else "  Ⅱ")]
		"memo":
			var txt := UI.fs.read("/home/guest/notes.txt") if UI.fs.exists("/home/guest/notes.txt") else ""
			var lines := txt.strip_edges().split("\n", false)
			return [ts.translate("메모"), lines[0] if lines.size() > 0 else ts.translate("비어 있음")]
		"calendar":
			var today := Cal.today()
			var d := Cal.parse_date(today)
			var next := ""
			var up := Cal.upcoming(today, 30)
			if not up.is_empty():
				var day: String = up[0][0]
				next = ("" if day == today else day.substr(5) + " ") + Cal.describe(up[0][1])
			var h := Cal.holiday(today)
			return [ts.translate("%d월 %d일") % [d.month, d.day] + (" · " + ts.translate(h) if h != "" else ""),
				next if next != "" else ts.translate("다가오는 일정 없음")]
		"usage":
			var r := Usage.ranking()
			return [ts.translate("오늘 %s") % Usage.fmt(Usage.total()),
				(ts.translate(Apps.app_name(r[0][0])) + " " + Usage.fmt(r[0][1])) if not r.is_empty() and Apps.LIST.has(r[0][0]) else ts.translate("아직 쓴 앱이 없어요")]
		"todo":
			var items := Todo.open_items()
			var od := Todo.overdue().size()
			return [ts.translate("할 일 %d개") % items.size() + (" · " + ts.translate("지난 것 %d개") % od if od > 0 else ""),
				Todo.describe(items[0]) if not items.is_empty() else ts.translate("할 일이 없어요")]
		"budget":
			var ym := Budget.this_month()
			var sp := Budget.spent(ym)
			var lim: int = UI.budget_limit
			return [ts.translate("이번 달 %s 씀") % Budget.won(sp),
				(ts.translate("예산 %s 남음") % Budget.won(lim - sp) if sp <= lim else ts.translate("예산 %s 넘음") % Budget.won(sp - lim)) if lim > 0 else ts.translate("들어온 돈 %s") % Budget.won(Budget.income(ym))]
	return ["", ""]


## 큰 위젯의 여러 줄 (없으면 작은 위젯과 같게)
static func _card_lines(kind: String) -> Array:
	match kind:
		"calendar":
			var today := Cal.today()
			return Cal.upcoming(today, 30).map(func(x): return ("" if x[0] == today else str(x[0]).substr(5) + " ") + Cal.describe(x[1]))
		"todo":
			return Todo.open_items().map(func(x): return Todo.describe(x))
		"memo":
			var txt := UI.fs.read("/home/guest/notes.txt") if UI.fs.exists("/home/guest/notes.txt") else ""
			return Array(txt.strip_edges().split("\n", false))
		"usage":
			return Usage.ranking().filter(func(r): return Apps.LIST.has(r[0])).map(func(r): return TranslationServer.translate(Apps.app_name(r[0])) + " " + Usage.fmt(r[1]))
	return []


## 길게 누르기(0.5초) · 오른쪽 단추 → 메뉴
func _long_menu(c: Control, kind: String, i: int) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = UI.long_press_ms / 1000.0
	c.add_child(timer)
	timer.timeout.connect(func():
		c.set_meta("long", true)
		UI.buzz(25)
		show_menu(kind, i, c.global_position + c.size / 2.0))
	c.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton:
			if e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
				show_menu(kind, i, c.global_position + e.position)
			elif e.button_index == MOUSE_BUTTON_LEFT:
				if e.pressed:
					c.set_meta("long", false)
					timer.start()
				else:
					timer.stop()
		elif e is InputEventMouseMotion and e.relative.length() > 6:
			timer.stop())


func show_menu(kind: String, i: int, at: Vector2) -> void:
	if _menu:
		_menu.queue_free()
	_menu = PopupMenu.new()
	_menu.add_item(tr("앞으로 옮기기"), 0)
	_menu.add_item(tr("뒤로 옮기기"), 1)
	_menu.add_item(tr("빼기"), 2)
	_menu.id_pressed.connect(menu_action.bind(kind, i))
	add_child(_menu)
	_menu.position = Vector2i(at)
	_menu.popup()


func menu_action(action: int, kind: String, i: int) -> void:
	var key := "shortcuts" if kind == "short" else "extra_widgets"
	var list: Array = (UI.get(key) as Array).duplicate()
	if i < 0 or i >= list.size():
		return
	match action:
		0:
			if i > 0:
				var x = list[i]
				list[i] = list[i - 1]
				list[i - 1] = x
		1:
			if i < list.size() - 1:
				var y = list[i]
				list[i] = list[i + 1]
				list[i + 1] = y
		2:
			list.remove_at(i)
	UI.set(key, list)
