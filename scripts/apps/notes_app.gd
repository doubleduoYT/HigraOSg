extends Control
## 메모 (앱 10, 엔트리판 618): 셸 가상 파일 /home/guest/notes.txt를 보여 주고 고친다. 셸에서 `cat notes.txt`로 같은 내용.
## 엔트리판은 줄 추가·마지막 줄 지우기·모두 지우기만 됐고, Godot판은 글 상자에서 바로 고치면 0.6초 뒤 저장된다.
## 파일이 지워졌으면(셸 rm) 쓸 때 다시 만든다.

const PATH := "/home/guest/notes.txt"
## v1.0.0g: 메모 여러 장 — notes.txt와 ~/notes/ 폴더의 .txt. 창마다 다른 메모를 열 수 있다
const DIR := "/home/guest/notes"

var path := PATH
var picker: OptionButton
var edit: TextEdit
var status: Label
var pin_btn: Button
var find: LineEdit
var _dirty := 0.0
var _loading := false


func _ready() -> void:
	var v := UI.app_root(self, 10, 6)
	var top := HBoxContainer.new()
	v.add_child(top)
	picker = OptionButton.new()
	picker.name = "Pick"
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.clip_text = true
	picker.custom_minimum_size.x = 60
	picker.item_selected.connect(func(i: int): open_file(picker.get_item_metadata(i)))
	top.add_child(picker)
	var add := UI.button("+", UI.BUTTON_OP, 18, 12)
	add.name = "New"
	add.tooltip_text = tr("새 메모")
	add.pressed.connect(new_note)
	add.custom_minimum_size.x = 36
	top.add_child(add)
	pin_btn = UI.button("☆", UI.BUTTON, 18, 12)
	pin_btn.name = "PinNote"
	pin_btn.tooltip_text = tr("맨 위에 고정")
	pin_btn.pressed.connect(toggle_pin)
	pin_btn.custom_minimum_size.x = 36
	top.add_child(pin_btn)
	var share := UI.button("보내기", UI.BUTTON, 14, 12)
	share.name = "Share"
	share.tooltip_text = tr("고른 글(없으면 메모 전체)을 다른 앱으로")
	share.pressed.connect(share_note)
	top.add_child(share)
	var row2 := HFlowContainer.new()
	row2.add_theme_constant_override("h_separation", 6)
	row2.add_theme_constant_override("v_separation", 4)
	v.add_child(row2)
	find = LineEdit.new()
	find.name = "Find"
	find.placeholder_text = tr("메모 찾기")
	find.clear_button_enabled = true
	find.custom_minimum_size.x = 150
	find.text_changed.connect(func(t: String): search(t))
	row2.add_child(find)
	var chk := UI.button("□ 할 일", UI.BUTTON, 14, 10)
	chk.name = "Check"
	chk.tooltip_text = tr("이 줄을 할 일로 (앞의 □를 누르면 체크)")
	chk.pressed.connect(make_todo)
	row2.add_child(chk)
	status = UI.label("", 13, UI.DIM)
	row2.add_child(status)
	var clear := UI.button("모두 지우기", UI.BUTTON_CLEAR, 14)
	clear.pressed.connect(func():
		edit.text = ""
		_save())
	row2.add_child(clear)
	edit = TextEdit.new()
	edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.add_theme_font_size_override("font_size", 18)
	edit.add_theme_stylebox_override("normal", UI.box(UI.DISPLAY, 10))
	edit.add_theme_stylebox_override("focus", UI.box(UI.DISPLAY, 10, UI.BUTTON_OP, 1))
	edit.text_changed.connect(func():
		if not _loading:
			_dirty = 0.6
			status.text = "고치는 중…")
	edit.gui_input.connect(_on_edit_input)
	v.add_child(edit)
	v.add_child(AskBar.make(10, func() -> String: return edit.text))
	_load()
	UI.fs.changed.connect(_on_fs_changed)


## 보내기 (v1.4.0g): 고른 글이 있으면 그것만
func share_note() -> ShareSheet:
	var t := edit.get_selected_text() if edit.has_selection() else edit.text
	if t.strip_edges() == "":
		return null
	return ShareSheet.open(self, {"kind": "text", "text": t, "vfs": path if not edit.has_selection() else "", "name": path.get_file()})


func on_focus() -> void:
	if edit:
		edit.call_deferred("grab_focus")


func _load() -> void:
	_loading = true
	edit.text = UI.fs.read(path) if UI.fs.exists(path) and not UI.fs.is_dir(path) else ""
	_loading = false
	status.text = "저장됨"
	_fill_picker()
	if pin_btn:
		pin_btn.text = "★" if UI.pinned_notes.has(path) else "☆"


