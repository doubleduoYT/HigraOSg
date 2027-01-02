extends Control
## 가계부 (앱 21, v1.4.0g): 쓴 돈·들어온 돈 적기, 달마다 보기(◀ ▶), 최근 6달 그래프, 분류별 막대, 한 달 예산.
## 데이터는 가상 파일 ~/budget.txt (Budget). HGAI "점심 8000원 썼어"로도 적는다.

const CAT_COLORS := {"식비": Color("#f0a04b"), "교통": Color("#4ba3f0"), "쇼핑": Color("#e46fb0"),
	"생활": Color("#6cc070"), "여가": Color("#a07cf0"), "기타": Color("#9aa4b4"), "수입": Color("#3fbf9f")}

var month := ""
var month_label: Label
var summary: Label
var chart: Control
var cats_box: VBoxContainer
var list: VBoxContainer
var amount_edit: LineEdit
var cat_pick: OptionButton
var memo_edit: LineEdit
var limit_edit: LineEdit
var status: Label


func _ready() -> void:
	month = Budget.this_month()
	var v := UI.app_root(self, 10, 6)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	v.add_child(top)
	var prev := UI.button("", UI.BUTTON, 14, 12)
	ControlIcon.apply(prev, "left", tr("이전"))
	prev.name = "Prev"
	prev.pressed.connect(func(): set_month(Budget.shift_month(month, -1)))
	top.add_child(prev)
	month_label = UI.label("", 16)
	month_label.name = "Month"
	month_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	month_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	month_label.custom_minimum_size.x = 110
	top.add_child(month_label)
	var nxt := UI.button("", UI.BUTTON, 14, 12)
	ControlIcon.apply(nxt, "right", tr("다음"))
	nxt.name = "Next"
	nxt.pressed.connect(func(): set_month(Budget.shift_month(month, 1)))
	top.add_child(nxt)
	summary = UI.label("", 14, UI.DIM)
	summary.name = "Summary"
	summary.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.custom_minimum_size.x = 80
	top.add_child(summary)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	sc.add_child(body)
	chart = Control.new()
	chart.name = "Chart"
	chart.custom_minimum_size = Vector2(0, 92)
	chart.draw.connect(_draw_chart)
	body.add_child(chart)
	cats_box = VBoxContainer.new()
	cats_box.name = "Cats"
	cats_box.add_theme_constant_override("separation", 2)
	body.add_child(cats_box)
	list = VBoxContainer.new()
	list.name = "List"
	list.add_theme_constant_override("separation", 2)
	body.add_child(list)

	status = UI.label("", 13, UI.DIM)
	status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	v.add_child(status)
	var add := HFlowContainer.new()
	add.add_theme_constant_override("h_separation", 4)
	add.add_theme_constant_override("v_separation", 4)
	v.add_child(add)
	amount_edit = LineEdit.new()
	amount_edit.name = "Amount"
	amount_edit.placeholder_text = tr("금액")
	amount_edit.custom_minimum_size.x = 90
	amount_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	amount_edit.text_submitted.connect(func(_t): add_from_input())
	add.add_child(amount_edit)
	cat_pick = OptionButton.new()
	cat_pick.name = "Cat"
	for c in Budget.cat_names():
		cat_pick.add_item(c)
	add.add_child(cat_pick)
	memo_edit = LineEdit.new()
	memo_edit.name = "Memo"
	memo_edit.placeholder_text = tr("내용 (예: 점심 8000원)")
	memo_edit.custom_minimum_size.x = 130
	memo_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	memo_edit.text_submitted.connect(func(_t): add_from_input())
	add.add_child(memo_edit)
	var ab := UI.button("적기", UI.BUTTON_OP, 14, 10)
	ab.name = "Add"
	ab.pressed.connect(add_from_input)
	add.add_child(ab)
	var lim := HBoxContainer.new()
	lim.add_theme_constant_override("separation", 4)
	v.add_child(lim)
	lim.add_child(UI.label("한 달 예산", 13, UI.DIM))
	limit_edit = LineEdit.new()
	limit_edit.name = "Limit"
	limit_edit.placeholder_text = tr("없음")
	limit_edit.custom_minimum_size.x = 100
	limit_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	limit_edit.text = str(UI.budget_limit) if UI.budget_limit > 0 else ""
	limit_edit.text_submitted.connect(func(_t): set_limit_from_input())
	lim.add_child(limit_edit)
	var lb := UI.button("정하기", UI.BUTTON, 13, 10)
	lb.name = "SetLimit"
	lb.pressed.connect(set_limit_from_input)
	lim.add_child(lb)
	v.add_child(AskBar.make(21, func() -> String:
		return "\n".join(Budget.month_items(month).map(func(x): return "%s %s %s %s" % [x.date, x.cat, x.memo, Budget.won(x.amount)]))))
	Budget.apply_fixed()   # v1.5.0g 고정 지출
	refresh()
	UI.fs.changed.connect(refresh)
	UI.settings_changed.connect(func(k: String):
		if k in ["budget_limit", "budget_fixed", "theme", ""]:
			refresh())


