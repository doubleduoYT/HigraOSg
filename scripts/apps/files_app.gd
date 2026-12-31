extends Control
## 파일 관리자 (앱 11, 엔트리판 623): 셸의 가상 파일 시스템을 창으로 본다.
## 위: `위로` + 지금 경로. 목록: 지금 폴더 바로 아래 항목(폴더는 "/"), 누르면 폴더는 들어가고 파일은 내용을 본다.
## 엔트리판은 6줄씩 쪽을 넘겼고 Godot판은 굴려 본다. 읽기 전용(고치기는 셸·메모에서). 처음 경로 /home/guest.

var path := VFS.HOME
var viewing := ""
var path_label: Label
var list: VBoxContainer
var viewer: RichTextLabel
var scroll: ScrollContainer
var picture: TextureRect
var actions: HFlowContainer
var sort_pick: OptionButton
var sort_by := "name"
var rename_row: HBoxContainer
var rename_edit: LineEdit
var restore_btn: Button
## v1.5.0g: 보기 ("" 폴더 · "@recent" 최근 · "@fav" 즐겨찾기 · "@photos" 사진), 여러 개 고르기
var view := ""
var selecting := false
var selected: Array = []
var select_bar: HFlowContainer
var move_pick: OptionButton
var fav_btn: Button
const SORTS := ["name", "date", "size"]
## 기기 안의 진짜 파일 (집 폴더 맨 위에 보임, 읽기만): [보이는 이름, 경로 또는 "@settings"]
const DEVICE := [["그림판 그림.png", "user://paint.png"], ["설정.json", "@settings"]]


