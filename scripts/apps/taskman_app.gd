extends Control
## 작업 관리자 (앱 17, v1.0.0g · Pulse Monitor 첫 판): 열린 창(닫기·앞으로), 화면 빠르기(FPS), 메모리,
## HGAIM 상태(내리기), 켠 지 얼마나 됐는지. 1초마다 새로.

var info: Label
var hist: Array = []
var graph: Control
var list: VBoxContainer
var ai_button: Button
var _sig := ""


func _ready() -> void:
	var v := UI.app_root(self, 12, 8)
	info = UI.label("", 14)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info)
	graph = Control.new()
	graph.name = "Graph"
	graph.custom_minimum_size.y = 60
	graph.draw.connect(_draw_graph)
	v.add_child(graph)
	ai_button = UI.button("HGAIM 내리기", UI.BUTTON, 14, 10)
	ai_button.name = "Unload"
	ai_button.tooltip_text = tr("모델을 메모리에서 내려요 (다시 물으면 다시 불러와요)")
	ai_button.pressed.connect(func(): Brain.unload())
	ai_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(ai_button)
	v.add_child(UI.label("열린 창", 15, UI.DIM))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(refresh)
	add_child(t)
	refresh()


func _wm() -> WindowManager:
	# 창 관리자를 가진 조상 (main)
	var n := get_parent()
	while n:
		if "wm" in n and n.wm is WindowManager:
			return n.wm
		n = n.get_parent()
	return null


func refresh() -> void:
	if not is_inside_tree():
		return
	var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	hist.append(mem)
	if hist.size() > 60:
		hist.pop_front()
	var up := Time.get_ticks_msec() / 1000
	info.text = tr("화면 %d FPS · 메모리 %.0f MB · 켠 지 %s · HGAIM %s") % [
		Engine.get_frames_per_second(), mem, Usage.fmt(up), tr({"idle": "쉬는 중", "loading": "불러오는 중", "ready": "올라와 있음", "failed": "못 씀"}.get(Brain.state, Brain.state))]
	ai_button.disabled = Brain.state != "ready" or Brain.busy
	graph.queue_redraw()
	var wm := _wm()
	var sig := ""
	if wm:
		for id in wm.windows:
			sig += "%d%s," % [id, "m" if wm.windows[id].minimized else ""]
	if sig == _sig:
		return
	_sig = sig
	for c in list.get_children():
		c.queue_free()
	if wm == null or wm.windows.is_empty():
		list.add_child(UI.label("열린 창이 없어요", 14, UI.DIM))
		return
	for id in wm.windows:
		var w: OSWindow = wm.windows[id]
		var row := HBoxContainer.new()
		var n := Label.new()
		n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		n.text = (tr(Apps.app_name(id)) + (" %d" % (id / 100 + 1) if id >= 100 else "")) + ("  · " + tr("줄임") if w.minimized else "")
		n.add_theme_font_size_override("font_size", UI.font_px(15))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.clip_text = true
		n.custom_minimum_size.x = 60
		row.add_child(n)
		var f := UI.button("앞으로", UI.BUTTON, 13, 8)
		f.pressed.connect(func(): wm.open(id))
		row.add_child(f)
		var x := UI.button("닫기", UI.BUTTON_CLEAR, 13, 8)
		x.name = "Close_%d" % id
		x.pressed.connect(func(): wm.close(id))
		row.add_child(x)
		list.add_child(row)


func _draw_graph() -> void:
	var r := Rect2(Vector2.ZERO, graph.size)
	graph.draw_rect(r, UI.DISPLAY)
	if hist.size() < 2:
		return
	var mx := 1.0
	for m in hist:
		mx = maxf(mx, m)
	var pts := PackedVector2Array()
	for i in hist.size():
		pts.append(Vector2(r.size.x * i / 59.0, r.size.y - 4 - (r.size.y - 8) * hist[i] / mx))
	graph.draw_polyline(pts, UI.ACCENT, 2.0, true)
