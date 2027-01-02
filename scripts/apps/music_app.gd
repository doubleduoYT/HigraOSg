extends Control
## 음악 (앱 2, 엔트리판 music 장면 + MusicService): 곡 이름·만든 이, 막대 스펙트럼, 진행 막대, 이전·재생/일시정지·다음.
## 엔트리판 스펙트럼은 미리 계산한 값을 읽었고, 여기서는 Godot 오디오 버스의 실제 주파수 분석을 쓴다.

const BARS := 24

var title: Label
var artist: Label
var play_btn: Button
var progress: HSlider
var time_label: Label
var bars: Control
var _levels := PackedFloat32Array()
var _analyzer: AudioEffectSpectrumAnalyzerInstance
var _seeking := false
var repeat_btn: Button
var shuffle_btn: Button
var list: ItemList


func _ready() -> void:
	_levels.resize(BARS)
	var v := UI.app_root(self, 14, 8)
	bars = Control.new()
	bars.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bars.custom_minimum_size.y = 80
	bars.draw.connect(_draw_bars)
	v.add_child(bars)
	title = UI.label("", 24, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	artist = UI.label("", 15, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	for l in [title, artist]:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.custom_minimum_size.x = 40
		v.add_child(l)
	var prow := HBoxContainer.new()
	v.add_child(prow)
	progress = HSlider.new()
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress.step = 0.1
	progress.focus_mode = Control.FOCUS_NONE
	progress.drag_started.connect(func(): _seeking = true)
	progress.drag_ended.connect(func(_c: bool):
		_seeking = false
		Audio.seek(progress.value))
	prow.add_child(progress)
	time_label = UI.label("0:00", 13, UI.DIM)
	time_label.custom_minimum_size.x = 72
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prow.add_child(time_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	for item in [["prev", Audio.prev, "Prev"], ["play", Audio.toggle, "Play"], ["next", Audio.next, "Next"]]:
		var b := UI.button("", UI.BUTTON_OP if item[2] == "Play" else UI.BUTTON, 20, 24)
		b.name = item[2]
		b.custom_minimum_size = Vector2(72 if item[2] == "Play" else 56, 48)
		ControlIcon.apply(b, item[0], {"prev": tr("이전 곡"), "next": tr("다음 곡"), "play": tr("재생")}[item[0]])
		b.pressed.connect(item[1])
		row.add_child(b)
		if item[2] == "Play":
			play_btn = b
	var row2 := HFlowContainer.new()   # 좁으면 다음 줄로
	row2.alignment = FlowContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("h_separation", 10)
	row2.add_theme_constant_override("v_separation", 8)
	v.add_child(row2)
	repeat_btn = UI.button("", UI.BUTTON, 15, 16)
	repeat_btn.name = "Repeat"
	repeat_btn.custom_minimum_size = Vector2(84, 34)
	repeat_btn.pressed.connect(Audio.cycle_repeat)
	row2.add_child(repeat_btn)
	shuffle_btn = UI.button("⇄ 섞기", UI.BUTTON, 15, 16)
	shuffle_btn.name = "Shuffle"
	shuffle_btn.custom_minimum_size = Vector2(84, 34)
	shuffle_btn.pressed.connect(Audio.toggle_shuffle)
	row2.add_child(shuffle_btn)
	var list_btn := UI.button("≡ 목록", UI.BUTTON, 15, 16)
	list_btn.name = "ListToggle"
	list_btn.custom_minimum_size = Vector2(84, 34)
	row2.add_child(list_btn)
	var add_btn := UI.button("+ 내 음악", UI.BUTTON, 15, 16)
	add_btn.name = "AddMusic"
	add_btn.tooltip_text = tr("mp3·ogg 파일을 목록에 더해요 (목록에서 오른쪽 단추로 빼기)")
	add_btn.custom_minimum_size = Vector2(96, 34)
	add_btn.pressed.connect(func():
		Perm.ask(self, 2, "files", func(): UI.pick_file(self, PackedStringArray(["*.mp3, *.ogg ; 음악"]), "audio/mpeg,audio/ogg,.mp3,.ogg", add_music)))
	row2.add_child(add_btn)
	# 곡 목록: ≡ 단추로 스펙트럼 자리와 바꿔 보기. 누르면 그 곡 재생
	list = ItemList.new()
	list.name = "Tracks"
	list.visible = false
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.focus_mode = Control.FOCUS_NONE
	list.add_theme_stylebox_override("panel", UI.box(UI.DISPLAY, 10))
	list.add_theme_font_size_override("font_size", 15)
	_fill_list()
	list.item_clicked.connect(func(i: int, _p: Vector2, b: int):
		if b == MOUSE_BUTTON_RIGHT:
			Audio.remove_user_track(i)
		else:
			Audio.play_index(i))
	v.add_child(list)
	v.move_child(list, 1)
	list_btn.pressed.connect(func():
		list.visible = not list.visible
		bars.visible = not list.visible)
	Audio.music_changed.connect(_update)
	Audio.fetch_progress.connect(func(_i, _f): _update())
	_analyzer = Audio.spectrum()
	_update()


func _fill_list() -> void:
	list.clear()
	for i in Audio.tracks.size():
		var t: Dictionary = Audio.tracks[i]
		var l := int(t.get("length", 0))
		list.add_item("%d. %s — %s   %d:%02d" % [i + 1, t["title"], tr(t["artist"]), l / 60, l % 60])


## 고른 음악 파일 더하고 바로 틀기
func add_music(file_name: String, bytes: PackedByteArray) -> void:
	var i := Audio.add_user_track(file_name, bytes)
	if i < 0:
		UI.notify.emit("음악", "mp3·ogg 파일만, 30MB까지 더할 수 있어요", 0)
		return
	Audio.play_index(i)


func _update() -> void:
	if list.item_count != Audio.tracks.size():
		_fill_list()
	title.text = Audio.title()
	artist.text = Audio.artist()
	if Audio.waiting() and Audio.fetching == Audio.index:
		artist.text = tr("곡을 받는 중… %d%%") % int(Audio.fetch_frac * 100)
	ControlIcon.apply(play_btn, "pause" if Audio.playing else "play", tr("일시 정지") if Audio.playing else tr("재생"))
	progress.max_value = Audio.length()
	repeat_btn.text = tr({"all": "⇆ 전체", "one": "⇆ 한 곡", "off": "→ 끔"}[Audio.repeat])
	repeat_btn.tooltip_text = tr({"all": "목록 반복", "one": "한 곡 반복", "off": "반복 안 함"}[Audio.repeat])
	var on := UI.BUTTON_OP
	repeat_btn.add_theme_stylebox_override("normal", UI.box(UI.BUTTON if Audio.repeat == "off" else on, 16))
	shuffle_btn.add_theme_stylebox_override("normal", UI.box(on if Audio.shuffle else UI.BUTTON, 16))
	shuffle_btn.tooltip_text = tr("곡 섞기")
	for i in list.item_count:
		list.set_item_custom_fg_color(i, UI.ACCENT if i == Audio.index else UI.TEXT)


func _process(delta: float) -> void:
	if not _seeking:
		progress.value = Audio.position()
	var p := int(Audio.position())
	var l := int(Audio.length())
	time_label.text = "%d:%02d / %d:%02d" % [p / 60, p % 60, l / 60, l % 60]
	for i in BARS:
		var target := 0.0
		if _analyzer and Audio.playing:
			var lo := 40.0 * pow(2.0, i * 9.0 / BARS)
			var hi := 40.0 * pow(2.0, (i + 1) * 9.0 / BARS)
			var m := _analyzer.get_magnitude_for_frequency_range(lo, hi).length()
			target = clampf((linear_to_db(m) + 60.0) / 60.0, 0.0, 1.0)
		_levels[i] = lerpf(_levels[i], target, minf(1.0, delta * 12.0))
	bars.queue_redraw()


func _draw_bars() -> void:
	var w := bars.size.x / BARS
	for i in BARS:
		var h := maxf(4.0, _levels[i] * bars.size.y)
		var c := Color.from_hsv(0.52 + 0.3 * i / BARS, 0.6, 1.0)
		bars.draw_rect(Rect2(i * w + 2, bars.size.y - h, w - 4, h), c)
