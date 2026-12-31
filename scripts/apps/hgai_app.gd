extends Control
## HGAI (앱 5): 캐릭터와 대화. 엔트리판 HGAI의 질문·답 목록(사용자 데이터, KI-017)은 옮기지 않는다.
## 1) OS 명령은 이 파일의 규칙이 바로 처리한다: 앱 열기, 음악, 시각·날짜·날씨, 계산, 메모하기, 타이머, 설정 바꾸기.
## 2) 그 밖의 대화는 HGAIMeow 모델 HGAIM(scripts/hgaim.gd, Brain)이 기기 안에서 답한다(설정 › HGAI에서 끌 수 있음).
##    모델을 끄거나 못 불러오면 예전처럼 간단한 규칙으로 답한다.
## 답은 엔트리판처럼 "[HGAI] " 머리를 붙여 나온다 (규칙 답은 한 글자씩, 모델 답은 만들어지는 대로).

const APP_WORDS := {"셸": 1, "터미널": 1, "음악": 2, "전화": 3, "문자": 4, "설정": 6, "전원": 7, "계산기": 8, "시계": 9,
	"메모": 10, "파일": 11, "날씨": 12}

var log_box: RichTextLabel
var input: LineEdit
var _queue := ""
var _typing := 0.0
var status: Label
var get_model: Button
## 답 밑 단추 (v1.5.0g): 명령이 채우면 답 아래에 보인다 [[이름, Callable], …]
var offers: Array = []
var offer_row: HFlowContainer
var _streaming := false
## 잠금 화면에서 물을 때: 시각·날짜·날씨·계산·간단 대화만 (앱 열기·설정 바꾸기·메모는 안 함)
var safe_mode := false
## 이어지는 대화 (v1.2.0g): 방금 다룬 것 {"kind": "event"|"todo"|"note"|"timer", …} — "그거 내일로 옮겨 줘", "하나 더"
var ctx := {}
var send: Button
## 대화 기록 [{who: "me"|"ai", text}] — user://hgai_history.json에 (100개까지)
var messages: Array = []
var _stopped := false
const HISTORY_PATH := "user://hgai_history.json"
const HISTORY_MAX := 100


func _ready() -> void:
	var root := HBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 8
	root.offset_top = 8
	root.offset_right = -10
	root.offset_bottom = -10
	root.add_theme_constant_override("separation", 10)
	add_child(root)
	var char_pic := TextureRect.new()
	char_pic.name = "Character"
	char_pic.texture = preload("res://assets/entry/hgai_char.png")
	char_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	char_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	char_pic.custom_minimum_size.x = 190
	root.add_child(char_pic)
	# 좁은 창(세로 모드 등)에서는 캐릭터를 숨겨 대화 칸을 넓힌다
	resized.connect(func():
		char_pic.visible = size.x >= 400
		char_pic.custom_minimum_size.x = 190 if size.x >= 640 else 120)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(v)
	log_box = RichTextLabel.new()
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.scroll_following = true
	log_box.selection_enabled = true
	log_box.add_theme_font_size_override("normal_font_size", 16)
	log_box.add_theme_stylebox_override("normal", UI.box(UI.DISPLAY, 10))
	v.add_child(log_box)
	offer_row = HFlowContainer.new()
	offer_row.name = "Offers"
	offer_row.add_theme_constant_override("h_separation", 6)
	offer_row.visible = false
	v.add_child(offer_row)
	status = UI.label("", 12, UI.DIM)
	status.name = "Status"
	v.add_child(status)
	# 웹 (v1.4.0g): 모델은 누를 때만 받는다 (첫 로딩을 가볍게)
	get_model = UI.button("HGAIM 받기 (약 37MB)", UI.BUTTON_OP, 13, 8)
	get_model.name = "GetModel"
	get_model.visible = false
	get_model.pressed.connect(func():
		get_model.visible = false
		Brain.ensure_loaded())
	v.add_child(get_model)
	var row := HBoxContainer.new()
	v.add_child(row)
	input = LineEdit.new()
	input.name = "Input"
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.placeholder_text = "HGAI에게 말 걸기"
	input.add_theme_font_size_override("font_size", 16)
	input.text_submitted.connect(func(_t: String): ask_from_input())
	row.add_child(input)
	send = UI.button("보내기", UI.BUTTON_OP, 15)
	send.name = "Send"
	send.pressed.connect(func():
		if _streaming:
			stop_answer()
		else:
			ask_from_input())
	row.add_child(send)
	var clear := UI.button("지우기", UI.BUTTON, 15)
	clear.name = "Clear"
	clear.tooltip_text = tr("대화 기록 지우기")
	clear.pressed.connect(clear_history)
	row.add_child(clear)
	load_history()
	if messages.is_empty():
		_say(tr("안녕하세요! 저는 HGAI예요. '도움말'이라고 물어보면 제가 할 수 있는 걸 알려 드려요."), false)
	Brain.progress.connect(func(p: float):
		if status:
			status.text = tr("HGAIM 받는 중… %d%%") % roundi(p * 100))
	Brain.state_changed.connect(_on_brain_state)
	Brain.delta.connect(_on_delta)
	Brain.finished.connect(_on_finished)
	if use_model():
		if Brain.state == "idle" and Brain.need_download():
			get_model.visible = true
		else:
			Brain.ensure_loaded()
	_on_brain_state(Brain.state)
	UI.share_to_hgai.connect(receive_share)


## 보내기 › HGAI (v1.4.0g): 받은 글을 요약해 준다
func receive_share(text: String) -> void:
	if not is_inside_tree() or text.strip_edges() == "":
		return
	var short := Clip.short(text, 60)
	log_box.add_text(_queue)
	_queue = ""
	log_box.push_color(UI.DIM)
	log_box.add_text(tr("나: ") + tr("[보낸 글] ") + short + "\n")
	log_box.pop()
	_record("me", tr("[보낸 글] ") + short)
	_say(AskBar.answer_for(10, "요약", text))


func use_model() -> bool:
	return UI.hgai_model and Brain.available()


func _on_brain_state(st: String) -> void:
	if not status:
		return
	if not use_model():
		status.text = tr("간단 대화 (모델 꺼짐)")
	elif Brain.busy:
		status.text = tr("HGAIM이 생각하는 중…")
	else:
		status.text = {"idle": tr("간단 대화 · HGAIM은 받으면 써요") if get_model and get_model.visible else "", "loading": tr("HGAIM 불러오는 중…"), "ready": tr("HGAIM · 기기 안에서 실행"),
			"failed": tr("HGAIM을 불러오지 못해 간단 대화로 답해요")}.get(st, "")


func _on_delta(d: String) -> void:
	if _streaming:
		log_box.add_text(d)


func _on_finished(reply: String) -> void:
	if not _streaming:
		return
	_streaming = false
	send.text = tr("보내기")
	if _stopped:
		log_box.add_text(" " + tr("(멈춤)"))
		reply += " " + tr("(멈춤)")
	elif reply.strip_edges() == "":
		log_box.add_text(tr("…(답을 만들지 못했어요)"))
	_stopped = false
	log_box.add_text("\n")
	_record("ai", reply)
	_on_brain_state(Brain.state)


## 흘러나오는 답 멈추기
func stop_answer() -> void:
	if _streaming:
		_stopped = true
		Brain.stop()


func _record(who: String, text: String) -> void:
	messages.append({"who": who, "text": text.strip_edges()})
	while messages.size() > HISTORY_MAX:
		messages.pop_front()
	save_history()


func save_history() -> void:
	if not UI.persist or UI.guest:
		return
	UI.write_text(HISTORY_PATH, JSON.stringify(messages))