func on_focus() -> void:
	memo_edit.call_deferred("grab_focus")


func set_month(ym: String) -> void:
	month = ym
	refresh()


func set_limit_from_input() -> void:
	var n := Budget.parse_amount(limit_edit.text)
	UI.budget_limit = n
	status.text = tr("한 달 예산을 %s으로 정했어요") % Budget.won(n) if n > 0 else tr("한 달 예산을 없앴어요")


func add_from_input() -> void:
	var memo := memo_edit.text.strip_edges()
	var amount := Budget.parse_amount(amount_edit.text)
	var cat: String = Budget.cat_names()[cat_pick.selected]
	if amount <= 0:
		# 내용 칸에 "점심 8000원"처럼 적었으면 알아듣기
		var p := Budget.parse_say(memo)
		if p.is_empty():
			status.text = tr("금액을 적어 주세요")
			return
		amount = p.amount
		memo = p.memo
		if cat_pick.selected == 0 and p.cat != "기타":
			cat = p.cat
	elif cat_pick.selected == 0 and memo != "":
		var g := Budget.guess_cat(memo)
		if g != "기타":
			cat = g
	var it := Budget.add(amount, cat, memo, Cal.today() if month == Budget.this_month() else month + "-01")
	if it.is_empty():
		return
	Audio.sfx("tap")
	amount_edit.clear()
	memo_edit.clear()
	cat_pick.select(0)
	status.text = tr("%s · %s 적었어요") % [tr(cat), Budget.won(absi(it.amount))]


