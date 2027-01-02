class_name ThemePack
extends RefCounted
## 테마 팩 (v1.0.0g, UI 꾸미기·스토어의 첫 판): .zip 하나 =
##   theme.json {"higraos_theme": 1, "name": "이름", "theme": 0–4, "accent": 0–4, "font_size": 0–2}
##   wallpaper.png (있으면 바탕화면으로)
##   icons/<아이콘 이름>.png (v1.1.0g, 예 icons/calc.png — 앱 아이콘 바꾸기, 512px까지)
##   sounds/<효과음>.ogg (v1.1.0g, open·close·minimize·tap·notify·error·ring)
## 알려진 값만 읽고, 형이 틀린 값은 버린다.

const MAX_BYTES := 16 * 1024 * 1024
const ICON_DIR := "user://theme/icons/"
const SOUND_DIR := "user://theme/sounds/"


## 지금 모습을 팩으로 (바탕화면을 직접 넣었으면 그 그림도)
static func make(name := "") -> PackedByteArray:
	var path := "user://theme_pack.tmp.zip"
	var z := ZIPPacker.new()
	if z.open(path) != OK:
		return PackedByteArray()
	var meta := {"higraos_theme": 1, "name": name if name != "" else UI.user_name + " theme",
		"theme": UI.theme, "accent": UI.accent, "font_size": UI.font_size}
	z.start_file("theme.json")
	z.write_file(JSON.stringify(meta, "  ").to_utf8_buffer())
	z.close_file()
	for dir in [[ICON_DIR, "icons/"], [SOUND_DIR, "sounds/"]]:
		if DirAccess.dir_exists_absolute(dir[0]):
			for f in DirAccess.get_files_at(dir[0]):
				z.start_file(dir[1] + f)
				z.write_file(FileAccess.get_file_as_bytes(dir[0] + f))
				z.close_file()
	if UI.wallpaper == UI.WALLPAPERS.size() and FileAccess.file_exists(UI.CUSTOM_WALL):
		z.start_file("wallpaper.png")
		z.write_file(FileAccess.get_file_as_bytes(UI.CUSTOM_WALL))
		z.close_file()
	z.close()
	var out := FileAccess.get_file_as_bytes(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return out


## 팩 입히기. 팩 이름 (팩이 아니면 "")
static func apply(data: PackedByteArray) -> String:
	if data.size() < 22 or data.size() > MAX_BYTES:
		return ""
	var path := "user://theme_pack.in.zip"
	if not UI.write_bytes(path, data):
		return ""
	var z := ZIPReader.new()
	var name := ""
	if z.open(path) == OK:
		var files := z.get_files()
		if "theme.json" in files:
			var d = JSON.parse_string(z.read_file("theme.json").get_string_from_utf8())
			if d is Dictionary and d.has("higraos_theme"):
				name = str(d.get("name", "?")).left(40)
				if d.get("theme") is float and int(d.theme) >= 0 and int(d.theme) < UI.THEMES.size():
					UI.theme = int(d.theme)
				if d.get("accent") is float and int(d.accent) >= 0 and int(d.accent) < UI.ACCENTS.size():
					UI.accent = int(d.accent)
				if d.get("font_size") is float and int(d.font_size) in [0, 1, 2]:
					UI.font_size = int(d.font_size)
				if "wallpaper.png" in files:
					UI.set_custom_wallpaper(z.read_file("wallpaper.png"))
				var icons_n := 0
				var sounds_n := 0
				for f in files:
					if f.begins_with("icons/") and f.ends_with(".png") and _icon_ok(f.get_file().get_basename()):
						var img := Image.new()
						if img.load_png_from_buffer(z.read_file(f)) == OK and img.get_width() <= 512 and img.get_height() <= 512:
							DirAccess.make_dir_recursive_absolute(ICON_DIR)
							UI.write_bytes(ICON_DIR + f.get_file(), img.save_png_to_buffer())
							icons_n += 1
					elif f.begins_with("sounds/") and f.ends_with(".ogg") and f.get_file().get_basename() in Audio.SFX:
						var b := z.read_file(f)
						if AudioStreamOggVorbis.load_from_buffer(b) != null:
							DirAccess.make_dir_recursive_absolute(SOUND_DIR)
							UI.write_bytes(SOUND_DIR + f.get_file(), b)
							sounds_n += 1
				if icons_n + sounds_n > 0:
					AppIcon.clear_cache()
					Audio.reload_sfx()
					UI.settings_changed.emit("theme")
		z.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return name


static func _icon_ok(n: String) -> bool:
	if n.begins_with("ui_") and ControlIcon.PATHS.has(n.trim_prefix("ui_")):
		return true
	for id in Apps.LIST:
		if Apps.LIST[id].get("icon", Apps.LIST[id].get("tex", "")) == n:
			return true
	return false


## 바꾼 아이콘·효과음을 지우고 기본으로
static func reset_assets() -> void:
	for dir in [ICON_DIR, SOUND_DIR]:
		if DirAccess.dir_exists_absolute(dir):
			for f in DirAccess.get_files_at(dir):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + f))
	AppIcon.clear_cache()
	Audio.reload_sfx()
	UI.settings_changed.emit("theme")


static func has_assets() -> bool:
	for dir in [ICON_DIR, SOUND_DIR]:
		if DirAccess.dir_exists_absolute(dir) and DirAccess.get_files_at(dir).size() > 0:
			return true
	return false
