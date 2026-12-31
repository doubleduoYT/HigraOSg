class_name RecorderApp
extends Control
## 녹음기 (앱 20, v1.2.0g): 마이크 → user://recordings/*.wav. 처음 쓸 때 마이크 권한을 묻는다 (Perm).
## 목록에서 듣기·이름 바꾸기·지우기, 파형 보기. 마이크가 없거나 막히면 "소리가 들어오지 않았어요".
## v1.3.0g: "메모에 붙이기"는 메모에 "♪ 녹음: 이름" 줄을 넣고, 메모에서 그 줄 앞 ♪를 누르면 여기서 듣는다.

const NOTE_MARK := "♪ 녹음: "
## 메모에서 들으라고 한 녹음 이름 (창이 열리면 바로 듣기)
static var pending_play := ""

const DIR := "user://recordings/"
const MAX_SEC := 600
const BUS := "Record"

var rec_btn: Button
var time_label: Label
var level: ProgressBar
var list: VBoxContainer
var wave: Control
var status: Label
var rename_edit: LineEdit
var acts: HFlowContainer
var player: AudioStreamPlayer
var _mic: AudioStreamPlayer
var _effect: AudioEffectRecord
var recording := false
var _rec_start := 0
var selected := ""
var peaks := PackedFloat32Array()


func _ready() -> void:
	var v := UI.app_root(self, 10, 6)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	rec_btn = UI.button("● 녹음", UI.CLOSE, 16, 12)
	rec_btn.name = "Record"
	rec_btn.custom_minimum_size = Vector2(96, 40)
	rec_btn.pressed.connect(toggle_record)
	top.add_child(rec_btn)
	var tb := VBoxContainer.new()
	tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tb)
	time_label = UI.label("0:00", 20)
	time_label.custom_minimum_size.x = 40
	time_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	tb.add_child(time_label)
	level = ProgressBar.new()
	level.show_percentage = false
	level.custom_minimum_size.y = 6
	level.max_value = 1.0
	tb.add_child(level)
	wave = Control.new()
	wave.name = "Wave"
	wave.custom_minimum_size.y = 56
	wave.draw.connect(_draw_wave)
	v.add_child(wave)
	acts = HFlowContainer.new()
	acts.name = "Actions"
	acts.add_theme_constant_override("h_separation", 6)
	v.add_child(acts)
	for a in [["▶ 듣기", play_selected, "Play"], ["■ 멈추기", stop_play, "Stop"], ["메모에 붙이기", attach_to_note, "Attach"], ["보내기", share_selected, "Share"], ["이름 바꾸기", start_rename, "Rename"], ["지우기", delete_selected, "Delete"]]:
		var b := UI.button(a[0], UI.BUTTON_CLEAR if a[2] == "Delete" else UI.BUTTON, 13, 10)
		b.name = a[2]
		b.pressed.connect(a[1])
		acts.add_child(b)
	rename_edit = LineEdit.new()
	rename_edit.name = "NewName"
	rename_edit.visible = false
	rename_edit.custom_minimum_size.x = 140
	rename_edit.text_submitted.connect(func(t): rename_selected(t))
	acts.add_child(rename_edit)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	list = VBoxContainer.new()
	list.name = "List"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	status = UI.label("", 13, UI.DIM)
	status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(status)
	player = AudioStreamPlayer.new()
	add_child(player)
	refresh()


func _exit_tree() -> void:
	if recording:
		stop_record()


## 녹음 버스 (소리는 내보내지 않음) + 녹음 효과
func _setup_bus() -> int:
	var b := AudioServer.get_bus_index(BUS)
	if b < 0:
		AudioServer.add_bus()
		b = AudioServer.bus_count - 1
		AudioServer.set_bus_name(b, BUS)
		AudioServer.set_bus_mute(b, true)
		AudioServer.add_bus_effect(b, AudioEffectRecord.new())
	_effect = AudioServer.get_bus_effect(b, 0) as AudioEffectRecord
	return b


func toggle_record() -> void:
	if recording:
		stop_record()
	else:
		Perm.ask(self, 20, "mic", start_record)


func start_record() -> void:
	if recording:
		return
	stop_play()
	_setup_bus()
	if _mic == null:
		_mic = AudioStreamPlayer.new()
		_mic.stream = AudioStreamMicrophone.new()
		_mic.bus = BUS
		add_child(_mic)
	_mic.play()
	_effect.set_recording_active(true)
	recording = true
	_rec_start = Time.get_ticks_msec()
	rec_btn.text = tr("■ 멈추기")
	status.text = tr("녹음 중…")