## 메모 목록 (notes.txt + ~/notes/*.txt). 고정한 메모가 먼저, 찾기 칸에 글이 있으면 그 글이 든 메모만
func files() -> Array:
	var out: Array = [PATH]
	if UI.fs.is_dir(DIR):
		for n in UI.fs.children(DIR):
			if not n.ends_with("/") and n.ends_with(".txt"):
				out.append(DIR + "/" + n)
	var q := find.text.strip_edges().to_lower() if find else ""
	if q != "":
		out = out.filter(func(p): return p == path or p.get_file().to_lower().contains(q) or (UI.fs.exists(p) and UI.fs.read(p).to_lower().contains(q)))
	var pinned := out.filter(func(p): return UI.pinned_notes.has(p))
	out = pinned + out.filter(func(p): return not UI.pinned_notes.has(p))
	if not path in out:
		out.append(path)
	return out


func toggle_pin() -> void:
	var a: Array = UI.pinned_notes.duplicate()
	if a.has(path):
		a.erase(path)
	else:
		a.append(path)
	UI.pinned_notes = a
	_fill_picker()


## 찾기: 목록을 줄이고 글 상자에서 표시. 찾은 메모 수
func search(q: String) -> int:
	edit.set_search_text(q)
	edit.set_search_flags(0)
	edit.queue_redraw()
	_fill_picker()
	if q.strip_edges() != "":
		var r := edit.search(q, 0, 0, 0)
		if r.x >= 0:
			edit.set_caret_line(r.y)
			edit.set_caret_column(r.x)
			edit.center_viewport_to_caret()
	return files().size()


## 지금 줄 앞에 "□ " (이미 있으면 그대로)
func make_todo() -> void:
	var ln := edit.get_caret_line()
	var t := edit.get_line(ln)
	if not (t.begins_with("□ ") or t.begins_with("▣ ")):
		edit.set_line(ln, "□ " + t)
		_changed_by_code()


## 줄 앞의 □/▣를 누르면 체크 바꾸기
func toggle_todo(ln: int) -> bool:
	var t := edit.get_line(ln)
	if t.begins_with("□ "):
		edit.set_line(ln, "▣ " + t.substr(2))
	elif t.begins_with("▣ "):
		edit.set_line(ln, "□ " + t.substr(2))
	else:
		return false
	_changed_by_code()
	return true


func _changed_by_code() -> void:
	_dirty = 0.6
	status.text = tr("고치는 중…")


func _on_edit_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		var pos := edit.get_line_column_at_pos(Vector2i(e.position), false)
		if pos.x >= 0 and pos.x <= 1 and pos.y >= 0 and toggle_todo(pos.y):
			Audio.sfx("tap")
		elif pos.x >= 0 and pos.x <= 1 and pos.y >= 0:
			play_recording_line(pos.y)


## "♪ 녹음: 이름" 줄 앞 ♪를 누르면 녹음기에서 듣기 (v1.3.0g)
func play_recording_line(ln: int) -> bool:
	var t := edit.get_line(ln)
	var mark := RecorderApp.NOTE_MARK
	if not t.begins_with(mark):
		return false
	RecorderApp.pending_play = t.substr(mark.length()).strip_edges()
	UI.request_open.emit(20)
	return true


func _fill_picker() -> void:
	if picker == null:
		return
	picker.clear()
	var fl := files()
	for i in fl.size():
		picker.add_item(("★ " if UI.pinned_notes.has(fl[i]) else "") + str(fl[i]).get_file())
		picker.set_item_metadata(i, fl[i])
		if fl[i] == path:
			picker.select(i)


func open_file(p: String) -> void:
	if _dirty > 0.0:
		_save()
	path = p
	_load()
	if find and find.text != "":
		edit.set_search_text(find.text)


## 새 메모: ~/notes/메모 N.txt
func new_note() -> String:
	if not UI.fs.is_dir(DIR):
		UI.fs.write(DIR, "d", "")
	var i := 1
	while UI.fs.exists(DIR + "/" + tr("메모") + " %d.txt" % i):
		i += 1
	var p := DIR + "/" + tr("메모") + " %d.txt" % i
	UI.fs.write(p, "f", "")
	open_file(p)
	edit.call_deferred("grab_focus")
	return p


func _on_fs_changed() -> void:
	# 셸에서 바꿨으면 다시 읽기 (고치는 중이 아닐 때)
	if _dirty <= 0.0 and UI.fs.exists(path) and UI.fs.read(path) != edit.text:
		_load()
	elif _dirty <= 0.0 and picker and picker.item_count != files().size():
		_fill_picker()


func _process(delta: float) -> void:
	if _dirty > 0.0:
		_dirty -= delta
		if _dirty <= 0.0:
			_save()


func _save() -> void:
	_dirty = 0.0
	if UI.fs.is_dir(path):
		status.text = "저장 못 함 (폴더)"
		return
	UI.fs.write(path, "f", edit.text)
	status.text = "저장됨"


func _exit_tree() -> void:
	if _dirty > 0.0:
		_save()
