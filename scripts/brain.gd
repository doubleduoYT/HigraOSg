extends Node
## HGAI의 머리: HGAIMeow 모델(HGAIM, scripts/hgaim.gd)을 처음 쓸 때 불러오고, 질문을 받아 답을 만든다.
## PC·Android는 따로 스레드에서(화면이 멈추지 않음), 웹은 토큰마다 한 프레임씩 쉬며 만든다.
## 답은 만들어지는 대로 `delta`로 흘러나오고, 다 되면 `finished`.

signal state_changed(state: String)   # idle · loading · ready · failed
signal delta(text: String)
signal finished(reply: String)
## 웹에서 모델 받는 중 (0–1)
signal progress(p: float)

var model: HGAIM
var state := "idle"
var busy := false
var _thread: Thread
var _threaded := false


## 이만큼 안 쓰면 모델을 메모리에서 내린다 (약 250MB, 다시 물으면 다시 불러옴)
const IDLE_UNLOAD_SEC := 600.0
var idle_sec := 0.0


func _ready() -> void:
	_threaded = not OS.has_feature("web")


func _process(d: float) -> void:
	if state != "ready" or busy:
		idle_sec = 0.0
		return
	idle_sec += d
	if idle_sec >= IDLE_UNLOAD_SEC:
		unload()


## 모델을 메모리에서 내리기 (다음에 물을 때 다시 불러옴)
func unload() -> void:
	if busy or state != "ready":
		return
	model = null
	idle_sec = 0.0
	_set_state("idle")


func available() -> bool:
	return FileAccess.file_exists(HGAIM.DIR + "model.json")


## 처음 한 번 불러오기 (이미 했으면 아무것도 안 함)
func ensure_loaded() -> void:
	if state != "idle" or not available():
		if not available():
			_set_state("failed")
		return
	_set_state("loading")
	if need_download():
		if not await download_web():
			_set_state("failed")
			return
	model = HGAIM.new()
	if _threaded:
		_thread = Thread.new()
		_thread.start(func():
			var ok := model.load_model()
			call_deferred("_loaded", ok))
	else:
		await get_tree().process_frame   # "불러오는 중"이 먼저 보이게
		await get_tree().process_frame
		_loaded(model.load_model())


## 웹 빌드: 큰 파일이 패키지에 없고 아직 받지 않았으면
func need_download() -> bool:
	for f in HGAIM.BIG_FILES:
		if not FileAccess.file_exists(HGAIM.path(f)):
			return true
	return false


var downloaded := 0.0


## 페이지 옆 hgaim/ 폴더에서 받아 user://hgaim/에 (브라우저 저장소라 다음부터는 바로)
func download_web() -> bool:
	if not WebFetch.online():
		UI.notify_ex.emit("인터넷", "오프라인이라 받을 수 없어요. 인터넷이 되면 다시 해 봐요", 5, {"quiet": true})
		return false
	DirAccess.make_dir_recursive_absolute(HGAIM.WEB_DIR)
	var base := "hgaim/"
	if OS.has_feature("web"):
		base = str(JavaScriptBridge.eval("new URL('hgaim/', location.href).href"))
	var sizes := {"weights.bin": 26.7, "prefix_ko.bin": 2.6, "prefix_en.bin": 2.7, "prefix_ja.bin": 2.7, "prefix_zh-Hans.bin": 2.5}
	var total := 0.0
	for f in sizes:
		total += sizes[f]
	var done := 0.0
	for f in HGAIM.BIG_FILES:
		if FileAccess.file_exists(HGAIM.path(f)):
			done += sizes[f]
			continue
		var req := HTTPRequest.new()
		req.download_file = HGAIM.WEB_DIR + f + ".part"
		add_child(req)
		if req.request(base + f) != OK:
			req.queue_free()
			return false
		var size_f: float = sizes[f]
		var done_before := done
		var poll := func():
			var b := req.get_downloaded_bytes()
			downloaded = clampf((done_before + b / 1e6) / total, 0.0, 1.0)
			progress.emit(downloaded)
		var t := Timer.new()
		t.wait_time = 0.25
		t.autostart = true
		t.timeout.connect(poll)
		add_child(t)
		var r: Array = await req.request_completed
		t.queue_free()
		req.queue_free()
		if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
			DirAccess.remove_absolute(HGAIM.WEB_DIR + f + ".part")
			return false
		DirAccess.rename_absolute(HGAIM.WEB_DIR + f + ".part", HGAIM.WEB_DIR + f)
		done += size_f
	progress.emit(1.0)
	return true


func _loaded(ok: bool) -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	_set_state("ready" if ok else "failed")


func _set_state(s: String) -> void:
	state = s
	state_changed.emit(s)


## 묻기. 바쁘거나 준비가 안 됐으면 false
func ask(question: String) -> bool:
	if busy or state != "ready":
		return false
	busy = true
	if _threaded:
		_thread = Thread.new()
		_thread.start(_run.bind(question))
	else:
		_run_web(question)
	return true


func _run(question: String) -> void:
	var reply: String = await model.ask(question, func(d: String): call_deferred("_emit_delta", d))
	call_deferred("_done", reply)


func _run_web(question: String) -> void:
	var reply: String = await model.ask(question, func(d: String): delta.emit(d), get_tree())
	_done(reply)


func _emit_delta(d: String) -> void:
	delta.emit(d)


func _done(reply: String) -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	busy = false
	finished.emit(reply)


func stop() -> void:
	if model:
		model.cancel = true


## 대화를 처음부터 (설정 초기화 등)
func forget() -> void:
	if model and not busy:
		model.lang = ""


func _exit_tree() -> void:
	stop()
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
