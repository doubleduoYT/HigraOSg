class_name DropZones
extends Control
## 끌어 놓기 (v1.4.0g): 파일·사진·녹음을 끌기 시작하면 받을 수 있는 다른 앱 창 위에 "여기에 놓기" 칸이 뜬다.
## 끈 것: {"share": ShareSheet 보낼 것, "from": 끈 창 번호}. 놓으면 ShareSheet.send로 보낸다.

var wm: WindowManager
var zones: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 앱 창(앱 번호)이 이 종류를 받으면 받을 곳 키, 아니면 ""
static func target_for(app_id: int, it: Dictionary, content: Node = null) -> String:
	var kind: String = it.get("kind", "")
	match Apps.base(app_id):
		10:
			if kind == "text" and it.get("vfs", "") != "":
				return "open_note"
			return "memo" if kind in ["text", "image", "audio"] else ""
		5:
			return "hgai" if kind == "text" else ""
		18:
			return "photos" if kind == "image" and not str(it.get("path", "")).begins_with("user://photos/") else ""
		19:
			return "todo" if kind == "text" else ""
		4:
			if content and "open_key" in content and str(content.open_key) != "" and not UI.guest:
				return "message:" + str(content.open_key)
	return ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		var d = get_viewport().gui_get_drag_data()
		if d is Dictionary and d.has("share"):
			show_for(d)
	elif what == NOTIFICATION_DRAG_END:
		clear()


## 끌기 시작: 받을 수 있는 창마다 칸 (시험도 부름). 만든 칸 수
func show_for(d: Dictionary) -> int:
	clear()
	if wm == null:
		return 0
	var it: Dictionary = d.share
	var from: int = d.get("from", 0)
	for id in wm.windows:
		var w: OSWindow = wm.windows[id]
		if id == from or not w.visible or w.minimized or w.desk != wm.desk:
			continue
		var target := target_for(id, it, w.content)
		if target == "":
			continue
		var z := Zone.new()
		z.name = "Zone%d" % id
		z.target = target
		z.item = it
		z.position = w.position + Vector2(8, UI.TITLE_H + 4)
		z.size = Vector2(w.size.x - 16, w.size.y - UI.TITLE_H - 12)
		z.label_text = TranslationServer.translate("여기에 놓기") + " · " + TranslationServer.translate(Apps.app_name(id))
		add_child(z)
		zones.append(z)
	if not zones.is_empty():
		move_to_front()
	return zones.size()


func clear() -> void:
	for z in zones:
		if is_instance_valid(z):
			z.queue_free()
	zones.clear()


class Zone extends Panel:
	var target := ""
	var item := {}
	var label_text := ""
	var _hover := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_style()
		var l := UI.wlabel(label_text, 16, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		l.grow_vertical = Control.GROW_DIRECTION_BOTH
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(l)
		mouse_exited.connect(func():
			_hover = false
			_style())

	func _style() -> void:
		add_theme_stylebox_override("panel", UI.box(Color(UI.ACCENT, 0.35 if _hover else 0.18), UI.RADIUS, Color(UI.ACCENT, 0.9), 2))

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		if not _hover:
			_hover = true
			_style()
		return data is Dictionary and data.has("share")

	func _drop_data(_at: Vector2, _data: Variant) -> void:
		var msg := ShareSheet.send(target, item)
		if msg != "":
			UI.notify_ex.emit("보내기", msg, 0, {"quiet": true})
			Audio.sfx("tap")
