class_name Cal
extends RefCounted
## 달력 일정 (앱 15). 가상 파일 ~/calendar.txt에 한 줄에 하나: "2026-12-31 18:00 송년회" (시각은 없어도 됨).
## 셸에서 `cat calendar.txt`·`echo "2027-01-02 치과" >> calendar.txt`로도 보고 더할 수 있다.

const PATH := "/home/guest/calendar.txt"
const WEEK := "일월화수목금토"


## 날짜 "YYYY-MM-DD" → {"year", "month", "day"} (틀리면 빈 사전)
static func parse_date(s: String) -> Dictionary:
	var p := s.split("-")
	if p.size() != 3 or not p[0].is_valid_int() or not p[1].is_valid_int() or not p[2].is_valid_int():
		return {}
	var y := int(p[0])
	var m := int(p[1])
	var d := int(p[2])
	if m < 1 or m > 12 or d < 1 or d > days_in(y, m):
		return {}
	return {"year": y, "month": m, "day": d}


static func key(y: int, m: int, d: int) -> String:
	return "%04d-%02d-%02d" % [y, m, d]


static func today() -> String:
	return Time.get_date_string_from_system()


static func add_days(date: String, n: int) -> String:
	var d := parse_date(date)
	if d.is_empty():
		return date
	var u := Time.get_unix_time_from_datetime_dict({"year": d.year, "month": d.month, "day": d.day, "hour": 12})
	return Time.get_date_string_from_unix_time(u + n * 86400)


static func days_in(y: int, m: int) -> int:
	if m == 2:
		return 29 if (y % 4 == 0 and y % 100 != 0) or y % 400 == 0 else 28
	return 30 if m in [4, 6, 9, 11] else 31


## 그달 1일의 요일 (0 = 일요일)
static func first_weekday(y: int, m: int) -> int:
	var u := Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": 1, "hour": 12})
	return int(Time.get_datetime_dict_from_unix_time(u).weekday)


## 되풀이: "every:day|week|month|year" (시각 다음, 글 앞에). 예 "2027-01-04 07:00 every:week 운동"
const REPEATS := ["", "day", "week", "month", "year"]


## 모든 일정: [{"date", "time", "repeat", "text", "line"}] (날짜·시각 차례). text를 주면 그 글에서 읽는다 (셸)
static func all_events(text: Variant = null) -> Array:
	var out: Array = []
	if text == null:
		if not UI.fs.exists(PATH) or UI.fs.is_dir(PATH):
			return out
		text = UI.fs.read(PATH)
	var n := 0
	for raw in str(text).split("\n"):
		var line := raw.strip_edges()
		n += 1
		if line == "" or line.begins_with("#"):
			continue
		var parts := line.split(" ", false)
		if parts.is_empty() or parse_date(parts[0]).is_empty():
			continue
		var k := 1
		var t := ""
		var rep := ""
		if parts.size() > k and _is_time(parts[k]):
			t = parts[k]
			k += 1
		if parts.size() > k and parts[k].begins_with("every:") and parts[k].substr(6) in REPEATS:
			rep = parts[k].substr(6)
			k += 1
		var words := parts.slice(k)
		out.append({"date": parts[0], "time": t, "repeat": rep, "text": " ".join(words), "line": n - 1})
	out.sort_custom(func(a, b): return (a.date + a.time) < (b.date + b.time))
	return out


## 그날 일어나는가 (되풀이 포함)
static func occurs_on(e: Dictionary, date: String) -> bool:
	var rep: String = e.get("repeat", "")
	if rep == "":
		return e.date == date
	if date < e.date:
		return false
	var a := parse_date(e.date)
	var b := parse_date(date)
	if a.is_empty() or b.is_empty():
		return false
	match rep:
		"day":
			return true
		"week":
			return _days_between(e.date, date) % 7 == 0
		"month":
			return a.day == b.day
		"year":
			return a.day == b.day and a.month == b.month
	return false


static func _days_between(a: String, b: String) -> int:
	var da := parse_date(a)
	var db := parse_date(b)
	var ua := Time.get_unix_time_from_datetime_dict({"year": da.year, "month": da.month, "day": da.day, "hour": 12})
	var ub := Time.get_unix_time_from_datetime_dict({"year": db.year, "month": db.month, "day": db.day, "hour": 12})
	return int(round((ub - ua) / 86400.0))


