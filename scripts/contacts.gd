class_name Contacts
extends RefCounted
## 연락처 (v1.5.0g): 내가 더한 사람. 가상 파일 /home/guest/contacts.txt 한 줄에 한 사람
## "이름<TAB>번호<TAB>생일(MM-DD 또는 빈칸)<TAB>메모". 가상 연락처(Comm.CONTACTS)와 함께 Comm.all_contacts()로 보인다.
## 생일을 넣으면 달력에 매년 "생일: 이름" 일정이 생기고, 지우면 그 일정도 지운다.

const PATH := "/home/guest/contacts.txt"
const MAX := 200


static func key_for(number: String) -> String:
	return "u:" + digits(number)


static func digits(number: String) -> String:
	var s := ""
	for ch in number:
		if ch >= "0" and ch <= "9" or ch in ["*", "#"]:
			s += ch
	return s


static func all() -> Array:
	var out: Array = []
	if not UI.fs.exists(PATH):
		return out
	var i := 0
	for line in UI.fs.read(PATH).split("\n"):
		var f := line.split("\t")
		if f.size() >= 2 and f[0].strip_edges() != "" and digits(f[1]) != "":
			out.append({"key": key_for(f[1]), "name": f[0].strip_edges(), "number": f[1].strip_edges(),
				"birthday": f[2].strip_edges() if f.size() > 2 else "", "memo": f[3].strip_edges() if f.size() > 3 else "",
				"user": true, "i": i})
		i += 1
	out.sort_custom(func(a, b): return a.name.naturalnocasecmp_to(b.name) < 0)
	return out


static func _write(list: Array) -> void:
	var lines: Array = []
	for c in list:
		lines.append("%s\t%s\t%s\t%s" % [c.name.replace("\t", " "), c.number, c.get("birthday", ""), str(c.get("memo", "")).replace("\t", " ").replace("\n", " ")])
	UI.fs.write(PATH, "f", "\n".join(lines) + ("\n" if not lines.is_empty() else ""))


## "3-5"·"03/05"·"0305" → "03-05" (틀리면 "")
static func norm_birthday(s: String) -> String:
	s = s.strip_edges().replace("/", "-").replace(".", "-").replace("월", "-").replace("일", "").replace(" ", "")
	var m := 0
	var d := 0
	if s.contains("-"):
		var p := s.split("-", false)
		if p.size() != 2 or not p[0].is_valid_int() or not p[1].is_valid_int():
			return ""
		m = int(p[0])
		d = int(p[1])
	elif s.length() == 4 and s.is_valid_int():
		m = int(s.left(2))
		d = int(s.right(2))
	else:
		return ""
	if m < 1 or m > 12 or d < 1 or d > [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m - 1]:
		return ""
	return "%02d-%02d" % [m, d]


static func birthday_text(name: String) -> String:
	return TranslationServer.translate("생일: %s") % name


## 더하기 (같은 번호면 고침). 그 사람 또는 {}
static func add(name: String, number: String, birthday := "", memo := "") -> Dictionary:
	name = name.strip_edges().left(30)
	if name == "" or digits(number) == "":
		return {}
	var bd := norm_birthday(birthday) if birthday.strip_edges() != "" else ""
	var list := all()
	var old := {}
	for c in list:
		if digits(c.number) == digits(number):
			old = c
	if not old.is_empty():
		_remove_birthday(old)
		list.erase(old)
	if list.size() >= MAX:
		return {}
	var c := {"name": name, "number": number.strip_edges(), "birthday": bd, "memo": memo.strip_edges(), "key": key_for(number), "user": true}
	list.append(c)
	_write(list)
	if bd != "":
		var y := int(Cal.today().left(4))
		Cal.add("%04d-%s" % [y, bd], "", birthday_text(name), "year")
	return c


static func remove(key: String) -> bool:
	var list := all()
	for c in list:
		if c.key == key:
			_remove_birthday(c)
			list.erase(c)
			_write(list)
			return true
	return false


static func _remove_birthday(c: Dictionary) -> void:
	if c.get("birthday", "") == "":
		return
	var t := birthday_text(c.name)
	var evs := Cal.all_events()
	for i in range(evs.size() - 1, -1, -1):
		if evs[i].text == t and evs[i].repeat == "year":
			Cal.remove_line(evs[i].line)
			return


## 이름이나 번호로 찾기 (HGAI "엄마한테 문자")
static func find(q: String) -> Dictionary:
	q = q.strip_edges().to_lower()
	if q == "":
		return {}
	for c in Comm.all_contacts():
		var n := TranslationServer.translate(c.name).to_lower()
		if n == q or c.name.to_lower() == q:
			return c
	for c in Comm.all_contacts():
		if q.contains(c.name.to_lower()) or q.contains(TranslationServer.translate(c.name).to_lower()) or (digits(q) != "" and digits(c.number) == digits(q)):
			return c
	return {}


## 오늘부터 days일 안의 생일 [[날짜, 사람], …]
static func upcoming_birthdays(today_s: String, days := 30) -> Array:
	var out: Array = []
	var d := today_s
	for i in days:
		for c in all():
			if c.birthday != "" and d.substr(5) == c.birthday:
				out.append([d, c])
		d = Cal.add_days(d, 1)
	return out
