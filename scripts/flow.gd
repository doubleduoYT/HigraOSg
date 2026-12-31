extends Node
## 자동화 (v1.0.0g, AutoFlow 첫 판): "이럴 때 이렇게" 규칙. UI.auto_rules에 저장.
## 규칙: {"when": "time"|"boot"|"open"|"lock"|"unlock", "arg": "22:00" 또는 앱 번호, "do": 동작, "on": 켜짐,
##        "days": "all"|"weekday"|"weekend" (v1.1.0g), "runs": 실행 횟수}
## 동작: dnd_on · dnd_off · theme_light · theme_dark · music_play · music_pause · lock · open:<앱> · notify:<글>

signal ran(rule: Dictionary)

const WHENS := ["time", "boot", "open", "lock", "unlock"]
const DAYS := ["all", "weekday", "weekend"]
const DOS := ["dnd_on", "dnd_off", "theme_light", "theme_dark", "music_play", "music_pause", "lock"]

var _last_minute := ""
var _theme_before := 0


func _process(_d: float) -> void:
	if Engine.get_process_frames() % 30 != 0:
		return
	var t := Time.get_time_dict_from_system()
	var hm := "%02d:%02d" % [t.hour, t.minute]
	if hm == _last_minute:
		return
	_last_minute = hm
	for e in Cal.due(Cal.today(), hm):
		UI.notify.emit("달력", Cal.describe(e), 15)
	remind_todos(Cal.today(), hm)
	Alarm.ring(Cal.today(), hm)
	if hm == "00:01" or hm == "09:00":
		Budget.apply_fixed()   # 고정 지출 (v1.5.0g)
	for r in UI.auto_rules:
		if r.get("on", true) and r.when == "time" and str(r.get("arg", "")) == hm and day_ok(r):
			run(r)


## 할 일 알림 시각 (v1.3.0g): "끝냈어요" 단추로 바로 끝내기. 알린 수
func remind_todos(date: String, hm: String) -> int:
	var items := Todo.due_at(date, hm)
	for it in items:
		var text: String = it.text
		UI.notify_ex.emit("할 일", text, 19, {"actions": [["끝냈어요", func():
			var f := Todo.find(text)
			if not f.is_empty():
				Todo.set_done(f.i, true)]]})
	return items.size()


## 부팅이 끝나 홈에 들어왔을 때 (main이 부름)
func on_boot() -> void:
	for r in UI.auto_rules:
		if r.get("on", true) and r.when == "boot" and day_ok(r):
			run(r)


## 잠글 때·풀 때 (main이 잠금 화면 신호에 이음)
func on_event(what: String) -> void:
	for r in UI.auto_rules:
		if r.get("on", true) and r.when == what and day_ok(r) and not (what == "lock" and r.do == "lock"):
			run(r)


## 요일 조건: 평일(월–금)·주말(토·일)
static func day_ok(r: Dictionary, weekday := -1) -> bool:
	if weekday < 0:
		weekday = int(Time.get_datetime_dict_from_system().weekday)
	match str(r.get("days", "all")):
		"weekday":
			return weekday >= 1 and weekday <= 5
		"weekend":
			return weekday == 0 or weekday == 6
	return true


## 앱이 열렸을 때 (main이 창 관리자 opened에 이음)
func on_open(app_id: int) -> void:
	for r in UI.auto_rules:
		if r.get("on", true) and r.when == "open" and int(r.get("arg", 0)) == app_id and day_ok(r):
			run(r)


func run(r: Dictionary) -> void:
	var what: String = str(r.do)
	match what:
		"dnd_on":
			UI.dnd = true
		"dnd_off":
			UI.dnd = false
		"theme_light":
			if UI.theme != UI.LIGHT_THEME:
				_theme_before = UI.theme
			UI.theme = UI.LIGHT_THEME
		"theme_dark":
			UI.theme = _theme_before if _theme_before != UI.LIGHT_THEME else 0
		"music_play":
			Audio.play()
		"music_pause":
			Audio.pause()
		"lock":
			UI.request_power.emit("lock")
		_:
			if what.begins_with("open:"):
				UI.request_open.emit(int(what.substr(5)))
			elif what.begins_with("notify:"):
				UI.notify.emit("자동화", what.substr(7), 0)
	r["runs"] = int(r.get("runs", 0)) + 1
	if UI.auto_rules.has(r):
		UI.save_settings()
	ran.emit(r)


func add_rule(when: String, arg: Variant, what: String, days := "all") -> Dictionary:
	var r := {"when": when, "arg": arg, "do": what, "on": true, "days": days if days in DAYS else "all"}
	var rules: Array = UI.auto_rules.duplicate()
	rules.append(r)
	UI.auto_rules = rules
	return r


func remove_rule(i: int) -> void:
	var rules: Array = UI.auto_rules.duplicate()
	if i >= 0 and i < rules.size():
		rules.remove_at(i)
		UI.auto_rules = rules