static func _is_time(s: String) -> bool:
	var p := s.split(":")
	return p.size() == 2 and p[0].is_valid_int() and p[1].is_valid_int() and int(p[0]) < 24 and int(p[1]) < 60 and p[1].length() == 2


static func events_on(date: String, evs: Variant = null) -> Array:
	var list: Array = all_events() if evs == null else evs
	return list.filter(func(e): return occurs_on(e, date))


## 앞으로 days일 안의 일정: [[날짜, 일정]] (되풀이는 날마다 펼침)
static func upcoming(from: String, days := 30, evs: Variant = null) -> Array:
	var list: Array = all_events() if evs == null else evs
	var out: Array = []
	var d := from
	for i in days:
		for e in list:
			if occurs_on(e, d):
				out.append([d, e])
		d = add_days(d, 1)
	return out


## 날짜 행사 (새해·생일·크리스마스, 알림과 같은 것)
## 되풀이 다음 날짜 (월·년은 같은 날, 없으면 그 달 마지막 날)
static func next_date(date: String, repeat: String) -> String:
	var d := parse_date(date)
	if d.is_empty():
		return date
	match repeat:
		"day":
			return add_days(date, 1)
		"week":
			return add_days(date, 7)
		"month":
			var y: int = d.year + (1 if d.month == 12 else 0)
			var mo: int = 1 if d.month == 12 else d.month + 1
			return key(y, mo, mini(d.day, days_in(y, mo)))
		"year":
			return key(d.year + 1, d.month, mini(d.day, days_in(d.year + 1, d.month)))
	return date


static func holiday(date: String) -> String:
	var d := parse_date(date)
	if d.is_empty():
		return ""
	var k := "%d-%d" % [d.month, d.day]
	return Toasts.EVENTS[k][0] if Toasts.EVENTS.has(k) else ""


## 일정 더하기. 시각은 "HH:MM" 또는 "". 더한 줄 글
static func add(date: String, time: String, text: String, repeat := "") -> String:
	text = text.strip_edges().replace("\n", " ")
	if parse_date(date).is_empty() or text == "" or (time != "" and not _is_time(time)) or not repeat in REPEATS:
		return ""
	var line := date + (" " + time if time != "" else "") + (" every:" + repeat if repeat != "" else "") + " " + text
	var old := UI.fs.read(PATH) if UI.fs.exists(PATH) and not UI.fs.is_dir(PATH) else ""
	UI.fs.write(PATH, "f", (old.trim_suffix("\n") + "\n" if old.strip_edges() != "" else "") + line + "\n")
	return line


## 일정 지우기 (all_events의 "line" 번호)
static func remove_line(n: int) -> void:
	if not UI.fs.exists(PATH):
		return
	var lines := UI.fs.read(PATH).split("\n")
	if n >= 0 and n < lines.size():
		lines.remove_at(n)
		UI.fs.write(PATH, "f", "\n".join(lines))


## 글로 일정 찾기 (HGAI "치과 일정 옮겨 줘"): 오늘부터 가장 가까운 것, 없으면 지난 것
static func find(q: String, today_s := "") -> Dictionary:
	q = q.strip_edges().to_lower()
	if q == "":
		return {}
	var t := today_s if today_s != "" else today()
	var hits := all_events().filter(func(e): return str(e.text).to_lower().contains(q) or (q.length() >= 2 and q.contains(str(e.text).to_lower())))
	for e in hits:
		if e.date >= t or e.repeat != "":
			return e
	return hits[-1] if not hits.is_empty() else {}


## 줄 n의 일정을 다른 날로 (시각·되풀이 그대로). 바뀐 줄 글
static func move(n: int, date: String, time := "") -> String:
	if parse_date(date).is_empty() or not UI.fs.exists(PATH):
		return ""
	var lines := UI.fs.read(PATH).split("\n")
	if n < 0 or n >= lines.size():
		return ""
	var parts := lines[n].strip_edges().split(" ", false)
	if parts.is_empty() or parse_date(parts[0]).is_empty():
		return ""
	parts[0] = date
	if time != "" and _is_time(time):
		if parts.size() > 1 and _is_time(parts[1]):
			parts[1] = time
		else:
			parts.insert(1, time)
	lines[n] = " ".join(parts)
	UI.fs.write(PATH, "f", "\n".join(lines))
	return lines[n]


## 요일·상대 날짜 말 (v1.3.0g): "금요일" "다음 주 금요일" "이번 주 토요일" "3일 뒤" "일주일 뒤" "다음 주" "글피"
## → {"date", "matched"} (없으면 빈 사전). 그냥 "금요일"은 오늘부터 가장 가까운 금요일 (오늘이면 오늘)
const EN_WEEK := ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]