func _ready() -> void:
	var v := UI.app_root(self, 10, 8)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	var up := UI.button("◀ 위로", UI.BUTTON, 15)
	up.name = "Up"
	up.pressed.connect(go_up)
	top.add_child(up)
	path_label = UI.label("", 16)
	path_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path_label.clip_text = true
	top.add_child(path_label)
	var imp := UI.button("가져오기", UI.BUTTON, 14, 10)
	imp.name = "Import"
	imp.tooltip_text = tr("기기의 글 파일을 지금 폴더로 가져와요 (1MB까지)")
	imp.pressed.connect(func():
		Perm.ask(self, 11, "files", func(): UI.pick_file(self, PackedStringArray(["*.txt, *.md, *.json, *.csv, *.log, *.png, *.jpg, *.jpeg, *.webp, *.mp3, *.ogg ; 글·그림·음악"]), ".txt,.md,.json,.csv,.log,text/plain,image/*,audio/mpeg,audio/ogg,.mp3,.ogg", import_bytes)))
	top.add_child(imp)
	sort_pick = OptionButton.new()
	sort_pick.name = "Sort"
	for n in ["이름", "날짜", "크기"]:
		sort_pick.add_item(n)
	sort_pick.tooltip_text = tr("정렬")
	sort_pick.item_selected.connect(func(i: int):
		sort_by = SORTS[i]
		refresh())
	top.add_child(sort_pick)
	var vrow := HFlowContainer.new()
	vrow.name = "Views"
	vrow.add_theme_constant_override("h_separation", 6)
	vrow.add_theme_constant_override("v_separation", 4)
	v.add_child(vrow)
	for x in [["폴더", ""], ["최근", "@recent"], ["☆ 즐겨찾기", "@fav"], ["사진", "@photos"]]:
		var vb := UI.button(x[0], UI.BUTTON, 13, 8)
		vb.name = "View" + (str(x[1]).substr(1) if x[1] != "" else "folder")
		var key: String = x[1]
		vb.pressed.connect(func(): set_view(key))
		vrow.add_child(vb)
	var selb := UI.button("고르기", UI.BUTTON, 13, 8)
	selb.name = "Select"
	selb.tooltip_text = tr("여러 파일을 골라 한 번에 옮기기·지우기·보내기")
	selb.pressed.connect(func(): set_selecting(not selecting))
	vrow.add_child(selb)
	select_bar = HFlowContainer.new()
	select_bar.name = "SelectBar"
	select_bar.add_theme_constant_override("h_separation", 6)
	select_bar.visible = false
	v.add_child(select_bar)
	move_pick = OptionButton.new()
	move_pick.name = "MoveTo"
	move_pick.fit_to_longest_item = false
	move_pick.custom_minimum_size.x = 120
	move_pick.clip_text = true
	select_bar.add_child(move_pick)
	for a in [["옮기기", func(): move_selected(_move_target()), "MoveSel"], ["보내기", share_selected, "ShareSel"], ["휴지통으로", trash_selected, "TrashSel"]]:
		var sb := UI.button(a[0], UI.BUTTON_CLEAR if a[2] == "TrashSel" else UI.BUTTON, 13, 8)
		sb.name = a[2]
		sb.pressed.connect(a[1])
		select_bar.add_child(sb)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	viewer = RichTextLabel.new()
	viewer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	viewer.selection_enabled = true
	viewer.add_theme_font_override("normal_font", UI.mono)
	viewer.add_theme_font_size_override("normal_font_size", 15)
	viewer.add_theme_stylebox_override("normal", UI.box(UI.DISPLAY, 10))
	viewer.visible = false
	v.add_child(viewer)
	picture = TextureRect.new()
	picture.name = "Picture"
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.visible = false
	v.add_child(picture)
	actions = HFlowContainer.new()
	actions.name = "Actions"
	actions.add_theme_constant_override("h_separation", 6)
	actions.add_theme_constant_override("v_separation", 6)
	actions.visible = false
	v.add_child(actions)
	for a in [["메모로 열기", open_in_notes, "ToNotes"], ["☆", toggle_fav, "Fav"], ["보내기", share_viewing, "Share"], ["내보내기", export_viewing, "Export"], ["바탕화면에 놓기", func(): _main_call("toggle_shortcut", ["file", viewing]), "Pin"],
			["이름 바꾸기", start_rename, "Rename"], ["휴지통으로", trash_viewing, "Trash"], ["되살리기", restore_viewing, "Restore"]]:
		var ab := UI.button(a[0], UI.BUTTON_CLEAR if a[2] == "Trash" else UI.BUTTON, 14, 10)
		ab.name = a[2]
		ab.pressed.connect(a[1])
		actions.add_child(ab)
	restore_btn = actions.get_node("Restore")
	fav_btn = actions.get_node("Fav")
	fav_btn.tooltip_text = tr("즐겨찾기")
	rename_row = HBoxContainer.new()
	rename_row.name = "RenameRow"
	rename_row.visible = false
	v.add_child(rename_row)
	rename_edit = LineEdit.new()
	rename_edit.name = "NewName"
	rename_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rename_edit.text_submitted.connect(func(t: String): rename_viewing(t))
	rename_row.add_child(rename_edit)
	var ok := UI.button("바꾸기", UI.BUTTON_OP, 14, 10)
	ok.pressed.connect(func(): rename_viewing(rename_edit.text))
	rename_row.add_child(ok)
	var cancel := UI.button("취소", UI.BUTTON, 14, 10)
	cancel.pressed.connect(func(): rename_row.visible = false)
	rename_row.add_child(cancel)
	up.set_drag_forwarding(Callable(), _can_drop.bind(".."), _drop.bind(".."))
	refresh()
	UI.fs.changed.connect(refresh)


