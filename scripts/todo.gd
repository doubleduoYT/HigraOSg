class_name Todo
extends RefCounted
## 할 일 (v1.2.0g, 앱 19): 가상 파일 ~/todo.txt 한 줄에 하나.
##   "[ ] 2027-01-04 every:week 운동"  /  "[x] 우유 사기"   (날짜·되풀이는 없어도 됨)
## 되풀이 할 일을 끝내면 다음 날짜로 넘어가고 [ ]로 남는다. 마감일은 달력에도 보인다.
## v1.3.0g: 날짜 뒤에 알림 시각 "[ ] 2027-01-04 09:00 보고서" — 그 시각에 알림 ("끝냈어요" 단추)

const PATH := "/home/guest/todo.txt"


static func _parse(line: String, i: int) -> Dictionary:
	var s := line.strip_edges()
	if not (s.begins_with("[ ]") or s.begins_with("[x]")):
		return {}
	var it := {"i": i, "done": s.begins_with("[x]"), "due": "", "time": "", "repeat": "", "text": ""}
	s = s.substr(3).strip_edges()
	var parts := s.split(" ", false)
	var k := 0
	if k < parts.size() and not Cal.parse_date(parts[k]).is_empty():
		it.due = parts[k]
		k += 1
		if k < parts.size() and Cal._is_time(parts[k]):
			it.time = parts[k]
			k += 1
	if k < parts.size() and parts[k].begins_with("every:") and parts[k].substr(6) in Cal.REPEATS:
		it.repeat = parts[k].substr(6)
		k += 1
	it.text = " ".join(parts.slice(k))
	return it if it.text != "" else {}


static func _line(it: Dictionary) -> String:
	var out := "[x]" if it.get("done", false) else "[ ]"
	if it.get("due", "") != "":
		out += " " + it.due
		if it.get("time", "") != "":
			out += " " + it.time
	if it.get("repeat", "") != "":
		out += " every:" + it.repeat
	return out + " " + str(it.text)


static func _lines() -> PackedStringArray:
	if not UI.fs.exists(PATH):
		return PackedStringArray()
	return UI.fs.read(PATH).split("\n")


static func _write(lines: PackedStringArray) -> void:
	var keep := PackedStringArray()
	for l in lines:
		if l.strip_edges() != "":
			keep.append(l)
	UI.fs.write(PATH, "f", "\n".join(keep) + ("\n" if keep.size() > 0 else ""))


## 모든 할 일 (줄 번호 i)
static func all() -> Array:
	var out: Array = []
	var lines := _lines()
	for i in lines.size():
		var it := _parse(lines[i], i)
		if not it.is_empty():
			out.append(it)
	return out


## 안 끝낸 것: 마감일 있는 것(빠른 순) → 없는 것
static func open_items() -> Array:
	var out := all().filter(func(x): return not x.done)
	out.sort_custom(func(a, b):
		if (a.due == "") != (b.due == ""):
			return a.due != ""
		return a.due < b.due if a.due != b.due else a.i < b.i)
	return out


static func due_on(date: String, items: Variant = null) -> Array:
	var src: Array = items if items != null else all()
	return src.filter(func(x): return not x.done and x.due == date)


static func overdue(today_s := "") -> Array:
	var t := today_s if today_s != "" else Cal.today()
	return all().filter(func(x): return not x.done and x.due != "" and x.due < t)


static func add(text: String, due := "", repeat := "", time := "") -> Dictionary:
	text = text.strip_edges().replace("\n", " ")
	if text == "" or (due != "" and Cal.parse_date(due).is_empty()):
		return {}
	if due == "":
		repeat = ""
		time = ""
	if time != "" and not Cal._is_time(time):
		time = ""
	var lines := _lines()
	var it := {"done": false, "due": due, "time": time, "repeat": repeat, "text": text}
	var keep := PackedStringArray()
	for l in lines:
		if l.strip_edges() != "":
			keep.append(l)
	keep.append(_line(it))
	_write(keep)
	it["i"] = keep.size() - 1
	return it


## 끝냄/되돌림. 되풀이 할 일은 끝내면 다음 날짜로
static func set_done(i: int, on := true) -> Dictionary:
	var lines := _lines()
	if i < 0 or i >= lines.size():
		return {}
	var it := _parse(lines[i], i)
	if it.is_empty():
		return {}
	if on and it.repeat != "" and it.due != "":
		it.due = Cal.next_date(it.due, it.repeat)
		it.done = false
	else:
		it.done = on
	lines[i] = _line(it)
	_write(lines)
	return it


static func remove(i: int) -> void:
	var lines := _lines()
	if i >= 0 and i < lines.size():
		lines.remove_at(i)
		_write(lines)


static func clear_done() -> int:
	var lines := _lines()
	var keep := PackedStringArray()
	var n := 0
	for l in lines:
		var it := _parse(l, 0)
		if not it.is_empty() and it.done:
			n += 1
		else:
			keep.append(l)
	_write(keep)
	return n


## 글로 찾기 (HGAI "우유 다 했어")
static func find(q: String) -> Dictionary:
	q = q.strip_edges().to_lower()
	if q == "":
		return {}
	for it in all():
		if not it.done and (str(it.text).to_lower().contains(q) or q.contains(str(it.text).to_lower())):
			return it
	return {}


static func describe(it: Dictionary, today_s := "") -> String:
	var t := today_s if today_s != "" else Cal.today()
	var out := ("▣ " if it.get("done", false) else "□ ") + str(it.text)
	if it.get("due", "") != "":
		var d := Cal.parse_date(it.due)
		if it.due == t:
			out += "  · " + TranslationServer.translate("오늘")
		elif it.due == Cal.add_days(t, 1):
			out += "  · " + TranslationServer.translate("내일")
		else:
			out += "  · " + TranslationServer.translate("%d월 %d일") % [d.month, d.day]
		if it.get("time", "") != "":
			out += " " + it.time
		if it.due < t and not it.get("done", false):
			out += " " + TranslationServer.translate("(지남)")
	if it.get("repeat", "") != "":
		out += "  ∞"
	return out


## "내일까지 보고서 할 일 더해 줘" → {due, repeat, text}. 날짜는 없어도 됨
static func parse_add(q: String, today_s := "") -> Dictionary:
	var s := q
	for w in ["할 일에", "할 일", "할일", "투두", "todo", "to-do", "to do", "더해 줘", "더해줘", "더해", "넣어 줘", "넣어줘", "넣어", "추가해 줘", "추가해줘", "추가", "까지", "add"]:
		s = s.replace(w, " ")
	var p := Cal.parse_add(s, today_s)
	if not p.is_empty():
		return {"due": p.date, "time": p.time, "repeat": p.repeat, "text": p.text}
	var rep := ""
	for r in [["매일", "day"], ["매주", "week"], ["매월", "month"], ["매달", "month"], ["매년", "year"]]:
		if s.contains(r[0]):
			rep = r[1]
			s = s.replace(r[0], " ")
	var text := " ".join(s.split(" ", false)).strip_edges()
	if text == "":
		return {}
	return {"due": Cal.today() if rep != "" and today_s == "" else (today_s if rep != "" else ""), "time": "", "repeat": rep, "text": text}


## 이 시각에 알릴 할 일 (Flow가 1분마다)
static func due_at(date: String, hm: String) -> Array:
	return all().filter(func(x): return not x.done and x.due == date and x.time == hm)