static func word_date(q: String, today_s := "") -> Dictionary:
	if today_s == "":
		today_s = today()
	var td := parse_date(today_s)
	if td.is_empty():
		return {}
	var wd := weekday(today_s)
	var re := RegEx.create_from_string("(다음\\s*주|다다음\\s*주|이번\\s*주|담주|next)?\\s*([일월화수목금토])요일")
	var m := re.search(q)
	if m:
		var target := WEEK.find(m.get_string(2))
		var pre := m.get_string(1).replace(" ", "")
		var n := posmod(target - wd, 7)
		if pre in ["다음주", "담주", "next"]:
			n = 7 - wd + target   # 다음 주(일요일 시작)의 그 요일
		elif pre == "다다음주":
			n = 14 - wd + target
		elif pre == "이번주":
			n = target - wd
		return {"date": add_days(today_s, n), "matched": m.get_string(0)}
	for i in EN_WEEK.size():
		var e := RegEx.create_from_string("(next\\s+)?" + EN_WEEK[i]).search(q.to_lower())
		if e:
			var n2 := posmod(i - wd, 7)
			if e.get_string(1) != "":
				n2 = 7 - wd + i
			return {"date": add_days(today_s, n2), "matched": q.substr(e.get_start(), e.get_end() - e.get_start())}
	var r := RegEx.create_from_string("([0-9]+)\\s*(일|주|주일|달|개월)\\s*(?:뒤|후)").search(q)
	if r:
		var k := int(r.get_string(1))
		match r.get_string(2):
			"일":
				return {"date": add_days(today_s, k), "matched": r.get_string(0)}
			"주", "주일":
				return {"date": add_days(today_s, 7 * k), "matched": r.get_string(0)}
			_:
				var mo: int = td.month - 1 + k
				var y: int = td.year + mo / 12
				mo = mo % 12 + 1
				return {"date": key(y, mo, mini(td.day, days_in(y, mo))), "matched": r.get_string(0)}
	for w in [["일주일 뒤", 7], ["일주일 후", 7], ["글피", 3], ["다음 주", 7], ["다음주", 7], ["in a week", 7]]:
		if q.contains(w[0]):
			return {"date": add_days(today_s, w[1]), "matched": w[0]}
	return {}


## 요일 (0 = 일요일)
static func weekday(date: String) -> int:
	var d := parse_date(date)
	if d.is_empty():
		return 0
	var u := Time.get_unix_time_from_datetime_dict({"year": d.year, "month": d.month, "day": d.day, "hour": 12})
	return int(Time.get_datetime_dict_from_unix_time(u).weekday)


## 두 날 사이 날 수 (b - a)
static func days_until(a: String, b: String) -> int:
	return _days_between(a, b)


## 말 속의 날짜 하나 (오늘·내일·모레·N월 N일·YYYY-MM-DD). 없으면 ""
static func date_in(q: String, today_s := "") -> String:
	var p := parse_add(q + " x", today_s)
	return p.get("date", "")


## "HH:MM"이 된 오늘 일정 (Flow가 1분마다 불러 알림)
static func due(date: String, hm: String) -> Array:
	return events_on(date).filter(func(e): return e.time == hm)


## 사람이 읽는 줄 ("18:00 송년회")
static func describe(e: Dictionary) -> String:
	return (e.time + " " if e.time != "" else "") + e.text + ("  ∞" if e.get("repeat", "") != "" else "")


static func repeat_name(r: String) -> String:
	return TranslationServer.translate({"": "안 함", "day": "매일", "week": "매주", "month": "매월", "year": "매년"}.get(r, r))


## 셸 cal: 달 모양 글 (일요일부터)
static func month_text(y: int, m: int, evs: Variant = null) -> String:
	var list: Array = all_events() if evs == null else evs
	var out := "      %04d-%02d\nSu Mo Tu We Th Fr Sa\n" % [y, m]
	var first := first_weekday(y, m)
	out += "   ".repeat(first)
	for d in range(1, days_in(y, m) + 1):
		var date := key(y, m, d)
		var mark := "*" if not events_on(date, list).is_empty() else " "
		out += "%2d%s" % [d, mark]
		if (first + d) % 7 == 0:
			out = out.trim_suffix(" ") + "\n"
	return out.strip_edges(false, true) + "\n"


