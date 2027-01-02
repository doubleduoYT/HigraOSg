extends Control
## 사진 (앱 18, v1.1.0g): 바탕화면 그림·그림판 그림·내 바탕화면·가져온 그림을 모아 본다.
## 그림을 누르면 크게, ◀ ▶로 넘기고 "바탕화면으로"·"지우기"(가져온 그림만). 가져오기는 기기 파일 권한을 묻는다.
## v1.3.0g 앨범: 위 목록에서 앨범을 고르면 그 사진만. 크게 볼 때 "앨범에 넣기"로 넣고 빼기 (UI.photo_albums).

const DIR := "user://photos/"
const MAX_MB := 8

var grid: GridContainer
var scroll: ScrollContainer
var big: TextureRect
var bar: HFlowContainer
var caption: Label
var items: Array = []      # [{"name", "path", "mine"}]
var current := -1
## 보고 있는 앨범 ("" = 모든 사진)
var album := ""
var album_pick: OptionButton
var album_name: LineEdit
var album_del: Button
var album_menu: PopupMenu
## 편집 (v1.5.0g): 고치는 중인 그림 (null이면 편집 안 함)
var editing: Image
var edit_bar: HFlowContainer
const EDIT_OPS := [["↻ 돌리기", "rotate"], ["⇆ 뒤집기", "flip"], ["밝게", "bright"], ["어둡게", "dark"], ["흑백", "gray"], ["□ 정사각형으로 자르기", "square"], ["가장자리 자르기", "trim"]]


