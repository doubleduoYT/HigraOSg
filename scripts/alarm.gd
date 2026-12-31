class_name Alarm
extends RefCounted
## 알람 (v1.4.0g): UI.alarms = [{"time": "07:00", "date": "2026-12-31" 또는 "", "repeat": ""|"day"|"weekday"|"weekend",
##   "label": "", "on": true}, …]. date가 있으면 그날 한 번, 없으면 repeat대로 (없으면 다음 그 시각에 한 번).
## Flow가 1분마다 ring을 부른다. 안드로이드에서는 앱이 꺼져 있어도 울리게 기기 알림도 예약한다 (DeviceNotify).

const REPEATS := ["", "day", "weekday", "weekend"]
const SNOOZE_MIN := 5


static func repeat_name(r: String) -> String:
	return {"": "한 번", "day": "매일", "weekday": "평일", "weekend": "주말"}.get(r, r)


static func all() -> Array:
	return UI.alarms


static func add(time: String, date := "", repeat := "", label := "") -> Dictionary:
	if not Cal._is_time(time) or not repeat in REPEATS:
		return {}
	if date == "" and repeat == "":
		# 한 번: 오늘 그 시각이 지났으면 내일
		var now := Time.get_time_dict_from_system()
		date = Cal.today() if "%02d:%02d" % [now.hour, now.minute] < time else Cal.add_days(Cal.today(), 1)
	var a := {"time": time, "date": date, "repeat": repeat, "label": label.strip_edges(), "on": true}
	var l: Array = UI.alarms.duplicate(true)
	l.append(a)
	l.sort_custom(func(x, y): return x.time < y.time)
	UI.alarms = l
	DeviceNotify.schedule_alarm(a)
	return a


static func remove(i: int) -> void:
	var l: Array = UI.alarms.duplicate(true)
	if i >= 0 and i < l.size():
		DeviceNotify.cancel_alarm(l[i])
		l.remove_at(i)
		UI.alarms = l


static func set_on(i: int, on: bool) -> void:
	var l: Array = UI.alarms.duplicate(true)
	if i >= 0 and i < l.size():
		l[i]["on"] = on
		UI.alarms = l
		if on:
			DeviceNotify.schedule_alarm(l[i])
		else:
			DeviceNotify.cancel_alarm(l[i])


## 그날 그 시각에 울릴 알람인가
static func rings(a: Dictionary, date: String, hm: String) -> bool:
	if not a.get("on", true) or a.get("time", "") != hm:
		return false
	if a.get("date", "") != "":
		return a.date == date
	var wd := Cal.weekday(date)
	match a.get("repeat", ""):
		"day":
			return true
		"weekday":
			return wd >= 1 and wd <= 5
		"weekend":
			return wd == 0 or wd == 6
	return false


## 1분마다: 울릴 알람을 알리고, 한 번짜리는 끈다. 울린 수
static func ring(date: String, hm: String) -> int:
	var n := 0
	var l: Array = UI.alarms.duplicate(true)
	var changed := false
	for i in l.size():
		var a: Dictionary = l[i]
		if not rings(a, date, hm):
			continue
		n += 1
		var label: String = a.get("label", "")
		var body := TranslationServer.translate("%s 알람") % UI.clock_text({"hour": int(a.time.substr(0, 2)), "minute": int(a.time.substr(3, 2)), "second": 0}, false) + ("  · " + label if label != "" else "")
		UI.notify_ex.emit("알람", body, 9, {"actions": [["%d분 뒤에" % SNOOZE_MIN, func(): snooze(label)], ["끄기", func(): pass]]})
		Audio.sfx("ring")
		UI.buzz(600)
		if a.get("date", "") != "":
			l[i]["on"] = false
			changed = true
	if changed:
		UI.alarms = l
	return n


## 5분 뒤에 한 번 더
static func snooze(label := "") -> Dictionary:
	var t := Time.get_datetime_dict_from_system()
	var mins: int = t.hour * 60 + t.minute + SNOOZE_MIN
	var date := Cal.today()
	if mins >= 24 * 60:
		mins -= 24 * 60
		date = Cal.add_days(date, 1)
	return add("%02d:%02d" % [mins / 60, mins % 60], date, "", label)


static func describe(a: Dictionary) -> String:
	var ts := TranslationServer
	var when := ""
	if a.get("date", "") != "":
		var d := Cal.parse_date(a.date)
		when = ts.translate("%d월 %d일") % [d.month, d.day] if a.date != Cal.today() else ts.translate("오늘")
		if a.date == Cal.add_days(Cal.today(), 1):
			when = ts.translate("내일")
	else:
		when = ts.translate(repeat_name(a.get("repeat", "")))
	return "%s %s" % [when, a.time] + (" · " + a.label if a.get("label", "") != "" else "")


## HGAI: "내일 아침 7시에 깨워 줘", "매일 6시 반 알람", "평일 7시 30분 알람 맞춰 줘", "알람 8시" → {time, date, repeat}
static func parse(q: String, today_s := "") -> Dictionary:
	var t := today_s if today_s != "" else Cal.today()
	var re := RegEx.new()
	re.compile("(오전|오후|아침|저녁|밤|새벽)?\\s*([0-9]{1,2})\\s*(?:시|:)\\s*(?:([0-9]{1,2})\\s*분?|(반))?")
	var m := re.search(q)
	if m == null:
		return {}
	var h := int(m.get_string(2))
	var mi := 30 if m.get_string(4) == "반" else (int(m.get_string(3)) if m.get_string(3) != "" else 0)
	var ap := m.get_string(1)
	if ap in ["오후", "저녁", "밤"] and h < 12:
		h += 12
	if h > 23 or mi > 59:
		return {}
	var rep := ""
	if q.contains("평일") or q.to_lower().contains("weekday"):
		rep = "weekday"
	elif q.contains("주말") or q.to_lower().contains("weekend"):
		rep = "weekend"
	elif q.contains("매일") or q.contains("날마다") or q.to_lower().contains("every day"):
		rep = "day"
	var date := ""
	if rep == "":
		if q.contains("내일"):
			date = Cal.add_days(t, 1)
		elif q.contains("모레"):
			date = Cal.add_days(t, 2)
		else:
			var wd := Cal.word_date(q, t)
			date = wd.get("date", "")
	return {"time": "%02d:%02d" % [h, mi], "date": date, "repeat": rep}