## 지난 대화를 그대로 다시 보임 (타이핑 없이)
func load_history() -> void:
	if not UI.persist or UI.guest or not FileAccess.file_exists(HISTORY_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(HISTORY_PATH))
	if not d is Array:
		return
	for m in d:
		if m is Dictionary and m.has("who") and m.has("text"):
			messages.append({"who": str(m.who), "text": str(m.text)})
	for m in messages:
		_show(m)
	if not messages.is_empty():
		log_box.push_color(UI.DIM)
		log_box.add_text("— " + tr("지난 대화") + " —\n")
		log_box.pop()


func _show(m: Dictionary) -> void:
	if m.who == "me":
		log_box.push_color(UI.DIM)
		log_box.add_text(tr("나: ") + m.text + "\n")
		log_box.pop()
	else:
		log_box.add_text("[HGAI] " + m.text + "\n")


func clear_history() -> void:
	messages.clear()
	_queue = ""
	log_box.clear()
	if FileAccess.file_exists(HISTORY_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(HISTORY_PATH))
	Brain.forget()
	_say(tr("대화를 지웠어요."), false)


func _exit_tree() -> void:
	if _streaming:
		Brain.stop()

func on_focus() -> void:
	if input:
		input.call_deferred("grab_focus")


func ask_from_input() -> void:
	var q := input.text.strip_edges()
	input.clear()
	if q == "":
		return
	# 앞 답이 아직 타이핑 중이면 마저 쓰고 묻는다
	log_box.add_text(_queue)
	_queue = ""
	log_box.push_color(UI.DIM)
	log_box.add_text(tr("나: ") + q + "\n")
	log_box.pop()
	_record("me", q)
	var c := command(q)
	_show_offers()
	if c != "":
		_say(c)
	elif use_model() and Brain.state == "ready" and not Brain.busy:
		_streaming = true
		_stopped = false
		send.text = tr("멈추기")
		log_box.add_text("[HGAI] ")
		Brain.ask(q)
		_on_brain_state(Brain.state)
	elif use_model() and (Brain.state == "loading" or Brain.busy):
		_say(tr("잠깐만요, 아직 준비 중이에요."))
	else:
		_say(small_talk(q))


func _say(text: String, record := true) -> void:
	_queue += "[HGAI] " + text + "\n"
	if record:
		_record("ai", text)


func _process(delta: float) -> void:
	if _queue == "" or _streaming:
		return
	_typing += delta * 60.0
	var n := int(_typing)
	if n > 0:
		_typing -= n
		log_box.add_text(_queue.left(n))
		_queue = _queue.substr(n)


func text() -> String:
	return log_box.get_parsed_text() + _queue


static func _has(q: String, words: Array) -> bool:
	for w in words:
		if q.contains(w):
			return true
	return false


## 규칙 응답 (오프라인)
## OS 명령 규칙 (오프라인). 한국어·영어 낱말을 모두 알아듣고, 답은 지금 언어로 (I18n). 명령이 아니면 "".
func command(q: String) -> String:
	var low := q.to_lower()
	var words := RegEx.create_from_string("[a-z]+").search_all(low).map(func(m): return m.get_string())
	var t := Time.get_datetime_dict_from_system()
	# 계산: 숫자와 + − × ÷ ( ) 만 있을 때
	var expr := low.replace("×", "*").replace("÷", "/").replace("−", "-").replace("는", "").replace("?", "").replace("=", "").replace("얼마", "").replace("계산", "").replace("what is", "").replace("what's", "").replace("calc", "").strip_edges()
	var re := RegEx.create_from_string("^[0-9.+\\-*/() ]+$")
	if re.search(expr) and RegEx.create_from_string("[0-9]\\s*[-+*/]\\s*[0-9(]").search(expr):
		var e := Expression.new()
		if e.parse(expr.replace("/", "*1.0/")) == OK:
			var r = e.execute()
			if not e.has_execute_failed() and (r is float or r is int):
				if is_inf(float(r)) or is_nan(float(r)):
					return tr("0으로는 나눌 수 없어요.")
				return "%s = %s" % [expr, preload("res://scripts/apps/calc_app.gd").fmt(float(r))]
	if _has(low, ["도움말", "뭐 할 수", "뭘 할 수", "기능"]) or "help" in words:
		return tr("이런 걸 할 수 있어요: 지금 시각·날짜, 서울 날씨, 계산(예: 12*3+4), 앱 열기(예: 계산기 열어), 음악 틀어/멈춰, 메모해 줘 …, 5분 타이머, 소리 꺼 줘, 언어 영어로. 그 밖의 말은 HGAIM 모델이 대답해요.") + " " + tr("일정·할 일도: 내일 3시 치과 일정 넣어 줘, 그거 모레로 옮겨 줘, 할 일 더해 줘 보고서, 보고서 다 했어, 오늘 어때?")
	offers.clear()
	var v15 := _v15_command(q, low, words)
	if v15 != "":
		return v15
	var ro := _read_only(q, low, words)
	if ro != "":
		return ro
	if safe_mode and (_has(low, ["열어", "켜", "꺼", "메모", "타이머", "음악", "노래", "설정", "바꿔", "언어"]) or "open" in words):
		return tr("잠금을 풀면 할 수 있어요.")
	if _has(low, ["열어", "켜 줘", "켜줘", "실행", "開いて", "開けて", "起動", "打开", "开启"]) or "open" in words or "launch" in words:
		for w in APP_WORDS:
			var other := I18n.translations_of(w)
			if low.contains(w) or other.any(func(x): return x != "" and low.contains(x.to_lower())):
				UI.request_open.emit(APP_WORDS[w])
				return tr("%s 앱을 열었어요.") % tr(w)
	if _has(low, ["몇 시", "몇시", "지금 시간", "시각"]) or low.contains("what time"):
		return tr("지금은 %s예요.") % UI.clock_text(t)
	if (_has(low, ["날짜", "며칠", "무슨 요일", "몇 월", "몇월"]) or "date" in words or low.contains("what day")) and not (low.contains("날씨") or "weather" in words):
		return tr("오늘은 %s이에요.") % I18n.date_text(t)
	if (low.contains("날씨") and not low.contains("기분")) or "weather" in words:
		var d: Array = Weather.days(0)
		Weather.fetch(0)
		if d.is_empty():
			return tr("지금은 날씨 정보를 받을 수 없어요. 인터넷에 연결되면 다시 물어봐 주세요.")
		return tr("서울은 %s, 최저 %d° / 최고 %d°예요.") % [tr(d[0].sky), d[0].min, d[0].max]
	if _has(low, ["음악", "노래"]) or "music" in words or "song" in words:
		if _has(low, ["멈", "꺼", "그만", "정지"]) or "stop" in words or "pause" in words:
			Audio.pause()
			return tr("음악을 멈췄어요.")
		if _has(low, ["다음"]) or "next" in words or "skip" in words:
			Audio.next()
			return tr("다음 곡 '%s'로 넘겼어요.") % Audio.title()
		if _has(low, ["틀", "켜", "재생", "들려"]) or "play" in words:
			Audio.play()
			return tr("'%s'를 틀었어요.") % Audio.title()
	if safe_mode:
		return ""
	if _has(low, ["higraos", "하이그라", "버전"]) or "version" in words:
		return tr("HigraOSg Beta %s예요. 엔트리판 HigraOS를 Godot으로 옮긴 판이에요.") % UI.VERSION
	var m := _os_command(q, low, words)
	if m != "":
		return m
	return ""


