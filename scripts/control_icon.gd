class_name ControlIcon
extends RefCounted

const PATHS := {
	"close": "M6 6L18 18M18 6L6 18",
	"minimize": "M5 17H19",
	"maximize": "M7 5H17Q19 5 19 7V17Q19 19 17 19H7Q5 19 5 17V7Q5 5 7 5Z",
	"left": "M15 5L8 12L15 19",
	"right": "M9 5L16 12L9 19",
	"prev": "M5 5V19M19 5L8 12L19 19Z",
	"next": "M19 5V19M5 5L16 12L5 19Z",
	"play": "M6 4L19 12L6 20Z",
	"pause": "M8 5V19M16 5V19",
	"user": "M8 8a4 4 0 1 0 8 0a4 4 0 1 0 -8 0M4 21C4 12 20 12 20 21",
	"display": "M3 4H21V17H3ZM12 17V21M8 21H16",
	"lock": "M5 10H19V21H5ZM8 10V7a4 4 0 0 1 8 0V10M12 15V17",
	"hgai": "M12 21L4 13C-2 5 8 1 12 8C16 1 26 5 20 13Z",
	"notify": "M4 17Q6 15 6 10a6 6 0 0 1 12 0Q18 15 20 17ZM10 21H14",
	"auto": "M14 2L4 14H11L10 22L20 10H13Z",
	"apps": "M3 3H10V10H3ZM14 3H21V10H14ZM3 14H10V21H3ZM14 14H21V21H14Z",
	"access": "M10 5a2 2 0 1 0 4 0a2 2 0 1 0 -4 0M4 9L12 11L20 9M12 11V14L7 21M12 14L17 21",
	"sound": "M3 9H7L13 4V20L7 15H3ZM17 9Q20 12 17 15M20 6Q25 12 20 18",
	"language": "M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0M2 12H22M12 2Q3 12 12 22Q21 12 12 2",
	"about": "M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0M12 11V17M12 7V7.2",
}

static func apply(b: Button, key: String, label := "", px := 20) -> void:
	if label != "":
		b.tooltip_text = label
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if b.get_meta("control_icon", "") == key:
		return
	b.set_meta("control_icon", key)
	b.add_theme_constant_override("icon_max_width", px)
	if not b.has_meta("icon_listener"):
		var listener := func(setting: String):
			if setting == "theme":
				_refresh(b)
		b.set_meta("icon_listener", listener)
		b.tree_entered.connect(func():
			UI.settings_changed.connect(listener)
			_refresh(b))
		b.tree_exiting.connect(func(): UI.settings_changed.disconnect(listener))
		if b.is_inside_tree():
			UI.settings_changed.connect(listener)
	_refresh(b)


static func _refresh(b: Button) -> void:
	var key: String = b.get_meta("control_icon")
	var path := "user://theme/icons/ui_" + key + ".png"
	var img := Image.load_from_file(path) if FileAccess.file_exists(path) else null
	if img == null or img.is_empty():
		img = Image.new()
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 24 24"><path fill="none" stroke="#%s" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="%s"/></svg>'
		img.load_svg_from_string(svg % [b.get_theme_color("font_color").to_html(false), PATHS[key]])
	var px := b.get_theme_constant("icon_max_width")
	img.resize(px, px, Image.INTERPOLATE_LANCZOS)
	b.icon = ImageTexture.create_from_image(img)