func refresh() -> void:
	if not is_inside_tree():
		return
	picture.visible = false
	actions.visible = false
	if viewing.begins_with("@device:"):
		var target: String = viewing.substr(8)
		path_label.text = target
		scroll.visible = false
		if target == "@settings":
			viewer.text = UI.export_settings()
			viewer.visible = true
		else:
			var img := Image.load_from_file(ProjectSettings.globalize_path(target))
			picture.texture = ImageTexture.create_from_image(img) if img else null
			picture.visible = true
			viewer.visible = false
		return
	if viewing != "" and UI.fs.exists(viewing):
		path_label.text = viewing
		_add_recent(viewing)
		fav_btn.text = "★" if UI.fav_files.has(viewing) else "☆"
		viewer.text = UI.fs.read(viewing)
		viewer.visible = true
		scroll.visible = false
		actions.visible = true
		var in_trash := VFS.parent(viewing) == VFS.TRASH
		for c in actions.get_children():
			c.visible = (c.name == "Restore") == in_trash or (in_trash and c.name == "Export")
		return
	viewing = ""
	select_bar.visible = selecting
	if view != "":
		_refresh_view()
		return
	if not UI.fs.is_dir(path):
		path = VFS.HOME if UI.fs.is_dir(VFS.HOME) else "/"
	path_label.text = path
	viewer.visible = false
	scroll.visible = true
	for c in list.get_children():
		c.queue_free()
	var names: Array = Array(UI.fs.children(path)).filter(func(n): return path == VFS.TRASH or not str(n).begins_with("."))
	names = sorted_names(path, names)
	if path == VFS.TRASH:
		var eb := UI.button("휴지통 비우기", UI.BUTTON_CLEAR, 14, 10)
		eb.name = "EmptyTrash"
		eb.pressed.connect(func():
			UI.fs.empty_trash()
			UI.notify.emit("파일", "휴지통을 비웠어요", 11))
		list.add_child(eb)
		list.add_child(UI.label("30일이 지나면 저절로 비워져요", 13, UI.DIM))
	if path == VFS.HOME and UI.fs.is_dir(VFS.TRASH) and not UI.fs.children(VFS.TRASH).is_empty():
		var tb := UI.button("◆ " + tr("휴지통") + " (%d)" % UI.fs.children(VFS.TRASH).size(), UI.DISPLAY, 16, 8)
		tb.name = "TrashDir"
		tb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tb.custom_minimum_size.y = 34
		tb.pressed.connect(func():
			path = VFS.TRASH
			refresh())
		list.add_child(tb)
	if path == VFS.HOME:
		for d in DEVICE:
			if d[1] == "@settings" or FileAccess.file_exists(d[1]):
				var db := UI.button("◆ " + tr(d[0]), UI.DISPLAY, 16, 8)
				db.alignment = HORIZONTAL_ALIGNMENT_LEFT
				db.custom_minimum_size.y = 34
				db.tooltip_text = tr("기기 안의 파일 (읽기만)")
				var target: String = d[1]
				db.pressed.connect(func():
					viewing = "@device:" + target
					refresh())
				list.add_child(db)
	if names.is_empty():
		list.add_child(UI.label("(비어 있음)", 15, UI.DIM))
	for n: String in names:
		var is_dir := n.ends_with("/")
		var b := UI.button(("● " if is_dir else "   ") + n, UI.BUTTON if is_dir else UI.DISPLAY, 16, 8)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 34
		b.pressed.connect(open.bind(n))
		# 끌어서 폴더(또는 ◀ 위로)에 놓으면 옮김
		var full := ("/" if path == "/" else path + "/") + n.trim_suffix("/")
		if not is_dir:
			_decorate(b, full)
		b.set_drag_forwarding(_drag.bind(full, b.text), _can_drop.bind(full if is_dir else ""), _drop.bind(full if is_dir else ""))
		list.add_child(b)


## ---- v1.5.0g: 미리보기·최근·즐겨찾기·사진·여러 개 고르기 ----
## 글 파일 첫 줄 (미리보기)
static func preview_line(p: String) -> String:
	if not UI.fs.exists(p) or UI.fs.is_dir(p):
		return ""
	for l in UI.fs.read(p).split("\n", false):
		var s := l.strip_edges()
		if s != "":
			return s.left(36)
	return ""


## 파일 줄 단추: 첫 줄 미리보기를 붙이고, 고르기 중이면 누르면 고름
func _decorate(b: Button, full: String) -> void:
	var pv := preview_line(full)
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if UI.fav_files.has(full):
		b.text = "★" + b.text.substr(1) if b.text.begins_with(" ") else "★ " + b.text
	if pv != "":
		b.text += "   — " + pv
	if selecting:
		b.text = ("☑ " if selected.has(full) else "☐ ") + b.text.strip_edges()
		for c in b.pressed.get_connections():
			b.pressed.disconnect(c.callable)
		b.pressed.connect(func():
			toggle_selected(full)
			refresh())