## 모델 없이 하는 간단한 대화 (모델을 껐거나 못 불러왔을 때)
func small_talk(q: String) -> String:
	var low := q.to_lower()
	var words := RegEx.create_from_string("[a-z]+").search_all(low).map(func(x): return x.get_string())
	if _has(low, ["안녕하", "반가", "hello"]) or "hi" in words or "hey" in words or low.strip_edges() == "안녕":
		return tr("안녕하세요! 오늘도 HigraOSg와 함께해요.")
	if _has(low, ["생일"]) or "birthday" in words:
		return tr("개발자의 생일은 6월 25일이에요.")
	if _has(low, ["이름", "누구"]) or "name" in words or "who" in words:
		return tr("저는 HigraOSg의 도우미 HGAI예요.")
	if _has(low, ["고마", "감사", "thank"]):
		return tr("천만에요!")
	if _has(low, ["잘 자", "안녕히", "bye"]):
		return tr("안녕히 가세요!")
	return tr("아직 그 말은 잘 모르겠어요. '도움말'이라고 물어보세요.")


## 규칙 답 (명령이면 답, 아니면 간단 대화)
func answer(q: String) -> String:
	var c := command(q)
	return c if c != "" else small_talk(q)


## 메모하기 · 타이머 · 설정 바꾸기
func _os_command(q: String, low: String, words: Array) -> String:
	var v14 := _v14_command(q, low, words)
	if v14 != "":
		return v14
	var v12 := _v12_command(q, low, words)
	if v12 != "":
		return v12
	# 메모: "메모해 줘 우유 사기", "메모: …", "note …", "remember …"
	var re := RegEx.create_from_string("(?i)^(?:메모\\s*(?:해\\s*줘|해줘|하기|추가)?\\s*[:：]?|take a note\\s*:?|note\\s*:?|remember\\s*:?)\\s*(.+)$")
	var mm := re.search(q.strip_edges())
	if mm and mm.get_string(1).strip_edges() != "" and not _has(low, ["열어", "open"]):
		var item := mm.get_string(1).strip_edges()
		var path := "/home/guest/notes.txt"
		var old := UI.fs.read(path) if UI.fs.exists(path) else ""
		UI.fs.write(path, "file", (old + ("\n" if old != "" and not old.ends_with("\n") else "") + "- " + item + "\n"))
		ctx = {"kind": "note", "text": item}
		return tr("메모에 '%s'를 적었어요.") % item
	# 일정 넣기: "내일 3시 치과 일정 넣어 줘", "12월 31일 오후 6시 송년회 일정 추가"
	# v1.3.0g: "매주 월요일 9시에 회의" — 되풀이 말이 있으면 "일정"이 없어도 (자동화 말이 없을 때)
	var rep_said := _has(low, ["매일", "매주", "매달", "매월", "매년"]) and not _has(low, ["틀어", "켜", "꺼", "알려", "보내", "타이머", "할 일", "할일"])
	if ((_has(low, ["일정", "스케줄"]) or "event" in words) and (_has(low, ["넣어", "추가", "잡아", "등록"]) or "add" in words)) or (rep_said and not Cal.parse_add(q).is_empty()):
		var p := Cal.parse_add(q)
		if p.is_empty():
			return tr("언제 무슨 일정인지 알려 주세요. 예: 내일 3시 치과 일정 넣어 줘")
		Cal.add(p.date, p.time, p.text, p.repeat)
		var found := Cal.find(p.text)
		ctx = {"kind": "event", "line": found.get("line", -1), "text": p.text}
		var d := Cal.parse_date(p.date)
		return tr("일정을 넣었어요: %s") % ((tr("%d월 %d일") % [d.month, d.day]) + " " + Cal.describe({"time": p.time, "text": p.text, "repeat": p.repeat}))
	# 자동화: "밤 10시에 방해 금지 켜 줘", "켤 때 음악 틀어 줘"
	if _has(low, ["시에", "켤 때", "부팅할 때", "켜지면", "잠글 때", "풀 때"]) or low.begins_with("at ") or low.contains("on boot"):
		var r := Flow.parse(q)
		if not r.is_empty():
			r = Flow.add_rule(r.when, r.arg, r.do, r.get("days", "all"))
			return tr("자동화 규칙을 만들었어요: %s") % Flow.describe(r)
	# 타이머: "5분 타이머", "타이머 30초", "timer 2 min", "set a timer for 10 seconds"
	if low.contains("타이머") or "timer" in words:
		if _has(low, ["취소", "꺼", "멈춰"]) or "cancel" in words or "stop" in words:
			UI.timer_end_ms = 0
			return tr("타이머를 취소했어요.")
		var secs := 0
		for r in [["([0-9]+)\\s*(?:시간|hours?|h\\b)", 3600], ["([0-9]+)\\s*(?:분|min(?:ute)?s?\\b)", 60], ["([0-9]+)\\s*(?:초|sec(?:ond)?s?\\b|s\\b)", 1]]:
			var x := RegEx.create_from_string(r[0]).search(low)
			if x:
				secs += int(x.get_string(1)) * r[1]
		if secs > 0:
			UI.timer_end_ms = Time.get_ticks_msec() + secs * 1000
			ctx = {"kind": "timer", "secs": secs}
			return tr("%s 타이머를 맞췄어요. 시계 앱에서 볼 수 있어요.") % _dur(secs)
	# 설정: 소리·애니메이션·위젯·24시간·언어
	var on := _has(low, ["켜", "보여"]) or "on" in words or "enable" in words or "show" in words
	var off := _has(low, ["꺼", "끄", "숨겨"]) or "off" in words or "disable" in words or "hide" in words or "mute" in words
	if on != off:
		var keys := [[["소리", "효과음"], ["sound", "sounds"], "sound_enabled", "효과음"],
			[["애니메이션"], ["animation", "animations"], "anim_enabled", "애니메이션"],
			[["위젯"], ["widget", "widgets"], "widgets_enabled", "홈 위젯"],
			[["24시간"], ["24"], "clock_24h", "24시간 시계"]]
		for k in keys:
			if _has(low, k[0]) or k[1].any(func(w): return w in words or low.contains(w + "-hour")):
				UI.set(k[2], on)
				return (tr("%s을(를) 켰어요.") if on else tr("%s을(를) 껐어요.")) % tr(k[3])
	for l in I18n.LANGUAGES:
		var names: Array = {"ko": ["한국어", "korean"], "en": ["영어", "english"], "ja": ["일본어", "japanese", "日本語"], "zh": ["중국어", "chinese", "中文"]}.get(l[0], [])
		if (low.contains("언어") or "language" in words or _has(low, ["로 바꿔", "로 해", "으로 바꿔"])) and _has(low, names):
			UI.language = l[0]
			return tr("화면 언어를 %s(으)로 바꿨어요.") % l[1]
	return ""