## 멈추고 저장. 저장한 경로 (소리가 없으면 "")
func stop_record() -> String:
	if not recording:
		return ""
	recording = false
	rec_btn.text = tr("● 녹음")
	level.value = 0
	var wav: AudioStreamWAV = _effect.get_recording() if _effect else null
	if _effect:
		_effect.set_recording_active(false)
	if _mic:
		_mic.stop()
	if wav == null or wav.data.size() < 64:
		status.text = tr("소리가 들어오지 않았어요. 마이크와 권한을 확인해 주세요")
		return ""
	return save_recording(wav)


## AudioStreamWAV → user://recordings/녹음 YYYY-MM-DD HH.MM.wav
func save_recording(wav: AudioStreamWAV, name := "") -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	if name == "":
		var t := Time.get_datetime_dict_from_system()
		name = tr("녹음") + " %04d-%02d-%02d %02d.%02d" % [t.year, t.month, t.day, t.hour, t.minute]
	var path := DIR + name + ".wav"
	var k := 2
	while FileAccess.file_exists(path):
		path = DIR + "%s (%d).wav" % [name, k]
		k += 1
	if wav.save_to_wav(path) != OK:
		status.text = tr("저장하지 못했어요")
		return ""
	status.text = tr("저장했어요: %s") % path.get_file().get_basename()
	refresh()
	select(path)
	return path


func _process(_d: float) -> void:
	if pending_play != "":
		play_name(pending_play)
		pending_play = ""
	if recording:
		var secs := (Time.get_ticks_msec() - _rec_start) / 1000
		time_label.text = "%d:%02d" % [secs / 60, secs % 60]
		var b := AudioServer.get_bus_index(BUS)
		if b >= 0:
			level.value = clampf(db_to_linear(AudioServer.get_bus_peak_volume_left_db(b, 0)) * 2.0, 0, 1)
		if secs >= MAX_SEC:
			stop_record()
	elif player.playing and player.stream:
		var p := player.get_playback_position()
		time_label.text = "%d:%02d" % [int(p) / 60, int(p) % 60]
		wave.queue_redraw()


func files() -> Array:
	if not DirAccess.dir_exists_absolute(DIR):
		return []
	var out := Array(DirAccess.get_files_at(DIR)).filter(func(f): return str(f).ends_with(".wav"))
	out.sort()
	out.reverse()   # 새것 먼저 (이름에 날짜)
	return out.map(func(f): return DIR + f)


func refresh() -> void:
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	var fs := files()
	for i in fs.size():
		var p: String = fs[i]
		var b := UI.button(p.get_file().get_basename(), UI.ACCENT_SOFT if p == selected else UI.BUTTON, 14, 10)
		b.name = "Rec%d" % i
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.pressed.connect(select.bind(p))
		b.set_drag_forwarding(func(_at: Vector2) -> Variant:
			b.set_drag_preview(UI.drag_chip("♪ " + p.get_file().get_basename()))
			return {"share": {"kind": "audio", "path": p, "name": p.get_file().get_basename()}, "from": UI.window_id_of(self)}, Callable(), Callable())
		list.add_child(b)
	if fs.is_empty():
		var e := UI.label("녹음이 없어요. ● 녹음을 눌러 보세요", 14, UI.DIM)
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.custom_minimum_size.x = 60
		list.add_child(e)
	if selected != "" and not fs.has(selected):
		selected = ""
		peaks = PackedFloat32Array()
	acts.visible = selected != ""
	wave.queue_redraw()


func select(path: String) -> void:
	selected = path
	rename_edit.visible = false
	var w := load_wav(path)
	peaks = wave_peaks(w, 120) if w else PackedFloat32Array()
	if w:
		var secs := int(w.get_length())
		time_label.text = "%d:%02d" % [secs / 60, secs % 60]
	refresh()


func play_selected() -> void:
	if selected == "":
		return
	player.stream = load_wav(selected)
	if player.stream:
		player.play()


## 이름으로 골라 듣기 (메모의 ♪ 줄). 없으면 false
func play_name(n: String) -> bool:
	var p := DIR + n + ".wav"
	if not FileAccess.file_exists(p):
		status.text = tr("그 녹음이 없어요 (지웠거나 이름을 바꿨어요)")
		return false
	select(p)
	play_selected()
	return true


## 고른 녹음을 메모(notes.txt) 끝에 "♪ 녹음: 이름" 줄로
func share_selected() -> ShareSheet:
	if selected == "":
		return null
	return ShareSheet.open(self, {"kind": "audio", "path": selected, "name": selected.get_file().get_basename()})


