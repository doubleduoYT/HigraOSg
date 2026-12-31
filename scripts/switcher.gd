class_name Switcher
extends Control
## 창 모아 보기: 열린 창(줄인 창 포함)을 작은 그림으로 늘어놓고 고른다.
## Ctrl+Tab(누른 채 Tab으로 다음, Shift+Tab 앞, Ctrl을 떼면 그 창), 알림 센터의 "창 모아 보기", 바깥 누르면 닫힘.
## 카드의 ×는 그 창을 닫는다.

signal overview_requested

var wm: WindowManager
var is_open := false
var _ids: Array = []
var _sel := 0
var _cards: Array[Control] = []
var _keyboard := false
var _grid: Control
## 창마다 맨 앞에 있을 때 찍어 둔 작은 그림 (가려진 창도 제 모습으로 보이게)
var _thumbs := {}
var _snap_pending := false
const CARD := Vector2(220, 150)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.08, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_grid = Control.new()
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_grid)
	wm.changed.connect(_schedule_snap)


func _schedule_snap() -> void:
	if _snap_pending or is_open:
		return
	_snap_pending = true
	get_tree().create_timer(0.6).timeout.connect(_try_snap.bind(4))


func _try_snap(tries: int) -> void:
	_snap_pending = false
	if not snap_active() and tries > 0 and not is_open:
		_snap_pending = true
		get_tree().create_timer(0.4).timeout.connect(_try_snap.bind(tries - 1))


## 맨 앞 창을 찍어 둔다 (열기·되돌리기 애니메이션이 끝난 뒤)
func snap_active(shot: Image = null) -> bool:
	if not wm.windows.has(wm.active) or is_open:
		return true
	var w: OSWindow = wm.windows[wm.active]
	if not w.visible or w.minimized:
		return true
	if w.scale != Vector2.ONE or w.has_node("Splash"):
		return false   # 아직 애니메이션 중
	if shot == null:
		shot = get_viewport().get_texture().get_image()
	if shot == null:
		return true
	var k := Vector2(shot.get_size()) / UI.stage
	var r := Rect2i(Vector2i(w.global_position * k), Vector2i(w.size * k)).intersection(Rect2i(Vector2i.ZERO, shot.get_size()))
	if r.size.x > 4 and r.size.y > 4:
		var img := shot.get_region(r)
		img.resize(maxi(1, int(r.size.x * 0.4)), maxi(1, int(r.size.y * 0.4)), Image.INTERPOLATE_BILINEAR)
		_thumbs[w.app_id] = ImageTexture.create_from_image(img)
	return true


