extends Node
## 화면 찍기 (화면 있는 실행에서만): godot --path . res://tests/screenshot.tscn -- out.png [launcher]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://shot.png"
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(0.3).timeout
	if "widgets" in args:
		main.widgets.weather = {"sky": "구름조금", "min": -2, "max": 6}  # 찍기용 보기 값 (실제 값 아님)
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png(out)
		get_tree().quit()
		return
	if "charge" in args:
		await get_tree().create_timer(0.7).timeout
		main.charge.play_charge()
		await get_tree().create_timer(0.45).timeout
		get_viewport().get_texture().get_image().save_png(out)
		get_tree().quit()
		return
	main.wm.open(3)
	main.wm.open(1)
	var shell = main.wm.windows[1].content
	for c in ["neofetch", "ls /", "echo 안녕하세요, HigraOSg!"]:
		shell.submit(c)
	if "launcher" in args:
		main.launcher.open_menu(false)
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