## 읽기만 하는 질문 (잠금 화면에서도): 하루 요약·일정·할 일 목록
func _read_only(q: String, low: String, words: Array) -> String:
	var acts := ["추가", "넣어", "더해", "옮겨", "미뤄", "지워", "취소", "빼 줘", "빼줘", "바꿔", "다 했", "끝냈", "완료", "적어"]
	var act := _has(low, acts) or "add" in words or "move" in words or "delete" in words or "cancel" in words or "done" in words
	var dq := date_question(q, low, words)
	if dq != "":
		return dq
	# 하루 요약: "오늘 어때?", "하루 요약", "브리핑"
	if _has(low, ["오늘 어때", "하루 요약", "오늘 요약", "브리핑", "오늘 하루 어때"]) or low.contains("my day") or "briefing" in words:
		return summary()
	if (_has(low, ["일정", "스케줄"]) or "schedule" in words or "calendar" in words or "agenda" in words) and not act:
		var tomorrow := _has(low, ["내일"]) or "tomorrow" in words
		var date := Cal.add_days(Cal.today(), 1) if tomorrow else Cal.today()
		var ev := Cal.events_on(date)
		var h := Cal.holiday(date)
		var when := tr("내일") if tomorrow else tr("오늘")
		if ev.is_empty():
			return tr("%s은 일정이 없어요.") % when + (" " + tr("(%s)") % tr(h) if h != "" else "")
		return tr("%s 일정: ") % when + ", ".join(ev.map(func(e): return Cal.describe(e))) + (" · " + tr(h) if h != "" else "")
	var money := money_question(low)
	if money != "":
		return money
	if _has(low, ["알람"]) and _has(low, ["뭐", "몇 개", "있어", "보여", "목록"]) and not _has(low, ["맞춰", "맞춰", "꺼", "지워", "취소"]):
		if UI.alarms.is_empty():
			return tr("맞춘 알람이 없어요.")
		return tr("알람 %d개: ") % UI.alarms.size() + ", ".join(UI.alarms.map(func(a): return Alarm.describe(a) + ("" if a.get("on", true) else " (" + tr("꺼짐") + ")")))
	if (_has(low, ["할 일", "할일", "투두"]) or "todo" in words or "todos" in words or low.contains("to-do")) and not act:
		var items := Todo.open_items()
		if items.is_empty():
			return tr("남은 할 일이 없어요.")
		var shown := items.slice(0, 5).map(func(x): return Todo.describe(x).substr(2))
		return tr("할 일 %d개: ") % items.size() + ", ".join(shown) + (" …" if items.size() > 5 else "")
	return ""


## 가계부 묻기 (v1.4.0g): "이번 달 얼마 썼어?", "지난달 식비 얼마야?", "예산 얼마 남았어?"
func money_question(low: String) -> String:
	if not (_has(low, ["얼마 썼", "얼마나 썼", "지출", "가계부", "예산", "얼마 남", "얼마 벌", "수입"]) or (low.contains("얼마") and _has(low, ["식비", "교통", "쇼핑", "생활", "여가"]))):
		return ""
	if Budget.parse_amount(low) > 0 and not low.contains("얼마"):
		return ""   # 금액이 있으면 적기 (_v14_command)
	var ym := Budget.this_month()
	var when := tr("이번 달")
	if _has(low, ["지난달", "지난 달", "저번 달", "저번달"]):
		ym = Budget.shift_month(ym, -1)
		when = tr("지난달")
	for c in Budget.cat_names():
		if c != Budget.INCOME and low.contains(c):
			return tr("%s %s: %s") % [when, tr(c), Budget.won(int(Budget.by_cat(ym).get(c, 0)))]
	var sp := Budget.spent(ym)
	var s := tr("%s 쓴 돈 %s, 들어온 돈 %s.") % [when, Budget.won(sp), Budget.won(Budget.income(ym))]
	if UI.budget_limit > 0 and ym == Budget.this_month():
		var left := UI.budget_limit - sp
		s += " " + (tr("예산이 %s 남았어요.") % Budget.won(left) if left >= 0 else tr("예산을 %s 넘었어요.") % Budget.won(-left))
	var bc := Budget.by_cat(ym)
	if not bc.is_empty():
		var top: String = bc.keys().reduce(func(a, b): return a if bc[a] >= bc[b] else b)
		s += " " + tr("가장 많이 쓴 곳은 %s예요.") % tr(top)
	return s


## ---- v1.5.0g: 루틴 · 알림 요약 · 가계부 비교 · 고정 지출 · 연락처 · 일기 ----
const ROUTINE_STEPS := {"날씨": "weather", "일정": "events", "할 일": "todos", "할일": "todos", "알람": "alarms",
	"가계부": "budget", "돈": "budget", "생일": "birthdays", "알림": "notifs"}


func _show_offers() -> void:
	if offer_row == null:
		return
	for c in offer_row.get_children():
		offer_row.remove_child(c)
		c.queue_free()
	offer_row.visible = not offers.is_empty()
	for i in offers.size():
		var o: Array = offers[i]
		var b := UI.button(o[0], UI.BUTTON, 13, 8)
		b.name = "Offer%d" % i
		var f: Callable = o[1]
		b.pressed.connect(func():
			f.call()
			offer_row.visible = false)
		offer_row.add_child(b)


func _offer(label: String, f: Callable) -> void:
	offers.append([label, f])


## 루틴 하나 돌리기: 글
func run_routine(name: String) -> String:
	var steps: Array = UI.routines.get(name, [])
	var parts: Array = []
	var t := Cal.today()
	for s in steps:
		match s:
			"weather":
				var d: Array = Weather.days(0)
				parts.append(tr("날씨 %s %d°/%d°") % [tr(d[0].sky), d[0].min, d[0].max] if not d.is_empty() else tr("날씨는 날씨 앱을 열면 받아요"))
			"events":
				var ev := Cal.events_on(t)
				parts.append(tr("일정 %d개") % ev.size() + (" (" + ", ".join(ev.slice(0, 3).map(func(e): return Cal.describe(e))) + ")" if not ev.is_empty() else ""))
				if not ev.is_empty():
					_offer(tr("달력 열기"), func(): UI.request_open.emit(15))
			"todos":
				var due := Todo.open_items().filter(func(x): return x.due != "" and x.due <= t)
				parts.append(tr("오늘까지 할 일 %d개") % due.size() + (" (" + ", ".join(due.slice(0, 3).map(func(x): return str(x.text))) + ")" if not due.is_empty() else ""))
			"alarms":
				var on := UI.alarms.filter(func(a): return a.get("on", true))
				parts.append(tr("알람 %d개") % on.size() + (" (" + ", ".join(on.slice(0, 3).map(func(a): return str(a.time))) + ")" if not on.is_empty() else ""))
				if not on.is_empty():
					_offer(tr("알람 다 끄기"), func(): UI.alarms = UI.alarms.map(func(a): a.on = false; return a))
			"budget":
				var ym := Budget.this_month()
				parts.append(tr("이번 달 %s 씀") % Budget.won(Budget.spent(ym)))
				_offer(tr("가계부 열기"), func(): UI.request_open.emit(21))
			"birthdays":
				var bd := Contacts.upcoming_birthdays(t, 7)
				if not bd.is_empty():
					parts.append(tr("이번 주 생일: %s") % ", ".join(bd.map(func(x): return "%s (%s)" % [x[1].name, x[0].substr(5)])))
			"notifs":
				parts.append(notif_summary(true))
	if parts.is_empty():
		return tr("'%s' 루틴에 할 것이 없어요.") % name
	return tr("%s 루틴: ") % name + " · ".join(parts)


## 놓친 알림 요약 (short = 루틴 안에서 한 줄로)
func notif_summary(short := false) -> String:
	var main: Node = get_parent()
	while main and not "toasts" in main:
		main = main.get_parent()
	var hist: Array = main.toasts.history if main and "toasts" in main else []
	var unread: int = main.toasts.unread if main and "toasts" in main else 0
	var recent := hist.slice(maxi(0, hist.size() - maxi(unread, 0)))
	if recent.is_empty():
		return tr("놓친 알림이 없어요") + ("" if short else ".")
	var by := {}
	for h in recent:
		var k := tr(str(h.title))
		by[k] = int(by.get(k, 0)) + 1
	var s := tr("놓친 알림 %d개") % recent.size() + " (" + ", ".join(by.keys().map(func(k): return "%s %d" % [k, by[k]])) + ")"
	if short:
		return s
	_offer(tr("알림 센터 열기"), func():
		if main and "center" in main:
			main.center.open())
	var last: Dictionary = recent[-1]
	return s + ". " + tr("마지막: %s — %s") % [tr(str(last.title)), str(last.body)]