func open(keyboard := false) -> void:
	if is_open:
		return
	_ids = []
	# 앞에 있는 창부터
	for i in range(wm.get_child_count() - 1, -1, -1):
		var w := wm.get_child(i) as OSWindow
		if w and wm.windows.has(w.app_id) and w.desk == wm.desk:
			_ids.append(w.app_id)
	snap_active()
	for k in _thumbs.keys():
		if not wm.windows.has(k):
			_thumbs.erase(k)
	is_open = true
	_keyboard = keyboard
	_sel = 1 if keyboard and _ids.size() > 1 else 0
	for c in _grid.get_children():
		c.queue_free()
	_cards.clear()
	var title := UI.label("창 모아 보기" if not _ids.is_empty() else "열린 창이 없어요", 20, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	title.size = Vector2(UI.stage.x, 30)
	title.position = Vector2(0, 24)
	_grid.add_child(title)
	# 가상 데스크톱 (v1.2.0g): 제목 아래 1·2·3 — 누르면 그 데스크톱으로
	var bar := HBoxContainer.new()
	bar.name = "Desks"
	bar.add_theme_constant_override("separation", 8)
	for i in WindowManager.DESKS:
		var n := wm.on_desk(i).size()
		var b := UI.button(("● " if i == wm.desk else "") + tr("데스크톱 %d") % (i + 1) + (" (%d)" % n if n > 0 else ""), UI.ACCENT_SOFT if i == wm.desk else UI.BUTTON, 14, 12)
		b.name = "Desk%d" % i
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.pressed.connect(func():
			wm.switch_desk(i)
			close(true)
			open())
		bar.add_child(b)
	var all := UI.button("모두 보기", UI.BUTTON_OP, 14, 12)
	all.name = "Overview"
	all.pressed.connect(func(): overview_requested.emit())
	bar.add_child(all)
	_grid.add_child(bar)
	bar.reset_size()
	bar.position = Vector2((UI.stage.x - bar.size.x) / 2.0, 62)
	var cols := clampi(int((UI.stage.x - 40) / (CARD.x + 16)), 1, 4)
	var rows := ceili(_ids.size() / float(cols))
	var total := Vector2(mini(cols, _ids.size()) * (CARD.x + 16) - 16, rows * (CARD.y + 16) - 16)
	var origin := (UI.stage - total) / 2.0
	origin.y = maxf(origin.y, 112.0)   # 데스크톱 막대 아래
	for i in _ids.size():
		var id: int = _ids[i]
		var card := _card(id)
		var at := origin + Vector2((i % cols) * (CARD.x + 16), (i / cols) * (CARD.y + 16))
		_grid.add_child(card)
		_cards.append(card)
		card.pivot_offset = CARD / 2.0
		if UI.anim_enabled:
			card.position = at + Vector2(0, 20)
			card.modulate.a = 0.0
			var t := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			t.tween_property(card, "position", at, 0.28).set_delay(0.03 * i)
			t.tween_property(card, "modulate:a", 1.0, 0.2).set_delay(0.03 * i)
		else:
			card.position = at
	move_to_front()
	visible = true
	modulate.a = 1.0
	_highlight()


func _card(id: int) -> Control:
	var card := Panel.new()
	card.name = "Card%d" % id
	card.size = CARD
	card.add_theme_stylebox_override("panel", UI.box(UI.BODY, 14, UI.BORDER, 2))
	var w: OSWindow = wm.windows[id]
	var pic := TextureRect.new()
	pic.position = Vector2(8, 34)
	pic.size = CARD - Vector2(16, 42)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.texture = _thumbs.get(id)
	if pic.texture == null:
		pic.texture = AppIcon.texture_for(id)
		pic.position = Vector2(CARD.x / 2 - 32, 50)
		pic.size = Vector2(64, 64)
	card.add_child(pic)
	var name_l := UI.label(tr(Apps.app_name(id)) + ("  (" + tr("줄임") + ")" if w.minimized else ""), 15)
	name_l.position = Vector2(12, 6)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(name_l)
	var x := UI.button("×", UI.CLOSE, 15, 12)
	x.name = "Close"
	x.size = Vector2(26, 26)
	x.position = Vector2(CARD.x - 32, 5)
	x.pressed.connect(func():
		wm.close(id)
		var keep := is_open
		close(true)
		if keep and wm.windows.size() > 0:
			open())
	card.add_child(x)
	var mv := UI.button("⇆", UI.BUTTON, 14, 12)
	mv.name = "MoveDesk"
	mv.tooltip_text = tr("다음 데스크톱으로 보내기")
	mv.size = Vector2(30, 26)
	mv.position = Vector2(CARD.x - 68, 5)
	mv.pressed.connect(func():
		wm.move_to_desk(id, wm.desk + 1)
		close(true)
		open())
	card.add_child(mv)
	card.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			_choose(id))
	return card


func select_next(dir := 1) -> void:
	if _ids.is_empty():
		return
	_sel = posmod(_sel + dir, _ids.size())
	_highlight()


func _highlight() -> void:
	for i in _cards.size():
		var on := i == _sel and _keyboard
		_cards[i].add_theme_stylebox_override("panel", UI.box(UI.BODY, 14, UI.ACCENT if on else UI.BORDER, 3 if on else 2))
		_cards[i].scale = Vector2.ONE * (1.05 if on else 1.0)


func _choose(id: int) -> void:
	close()
	wm.open(id)


func close(instant := false) -> void:
	if not is_open:
		return
	is_open = false
	if UI.anim_enabled and not instant:
		var t := create_tween()
		t.tween_property(self, "modulate:a", 0.0, 0.15)
		t.tween_callback(hide)
	else:
		hide()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		close()
		accept_event()


func _input(e: InputEvent) -> void:
	if not is_open:
		return
	if e is InputEventKey:
		if not e.pressed and e.keycode == KEY_CTRL and _keyboard:
			if _ids.size() > 0:
				_choose(_ids[_sel])
			else:
				close()
			get_viewport().set_input_as_handled()
		elif e.pressed and e.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
		elif e.pressed and e.keycode in [KEY_ENTER, KEY_KP_ENTER] and _ids.size() > 0:
			_choose(_ids[_sel])
			get_viewport().set_input_as_handled()
		elif e.pressed and e.keycode in [KEY_RIGHT, KEY_LEFT]:
			_keyboard = true
			select_next(1 if e.keycode == KEY_RIGHT else -1)
			get_viewport().set_input_as_handled()
