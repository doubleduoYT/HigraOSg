extends Control
## 별 받기 (앱 14, Godot판에서 새로 만든 작은 게임): 고양이를 좌우로 움직여 떨어지는 별을 받는다.
## 노란 별 +1, 큰 별 +5, 먹구름에 닿으면 목숨 −1 (목숨 3). 점수가 오를수록 빨라진다. 최고 점수는 user://game.cfg.
## 움직이기: 끌기·누르기(손가락 쪽으로), ←/→ 또는 A/D. 창이 앞에 없으면 멈춘다.

const BEST_PATH := "user://game.cfg"
const CAT_W := 96.0

var score := 0
var best := 0
var lives := 3
var state := "ready"      # ready · play · over
var cat_x := 0.5          # 0–1
var items: Array = []     # {x, y, kind, vy, r}
var _spawn := 0.0
var _target := -1.0
var _cat: Texture2D = preload("res://assets/entry/hgai_char.png")
var _flash := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	var c := ConfigFile.new()
	if c.load(BEST_PATH) == OK:
		best = c.get_value("game", "best", 0)


func on_focus() -> void:
	grab_focus()


func start() -> void:
	score = 0
	lives = 3
	items.clear()
	_spawn = 0.0
	cat_x = 0.5
	_target = -1.0
	state = "play"
	queue_redraw()


func speed() -> float:
	return 1.0 + minf(score, 200) / 60.0


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			if state != "play":
				start()
			_target = e.position.x / maxf(1.0, size.x)
		else:
			_target = -1.0
		accept_event()
	elif e is InputEventMouseMotion and _target >= 0.0:
		_target = e.position.x / maxf(1.0, size.x)
	elif e is InputEventKey and e.pressed and e.keycode in [KEY_SPACE, KEY_ENTER] and state != "play":
		start()
		accept_event()


func _process(delta: float) -> void:
	if state != "play" or not is_visible_in_tree():
		return
	var win := get_parent()
	while win and not win is OSWindow:
		win = win.get_parent()
	if win and not (win as OSWindow).active:
		return   # 앞에 있는 창일 때만
	step(delta)


## 한 걸음 (시험에서 직접 부른다)
func step(delta: float) -> void:
	var dir := 0.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		dir -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		dir += 1.0
	if dir != 0.0:
		cat_x += dir * delta * 0.9
	elif _target >= 0.0:
		cat_x = move_toward(cat_x, _target, delta * 1.6)
	var half := CAT_W / 2.0 / maxf(1.0, size.x)
	cat_x = clampf(cat_x, half, 1.0 - half)
	_spawn -= delta * speed()
	if _spawn <= 0.0:
		_spawn = _rng.randf_range(0.45, 0.9)
		var roll := _rng.randf()
		var kind := "cloud" if roll < 0.22 + minf(score, 150) / 600.0 else ("big" if roll > 0.93 else "star")
		items.append({"x": _rng.randf_range(0.06, 0.94), "y": -20.0, "kind": kind,
			"vy": _rng.randf_range(110, 160), "r": 0.0})
	var cat_rect := cat_box()
	for it in items.duplicate():
		it.y += it.vy * speed() * delta
		it.r += delta * 2.0
		var p := Vector2(it.x * size.x, it.y)
		if cat_rect.has_point(p):
			items.erase(it)
			catch(it.kind)
		elif it.y > size.y + 30:
			items.erase(it)
	_flash = maxf(0.0, _flash - delta * 3.0)
	queue_redraw()


func cat_box() -> Rect2:
	var h := CAT_W * 0.69
	return Rect2(cat_x * size.x - CAT_W / 2.0, size.y - h - 6, CAT_W, h * 0.6)


func catch(kind: String) -> void:
	match kind:
		"star":
			score += 1
			Audio.sfx("tap")
		"big":
			score += 5
			Audio.sfx("notify")
		"cloud":
			lives -= 1
			_flash = 1.0
			Audio.sfx("error")
			if lives <= 0:
				game_over()


func game_over() -> void:
	state = "over"
	if score > best:
		best = score
		var c := ConfigFile.new()
		c.set_value("game", "best", best)
		if UI.persist:
			c.save(BEST_PATH)
	queue_redraw()


func _star(c: Vector2, r: float, rot: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + rot + i * PI / 5
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, col)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#141c33"))
	for i in 18:   # 배경의 작은 별 (고정)
		var p := Vector2(fmod(i * 97.0, size.x), fmod(i * 53.0 + 20, size.y * 0.8))
		draw_circle(p, 1.5, Color(1, 1, 1, 0.25))
	for it in items:
		var p := Vector2(it.x * size.x, it.y)
		match it.kind:
			"star":
				_star(p, 13, it.r, UI.ACCENT)
			"big":
				_star(p, 22, it.r, Color("#ffe066"))
			"cloud":
				for k in [[-12, 3, 12], [0, -4, 15], [13, 3, 11]]:
					draw_circle(p + Vector2(k[0], k[1]), k[2], Color("#5a6178"))
				draw_line(p + Vector2(-4, 14), p + Vector2(-9, 26), Color("#ffe066"), 3)
	var h := CAT_W * 0.69
	draw_texture_rect(_cat, Rect2(cat_x * size.x - CAT_W / 2.0, size.y - h - 4, CAT_W, h), false)
	var font := get_theme_default_font()
	draw_string(font, Vector2(12, 26), tr("점수 %d") % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
	draw_string(font, Vector2(12, 48), tr("최고 %d") % best, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.DIM)
	draw_string(font, Vector2(size.x - 90, 26), "♥".repeat(maxi(lives, 0)), HORIZONTAL_ALIGNMENT_RIGHT, 78, 20, Color("#ff7ab6"))
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 0.2, 0.2, 0.25 * _flash))
	if state != "play":
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
		var title := tr("별 받기") if state == "ready" else tr("끝! 점수 %d") % score
		draw_string(font, Vector2(0, size.y / 2 - 20), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 30)
		draw_string(font, Vector2(0, size.y / 2 + 16), tr("눌러서 시작 · ←/→로 움직이기"), HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, UI.DIM)
		draw_string(font, Vector2(0, size.y / 2 + 40), tr("별은 받고, 먹구름은 피해요"), HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, UI.DIM)