func toggle_rule(i: int) -> void:
	var rules: Array = UI.auto_rules.duplicate(true)
	if i >= 0 and i < rules.size():
		rules[i]["on"] = not rules[i].get("on", true)
		UI.auto_rules = rules


## 사람이 읽는 규칙 설명 ("22:00에 → 방해 금지 켜기")
static func describe(r: Dictionary) -> String:
	var w := ""
	match str(r.when):
		"time":
			w = _t("%s에") % str(r.get("arg", ""))
		"boot":
			w = _t("켤 때")
		"open":
			w = _t("%s 열 때") % _t(Apps.app_name(int(r.get("arg", 0)))) if Apps.LIST.has(int(r.get("arg", 0))) else "?"
		"lock":
			w = _t("잠글 때")
		"unlock":
			w = _t("잠금을 풀 때")
	var d: String = {"weekday": _t("평일"), "weekend": _t("주말")}.get(str(r.get("days", "all")), "")
	var runs := int(r.get("runs", 0))
	return ("%s " % d if d != "" else "") + "%s → %s" % [w, do_name(str(r.do))] + (("  · " + _t("%d번 실행") % runs) if runs > 0 else "")


static func do_name(what: String) -> String:
	var names := {"dnd_on": "방해 금지 켜기", "dnd_off": "방해 금지 끄기", "theme_light": "밝은 테마로", "theme_dark": "어두운 테마로",
		"music_play": "음악 틀기", "music_pause": "음악 멈추기", "lock": "잠그기"}
	if names.has(what):
		return _t(names[what])
	if what.begins_with("open:") and Apps.LIST.has(int(what.substr(5))):
		return _t("%s 열기") % _t(Apps.app_name(int(what.substr(5))))
	if what.begins_with("notify:"):
		return _t("알림: %s") % what.substr(7)
	return what


## HGAI·셸에서 쓰는 말 풀기: "밤 10시에 방해 금지 켜 줘", "7시 30분에 음악 틀어 줘", "켤 때 밝은 테마" →
## 규칙 사전 (못 알아들으면 빈 사전)
static func parse(text: String) -> Dictionary:
	var s := text.strip_edges().to_lower()
	var what := ""
	if (s.contains("방해") or s.contains("do not disturb") or s.contains("dnd")):
		what = "dnd_off" if (s.contains("끄") or s.contains(" off")) else "dnd_on"
	elif s.contains("밝은") or s.contains("light theme"):
		what = "theme_light"
	elif s.contains("어두운") or s.contains("dark theme"):
		what = "theme_dark"
	elif s.contains("음악") or s.contains("노래") or s.contains("music"):
		what = "music_pause" if (s.contains("멈") or s.contains("꺼") or s.contains("끄") or s.contains("stop") or s.contains("pause")) else "music_play"
	elif s.contains("잠가") or s.contains("잠금") or s.contains("lock"):
		what = "lock"
	if what == "":
		return {}
	var days := "weekday" if (s.contains("평일") or s.contains("weekday")) else ("weekend" if (s.contains("주말") or s.contains("weekend")) else "all")
	if s.contains("켤 때") or s.contains("부팅") or s.contains("on boot") or s.contains("at startup"):
		return {"when": "boot", "arg": "", "do": what, "days": days}
	if s.contains("풀 때") or s.contains("on unlock"):
		return {"when": "unlock", "arg": "", "do": what, "days": days}
	if s.contains("잠글 때") or s.contains("on lock"):
		return {"when": "lock", "arg": "", "do": what, "days": days}
	var re := RegEx.create_from_string("(오전|오후|아침|저녁|밤|새벽)?\\s*([0-9]{1,2})\\s*시(?:\\s*([0-9]{1,2})\\s*분|\\s*반)?")
	var m := re.search(s)
	var h := -1
	var mi := 0
	if m:
		h = int(m.get_string(2))
		mi = 30 if s.substr(m.get_end() - 1, 1) == "반" else (int(m.get_string(3)) if m.get_string(3) != "" else 0)
		var part := m.get_string(1)
		if part in ["오후", "저녁", "밤"] and h < 12:
			h += 12
		if part in ["밤"] and h == 24:
			h = 0
	else:
		var re2 := RegEx.create_from_string("at\\s*([0-9]{1,2})(?::([0-9]{2}))?\\s*(am|pm)?")
		var m2 := re2.search(s)
		if m2:
			h = int(m2.get_string(1))
			mi = int(m2.get_string(2)) if m2.get_string(2) != "" else 0
			if m2.get_string(3) == "pm" and h < 12:
				h += 12
			elif m2.get_string(3) == "am" and h == 12:
				h = 0
	if h < 0 or h > 23 or mi > 59:
		return {}
	return {"when": "time", "arg": "%02d:%02d" % [h, mi], "do": what, "days": days}


static func _t(s: String) -> String:
	return TranslationServer.translate(s)