func _ready() -> void:
	var v := UI.app_root(self, 10, 6)
	var top := HBoxContainer.new()
	v.add_child(top)
	var back := UI.button("모두", UI.BUTTON, 14, 10)
	ControlIcon.apply(back, "left")
	back.name = "Back"
	back.pressed.connect(show_grid)
	top.add_child(back)
	caption = UI.label("", 15)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.clip_text = true
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.custom_minimum_size.x = 40
	top.add_child(caption)
	var imp := UI.button("가져오기", UI.BUTTON, 14, 10)
	imp.name = "Import"
	imp.pressed.connect(func(): Perm.ask(self, 18, "photos", func():
		UI.pick_file(self, PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; 그림"]), ".png,.jpg,.jpeg,.webp,image/*", import_bytes)))
	top.add_child(imp)
	var arow := HFlowContainer.new()
	arow.add_theme_constant_override("h_separation", 6)
	arow.add_theme_constant_override("v_separation", 4)
	v.add_child(arow)
	album_pick = OptionButton.new()
	album_pick.name = "Album"
	album_pick.fit_to_longest_item = false
	album_pick.clip_text = true
	album_pick.custom_minimum_size.x = 140
	album_pick.item_selected.connect(_on_album_picked)
	arow.add_child(album_pick)
	album_name = LineEdit.new()
	album_name.name = "AlbumName"
	album_name.placeholder_text = tr("새 앨범 이름")
	album_name.custom_minimum_size.x = 140
	album_name.visible = false
	album_name.text_submitted.connect(func(t: String):
		if create_album(t) != "":
			set_album(t.strip_edges()))
	arow.add_child(album_name)
	album_del = UI.button("앨범 지우기", UI.BUTTON_CLEAR, 13, 10)
	album_del.name = "AlbumDelete"
	album_del.tooltip_text = tr("앨범만 지우고 사진은 남아요")
	album_del.pressed.connect(func(): delete_album(album))
	arow.add_child(album_del)
	album_menu = PopupMenu.new()
	album_menu.name = "AlbumMenu"
	album_menu.id_pressed.connect(func(i: int):
		var names := album_names()
		if current >= 0 and i < names.size():
			toggle_in_album(names[i], items[current].path))
	add_child(album_menu)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	grid = GridContainer.new()
	grid.name = "Grid"
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	big = TextureRect.new()
	big.name = "Big"
	big.size_flags_vertical = Control.SIZE_EXPAND_FILL
	big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	big.visible = false
	big.gui_input.connect(_on_big_input)
	v.add_child(big)
	bar = HFlowContainer.new()
	bar.name = "Bar"
	bar.add_theme_constant_override("h_separation", 6)
	bar.add_theme_constant_override("v_separation", 6)
	bar.visible = false
	v.add_child(bar)
	for a in [["", func(): step(-1), "Prev"], ["", func(): step(1), "Next"], ["바탕화면으로", set_wallpaper, "Wall"], ["앨범에 넣기", _show_album_menu, "AddAlbum"], ["보내기", share_current, "Share"], ["편집", start_edit, "Edit"], ["지우기", delete_current, "Delete"]]:
		var b := UI.button(a[0], UI.BUTTON_CLEAR if a[2] == "Delete" else UI.BUTTON, 14, 10)
		if a[2] == "Prev":
			ControlIcon.apply(b, "left", tr("이전"))
		elif a[2] == "Next":
			ControlIcon.apply(b, "right", tr("다음"))
		b.name = a[2]
		b.pressed.connect(a[1])
		bar.add_child(b)
	edit_bar = HFlowContainer.new()
	edit_bar.name = "EditBar"
	edit_bar.add_theme_constant_override("h_separation", 6)
	edit_bar.add_theme_constant_override("v_separation", 6)
	edit_bar.visible = false
	v.add_child(edit_bar)
	for op in EDIT_OPS:
		var eb := UI.button(op[0], UI.BUTTON, 13, 8)
		eb.name = "Op_" + op[1]
		var o: String = op[1]
		eb.pressed.connect(func(): apply_edit(o))
		edit_bar.add_child(eb)
	for a in [["새 사진으로 저장", save_edit, "SaveEdit"], ["취소", cancel_edit, "CancelEdit"]]:
		var sb := UI.button(a[0], UI.BUTTON_OP if a[2] == "SaveEdit" else UI.BUTTON_CLEAR, 13, 8)
		sb.name = a[2]
		sb.pressed.connect(a[1])
		edit_bar.add_child(sb)
	resized.connect(_columns)
	refresh()


func _columns() -> void:
	grid.columns = maxi(2, int(size.x / 130.0))


## 모든 사진
func collect() -> Array:
	var out: Array = []
	for w in UI.WALLPAPERS:
		if w[1] == "":
			continue   # "밤"은 그림 없이 색만
		out.append({"name": TranslationServer.translate(w[0]), "path": w[1], "mine": false})
	if UI.guest:
		return out   # 손님은 기본 바탕화면만
	if FileAccess.file_exists(UI.CUSTOM_WALL):
		out.append({"name": TranslationServer.translate("내 바탕화면"), "path": UI.CUSTOM_WALL, "mine": false})
	if FileAccess.file_exists("user://paint.png"):
		out.append({"name": TranslationServer.translate("그림판 그림"), "path": "user://paint.png", "mine": false})
	if DirAccess.dir_exists_absolute(DIR):
		var names := Array(DirAccess.get_files_at(DIR))
		names.sort()
		for n in names:
			out.append({"name": str(n).get_basename(), "path": DIR + n, "mine": true})
	return out


static func texture(path: String) -> Texture2D:
	if path == "":
		return null
	if path.begins_with("res://"):
		return load(path)
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	return ImageTexture.create_from_image(img) if img and not img.is_empty() else null


func refresh() -> void:
	_fill_albums()
	items = collect()
	if album != "":
		var keep: Array = UI.photo_albums.get(album, [])
		items = items.filter(func(x): return keep.has(x.path))
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	_columns()
	for i in items.size():
		var b := Button.new()
		b.name = "Photo%d" % i
		b.custom_minimum_size = Vector2(120, 80)
		b.icon = texture(items[i].path)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = items[i].name
		b.add_theme_stylebox_override("normal", UI.box(UI.DISPLAY, 8))
		b.add_theme_stylebox_override("hover", UI.box(UI.DISPLAY.lightened(0.1), 8))
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(open.bind(i))
		var it: Dictionary = items[i]
		b.set_drag_forwarding(func(_at: Vector2) -> Variant:
			b.set_drag_preview(UI.drag_chip("▣ " + str(it.name)))
			return {"share": share_item(it), "from": UI.window_id_of(self)}, Callable(), Callable())
		grid.add_child(b)
	caption.text = tr("사진 %d장") % items.size()
	if items.is_empty() and album != "":
		grid.columns = 1
		var e := UI.label("이 앨범은 비어 있어요. 사진을 크게 보고 \"앨범에 넣기\"를 눌러요", 14, UI.DIM)
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.custom_minimum_size.x = 100
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(e)
	if current >= items.size():
		show_grid()


func open(i: int) -> void:
	if i < 0 or i >= items.size():
		return
	current = i
	big.texture = texture(items[i].path)
	big.visible = true
	bar.visible = true
	scroll.visible = false
	caption.text = "%s  (%d/%d)" % [items[i].name, i + 1, items.size()]
	bar.get_node("Delete").visible = items[i].mine


## 보내기 (v1.4.0g)
static func share_item(it: Dictionary) -> Dictionary:
	return {"kind": "image", "path": it.path, "name": it.name}


func share_current() -> ShareSheet:
	if current < 0:
		return null
	return ShareSheet.open(self, share_item(items[current]))


## ---- 편집 (v1.5.0g): 원본은 두고 새 사진으로 저장 ----
static func edit_image(img: Image, op: String) -> Image:
	var out := img.duplicate() as Image
	if out.is_compressed():
		out.decompress()
	out.convert(Image.FORMAT_RGBA8)
	match op:
		"rotate":
			out.rotate_90(CLOCKWISE)
		"flip":
			out.flip_x()
		"bright", "dark":
			var k := 1.15 if op == "bright" else 0.87
			for y in out.get_height():
				for x in out.get_width():
					var c := out.get_pixel(x, y)
					out.set_pixel(x, y, Color(clampf(c.r * k, 0, 1), clampf(c.g * k, 0, 1), clampf(c.b * k, 0, 1), c.a))
		"gray":
			for y in out.get_height():
				for x in out.get_width():
					var c := out.get_pixel(x, y)
					var l := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
					out.set_pixel(x, y, Color(l, l, l, c.a))
		"square":
			var s := mini(out.get_width(), out.get_height())
			out = out.get_region(Rect2i((out.get_width() - s) / 2, (out.get_height() - s) / 2, s, s))
		"trim":
			var mx := out.get_width() / 10
			var my := out.get_height() / 10
			if out.get_width() >= 10 and out.get_height() >= 10:
				out = out.get_region(Rect2i(mx, my, out.get_width() - mx * 2, out.get_height() - my * 2))
	return out


func start_edit() -> void:
	if current < 0:
		return
	var tex := texture(items[current].path)
	if tex == null:
		return
	editing = tex.get_image()
	# 큰 그림은 편집이 느리니 긴 쪽 1200px로
	var long := maxi(editing.get_width(), editing.get_height())
	if long > 1200:
		editing.resize(editing.get_width() * 1200 / long, editing.get_height() * 1200 / long, Image.INTERPOLATE_BILINEAR)
	bar.visible = false
	edit_bar.visible = true
	caption.text = tr("편집: %s") % items[current].name


func apply_edit(op: String) -> void:
	if editing == null:
		return
	editing = edit_image(editing, op)
	big.texture = ImageTexture.create_from_image(editing)


## 편집한 것을 새 사진으로. 저장한 경로
func save_edit() -> String:
	if editing == null or current < 0:
		return ""
	var dst := save_image(str(items[current].name) + " 편집", editing.save_png_to_buffer())
	cancel_edit()
	if dst != "":
		UI.notify_ex.emit("사진", tr("새 사진으로 저장했어요: %s") % dst.get_file().get_basename(), 18, {"quiet": true})
		refresh()
		for i in items.size():
			if items[i].path == dst:
				open(i)
	return dst


func cancel_edit() -> void:
	editing = null
	edit_bar.visible = false
	if current >= 0 and current < items.size():
		open(current)


func show_grid() -> void:
	if editing != null:
		editing = null
		edit_bar.visible = false
	current = -1
	big.visible = false
	bar.visible = false
	scroll.visible = true
	caption.text = tr("사진 %d장") % items.size()


func step(n: int) -> void:
	if current >= 0 and not items.is_empty():
		open(posmod(current + n, items.size()))


## 크게 볼 때 옆으로 밀면 넘기기
var _press_x := 0.0


func _on_big_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press_x = e.position.x
		elif absf(e.position.x - _press_x) > 60:
			step(-1 if e.position.x > _press_x else 1)


func go_back() -> bool:
	if current >= 0:
		show_grid()
		return true
	return false


func set_wallpaper() -> void:
	if current < 0:
		return
	var p: String = items[current].path
	var idx := -1
	for k in UI.WALLPAPERS.size():
		if UI.WALLPAPERS[k][1] == p:
			idx = k
	if idx >= 0:
		UI.wallpaper = idx
	elif p == UI.CUSTOM_WALL:
		UI.wallpaper = UI.WALLPAPERS.size()
	else:
		var bytes := FileAccess.get_file_as_bytes(p)
		if bytes.is_empty() or not UI.set_custom_wallpaper(bytes):
			UI.notify.emit("사진", "그림을 읽지 못했어요", 18)
			return
	UI.notify.emit("사진", "바탕화면으로 했어요", 18)


func delete_current() -> void:
	if current < 0 or not items[current].mine:
		return
	var gone: String = items[current].path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(gone))
	var al: Dictionary = UI.photo_albums.duplicate(true)
	for k in al:
		al[k].erase(gone)
	UI.photo_albums = al
	var at := current
	refresh()
	if items.is_empty():
		show_grid()
	else:
		open(mini(at, items.size() - 1))


## 그림 가져오기 (png·jpg·webp, 8MB까지) → user://photos/. 저장한 경로 (못 하면 "")
func import_bytes(name: String, data: PackedByteArray) -> String:
	var dst := save_image(name, data)
	if dst != "":
		if album != "":
			toggle_in_album(album, dst)   # 앨범을 보고 있으면 그 앨범에
		refresh()
		open(items.size() - 1)
	return dst


## ---- 앨범 (v1.3.0g) ----
func album_names() -> Array:
	var n: Array = UI.photo_albums.keys()
	n.sort()
	return n


func _fill_albums() -> void:
	if album_pick == null:
		return
	if album != "" and not UI.photo_albums.has(album):
		album = ""
	album_pick.clear()
	album_pick.add_item(tr("모든 사진"))
	var names := album_names()
	for n in names:
		album_pick.add_item("▣ " + str(n))
	album_pick.add_item(tr("+ 새 앨범"))
	album_pick.select(0 if album == "" else names.find(album) + 1)
	album_del.visible = album != ""


func _on_album_picked(i: int) -> void:
	var names := album_names()
	if i == 0:
		set_album("")
	elif i <= names.size():
		set_album(names[i - 1])
	else:
		album_name.visible = true
		album_name.text = ""
		album_name.grab_focus()
		_fill_albums()


func set_album(n: String) -> void:
	album = n if UI.photo_albums.has(n) else ""
	album_name.visible = false
	show_grid()
	refresh()


## 새 앨범. 만든 이름 (못 만들면 "")
func create_album(n: String) -> String:
	n = n.strip_edges().left(24)
	if n == "" or UI.photo_albums.has(n):
		return ""
	var al: Dictionary = UI.photo_albums.duplicate(true)
	al[n] = []
	UI.photo_albums = al
	album_name.visible = false
	return n


func delete_album(n: String) -> void:
	var al: Dictionary = UI.photo_albums.duplicate(true)
	al.erase(n)
	UI.photo_albums = al
	set_album("")


## 사진을 앨범에 넣기/빼기. 넣었으면 true
func toggle_in_album(n: String, path: String) -> bool:
	var al: Dictionary = UI.photo_albums.duplicate(true)
	if not al.has(n):
		return false
	var list: Array = al[n]
	var added := not list.has(path)
	if added:
		list.append(path)
	else:
		list.erase(path)
	UI.photo_albums = al
	UI.notify_ex.emit("사진", tr("'%s' 앨범에 넣었어요") % n if added else tr("'%s' 앨범에서 뺐어요") % n, 18, {"quiet": true})
	if not added and album == n:
		var at := current
		refresh()
		if items.is_empty():
			show_grid()
		elif at >= 0:
			open(mini(at, items.size() - 1))
	return added


func _show_album_menu() -> void:
	if current < 0:
		return
	album_menu.clear()
	var names := album_names()
	if names.is_empty():
		UI.notify_ex.emit("사진", "먼저 위 목록에서 \"+ 새 앨범\"으로 앨범을 만들어요", 18, {"quiet": true})
		return
	for i in names.size():
		album_menu.add_check_item(str(names[i]), i)
		album_menu.set_item_checked(i, (UI.photo_albums[names[i]] as Array).has(items[current].path))
	var b: Control = bar.get_node("AddAlbum")
	album_menu.popup(Rect2i(Vector2i(b.get_screen_position() + Vector2(0, b.size.y)), Vector2i(160, 0)))


## 사진이 보일 때마다 새로 읽기 (파일 앱에서 보낸 그림)
func on_focus() -> void:
	if collect().size() != items.size():
		refresh()


## 그림 바이트 → user://photos/<이름>.png (긴 쪽 1600px까지). 파일 앱도 씀
static func save_image(name: String, data: PackedByteArray) -> String:
	if data.is_empty() or data.size() > MAX_MB * 1024 * 1024:
		UI.notify.emit("사진", "8MB보다 큰 그림은 가져올 수 없어요", 18)
		return ""
	var img := Image.new()
	var ok := FAILED
	for f in [img.load_png_from_buffer, img.load_jpg_from_buffer, img.load_webp_from_buffer]:
		ok = f.call(data)
		if ok == OK:
			break
	if ok != OK or img.is_empty():
		UI.notify.emit("사진", "그림 파일이 아니에요", 18)
		return ""
	# 너무 큰 그림은 긴 쪽 1600px로 줄여 png로 저장
	var long := maxi(img.get_width(), img.get_height())
	if long > 1600:
		img.resize(img.get_width() * 1600 / long, img.get_height() * 1600 / long, Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(DIR)
	var base := name.get_file().get_basename().validate_filename().left(40)
	if base == "":
		base = "photo"
	var dst := DIR + base + ".png"
	var k := 2
	while FileAccess.file_exists(dst):
		dst = DIR + "%s (%d).png" % [base, k]
		k += 1
	if not UI.write_bytes(dst, img.save_png_to_buffer()):
		return ""
	return dst