func _v15_command(q: String, low: String, words: Array) -> String:
	# 루틴: "아침 루틴", "루틴 뭐 있어?", "운동 루틴 만들어 줘 날씨 일정", "운동 루틴 지워 줘"
	if low.contains("루틴") or "routine" in words:
		if _has(low, ["뭐 있", "목록", "보여"]) and not _has(low, ["만들", "바꿔"]):
			if UI.routines.is_empty():
				return tr("루틴이 없어요. 예: 아침 루틴 만들어 줘 날씨 일정 할 일")
			return tr("루틴: %s") % ", ".join(UI.routines.keys())
		var m := RegEx.create_from_string("(\\S+)\\s*루틴").search(q)
		var name := m.get_string(1) if m else ""
		if _has(low, ["만들", "바꿔", "정해"]):
			if name == "" or name in ["새", "이"]:
				return tr("루틴 이름을 알려 주세요. 예: 아침 루틴 만들어 줘 날씨 일정 할 일")
			var steps: Array = []
			for w in ROUTINE_STEPS:
				if low.contains(w) and not steps.has(ROUTINE_STEPS[w]):
					steps.append(ROUTINE_STEPS[w])
			if steps.is_empty():
				return tr("무엇을 넣을지 알려 주세요: 날씨·일정·할 일·알람·가계부·생일·알림")
			var r: Dictionary = UI.routines.duplicate(true)
			r[name] = steps
			UI.routines = r
			return tr("'%s' 루틴을 만들었어요: %s") % [name, ", ".join(steps.map(func(s): return tr(ROUTINE_STEPS.find_key(s))))]
		if _has(low, ["지워", "없애", "빼"]):
			if not UI.routines.has(name):
				return tr("'%s' 루틴이 없어요.") % name
			var r2: Dictionary = UI.routines.duplicate(true)
			r2.erase(name)
			UI.routines = r2
			return tr("'%s' 루틴을 지웠어요.") % name
		if UI.routines.has(name):
			return run_routine(name)
		return tr("'%s' 루틴이 없어요. 있는 루틴: %s") % [name, ", ".join(UI.routines.keys())]
	# 알림 요약: "놓친 알림 뭐 있어?", "알림 요약"
	if _has(low, ["놓친 알림", "알림 요약", "알림 뭐", "무슨 알림"]) or (low.contains("notification") and _has(low, ["miss", "summar"])):
		return notif_summary()
	# 가계부 비교: "지난달보다 얼마 더 썼어?"
	if _has(low, ["지난달보다", "지난 달보다", "저번 달보다", "저번달보다"]) and _has(low, ["썼", "지출", "돈"]):
		var ym := Budget.this_month()
		var now_s := Budget.spent(ym)
		var prev_s := Budget.spent(Budget.shift_month(ym, -1))
		var diff := now_s - prev_s
		_offer(tr("가계부 열기"), func(): UI.request_open.emit(21))
		if diff > 0:
			return tr("이번 달은 %s, 지난달은 %s 썼어요. %s 더 썼어요.") % [Budget.won(now_s), Budget.won(prev_s), Budget.won(diff)]
		elif diff < 0:
			return tr("이번 달은 %s, 지난달은 %s 썼어요. %s 덜 썼어요.") % [Budget.won(now_s), Budget.won(prev_s), Budget.won(-diff)]
		return tr("이번 달과 지난달 모두 %s 썼어요.") % Budget.won(now_s)
	# 고정 지출: "매달 25일 월세 50만원 나가", "고정 지출 뭐 있어?", "월세 고정 지출 지워 줘"
	if low.contains("고정 지출") or low.contains("고정지출") or ((low.contains("매달") or low.contains("매월")) and low.contains("원") and _has(low, ["나가", "내", "빠져", "결제"])):
		if _has(low, ["뭐 있", "목록", "보여"]):
			if UI.budget_fixed.is_empty():
				return tr("고정 지출이 없어요. 예: 매달 25일 월세 50만원 나가")
			return tr("고정 지출: %s") % ", ".join(UI.budget_fixed.map(func(f): return tr("%d일 %s %s") % [f.day, f.memo, Budget.won(f.amount)]))
		if _has(low, ["지워", "없애", "빼", "그만"]):
			for f in UI.budget_fixed:
				if low.contains(str(f.memo).to_lower()):
					Budget.remove_fixed(f.memo)
					return tr("고정 지출 '%s'를 지웠어요.") % f.memo
			return tr("어떤 고정 지출인지 알려 주세요.")
		var dm := RegEx.create_from_string("([0-9]{1,2})\\s*일").search(q)
		var amount := Budget.parse_amount(q.replace(dm.get_string(0), " ") if dm else q)
		if not dm or amount <= 0:
			return tr("며칠에 얼마인지 알려 주세요. 예: 매달 25일 월세 50만원 나가")
		var memo := _name_in(q.replace(dm.get_string(0), " "), ["매달", "매월", "고정 지출", "고정지출", "나가", "나가요", "내", "내요", "빠져", "결제", "돼", "원", "만원", "천원"])
		memo = RegEx.create_from_string("[0-9][0-9,\\.]*\\s*(억|만|천|백)?\\s*원?").sub(memo, "", true).strip_edges()
		if memo == "":
			memo = tr("고정 지출")
		Budget.add_fixed(int(dm.get_string(1)), amount, Budget.guess_cat(memo) if Budget.guess_cat(memo) != "기타" else "생활", memo)
		Budget.apply_fixed()
		return tr("매달 %d일에 %s %s를 가계부에 적을게요.") % [int(dm.get_string(1)), memo, Budget.won(amount)]
	# 연락처·생일: "민수 번호 뭐야?", "생일 다가오는 사람"
	if _has(low, ["번호 뭐", "번호 알려", "전화번호"]):
		var who := _name_in(q, ["번호", "뭐야", "뭐", "알려", "전화번호", "의"])
		var c := Contacts.find(who)
		if c.is_empty():
			return tr("'%s' 연락처가 없어요.") % who
		_offer(tr("전화하기"), func():
			UI.request_open.emit(3)
			Comm.dial(Contacts.digits(c.number)))
		_offer(tr("문자 보내기"), func(): UI.request_chat.emit(c.key))
		return tr("%s: %s") % [tr(c.name), c.number]
	if low.contains("생일") and _has(low, ["누구", "다가", "언제", "있어"]):
		var bd := Contacts.upcoming_birthdays(Cal.today(), 30)
		if bd.is_empty():
			return tr("한 달 안에 생일인 사람이 없어요.")
		return tr("다가오는 생일: %s") % ", ".join(bd.map(func(x): return "%s (%s)" % [x[1].name, x[0].substr(5)]))
	# 일기: "이번 달 일기 요약해 줘", "일기 써 줘 오늘 즐거웠다"
	if low.contains("일기"):
		if _has(low, ["요약", "어땠", "정리"]):
			_offer(tr("일기 열기"), func(): UI.request_open.emit(23))
			return Diary.month_summary(Cal.today().left(7))
		var dm2 := RegEx.create_from_string("일기\\s*(?:써\\s*줘|써줘|쓰기|에)?\\s*[:：]?\\s*(.+)$").search(q.strip_edges())
		if dm2 and _has(low, ["써", "적어"]) and dm2.get_string(1).strip_edges() != "":
			var body := dm2.get_string(1).strip_edges()
			var old := Diary.get_entry(Cal.today())
			var text := (str(old.text) + "\n" if not old.is_empty() else "") + body
			Diary.write(Cal.today(), int(old.get("mood", 2)), text)
			return tr("오늘 일기에 적었어요: %s") % body
	return ""