func _add_recent(p: String) -> void:
	if p.begins_with("@") or VFS.parent(p) == VFS.TRASH:
		return
	var r: Array = UI.recent_files.duplicate()
	r.erase(p)
	r.push_front(p)
	UI.recent_files = r


func toggle_fav() -> bool:
	if viewing == "":
		return false
	var f: Array = UI.fav_files.duplicate()
	var on := not f.has(viewing)
	if on:
		f.append(viewing)
	else:
		f.erase(viewing)
	UI.fav_files = f
	fav_btn.text = "★" if on else "☆"
	return on


func set_view(v: String) -> void:
	view = v
	viewing = ""
	refresh()


func _refresh_view() -> void:
	path_label.text = {"@recent": tr("최근"), "@fav": tr("즐겨찾기"), "@photos": tr("사진")}.get(view, "")
	viewer.visible = false
	scroll.visible = true
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	if view == "@photos":
		_fill_photos()
		return
	var src: Array = UI.recent_files if view == "@recent" else UI.fav_files
	var shown := 0
	for p: String in src:
		if not UI.fs.exists(p) or UI.fs.is_dir(p):
			continue
		var b := UI.button("   " + p.get_file(), UI.DISPLAY, 16, 8)
		b.name = "F%d" % shown
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 34
		b.tooltip_text = p
		b.pressed.connect(func():
			path = VFS.parent(p)
			view = ""
			viewing = p
			refresh())
		_decorate(b, p)
		list.add_child(b)
		shown += 1
	if shown == 0:
		list.add_child(UI.label("최근 연 파일이 없어요" if view == "@recent" else "☆을 눌러 즐겨찾기에 넣어요", 15, UI.DIM))


## 사진 보기: 작은 그림 (누르면 사진 앱)
func _fill_photos() -> void:
	var g := GridContainer.new()
	g.name = "Thumbs"
	g.columns = maxi(2, int(size.x / 130))
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	list.add_child(g)
	var dir := "user://photos/"
	var names: Array = Array(DirAccess.get_files_at(dir)) if DirAccess.dir_exists_absolute(dir) else []
	names.sort()
	for n in names:
		var tb := Button.new()
		tb.name = "Thumb_" + str(n).get_basename().validate_node_name()
		tb.custom_minimum_size = Vector2(120, 80)
		tb.icon = preload("res://scripts/apps/photos_app.gd").texture(dir + n)
		tb.expand_icon = true
		tb.tooltip_text = str(n).get_basename()
		tb.add_theme_stylebox_override("normal", UI.box(UI.DISPLAY, 8))
		tb.pressed.connect(func(): UI.request_open.emit(18))
		g.add_child(tb)
	if names.is_empty():
		list.add_child(UI.label("가져온 사진이 없어요", 15, UI.DIM))


func set_selecting(on: bool) -> void:
	selecting = on
	selected.clear()
	if on:
		move_pick.clear()
		for p in UI.fs.order:
			if UI.fs.is_dir(p) and not p.get_file().begins_with(".") and p != VFS.TRASH:
				move_pick.add_item(p)
	refresh()


func toggle_selected(p: String) -> void:
	if selected.has(p):
		selected.erase(p)
	else:
		selected.append(p)


func _move_target() -> String:
	return move_pick.get_item_text(move_pick.selected) if move_pick.selected >= 0 else ""


## 고른 것 옮기기. 옮긴 수
func move_selected(dst: String) -> int:
	var n := 0
	for p in selected:
		if dst != "" and UI.fs.move(p, dst):
			n += 1
	if n > 0:
		UI.notify.emit("파일", tr("%d개를 옮겼어요") % n, 11)
	set_selecting(false)
	return n


func trash_selected() -> int:
	var n := 0
	for p in selected:
		if UI.fs.trash(p) != "":
			n += 1
	if n > 0:
		UI.notify.emit("파일", tr("%d개를 휴지통으로 옮겼어요") % n, 11)
	set_selecting(false)
	return n


