extends Node
## 소리: 효과음과 음악 서비스 (엔트리판 MusicService가 장면마다 복제되던 일을 한 곳에서).
## 음악은 엔트리판에서 쓰던 Roa의 Luminous 한 곡(assets/music/, 목록 assets/audio/tracks.json). 나머지 세 곡은 v1.5.0g 공개 때 뺐다.
## `bands`: 지금 나오는 소리의 주파수 세기 8칸(낮은 음 → 높은 음, 0–1). 충전 아이콘·앱 아이콘이 이에 맞춰 스펙트럼처럼 튄다.

signal music_changed
## 웹판: 곡을 처음 틀 때 받는 중 (곡 번호, 0–1). 다 받으면 1
signal fetch_progress(i: int, frac: float)
const WEB_MUSIC := "user://web_music/"
var fetching := -1
var fetch_frac := 0.0

const SFX := ["open", "close", "minimize", "tap", "notify", "error", "ring"]

var tracks: Array = []
var index := 0
var playing := false
var started := false          # 엔트리판 `음악 시작됨`: 한 번 재생한 뒤로 트레이 단추가 보인다
var beat := 0.0               # 0–1, 박자마다 1로 뛰고 줄어든다 (엔트리판 `음악 박자 세기`)
var _player: AudioStreamPlayer
var _sfx := {}
var _pool: Array[AudioStreamPlayer] = []
var _last_beat := -1
var _paused_for_call := false
const BANDS := 8
var bands := PackedFloat32Array()
var _analyzer: AudioEffectSpectrumAnalyzerInstance
## 반복: "all" 목록 반복(기본, 엔트리판처럼 끝나면 다음 곡), "one" 한 곡 반복, "off" 끝 곡에서 멈춤
var repeat := "all"
var shuffle := false
const REPEATS := ["all", "one", "off"]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tracks = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/tracks.json"))
	load_user_tracks()
	_player = AudioStreamPlayer.new()
	_player.finished.connect(_on_finished)
	add_child(_player)
	reload_sfx()
	bands.resize(BANDS)
	_analyzer = spectrum()
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)


## 효과음 (테마 팩 효과음이 있으면 그것)
func reload_sfx() -> void:
	for n in SFX:
		var p: String = ThemePack.SOUND_DIR + n + ".ogg"
		var st: AudioStream = AudioStreamOggVorbis.load_from_file(p) if FileAccess.file_exists(p) else null
		_sfx[n] = st if st else load("res://assets/audio/sfx_%s.ogg" % n)


func sfx(name: String) -> void:
	if not UI.sound_enabled or not _sfx.has(name):
		return
	for p in _pool:
		if not p.playing:
			p.stream = _sfx[name]
			p.play()
			return


## 엔트리판 기본 효과음(충전·잠금·부팅 등)
func play_file(path: String) -> void:
	if not UI.sound_enabled:
		return
	for p in _pool:
		if not p.playing:
			p.stream = load(path)
			p.play()
			return


func _stream_at(i: int) -> AudioStream:
	var f: String = tracks[i]["file"]
	if not f.begins_with("res://"):
		return stream_from_file(f)
	if ResourceLoader.exists(f):
		return load(f)
	# 웹판은 음악을 빌드에 넣지 않고 페이지 옆 music/에서 처음 틀 때 받는다 (첫 로딩 약 21MB 줄임)
	var cached := WEB_MUSIC + f.get_file()
	if FileAccess.file_exists(cached):
		return stream_from_file(cached)
	_fetch(i)
	return null


## 지금 곡이 받아지지 않아 기다리는 중인가
func waiting() -> bool:
	return fetching >= 0


func _fetch(i: int) -> void:
	if fetching >= 0:
		return
	fetching = i
	fetch_frac = 0.0
	fetch_progress.emit(i, 0.0)
	var f: String = tracks[i]["file"]
	var ok: bool = await WebFetch.fetch(self, "music/" + f.get_file(), WEB_MUSIC + f.get_file(), func(x: float):
		fetch_frac = x
		fetch_progress.emit(i, x))
	fetching = -1
	fetch_progress.emit(i, 1.0)
	if not ok:
		UI.notify.emit("음악", "곡을 받지 못했어요. 인터넷 연결을 확인해 주세요", 2)
		if i == index:
			playing = false
			music_changed.emit()
		return
	if i == index:
		_player.stream = _stream_at(i)
		if playing and _player.stream:
			_player.play()
		music_changed.emit()


func title() -> String:
	return tracks[index]["title"]


func artist() -> String:
	return tracks[index]["artist"]


func position() -> float:
	return _player.get_playback_position() if _player.stream else 0.0


func length() -> float:
	return float(tracks[index]["length"])


func play() -> void:
	if not _player.stream:
		_player.stream = _stream_at(index)
	if not _player.stream:
		# 받는 중: 다 받으면 _fetch가 튼다
		playing = true
		started = true
		music_changed.emit()
		return
	if _player.stream_paused:
		_player.stream_paused = false
	elif not _player.playing:
		_player.play()
	playing = true
	started = true
	music_changed.emit()


func pause() -> void:
	_player.stream_paused = true
	playing = false
	music_changed.emit()


func toggle() -> void:
	if playing:
		pause()
	else:
		play()


func _load(i: int) -> void:
	index = posmod(i, tracks.size())
	_player.stream = _stream_at(index)
	_player.stream_paused = false
	_last_beat = -1
	if playing and _player.stream:
		_player.play()
	music_changed.emit()


## ---- 사용자가 고른 음악 (mp3·ogg). user://music/에 옮겨 두고 목록에 더한다 ----
const USER_DIR := "user://music/"
const USER_LIST := "user://music/list.json"
const MAX_USER_MB := 30