func attach_to_note() -> String:
	if selected == "":
		return ""
	var n := selected.get_file().get_basename()
	var path := "/home/guest/notes.txt"
	var old := UI.fs.read(path) if UI.fs.exists(path) else ""
	UI.fs.write(path, "f", old + ("\n" if old != "" and not old.ends_with("\n") else "") + NOTE_MARK + n + "\n")
	status.text = tr("메모에 붙였어요")
	UI.notify_ex.emit("녹음기", tr("메모에 붙였어요: %s") % n, 20, {"quiet": true, "actions": [["메모 열기", func(): UI.request_open.emit(10)]]})
	return n


func stop_play() -> void:
	if player:
		player.stop()
	if wave:
		wave.queue_redraw()


func start_rename() -> void:
	rename_edit.text = selected.get_file().get_basename()
	rename_edit.visible = true
	rename_edit.grab_focus()
	rename_edit.select_all()


func rename_selected(new_name: String) -> bool:
	new_name = new_name.strip_edges().validate_filename()
	rename_edit.visible = false
	if selected == "" or new_name == "":
		return false
	var dst := DIR + new_name + ".wav"
	if FileAccess.file_exists(dst):
		status.text = tr("같은 이름이 있어요")
		return false
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(selected), ProjectSettings.globalize_path(dst)) != OK:
		return false
	selected = dst
	refresh()
	return true


func delete_selected() -> void:
	if selected == "":
		return
	stop_play()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(selected))
	selected = ""
	peaks = PackedFloat32Array()
	time_label.text = "0:00"
	refresh()


## 녹음기가 저장한 .wav 읽기 (PCM 8/16비트). Godot 4.3에는 실행 중 wav 읽기가 없어 직접 읽는다
static func load_wav(path: String) -> AudioStreamWAV:
	var b := FileAccess.get_file_as_bytes(path)
	if b.size() < 44 or b.slice(0, 4).get_string_from_ascii() != "RIFF" or b.slice(8, 12).get_string_from_ascii() != "WAVE":
		return null
	var w := AudioStreamWAV.new()
	var pos := 12
	var got_fmt := false
	while pos + 8 <= b.size():
		var id := b.slice(pos, pos + 4).get_string_from_ascii()
		var n := b.decode_u32(pos + 4)
		var body := pos + 8
		if id == "fmt ":
			if b.decode_u16(body) != 1:
				return null   # PCM만
			w.stereo = b.decode_u16(body + 2) == 2
			w.mix_rate = b.decode_u32(body + 4)
			var bits := b.decode_u16(body + 14)
			if bits == 16:
				w.format = AudioStreamWAV.FORMAT_16_BITS
			elif bits == 8:
				w.format = AudioStreamWAV.FORMAT_8_BITS
			else:
				return null
			got_fmt = true
		elif id == "data" and got_fmt:
			var data := b.slice(body, mini(body + n, b.size()))
			if w.format == AudioStreamWAV.FORMAT_8_BITS:
				for i in data.size():
					data[i] = (data[i] - 128) & 0xFF   # wav 8비트는 부호 없음, Godot은 부호 있음
			w.data = data
			return w
		pos = body + n + (n & 1)
	return null


## 파형: n칸마다 가장 큰 소리 (0–1)
static func wave_peaks(w: AudioStreamWAV, n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	if w == null or w.data.is_empty():
		return out
	var step := 2 if w.format == AudioStreamWAV.FORMAT_16_BITS else 1
	var frames := w.data.size() / step
	var per := maxi(1, frames / n)
	var stride := maxi(1, per / 64)   # 한 칸에서 64개쯤만 살펴봄
	for k in n:
		var m := 0.0
		var i := k * per
		while i < mini((k + 1) * per, frames):
			var v: float = absf(w.data.decode_s16(i * 2) / 32768.0) if step == 2 else absf(w.data.decode_s8(i) / 128.0)
			m = maxf(m, v)
			i += stride
		out[k] = m
	return out


func _draw_wave() -> void:
	var sz := wave.size
	wave.draw_rect(Rect2(Vector2.ZERO, sz), UI.DISPLAY)
	if peaks.is_empty():
		return
	var w := sz.x / peaks.size()
	var played := 0.0
	if player.playing and player.stream:
		played = player.get_playback_position() / maxf(0.01, player.stream.get_length())
	for i in peaks.size():
		var h := maxf(2.0, peaks[i] * (sz.y - 8))
		var col := UI.ACCENT if float(i) / peaks.size() < played else UI.DIM
		wave.draw_rect(Rect2(i * w + 1, (sz.y - h) / 2.0, maxf(1.0, w - 2), h), col)