func refresh() -> void:
	if not is_inside_tree() or list == null:
		return
	var y := int(month.substr(0, 4))
	var m := int(month.substr(5, 2))
	month_label.text = tr("%d년 %d월") % [y, m]
	var sp := Budget.spent(month)
	var inc := Budget.income(month)
	var s := tr("쓴 돈 %s") % Budget.won(sp) + "  ·  " + tr("들어온 돈 %s") % Budget.won(inc)
	if UI.budget_limit > 0:
		var left := UI.budget_limit - sp
		s += "  ·  " + (tr("예산 %s 남음") % Budget.won(left) if left >= 0 else tr("예산 %s 넘음") % Budget.won(-left))
	summary.text = s
	summary.add_theme_color_override("font_color", UI.CLOSE if UI.budget_limit > 0 and sp > UI.budget_limit else UI.DIM)
	chart.queue_redraw()
	# 분류별 막대
	for c in cats_box.get_children():
		cats_box.remove_child(c)
		c.queue_free()
	var bc := Budget.by_cat(month)
	var keys := bc.keys()
	keys.sort_custom(func(a, b): return bc[a] > bc[b])
	for k in keys:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var nl := UI.label(k, 13)
		nl.custom_minimum_size.x = 52
		row.add_child(nl)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = maxi(1, sp)
		bar.value = bc[k]
		bar.custom_minimum_size = Vector2(60, 12)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("background", UI.box(Color(1, 1, 1, 0.08), 6))
		bar.add_theme_stylebox_override("fill", UI.box(CAT_COLORS.get(k, UI.ACCENT), 6))
		row.add_child(bar)
		var al := UI.label(Budget.won(bc[k]), 13, UI.DIM)
		al.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		al.custom_minimum_size.x = 84
		al.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(al)
		cats_box.add_child(row)
	# 항목
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	var items := Budget.month_items(month)
	for it in items:
		var row := HBoxContainer.new()
		row.name = "Item%d" % it.i
		row.add_theme_constant_override("separation", 6)
		var d := Cal.parse_date(it.date)
		var dl := UI.label(tr("%d일") % d.day, 13, UI.DIM)
		dl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		dl.custom_minimum_size.x = 34
		row.add_child(dl)
		var dot := ColorRect.new()
		dot.color = CAT_COLORS.get(it.cat, UI.ACCENT)
		dot.custom_minimum_size = Vector2(8, 8)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		var tl := UI.label(tr(it.cat) + ("  " + it.memo if it.memo != "" else ""), 14)
		tl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.clip_text = true
		tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tl.custom_minimum_size.x = 60
		row.add_child(tl)
		var al := UI.label(("+" if it.amount > 0 else "") + Budget.won(it.amount), 14, Color("#3fbf9f") if it.amount > 0 else UI.TEXT)
		al.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.add_child(al)
		var del := UI.button("×", UI.BUTTON_CLEAR, 13, 6)
		del.name = "Del%d" % it.i
		del.custom_minimum_size = Vector2(28, 26)
		del.pressed.connect(func(): Budget.remove(it.i))
		row.add_child(del)
		list.add_child(row)
	if items.is_empty():
		list.add_child(UI.label("이 달에 적은 것이 없어요", 14, UI.DIM))
	# 고정 지출 (v1.5.0g): HGAI "매달 25일 월세 50만원 나가"로 더함
	if not UI.budget_fixed.is_empty():
		var fh := UI.label("고정 지출 (매달 저절로 적힘)", 13, UI.DIM)
		fh.name = "FixedHead"
		list.add_child(fh)
		for f in UI.budget_fixed:
			var fr := HBoxContainer.new()
			var fl := UI.label(tr("%d일 %s %s") % [f.day, f.memo, Budget.won(f.amount)], 13)
			fl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			fr.add_child(fl)
			var fx := UI.button("×", UI.BUTTON_CLEAR, 13, 6)
			fx.custom_minimum_size = Vector2(28, 26)
			var memo: String = f.memo
			fx.pressed.connect(func(): Budget.remove_fixed(memo))
			fr.add_child(fx)
			list.add_child(fr)


## 최근 6달 쓴 돈 막대 (이 달은 강조색, 예산 선은 점선 대신 가는 선)
func _draw_chart() -> void:
	var w := chart.size.x
	var h := chart.size.y
	var font := get_theme_default_font()
	var px := UI.font_px(11)
	var months: Array = []
	for k in range(-5, 1):
		months.append(Budget.shift_month(month, k))
	var vals: Array = months.map(func(x): return Budget.spent(x))
	var top := maxi(1, maxi(vals.max(), UI.budget_limit))
	var gap := 8.0
	var bw := (w - gap * 7) / 6.0
	var base := h - 16.0
	for i in 6:
		var bh := (base - 4) * float(vals[i]) / float(top)
		var x := gap + i * (bw + gap)
		var col: Color = UI.ACCENT if months[i] == month else Color(1, 1, 1, 0.22) if not UI.is_light() else Color(0, 0, 0, 0.18)
		chart.draw_rect(Rect2(x, base - bh, bw, maxf(bh, 1)), col)
		var lbl := tr("%d월") % int(months[i].substr(5, 2))
		chart.draw_string(font, Vector2(x, h - 2), lbl, HORIZONTAL_ALIGNMENT_CENTER, bw, px, UI.DIM)
	if UI.budget_limit > 0:
		var ly := base - (base - 4) * float(UI.budget_limit) / float(top)
		chart.draw_line(Vector2(gap, ly), Vector2(w - gap, ly), UI.CLOSE, 1.0)