## 고른 글 파일들을 이어서 보내기
func share_selected() -> ShareSheet:
	if selected.is_empty():
		return null
	var parts: Array = []
	for p in selected:
		parts.append("# " + p.get_file() + "\n" + UI.fs.read(p))
	var s := ShareSheet.open(self, {"kind": "text", "text": "\n\n".join(parts), "name": tr("파일 %d개") % selected.size()})
	set_selecting(false)
	return s


## 이름·날짜(새것 먼저)·크기(큰 것 먼저). 폴더는 늘 위
func sorted_names(dir: String, names: Array) -> Array:
	var full := func(n): return ("/" if dir == "/" else dir + "/") + str(n).trim_suffix("/")
	var out := names.duplicate()
	out.sort_custom(func(a, b):
		var da: bool = str(a).ends_with("/")
		var db: bool = str(b).ends_with("/")
		if da != db:
			return da
		match sort_by:
			"date":
				var ta := UI.fs.mtime(full.call(a))
				var tb := UI.fs.mtime(full.call(b))
				if ta != tb:
					return ta > tb
			"size":
				var sa := UI.fs.size_of(full.call(a))
				var sb := UI.fs.size_of(full.call(b))
				if sa != sb:
					return sa > sb
		return str(a).naturalnocasecmp_to(str(b)) < 0)
	return out


func start_rename() -> void:
	if viewing == "":
		return
	rename_row.visible = true
	rename_edit.text = viewing.get_file()
	rename_edit.call_deferred("grab_focus")
	rename_edit.select(0, viewing.get_file().get_basename().length())


func rename_viewing(new_name: String) -> bool:
	var dst := ("/" if path == "/" else path + "/") + new_name.strip_edges()
	if not UI.fs.rename(viewing, new_name):
		UI.notify.emit("파일", "이름을 바꿀 수 없어요 (빈 이름·/ 들어감·같은 이름)", 11)
		return false
	rename_row.visible = false
	viewing = dst
	refresh()
	return true


func trash_viewing() -> String:
	if viewing == "":
		return ""
	var t := UI.fs.trash(viewing)
	if t == "":
		UI.notify.emit("파일", "이 파일은 지울 수 없어요", 11)
		return ""
	var name := viewing.get_file()
	viewing = ""
	refresh()
	UI.notify_ex.emit("파일", tr("휴지통으로 옮겼어요: %s") % name, 11, {"actions": [["되돌리기", func(): UI.fs.restore(t)]]})
	return t


func restore_viewing() -> String:
	var back := UI.fs.restore(viewing)
	if back == "":
		return ""
	viewing = ""
	refresh()
	UI.notify.emit("파일", tr("되살렸어요: %s") % back, 11)
	return back


func open(name: String) -> void:
	Audio.sfx("tap")
	var full := ("/" if path == "/" else path + "/") + name.trim_suffix("/")
	if UI.fs.is_dir(full):
		path = full
	else:
		viewing = full
	refresh()


func go_up() -> void:
	Audio.sfx("tap")
	if view != "" and viewing == "":
		view = ""
	elif viewing != "":
		viewing = ""
	else:
		path = VFS.parent(path)
	refresh()


func _drag(_at: Vector2, src: String, text: String) -> Variant:
	var l := UI.label(text.strip_edges(), 15)
	set_drag_preview(l)
	var d := {"vfs_path": src}
	if not UI.fs.is_dir(src):
		d["share"] = share_item(src)   # 다른 앱 창에 놓기 (v1.4.0g)
		d["from"] = UI.window_id_of(self)
	return d


## 보내기 (v1.4.0g): 가상 파일은 글
static func share_item(p: String) -> Dictionary:
	return {"kind": "text", "text": UI.fs.read(p) if UI.fs.exists(p) and not UI.fs.is_dir(p) else "", "vfs": p, "name": p.get_file()}


func share_viewing() -> ShareSheet:
	if viewing == "" or UI.fs.is_dir(viewing):
		return null
	return ShareSheet.open(self, share_item(viewing))


