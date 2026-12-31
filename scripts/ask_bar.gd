class_name AskBar
extends VBoxContainer
## 앱 안에서 바로 HGAI에게 묻기 (v1.4.0g): 메모·할 일·가계부 아래의 "♥ 묻기".
## "이거 요약해 줘", "몇 줄이야?"는 지금 앱 내용으로 답하고, 그 밖의 말은 HGAI 규칙 답(일정·할 일·가계부·계산 …)으로.

var app_id := 0
## 지금 앱 내용을 돌려주는 함수 (없으면 빈 글)
var context: Callable = func() -> String: return ""
var toggle: Button
var input: LineEdit
var answer_label: Label
var _row: HBoxContainer


static func make(id: int, ctx: Callable) -> AskBar:
	var a := AskBar.new()
	a.app_id = id
	a.context = ctx
	a.name = "AskBar"
	return a


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	add_child(_row)
	toggle = UI.button("♥ 묻기", UI.BUTTON, 13, 10)
	toggle.name = "Ask"
	toggle.tooltip_text = tr("HGAI에게 이 앱 내용으로 묻기")
	toggle.pressed.connect(func(): set_open(not input.visible))
	_row.add_child(toggle)
	input = LineEdit.new()
	input.name = "AskInput"
	input.placeholder_text = tr(PLACEHOLDERS.get(app_id, "HGAI에게 묻기"))
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.visible = false
	input.text_submitted.connect(func(t: String): ask(t))
	_row.add_child(input)
	answer_label = UI.label("", 14)
	answer_label.name = "AskAnswer"
	answer_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	answer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	answer_label.custom_minimum_size.x = 80
	answer_label.visible = false
	add_child(answer_label)


const PLACEHOLDERS := {10: "예: 이거 요약해 줘", 19: "예: 오늘 거 뭐 있어?", 21: "예: 이번 달 얼마 썼어?"}


func set_open(on: bool) -> void:
	input.visible = on
	answer_label.visible = on and answer_label.text != ""
	if on:
		input.call_deferred("grab_focus")


func ask(q: String) -> String:
	q = q.strip_edges()
	if q == "":
		return ""
	var a := AskBar.answer_for(app_id, q, str(context.call()))
	answer_label.text = "HGAI: " + a
	answer_label.visible = true
	input.clear()
	return a


## 답 만들기 (시험에서도 부름)
static func answer_for(id: int, q: String, ctx: String) -> String:
	var ts := TranslationServer
	var low := q.to_lower()
	var lines := Array(ctx.split("\n")).map(func(x): return str(x).strip_edges()).filter(func(x): return x != "")
	if _has(low, ["요약", "정리", "줄여"]) or low.contains("summar"):
		if lines.is_empty():
			return ts.translate("비어 있어서 요약할 게 없어요.")
		var todo := lines.filter(func(x): return x.begins_with("- [ ]") or x.begins_with("[ ]") or x.begins_with("□"))
		var head := lines.slice(0, 3).map(func(x): return x.substr(0, 28) + ("…" if x.length() > 28 else ""))
		var s := ts.translate("%d줄이에요.") % lines.size()
		if not todo.is_empty():
			s += " " + ts.translate("안 한 일 %d개.") % todo.size()
		var words := _top_words(lines)
		if not words.is_empty():
			s += " " + ts.translate("자주 나온 말: %s.") % ", ".join(words)
		return s + " " + ts.translate("처음: %s") % " / ".join(head)
	if _has(low, ["몇 줄", "몇줄"]) or low.contains("how many lines"):
		return ts.translate("%d줄이에요.") % lines.size()
	if _has(low, ["몇 글자", "몇글자", "글자 수"]):
		return ts.translate("%d글자예요.") % ctx.replace("\n", "").length()
	var brain: Node = load(Apps.SCRIPTS[5]).new()
	var r: String = brain.command(q)
	brain.free()
	if r != "":
		return r
	return ts.translate("그건 HGAI 앱에서 물어봐 주세요.")


static func _has(low: String, words: Array) -> bool:
	return words.any(func(w): return low.contains(w))


## 두 글자 넘는 낱말 중 두 번 넘게 나온 것 (많은 순 3개)
static func _top_words(lines: Array) -> Array:
	var n := {}
	for l in lines:
		for w in str(l).replace(",", " ").replace(".", " ").replace("-", " ").split(" ", false):
			if w.length() >= 2 and not w in ["[ ]", "[x]"]:
				n[w] = int(n.get(w, 0)) + 1
	var keys := n.keys().filter(func(k): return n[k] >= 2)
	keys.sort_custom(func(a, b): return n[a] > n[b])
	return keys.slice(0, 3)