static func stream_from_file(path: String) -> AudioStream:
	var b := FileAccess.get_file_as_bytes(path)
	if b.is_empty():
		return null
	if path.to_lower().ends_with(".ogg"):
		return AudioStreamOggVorbis.load_from_buffer(b)
	var m := AudioStreamMP3.new()
	m.data = b
	return m


## 음악 파일 더하기 (이름, 내용). 더한 곡 번호, 못 하면 -1
func add_user_track(file_name: String, bytes: PackedByteArray) -> int:
	var ext := file_name.get_extension().to_lower()
	if not ext in ["mp3", "ogg"] or bytes.is_empty() or bytes.size() > MAX_USER_MB * 1024 * 1024:
		return -1
	DirAccess.make_dir_recursive_absolute(USER_DIR)
	var safe := file_name.get_file().get_basename().validate_filename().left(40)
	var path := USER_DIR + "%d_%s.%s" % [Time.get_unix_time_from_system(), safe, ext]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return -1
	f.store_buffer(bytes)
	f.close()
	var st := stream_from_file(path)
	if st == null or st.get_length() <= 0.0:
		DirAccess.remove_absolute(path)
		return -1
	tracks.append({"file": path, "title": file_name.get_file().get_basename().left(60), "artist": "내 음악",
		"bpm": 120, "length": st.get_length(), "user": true})
	_save_user_tracks()
	music_changed.emit()
	return tracks.size() - 1


func remove_user_track(i: int) -> void:
	if i < 0 or i >= tracks.size() or not tracks[i].get("user", false):
		return
	var was := i == index
	DirAccess.remove_absolute(tracks[i]["file"])
	tracks.remove_at(i)
	if i < index or (was and index >= tracks.size()):
		index = maxi(0, index - 1)
	_save_user_tracks()
	if was:
		_load(index)
	music_changed.emit()


func _save_user_tracks() -> void:
	var mine := tracks.filter(func(t): return t.get("user", false))
	UI.write_text(USER_LIST, JSON.stringify(mine))


func load_user_tracks() -> void:
	if not FileAccess.file_exists(USER_LIST):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(USER_LIST))
	if d is Array:
		for t in d:
			if t is Dictionary and FileAccess.file_exists(str(t.get("file", ""))):
				tracks.append(t)


func _on_finished() -> void:
	if repeat == "one":
		_player.play()
		_last_beat = -1
		return
	if repeat == "off" and not shuffle and index == tracks.size() - 1:
		playing = false
		_player.stream = null
		index = 0
		music_changed.emit()
		return
	next()


func next() -> void:
	if shuffle and tracks.size() > 1:
		var j := randi() % (tracks.size() - 1)
		_load(j if j < index else j + 1)   # 지금 곡이 아닌 곡
	else:
		_load(index + 1)


## 목록에서 고른 곡을 바로 재생
func play_index(i: int) -> void:
	playing = true
	started = true
	_load(i)


func cycle_repeat() -> void:
	repeat = REPEATS[(REPEATS.find(repeat) + 1) % REPEATS.size()]
	music_changed.emit()


func toggle_shuffle() -> void:
	shuffle = not shuffle
	music_changed.emit()


func prev() -> void:
	# 3초 넘게 들었으면 처음으로, 아니면 앞 곡 (흔한 음악 앱 규칙)
	if position() > 3.0:
		_player.seek(0)
		_last_beat = -1
		music_changed.emit()
	else:
		_load(index - 1)


func seek(sec: float) -> void:
	if _player.stream:
		_player.seek(clampf(sec, 0, length() - 0.1))


## 전화가 오거나 걸 때 멈췄다가 끝나면 다시 (엔트리판 `음악 재개 필요`)
func pause_for_call() -> void:
	if playing:
		_paused_for_call = true
		pause()


func resume_after_call() -> void:
	if _paused_for_call:
		_paused_for_call = false
		play()


## Master 버스의 스펙트럼 분석기 (없으면 붙인다). 음악 앱 막대와 아이콘이 같이 쓴다.
static func spectrum() -> AudioEffectSpectrumAnalyzerInstance:
	var bus := AudioServer.get_bus_index("Master")
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectSpectrumAnalyzer:
			return AudioServer.get_bus_effect_instance(bus, i)
	AudioServer.add_bus_effect(bus, AudioEffectSpectrumAnalyzer.new())
	return AudioServer.get_bus_effect_instance(bus, AudioServer.get_bus_effect_count(bus) - 1)


func band(i: int) -> float:
	return bands[posmod(i, BANDS)]


func _update_bands(delta: float) -> void:
	for i in BANDS:
		var target := 0.0
		if _analyzer and playing:
			var lo := 40.0 * pow(2.0, i * 8.0 / BANDS)
			var hi := 40.0 * pow(2.0, (i + 1) * 8.0 / BANDS)
			var m := _analyzer.get_magnitude_for_frequency_range(lo, hi).length()
			# 높은 음은 원래 약하니 조금 더 키운다
			target = clampf((linear_to_db(m) + 54.0 - i * 2.5) / 48.0, 0.0, 1.0)
			target = pow(target, 1.6)
		# 빨리 오르고 천천히 내려온다
		var k := 22.0 if target > bands[i] else 7.0
		bands[i] = lerpf(bands[i], target, minf(1.0, delta * k))


func _process(delta: float) -> void:
	_update_bands(delta)
	beat = maxf(0.0, beat - delta * 4.0)
	if playing and _player.playing:
		var b := int(position() * float(tracks[index]["bpm"]) / 60.0)
		if b != _last_beat:
			_last_beat = b
			beat = 1.0 if b % 2 == 0 else 0.6
