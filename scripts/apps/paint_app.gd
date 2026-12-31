extends Control
## 그림판 (앱 13, Godot판에서 새로): 손가락·마우스로 그리기. 색 8가지, 굵기 3가지, 지우개, 되돌리기, 모두 지우기.
## 저장하면 user://paint.png에 남고, 다시 열면 이어서 그린다. "바탕화면으로"는 그 그림을 바탕화면으로 쓴다.

const COLORS := ["#ffffff", "#1b1b1b", "#e5484d", "#ffb454", "#ffe066", "#4fd18b", "#5ab4ff", "#b08cff"]
const WIDTHS := [3.0, 8.0, 18.0]
const SAVE_PATH := "user://paint.png"
const PAPER := Color("#fdfbf7")

var strokes: Array = []          # {color, width, points: PackedVector2Array}
var color := Color(COLORS[1])
var width := WIDTHS[1]
var eraser := false
var _canvas: SubViewport
var _painter: Node2D
var _back: Texture2D
var _drawing := false
var _color_btns: Array[Button] = []
var _width_btns: Array[Button] = []
var _eraser_btn: Button


func _ready() -> void:
	var v := UI.app_root(self, 10, 8)
	var bar := HFlowContainer.new()   # 좁은 창·세로 모드에서는 줄을 바꿔 다 보이게
	bar.add_theme_constant_override("h_separation", 5)
	bar.add_theme_constant_override("v_separation", 5)
	v.add_child(bar)
	for c in COLORS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(26, 26)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", UI.box(Color(c), 13))
		b.add_theme_stylebox_override("hover", UI.box(Color(c).lightened(0.15), 13))
		b.add_theme_stylebox_override("pressed", UI.box(Color(c).darkened(0.2), 13))
		b.pressed.connect(func():
			color = Color(c)
			eraser = false
			_refresh())
		bar.add_child(b)
		_color_btns.append(b)
	bar.add_child(VSeparator.new())
	for i in WIDTHS.size():
		var b := UI.button(["·", "●", "●"][i], UI.BUTTON, [10, 15, 22][i], 8)
		b.custom_minimum_size = Vector2(30, 28)
		b.pressed.connect(func():
			width = WIDTHS[i]
			_refresh())
		bar.add_child(b)
		_width_btns.append(b)
	_eraser_btn = UI.button("지우개", UI.BUTTON, 13, 8)
	_eraser_btn.pressed.connect(func():
		eraser = not eraser
		_refresh())
	bar.add_child(_eraser_btn)

	var box := SubViewportContainer.new()
	box.name = "Canvas"
	box.stretch = true
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.gui_input.connect(_on_canvas_input)
	v.add_child(box)
	_canvas = SubViewport.new()
	_canvas.disable_3d = true
	_canvas.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	box.add_child(_canvas)
	_painter = Node2D.new()
	_painter.draw.connect(_paint)
	_canvas.add_child(_painter)
	_canvas.size_changed.connect(_painter.queue_redraw)

	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	v.add_child(row)
	for item in [["되돌리기", undo, "Undo"], ["모두 지우기", clear, "Clear"], ["저장", save, "Save"], ["바탕화면으로", to_wallpaper, "Wall"]]:
		var b := UI.button(item[0], UI.BUTTON_OP if item[2] == "Save" else UI.BUTTON, 14, 8)
		b.name = item[2]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(item[1])
		row.add_child(b)
	if FileAccess.file_exists(SAVE_PATH):
		var img := Image.load_from_file(ProjectSettings.globalize_path(SAVE_PATH))
		if img and not img.is_empty():
			_back = ImageTexture.create_from_image(img)
	_refresh()


func _refresh() -> void:
	for i in _color_btns.size():
		var on := not eraser and color == Color(COLORS[i])
		var c := Color(COLORS[i])
		_color_btns[i].add_theme_stylebox_override("normal", UI.box(c, 13, UI.ACCENT if on else Color("#00000055"), 3 if on else 1))
	for i in _width_btns.size():
		_width_btns[i].add_theme_stylebox_override("normal", UI.box(UI.BUTTON_OP if width == WIDTHS[i] else UI.BUTTON, 8))
	_eraser_btn.add_theme_stylebox_override("normal", UI.box(UI.BUTTON_OP if eraser else UI.BUTTON, 8))


func _on_canvas_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			begin_stroke(e.position)
		else:
			_drawing = false
	elif e is InputEventMouseMotion and _drawing:
		add_point(e.position)


func begin_stroke(p: Vector2) -> void:
	_drawing = true
	strokes.append({"color": PAPER if eraser else color, "width": width * (2.0 if eraser else 1.0),
		"points": PackedVector2Array([p])})
	_painter.queue_redraw()


func add_point(p: Vector2) -> void:
	if strokes.is_empty():
		return
	var pts: PackedVector2Array = strokes[-1].points
	if pts.size() > 0 and pts[-1].distance_to(p) < 1.5:
		return
	pts.append(p)
	strokes[-1].points = pts
	_painter.queue_redraw()


func _paint() -> void:
	var sz := Vector2(_canvas.size)
	_painter.draw_rect(Rect2(Vector2.ZERO, sz), PAPER)
	if _back:
		_painter.draw_texture_rect(_back, Rect2(Vector2.ZERO, _back.get_size()), false)
	for s in strokes:
		var pts: PackedVector2Array = s.points
		var w: float = s.width
		if pts.size() == 1:
			_painter.draw_circle(pts[0], w / 2.0, s.color)
		else:
			_painter.draw_polyline(pts, s.color, w, true)
			# 둥근 끝과 꺾임
			for p in pts:
				_painter.draw_circle(p, w / 2.0, s.color)


func undo() -> void:
	if not strokes.is_empty():
		strokes.pop_back()
		_painter.queue_redraw()


func clear() -> void:
	strokes.clear()
	_back = null
	_painter.queue_redraw()


func snapshot() -> Image:
	return _canvas.get_texture().get_image()


func save() -> void:
	await RenderingServer.frame_post_draw
	var img := snapshot()
	if img == null or img.is_empty():
		UI.notify.emit("그림판", "그림을 저장하지 못했어요", 13)
		return
	UI.write_bytes(SAVE_PATH, img.save_png_to_buffer())
	UI.notify.emit("그림판", "그림을 저장했어요", 13)


func to_wallpaper() -> void:
	await RenderingServer.frame_post_draw
	var img := snapshot()
	if img and not img.is_empty() and UI.set_custom_wallpaper(img.save_png_to_buffer()):
		UI.notify.emit("그림판", "그림을 바탕화면으로 했어요", 13)