## v1.4.0g: 가계부 적기 · 알람 · 되풀이 일정 바꾸기·지우기
func _v14_command(q: String, low: String, words: Array) -> String:
	# 가계부: "점심 8000원 썼어", "택시비 12,000원", "월급 250만원 들어왔어", "가계부에 커피 4500원 적어 줘"
	var spend := _has(low, ["썼어", "썼다", "썼음", "결제했", "샀어", "냈어", "지출", "들어왔", "받았어", "벌었"]) or (low.contains("가계부") and _has(low, ["적어", "넣어", "추가"]))
	if spend and (low.contains("원") or low.contains("가계부")) and not _has(low, ["얼마"]):
		var p := Budget.parse_say(q)
		if p.is_empty():
			return tr("얼마인지 알려 주세요. 예: 점심 8000원 썼어")
		var it := Budget.add(p.amount, p.cat, p.memo, p.date)
		ctx = {"kind": "budget", "i": it.get("i", -1)}
		var tail := ""
		if UI.budget_limit > 0 and p.cat != Budget.INCOME:
			var left := UI.budget_limit - Budget.spent(Budget.this_month())
			tail = " " + (tr("이번 달 예산이 %s 남았어요.") % Budget.won(left) if left >= 0 else tr("이번 달 예산을 %s 넘었어요.") % Budget.won(-left))
		return tr("가계부에 적었어요: %s %s") % [tr(p.cat) + ("  " + p.memo if p.memo != "" else ""), Budget.won(p.amount)] + tail
	# 알람: "내일 아침 7시에 깨워 줘", "평일 6시 반 알람 맞춰 줘", "알람 다 꺼 줘", "7시 알람 지워 줘"
	if _has(low, ["깨워", "알람"]) or "alarm" in words or ("wake" in words and "me" in words):
		if _has(low, ["다 꺼", "모두 꺼", "전부 꺼", "다 지워", "모두 지워"]):
			var n: int = UI.alarms.size()
			UI.alarms = []
			return tr("알람 %d개를 모두 지웠어요.") % n
		var p2 := Alarm.parse(q)
		if _has(low, ["지워", "취소", "꺼", "없애"]):
			if p2.is_empty():
				return tr("몇 시 알람인지 알려 주세요. 예: 7시 알람 꺼 줘")
			for i in UI.alarms.size():
				if UI.alarms[i].time == p2.time:
					Alarm.remove(i)
					return tr("%s 알람을 지웠어요.") % p2.time
			return tr("%s 알람이 없어요.") % p2.time
		if p2.is_empty():
			return tr("몇 시에 깨울지 알려 주세요. 예: 내일 아침 7시에 깨워 줘")
		var a := Alarm.add(p2.time, p2.date, p2.repeat)
		ctx = {"kind": "alarm", "time": p2.time}
		return tr("알람을 맞췄어요: %s") % Alarm.describe(a)
	# 되풀이 일정: "매주 회의 이제 안 해", "매주 회의 10시로 바꿔 줘", "매달 월급 일정 지워 줘"
	if _has(low, ["매일", "매주", "매달", "매월", "매년", "되풀이"]) and _has(low, ["안 해", "안해", "그만", "지워", "빼 줘", "빼줘", "없애", "바꿔", "옮겨", "로 해"]):
		var key := _name_in(q, ["매일", "매주", "매달", "매월", "매년", "되풀이", "일정", "이제", "안 해", "안해", "그만", "할래", "해", "지워", "줘", "빼", "없애", "바꿔", "옮겨", "로", "으로"])
		var re := RegEx.create_from_string("([0-9]{1,2})\\s*시(?:\\s*([0-9]{1,2})\\s*분|\\s*(반))?")
		var tm := re.search(q)
		if tm:
			key = _name_in(key.replace(tm.get_string(0), " "), [])
		var ev := find_repeating(key)
		if ev.is_empty():
			return tr("되풀이 일정 '%s'를 찾지 못했어요.") % key if key != "" else tr("어떤 되풀이 일정인지 알려 주세요. 예: 매주 회의 이제 안 해")
		if _has(low, ["바꿔", "옮겨", "로 해"]):
			if tm == null:
				return tr("몇 시로 바꿀지 알려 주세요. 예: 매주 회의 10시로 바꿔 줘")
			var h := int(tm.get_string(1))
			if low.contains("오후") and h < 12:
				h += 12
			var mi := 30 if tm.get_string(3) == "반" else int(tm.get_string(2)) if tm.get_string(2) != "" else 0
			var hm := "%02d:%02d" % [h, mi]
			Cal.move(ev.line, ev.date, hm)
			ctx = {"kind": "event", "line": ev.line, "text": ev.text}
			return tr("되풀이 일정 '%s'를 %s로 바꿨어요.") % [ev.text, hm]
		Cal.remove_line(ev.line)
		ctx = {}
		return tr("되풀이 일정 '%s'를 지웠어요. (%s)") % [ev.text, tr(Cal.repeat_name(ev.repeat))]
	return ""


## 되풀이 일정 중 이름이 맞는 것 (가장 먼저 찾은 것)
static func find_repeating(key: String) -> Dictionary:
	key = key.strip_edges().to_lower()
	if key == "":
		return {}
	for e in Cal.all_events():
		if e.repeat == "":
			continue
		var t := str(e.text).to_lower()
		if t.contains(key) or key.contains(t):
			return e
	return {}


## 날짜 묻기 (v1.3.0g): "다음 주 금요일 며칠이야?", "크리스마스까지 며칠 남았어?", "오늘 무슨 요일이야?", "3일 뒤가 언제야?"
const _NAMED_DAYS := [["크리스마스", 12, 25], ["christmas", 12, 25], ["새해", 1, 1], ["설날", 1, 1], ["new year", 1, 1], ["개발자 생일", 6, 25]]


func date_question(q: String, low: String, words: Array) -> String:
	var t := Cal.today()
	var until := _has(low, ["며칠 남", "몇 일 남", "몇일 남", "디데이", "d-day"]) or low.contains("how many days")
	if until:
		var target := ""
		for nd in _NAMED_DAYS:
			if low.contains(nd[0]):
				var td := Cal.parse_date(t)
				var y: int = td.year
				if Cal.key(y, nd[1], nd[2]) < t:
					y += 1
				target = Cal.key(y, nd[1], nd[2])
				break
		if target == "":
			target = Cal.date_in(q.replace("까지", " "), t)
		if target == "":
			var e := Cal.find(_name_in(q, ["까지", "며칠", "남았어", "남았어요", "남았나", "남", "디데이", "몇", "일", "?"]), t)
			if not e.is_empty() and e.date >= t:
				target = e.date
		if target == "":
			return tr("어느 날까지인지 알려 주세요. 예: 크리스마스까지 며칠 남았어?")
		var n := Cal.days_until(t, target)
		var d := Cal.parse_date(target)
		var day := tr("%d월 %d일") % [d.month, d.day]
		if n == 0:
			return tr("%s은 바로 오늘이에요!") % day
		if n < 0:
			return tr("%s은 %d일 지났어요.") % [day, -n]
		return tr("%s까지 %d일 남았어요.") % [day, n]
	var asks_day := _has(low, ["무슨 요일", "몇 요일", "무슨요일"]) or low.contains("what day")
	var asks_date := _has(low, ["며칠이야", "며칠이에요", "며칠이지", "몇 월 며칠", "언제야", "언제예요", "날짜가"]) or low.contains("what date")
	if not (asks_day or asks_date):
		return ""
	var target2 := Cal.date_in(q, t)
	if target2 == "":
		if _has(low, ["오늘"]) or "today" in words:
			target2 = t
		else:
			return ""
	var d2 := Cal.parse_date(target2)
	var wname := tr(Cal.WEEK[Cal.weekday(target2)] + "요일")
	var rel := ""
	var n2 := Cal.days_until(t, target2)
	if n2 > 0:
		rel = " " + tr("(%d일 뒤)") % n2
	elif n2 < 0:
		rel = " " + tr("(%d일 전)") % -n2
	return tr("%d년 %d월 %d일 %s이에요.") % [d2.year, d2.month, d2.day, wname] + rel