## HGAI·셸 말 풀기: "내일 3시 치과", "12월 31일 오후 6시 송년회", "모레 운동", "1월 5일 매주 수영"
## → {"date", "time", "repeat", "text"} (날짜를 못 찾으면 빈 사전)
static func parse_add(q: String, today_s := "") -> Dictionary:
	if today_s == "":
		today_s = today()
	var s := " " + q.strip_edges() + " "
	var date := ""
	var td := parse_date(today_s)
	for w in [["오늘", 0], ["내일", 1], ["모레", 2], ["today", 0], ["tomorrow", 1]]:
		if s.contains(w[0]):
			date = add_days(today_s, w[1])
			s = s.replace(w[0], " ")
			break
	if date == "":
		var m := RegEx.create_from_string("(?:([0-9]{4})\\s*년\\s*)?([0-9]{1,2})\\s*월\\s*([0-9]{1,2})\\s*일").search(s)
		if m:
			var y: int = int(m.get_string(1)) if m.get_string(1) != "" else td.year
			var mo := int(m.get_string(2))
			var dd := int(m.get_string(3))
			if m.get_string(1) == "" and key(y, mo, 1) < key(td.year, td.month, 1):
				y += 1   # 지난 달이면 내년
			if not parse_date(key(y, mo, dd)).is_empty():
				date = key(y, mo, dd)
			s = s.replace(m.get_string(0), " ")
	if date == "":
		var m2 := RegEx.create_from_string("([0-9]{4}-[0-9]{2}-[0-9]{2})").search(s)
		if m2 and not parse_date(m2.get_string(1)).is_empty():
			date = m2.get_string(1)
			s = s.replace(m2.get_string(0), " ")
	if date == "":
		var w := word_date(s, today_s)
		if not w.is_empty():
			date = w.date
			s = s.replace(w.matched, " ")
	if date == "":
		# 되풀이만 있으면 (매일·매주 월요일은 위에서): 오늘부터. "매달 5일"은 다음 5일
		var md := RegEx.create_from_string("매(?:달|월)\\s*([0-9]{1,2})\\s*일").search(s)
		if md:
			var dd := int(md.get_string(1))
			var y: int = td.year
			var mo: int = td.month
			if dd < td.day:
				mo += 1
				if mo > 12:
					mo = 1
					y += 1
			if dd >= 1 and dd <= days_in(y, mo):
				date = key(y, mo, dd)
				s = s.replace(md.get_string(0), " 매달 ")
		elif s.contains("매일"):
			date = today_s
	if date == "":
		return {}
	var time := ""
	var tm := RegEx.create_from_string("(오전|오후|아침|저녁|밤|새벽)?\\s*([0-9]{1,2})\\s*시(?:\\s*([0-9]{1,2})\\s*분|\\s*(반))?").search(s)
	if tm:
		var h := int(tm.get_string(2))
		var mi := 30 if tm.get_string(4) != "" else (int(tm.get_string(3)) if tm.get_string(3) != "" else 0)
		var part := tm.get_string(1)
		if part in ["오후", "저녁", "밤"] and h < 12:
			h += 12
		elif part == "" and h >= 1 and h <= 6:
			h += 12   # "3시 치과"는 보통 오후
		if h < 24 and mi < 60:
			time = "%02d:%02d" % [h, mi]
		s = s.replace(tm.get_string(0), " ")
	else:
		var tm2 := RegEx.create_from_string("([0-9]{1,2}):([0-9]{2})").search(s)
		if tm2 and int(tm2.get_string(1)) < 24 and int(tm2.get_string(2)) < 60:
			time = "%02d:%02d" % [int(tm2.get_string(1)), int(tm2.get_string(2))]
			s = s.replace(tm2.get_string(0), " ")
	var rep := ""
	for r in [["매일", "day"], ["매주", "week"], ["매월", "month"], ["매달", "month"], ["매년", "year"]]:
		if s.contains(r[0]):
			rep = r[1]
			s = s.replace(r[0], " ")
	# 명령 말 빼기
	for w in ["일정을", "일정", "넣어 줘", "넣어줘", "넣어", "추가해 줘", "추가해줘", "추가", "잡아 줘", "잡아줘", "등록", "에 ", "add", "event"]:
		s = s.replace(w, " ")
	var text := " ".join(s.split(" ", false)).strip_edges()
	if text == "":
		return {}
	return {"date": date, "time": time, "repeat": rep, "text": text}