func _can_drop(_at: Vector2, data: Variant, dir: String) -> bool:
	if dir == "" or not data is Dictionary or not data.has("vfs_path"):
		return false
	var target := VFS.parent(path) if dir == ".." else dir
	return target != data.vfs_path and VFS.parent(data.vfs_path) != target


func _drop(_at: Vector2, data: Variant, dir: String) -> void:
	move_to(data.vfs_path, VFS.parent(path) if dir == ".." else dir)


## 옮기기 (끌어 놓기·시험)
func move_to(src: String, dst_dir: String) -> bool:
	var ok := UI.fs.move(src, dst_dir)
	if not ok:
		UI.notify.emit("파일", "옮길 수 없어요 (같은 이름이 있거나 제 안으로)", 11)
	else:
		Audio.sfx("tap")
	return ok


## 바탕화면 바로 가기 등에서: 경로를 바로 보기 (폴더면 들어가기)
func show_path(p: String) -> void:
	if UI.fs.is_dir(p):
		path = p
		viewing = ""
	elif UI.fs.exists(p):
		path = VFS.parent(p)
		viewing = p
	refresh()


func open_in_notes() -> void:
	if viewing == "":
		return
	var p := viewing
	var main := get_tree().current_scene
	if main and "wm" in main:
		main.wm.open(10)
		var w = main.wm.windows.get(10)
		if w and w.content.has_method("open_file"):
			w.content.open_file(p)


func export_viewing() -> void:
	if viewing != "" and UI.fs.exists(viewing):
		UI.save_file(self, viewing.get_file(), UI.fs.read(viewing).to_utf8_buffer())


## 기기 파일 가져오기 (글 파일만, 1MB까지). 같은 이름이 있으면 " (2)"를 붙인다
func import_bytes(name: String, data: PackedByteArray) -> String:
	# 기본 앱 (v1.2.0g): 그림 → 사진(또는 그림판), 음악 → 음악 앱
	var ext := name.get_extension().to_lower()
	if ext in ["png", "jpg", "jpeg", "webp"]:
		return open_image(name, data)
	if ext in ["mp3", "ogg"]:
		var i := Audio.add_user_track(name, data)
		if i < 0:
			UI.notify.emit("음악", "mp3·ogg 파일만, 30MB까지 더할 수 있어요", 2)
			return ""
		UI.request_open.emit(2)
		Audio.play_index(i)
		return "music:" + str(i)
	if data.size() > 1024 * 1024:
		UI.notify.emit("파일", "1MB보다 큰 파일은 가져올 수 없어요", 11)
		return ""
	var text := data.get_string_from_utf8()
	if text == "" and data.size() > 0:
		UI.notify.emit("파일", "글 파일만 가져올 수 있어요", 11)
		return ""
	var base := name.get_file().replace("/", "_")
	var dst := ("/" if path == "/" else path + "/") + base
	var i := 2
	while UI.fs.exists(dst):
		dst = ("/" if path == "/" else path + "/") + "%s (%d).%s" % [base.get_basename(), i, base.get_extension()]
		i += 1
	UI.fs.write(dst, "f", text)
	UI.notify.emit("파일", tr("가져왔어요: %s") % dst.get_file(), 11)
	return dst


## 그림 파일을 기본 앱으로 (설정 › 앱 › 그림 파일 열기)
static func open_image(name: String, data: PackedByteArray) -> String:
	var dst := preload("res://scripts/apps/photos_app.gd").save_image(name, data)
	if dst == "":
		return ""
	if UI.open_image_with == 13:
		# 그림판: 그 그림 위에 이어 그리기
		var img := Image.load_from_file(ProjectSettings.globalize_path(dst))
		if img:
			var k := minf(1.0, minf(800.0 / img.get_width(), 600.0 / img.get_height()))
			if k < 1.0:
				img.resize(int(img.get_width() * k), int(img.get_height() * k), Image.INTERPOLATE_BILINEAR)
			img.save_png("user://paint.png")
	UI.request_open.emit(UI.open_image_with)
	return dst


func _main_call(method: String, args: Array) -> void:
	var main := get_tree().current_scene
	if main and main.has_method(method):
		main.callv(method, args)