## 하루 요약: 날씨·오늘 일정·할 일·어제 사용 시간
func summary() -> String:
	var parts: Array = []
	var d: Array = Weather.days(0)
	if not d.is_empty():
		parts.append(tr("날씨 %s %d°/%d°") % [tr(d[0].sky), d[0].min, d[0].max])
	var ev := Cal.events_on(Cal.today())
	parts.append(tr("일정 %d개") % ev.size() + (" (" + ", ".join(ev.slice(0, 3).map(func(e): return Cal.describe(e))) + ")" if not ev.is_empty() else ""))
	var t := Cal.today()
	var due := Todo.open_items().filter(func(x): return x.due != "" and x.due <= t)
	parts.append(tr("오늘까지 할 일 %d개") % due.size() + (" (" + ", ".join(due.slice(0, 3).map(func(x): return str(x.text))) + ")" if not due.is_empty() else ""))
	var y := Usage.total(Cal.add_days(t, -1))
	if y > 0:
		parts.append(tr("어제 %s 썼어요") % Usage.fmt(y))
	return tr("오늘 요약: ") + " · ".join(parts)


## 말에서 명령 낱말·조사를 빼고 남은 이름 ("치과 일정을 내일로 옮겨 줘" → "치과")
static func _name_in(q: String, drop: Array) -> String:
	var s := " " + q + " "
	for w in drop + ["일정을", "일정", "할 일을", "할 일", "할일", "그것을", "그거", "그것", "그 ", "좀", "줘", "주세요", "요"]:
		s = s.replace(w, " ")
	var out: Array = []
	for t in s.split(" ", false):
		var w := str(t)
		if w in ["로", "으로", "에", "을", "를", "은", "는", "이", "가", "다", "전부"]:
			continue
		for suf in ["을", "를", "은", "는"]:
			if w.length() > 1 and w.ends_with(suf):
				w = w.left(w.length() - 1)
		out.append(w)
	return " ".join(out).strip_edges()


## v1.2.0g: 일정 옮기기·지우기, 할 일, 메모 찾기, 휴지통, 집중 모드, 사진 바탕화면, "하나 더"
func _v12_command(q: String, low: String, words: Array) -> String:
	var ref := _has(low, ["그거", "그것", "그 일정", "방금"]) or "it" in words or "that" in words
	# 메모 찾기: "우유 적은 메모 찾아 줘", "메모에서 우유 찾아"
	if low.contains("메모") and _has(low, ["찾아", "검색"]) or ("find" in words and ("note" in words or "notes" in words)):
		var key := _name_in(q, ["메모에서", "메모를", "메모", "적은", "쓴", "들어간", "찾아", "검색해", "검색", "find", "notes", "note", "in", "with"])
		if key == "":
			return tr("무엇을 찾을지 알려 주세요. 예: 우유 적은 메모 찾아 줘")
		var hits: Array = []
		var paths: Array = ["/home/guest/notes.txt"]
		if UI.fs.exists("/home/guest/notes"):
			for f in UI.fs.children("/home/guest/notes"):
				paths.append("/home/guest/notes/" + str(f))
		for pth in paths:
			if UI.fs.exists(pth) and not UI.fs.is_dir(pth):
				for ln in UI.fs.read(pth).split("\n"):
					if ln.to_lower().contains(key.to_lower()):
						hits.append(ln.strip_edges())
		if hits.is_empty():
			return tr("'%s'가 들어간 메모가 없어요.") % key
		return tr("메모에서 찾았어요: ") + " / ".join(hits.slice(0, 4)) + (" …" if hits.size() > 4 else "")
	# 할 일 더하기
	if (_has(low, ["할 일", "할일", "투두"]) or "todo" in words or low.contains("to-do")) and (_has(low, ["더해", "넣어", "추가", "적어"]) or "add" in words):
		var p := Todo.parse_add(q)
		if p.is_empty():
			return tr("무슨 할 일인지 알려 주세요. 예: 내일까지 보고서 할 일 더해 줘")
		var it := Todo.add(p.text, p.due, p.repeat, p.get("time", ""))
		ctx = {"kind": "todo", "text": p.text}
		return tr("할 일에 넣었어요: %s") % Todo.describe(it).substr(2)
	# 할 일 끝냄: "보고서 다 했어", "그거 끝냈어"
	if _has(low, ["다 했", "끝냈", "완료했", "완료"]) or ("done" in words and not "not" in words):
		var name := _name_in(q, ["다 했어", "다 했어요", "다 했다", "끝냈어", "끝냈어요", "완료했어", "완료", "done", "is", "i'm", "with"])
		var it2: Dictionary = {}
		if (name == "" or ref) and ctx.get("kind") == "todo":
			it2 = Todo.find(ctx.text)
		elif name != "":
			it2 = Todo.find(name)
		if it2.is_empty():
			if name == "" and not ctx.has("kind"):
				return ""
			return tr("그런 할 일을 못 찾았어요.")
		var after := Todo.set_done(it2.i, true)
		ctx = {"kind": "todo", "text": it2.text}
		if after.get("repeat", "") != "":
			var nd := Cal.parse_date(after.due)
			return tr("잘했어요! 다음은 %s이에요.") % (tr("%d월 %d일") % [nd.month, nd.day])
		return tr("잘했어요! '%s'를 끝냈어요.") % it2.text
	# 일정 옮기기: "치과 일정 내일로 옮겨 줘", "그거 모레 4시로 미뤄 줘"
	if _has(low, ["옮겨", "미뤄", "바꿔 줘", "바꿔줘", "변경"]) or "move" in words or "reschedule" in words:
		var later := postpone(q, low)
		if not later.is_empty():
			return later.text
		var p2 := Cal.parse_add(q.replace("옮겨", " ").replace("미뤄", " ").replace("바꿔", " ").replace("변경", " ") + " x")
		if p2.is_empty() and not (ref or low.contains("일정")):
			return ""
		if p2.is_empty():
			return tr("언제로 옮길지 알려 주세요. 예: 그거 모레로 옮겨 줘")
		var name2 := _name_in(str(p2.text).trim_suffix(" x").trim_suffix("x"), ["move", "to", "reschedule"])
		var e: Dictionary = {}
		if (name2 == "" or ref) and ctx.get("kind") == "event":
			e = Cal.find(ctx.text)
		elif name2 != "":
			e = Cal.find(name2)
		if e.is_empty():
			if ctx.get("kind") == "todo" and (name2 == "" or ref):
				var t3 := Todo.find(ctx.text)
				if not t3.is_empty():
					_todo_set_due(t3.i, p2.date)
					var dd := Cal.parse_date(p2.date)
					return tr("할 일 '%s'의 마감을 %s로 옮겼어요.") % [t3.text, tr("%d월 %d일") % [dd.month, dd.day]]
			if not (low.contains("일정") or ref):
				return ""
			return tr("옮길 일정을 못 찾았어요. 일정 이름을 같이 말해 주세요.")
		Cal.move(e.line, p2.date, p2.time)
		ctx = {"kind": "event", "text": e.text}
		var d2 := Cal.parse_date(p2.date)
		return tr("'%s' 일정을 %s(으)로 옮겼어요.") % [e.text, tr("%d월 %d일") % [d2.month, d2.day] + (" " + p2.time if p2.time != "" else "")]
	# 일정·할 일 지우기: "치과 일정 지워 줘", "그거 취소해 줘"
	if (_has(low, ["지워", "취소", "빼 줘", "빼줘", "없애"]) or "delete" in words or "remove" in words or "cancel" in words) and (low.contains("일정") or low.contains("할 일") or ref) and not low.contains("타이머") and not "timer" in words:
		var name3 := _name_in(q, ["지워", "취소해", "취소", "빼", "없애", "delete", "remove", "cancel"])
		if low.contains("할 일") or (ctx.get("kind") == "todo" and (name3 == "" or ref)):
			var t4 := Todo.find(ctx.text if (name3 == "" or ref) and ctx.get("kind") == "todo" else name3)
			if t4.is_empty():
				return tr("그런 할 일을 못 찾았어요.")
			Todo.remove(t4.i)
			ctx = {}
			return tr("할 일 '%s'를 지웠어요.") % t4.text
		var e2: Dictionary = Cal.find(ctx.text) if (name3 == "" or ref) and ctx.get("kind") == "event" else Cal.find(name3)
		if e2.is_empty():
			return tr("지울 일정을 못 찾았어요.")
		Cal.remove_line(e2.line)
		ctx = {}
		return tr("'%s' 일정을 지웠어요.") % e2.text
	# 하나 더 / 다시 (방금 타이머)
	if (_has(low, ["하나 더", "한 번 더", "한번 더", "다시 맞춰"]) or low.contains("again") or low.contains("one more")) and ctx.get("kind") == "timer":
		UI.timer_end_ms = Time.get_ticks_msec() + int(ctx.secs) * 1000
		return tr("%s 타이머를 다시 맞췄어요.") % _dur(int(ctx.secs))
	# 휴지통 비우기
	if low.contains("휴지통") and _has(low, ["비워", "비우"]) or low.contains("empty trash") or low.contains("empty the trash"):
		var n := UI.fs.empty_trash()
		return tr("휴지통을 비웠어요 (%d개).") % n
	# 집중 모드
	if _has(low, ["집중 모드", "집중모드"]) or ("focus" in words and "mode" in words):
		if _has(low, ["꺼", "끝", "그만", "멈춰"]) or "off" in words or "stop" in words:
			if not Usage.focusing():
				return tr("집중 모드가 켜져 있지 않아요.")
			Usage.stop_focus()
			return tr("집중 모드를 끝냈어요.")
		var m := RegEx.create_from_string("([0-9]+)\\s*(?:분|min)").search(low)
		var mins := clampi(int(m.get_string(1)), 5, 240) if m else 25
		Usage.start_focus(mins)
		return tr("%d분 동안 집중 모드를 켰어요. 정한 앱만 열려요.") % mins
	# 사진·그림을 바탕화면으로
	if (low.contains("바탕화면") or "wallpaper" in words) and (_has(low, ["사진", "그림"]) or "photo" in words or "picture" in words):
		var src := ""
		if low.contains("그림판") or "paint" in words:
			src = "user://paint.png"
		elif DirAccess.dir_exists_absolute("user://photos/"):
			var newest := -1
			for f in DirAccess.get_files_at("user://photos/"):
				var t5 := FileAccess.get_modified_time("user://photos/" + f)
				if t5 > newest:
					newest = t5
					src = "user://photos/" + f
		if src == "" or not FileAccess.file_exists(src):
			return tr("바탕화면으로 할 그림이 없어요. 사진 앱에서 그림을 가져오거나 그림판에서 그려 보세요.")
		if not UI.set_custom_wallpaper(FileAccess.get_file_as_bytes(src)):
			return tr("그림을 읽지 못했어요")
		return tr("바탕화면을 바꿨어요.")
	return ""


