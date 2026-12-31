class_name ShareSheet
extends Control
## 보내기 (v1.4.0g): 사진·메모·녹음·파일에서 "보내기"를 누르면 받을 곳을 고른다.
## 보낼 것: {"kind": "text"|"image"|"audio", "text": 글, "path": 파일 경로, "name": 보이는 이름}
## 받을 곳은 targets(kind), 실제로 보내기는 send(target, item) (시험도 이것을 부른다).

var item := {}
var panel: PanelContainer


## [[받을 곳 키, 이름], …]
static func targets(kind: String) -> Array:
	var out: Array = []
	match kind:
		"text":
			out = [["memo", "메모에 붙이기"], ["todo", "할 일로"], ["hgai", "HGAI에게 묻기"], ["copy", "복사"]]
		"image":
			out = [["wallpaper", "바탕화면으로"], ["memo", "메모에 붙이기"], ["photos", "사진에 넣기"]]
		"audio":
			out = [["memo", "메모에 붙이기"]]
	if not UI.guest:
		for c in Comm.all_contacts():
			out.append(["message:" + str(c.key), TranslationServer.translate("문자: %s") % TranslationServer.translate(c.name)])
	return out


## 보내고 알릴 글을 돌려준다 ("" = 못 보냄)
static func send(target: String, it: Dictionary) -> String:
	var ts := TranslationServer
	var kind: String = it.get("kind", "text")
	var text: String = it.get("text", "")
	var path: String = it.get("path", "")
	var name: String = it.get("name", path.get_file())
	if target.begins_with("message:"):
		var key := target.substr(8)
		var body := text if kind == "text" else ("[%s] %s" % [ts.translate("사진" if kind == "image" else "녹음"), name])
		if body.strip_edges() == "":
			return ""
		Comm.send(key, body)
		return ts.translate("문자로 보냈어요")
	match target:
		"memo":
			var line := text
			if kind == "image":
				line = PHOTO_MARK + name
			elif kind == "audio":
				line = RecorderApp.NOTE_MARK + name
			if line.strip_edges() == "":
				return ""
			var p := "/home/guest/notes.txt"
			var old := UI.fs.read(p) if UI.fs.exists(p) else ""
			UI.fs.write(p, "f", old + ("\n" if old != "" and not old.ends_with("\n") else "") + line + "\n")
			return ts.translate("메모에 붙였어요")
		"todo":
			var first := text.strip_edges().split("\n", false)
			if first.is_empty():
				return ""
			var t: String = first[0].trim_prefix("- [ ] ").trim_prefix("- ").strip_edges().left(80)
			Todo.add(t)
			return ts.translate("할 일에 넣었어요: %s") % t
		"open_note":
			UI.request_open_path.emit(str(it.get("vfs", "")))
			return ts.translate("메모로 열었어요")
		"copy":
			Clip.copy(text)
			return ts.translate("복사했어요")
		"hgai":
			UI.request_open.emit(5)
			UI.share_to_hgai.emit(text)
			return ts.translate("HGAI에게 보냈어요")
		"wallpaper":
			var bytes := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
			if bytes.is_empty() and path != "" and ResourceLoader.exists(path):
				var tex: Texture2D = load(path)
				if tex:
					bytes = tex.get_image().save_png_to_buffer()
			if bytes.is_empty() or not UI.set_custom_wallpaper(bytes):
				return ""
			return ts.translate("바탕화면으로 했어요")
		"photos":
			var b := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
			if b.is_empty() and path != "" and ResourceLoader.exists(path):
				var tx: Texture2D = load(path)
				if tx:
					b = tx.get_image().save_png_to_buffer()
					name = name.get_basename() + ".png"
			if b.is_empty():
				return ""
			DirAccess.make_dir_recursive_absolute("user://photos")
			var dst := "user://photos/" + name.get_file()
			var f := FileAccess.open(dst, FileAccess.WRITE)
			if f == null:
				return ""
			f.store_buffer(b)
			f.close()
			return ts.translate("사진에 넣었어요")
	return ""


const PHOTO_MARK := "▣ 사진: "


## 화면에 띄우기
static func open(host: Node, it: Dictionary) -> ShareSheet:
	var s := ShareSheet.new()
	s.name = "ShareSheet"
	s.item = it
	host.get_tree().root.add_child(s)
	return s


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.4)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			queue_free())
	add_child(dim)
	panel = PanelContainer.new()
	panel.name = "Panel"
	var st := UI.box(Color(0.1, 0.13, 0.22, 0.98), 18, Color(1, 1, 1, 0.2), 1)
	for side in ["left", "right", "top", "bottom"]:
		st.set("content_margin_" + side, 14)
	panel.add_theme_stylebox_override("panel", st)
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var ts := TranslationServer
	var what: String = item.get("name", "")
	if what == "":
		what = str(item.get("text", "")).strip_edges().split("\n", false)[0] if str(item.get("text", "")).strip_edges() != "" else ""
	var title := UI.wlabel(ts.translate("보내기") + ("  · " + what.left(30) if what != "" else ""), 17)
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	v.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)
	for t in targets(item.get("kind", "text")):
		var b := UI.button(t[1], UI.BUTTON, 14, 10)
		b.name = "To_" + str(t[0]).replace(":", "_")
		b.custom_minimum_size = Vector2(150, 38)
		b.pressed.connect(func(): choose(t[0]))
		grid.add_child(b)
	var cancel := UI.button("취소", UI.BUTTON_CLEAR, 14, 10)
	cancel.name = "Cancel"
	cancel.pressed.connect(queue_free)
	v.add_child(cancel)
	await get_tree().process_frame
	if is_instance_valid(panel):
		panel.reset_size()
		panel.position = Vector2((UI.stage.x - panel.size.x) / 2.0, maxf(20.0, UI.stage.y - panel.size.y - 100))


func choose(target: String) -> String:
	var msg := send(target, item)
	if msg != "":
		UI.notify_ex.emit("보내기", msg, 0, {"quiet": true})
		Audio.sfx("tap")
	else:
		UI.notify.emit("보내기", "보내지 못했어요", 0)
	queue_free()
	return msg
