extends SceneTree
## HGAIM이 HGAIMeow 원래 실행기와 같은 토큰을 내는지 (assets/hgaim/check.json, tools/export_hgaim.py가 만듦)
func _init():
	run()


func run():
	var m := HGAIM.new()
	var t := Time.get_ticks_msec()
	m.load_model()
	print("load %d ms" % (Time.get_ticks_msec() - t))
	var c = JSON.parse_string(FileAccess.get_file_as_string("res://assets/hgaim/check.json"))
	var bad := 0
	for text in c.encode:
		var got := Array(m.encode(text))
		var want: Array = c.encode[text].map(func(x): return int(x))
		if got != want:
			bad += 1
			print("ENCODE FAIL ", text, " ", got, " != ", want)
	m.temperature = 0.0
	m.repetition_penalty = 1.0
	m.max_new_tokens = 12
	for g in c.greedy:
		m.lang = ""
		t = Time.get_ticks_msec()
		var reply = await m.ask(g.question)
		var dt := Time.get_ticks_msec() - t
		print(g.question, " → ", reply, "  (", dt, " ms, want: ", g.text, ")")
		if reply != g.text:
			bad += 1
			print("GREEDY FAIL")
	print("hgaim check: %d failed" % bad)
	quit(1 if bad else 0)