## 얼마만큼 미루기 (v1.3.0g): "보고서 하루 미뤄 줘", "그거 일주일 미뤄", "치과 2일 미뤄 줘"
## 할 일(마감 없으면 오늘부터)·일정 모두. {text} 또는 빈 사전 (날짜를 말한 "모레로 미뤄"는 아래 옮기기가 맡음)
const _DELAYS := [["하루", 1], ["이틀", 2], ["사흘", 3], ["일주일", 7], ["한 주", 7], ["한주", 7], ["a day", 1], ["a week", 7]]


func postpone(q: String, low: String) -> Dictionary:
	var n := 0
	var drop: Array = ["미뤄", "줘", "주세요", "만", "더", "postpone", "by"]
	var m := RegEx.create_from_string("([0-9]+)\\s*(일|주)\\s*(?:만|더)?\\s*(?:미뤄|뒤로)").search(q)
	if m:
		n = int(m.get_string(1)) * (7 if m.get_string(2) == "주" else 1)
		drop.append(m.get_string(0))
	else:
		for d in _DELAYS:
			if low.contains(d[0]):
				n = d[1]
				drop.append(d[0])
				break
	if n == 0:
		return {}
	var ref := _has(low, ["그거", "그것", "방금"])
	var name := _name_in(q, drop)
	var t := Cal.today()
	# 할 일 먼저 (말한 이름, 아니면 방금 말한 할 일)
	var it: Dictionary = {}
	if name != "":
		it = Todo.find(name)
	elif ref or name == "":
		if ctx.get("kind") == "todo":
			it = Todo.find(ctx.text)
	if not it.is_empty() and not (ctx.get("kind") == "event" and (ref or name == "")):
		var base: String = it.due if it.due != "" and it.due >= t else t
		var nd := Cal.add_days(base, n)
		_todo_set_due(it.i, nd)
		ctx = {"kind": "todo", "text": it.text}
		var d := Cal.parse_date(nd)
		return {"text": tr("할 일 '%s'를 %s로 미뤘어요.") % [it.text, tr("%d월 %d일") % [d.month, d.day]]}
	var e: Dictionary = {}
	if name != "":
		e = Cal.find(name)
	elif ctx.get("kind") == "event":
		e = Cal.find(ctx.text)
	if e.is_empty():
		return {"text": tr("무엇을 미룰지 알려 주세요. 예: 보고서 하루 미뤄 줘")}
	var nd2 := Cal.add_days(e.date if e.date >= t else t, n)
	Cal.move(e.line, nd2)
	ctx = {"kind": "event", "text": e.text}
	var d2 := Cal.parse_date(nd2)
	return {"text": tr("'%s' 일정을 %s(으)로 옮겼어요.") % [e.text, tr("%d월 %d일") % [d2.month, d2.day]]}


func _todo_set_due(i: int, date: String) -> void:
	var lines := UI.fs.read(Todo.PATH).split("\n")
	if i < 0 or i >= lines.size():
		return
	var it := Todo._parse(lines[i], i)
	if it.is_empty():
		return
	it.due = date
	lines[i] = Todo._line(it)
	UI.fs.write(Todo.PATH, "f", "\n".join(lines))


static func _dur(secs: int) -> String:
	var parts := []
	if secs >= 3600:
		parts.append(tr_static("%d시간") % (secs / 3600))
	if secs % 3600 >= 60:
		parts.append(tr_static("%d분") % (secs % 3600 / 60))
	if secs % 60 > 0:
		parts.append(tr_static("%d초") % (secs % 60))
	return " ".join(parts)


static func tr_static(t: String) -> String:
	return TranslationServer.translate(t)
