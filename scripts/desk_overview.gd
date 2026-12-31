class_name DeskOverview
extends Control
## 데스크톱 모아 보기 (v1.3.0g): 데스크톱 3개를 한 화면에 칸으로 늘어놓는다.
## 창 카드를 다른 칸으로 끌면 그 데스크톱으로 옮기고, 카드를 누르면 그 창으로, 칸 제목을 누르면 그 데스크톱으로.
## Ctrl+Alt+↑, 창 모아 보기의 "모두 보기", 명령 막대 "데스크톱 모아 보기". 바깥을 누르거나 Esc로 닫힘.

var wm: WindowManager
var switcher: Switcher
var is_open := false
var _cols: Array[Control] = []
var _body: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.08, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			close())
	add_child(dim)
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)


func open() -> void:
	is_open = true
	visible = true
	move_to_front()
	_build()
	if UI.fancy():
		_body.modulate.a = 0.0
		create_tween().tween_property(_body, "modulate:a", 1.0, UI.anim_time(0.18))


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false


## 창 id를 데스크톱 i로 (끌어 놓기·시험)
func drop(id: int, i: int) -> void:
	if not wm.windows.has(id):
		return
	wm.move_to_desk(id, i)
	_build()


func _build() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_cols.clear()
	var title := UI.label("데스크톱 모아 보기", 20, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	title.size = Vector2(UI.stage.x, 30)
	title.position = Vector2(0, 18 + UI.safe_insets().y)
	_body.add_child(title)
	var hint := UI.label("창을 다른 칸으로 끌어서 옮겨요", 13, UI.ON_DARK_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	hint.size = Vector2(UI.stage.x, 20)
	hint.position = Vector2(0, 48 + UI.safe_insets().y)
	_body.add_child(hint)
	var n := WindowManager.DESKS
	var top := 80.0 + UI.safe_insets().y
	var bottom := 96.0
	var vertical := UI.stage.x < UI.stage.y
	var gap := 12.0
	var area := Rect2(16, top, UI.stage.x - 32, UI.stage.y - top - bottom)
	for i in n:
		var r: Rect2
		if vertical:
			var h := (area.size.y - gap * (n - 1)) / n
			r = Rect2(area.position + Vector2(0, (h + gap) * i), Vector2(area.size.x, h))
		else:
			var w := (area.size.x - gap * (n - 1)) / n
			r = Rect2(area.position + Vector2((w + gap) * i, 0), Vector2(w, area.size.y))
		_body.add_child(_column(i, r))


func _column(i: int, r: Rect2) -> Control:
	var col := Panel.new()
	col.name = "Desk%d" % i
	col.position = r.position
	col.size = r.size
	var here := i == wm.desk
	col.add_theme_stylebox_override("panel", UI.box(Color(1, 1, 1, 0.12 if here else 0.06), 14, UI.ACCENT if here else Color(1, 1, 1, 0.18), 2))
	col.set_drag_forwarding(Callable(), _can_drop, func(_at, data): drop(int(data.win), i))
	_cols.append(col)
	var head := UI.button(("● " if here else "") + tr("데스크톱 %d") % (i + 1), Color(1, 1, 1, 0.0), 15, 8)
	head.name = "Head"
	head.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	head.add_theme_color_override("font_color", UI.ON_DARK)
	head.position = Vector2(8, 6)
	head.size = Vector2(r.size.x - 16, 30)
	head.pressed.connect(func():
		wm.switch_desk(i)
		close())
	col.add_child(head)
	var ids: Array = wm.on_desk(i)
	if ids.is_empty():
		var e := UI.label("빈 데스크톱", 13, UI.ON_DARK_DIM, HORIZONTAL_ALIGNMENT_CENTER)
		e.position = Vector2(0, r.size.y / 2.0 - 10)
		e.size = Vector2(r.size.x, 20)
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(e)
		return col
	# 카드: 칸 너비에 맞춰 1–2줄
	var per_row := 2 if r.size.x > 300 else 1
	var cw := (r.size.x - 16 - 8 * (per_row - 1)) / per_row
	var ch := minf(cw * 0.62, (r.size.y - 48) / ceilf(ids.size() / float(per_row)) - 8)
	ch = maxf(ch, 34)
	for k in ids.size():
		var id: int = ids[k]
		var at := Vector2(8 + (k % per_row) * (cw + 8), 42 + (k / per_row) * (ch + 8))
		if at.y + ch > r.size.y:
			break
		col.add_child(_card(id, Rect2(at, Vector2(cw, ch))))
	return col


func _card(id: int, r: Rect2) -> Control:
	var b := Button.new()
	b.name = "Win%d" % id
	b.position = r.position
	b.size = r.size
	b.clip_contents = true
	b.add_theme_stylebox_override("normal", UI.box(UI.BODY, 10, UI.BORDER, 1))
	b.add_theme_stylebox_override("hover", UI.box(UI.BODY, 10, UI.ACCENT, 2))
	b.add_theme_stylebox_override("pressed", UI.box(UI.BODY, 10, UI.ACCENT, 2))
	b.focus_mode = Control.FOCUS_ALL if UI.keyboard_nav else Control.FOCUS_NONE
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var thumb: Texture2D = switcher._thumbs.get(id) if switcher else null
	pic.texture = thumb if thumb else AppIcon.texture_for(id)
	var s := minf(r.size.y - 26, 40.0) if thumb == null else r.size.y - 28
	pic.size = Vector2(r.size.x - 12, s) if thumb else Vector2(s, s)
	pic.position = Vector2(6, 24) if thumb else Vector2((r.size.x - s) / 2.0, 24)
	b.add_child(pic)
	var l := UI.label(tr(Apps.app_name(id)), 13)
	l.position = Vector2(8, 3)
	l.size = Vector2(r.size.x - 16, 18)
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	b.pressed.connect(func():
		close()
		wm.open(id))
	b.set_drag_forwarding(func(_at):
		var pv := UI.label(tr(Apps.app_name(id)), 15, UI.ON_DARK)
		pv.add_theme_stylebox_override("normal", UI.box(Color(UI.ACCENT, 0.8), 8))
		set_drag_preview(pv)
		return {"win": id}, _can_drop, func(_at, data):
			# 같은 칸 안의 카드 위에 놓아도 그 칸으로
			drop(int(data.win), wm.windows[id].desk if wm.windows.has(id) else 0))
	return b


func _can_drop(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("win")


func _unhandled_key_input(e: InputEvent) -> void:
	if is_open and e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
