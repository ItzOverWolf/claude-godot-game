extends Node2D
## Flappy Chirp - a complete flappy-style game in ONE script.
## All art, UI and menus are generated in code from Godot shapes - no assets.
##
## Controls: SPACE / UP / W / Left click = flap, ESC / P = pause, ENTER = confirm.

enum State { MENU, READY, PLAYING, PAUSED, DEAD }

# ---------------------------------------------------------------- tuning ----
const W := 480.0
const H := 720.0
const GROUND_H := 100.0
const GRAVITY := 1500.0
const FLAP_SPEED := -470.0
const MAX_FALL := 750.0
const SCROLL_SPEED := 170.0
const PIPE_W := 78.0
const PIPE_GAP_START := 185.0
const PIPE_GAP_MIN := 140.0
const PIPE_SPACING := 240.0
const BIRD_X := 140.0
const BIRD_R := 17.0
const SAVE_PATH := "user://flappy_chirp.cfg"

# --------------------------------------------------------------- palette ----
const OUTLINE := Color(0.18, 0.11, 0.06)
const SKY_TOP := Color(0.33, 0.72, 0.97)
const SKY_BOTTOM := Color(0.80, 0.95, 1.0)
const HILL_FAR := Color(0.62, 0.86, 0.55)
const HILL_NEAR := Color(0.42, 0.74, 0.36)
const PIPE_MID := Color(0.45, 0.78, 0.24)
const PIPE_LIGHT := Color(0.66, 0.92, 0.42)
const PIPE_DARK := Color(0.31, 0.58, 0.16)
const GRASS := Color(0.47, 0.81, 0.29)
const GRASS_LIGHT := Color(0.60, 0.90, 0.38)
const DIRT := Color(0.88, 0.77, 0.50)
const DIRT_DARK := Color(0.78, 0.66, 0.40)
const BIRD_BODY := Color(1.0, 0.83, 0.18)
const BIRD_BELLY := Color(1.0, 0.95, 0.62)
const BIRD_WING := Color(1.0, 0.66, 0.14)
const BEAK := Color(1.0, 0.50, 0.10)
const BEAK_DARK := Color(0.90, 0.36, 0.06)
const CREAM := Color(1.0, 0.96, 0.84)
const BROWN := Color(0.45, 0.27, 0.11)
const BTN_GREEN := Color(0.36, 0.76, 0.25)
const BTN_ORANGE := Color(1.0, 0.60, 0.15)
const BTN_BLUE := Color(0.27, 0.60, 0.95)
const BTN_RED := Color(0.93, 0.36, 0.30)

const CLOUD_BLOBS := [
	Vector3(-36, 8, 18), Vector3(-14, -4, 24), Vector3(14, -10, 28),
	Vector3(40, 2, 22), Vector3(58, 10, 14), Vector3(0, 10, 22),
]

# ----------------------------------------------------------------- state ----
var state := State.MENU
var paused_from := State.PLAYING
var bird_pos := Vector2(BIRD_X, H * 0.42)
var bird_vel := 0.0
var bird_rot := 0.0
var wing_t := 0.0
var time := 0.0
var ground_off := 0.0
var hills_off := 0.0
var bush_off := 0.0
var pipes: Array = []      # {x, gap_y, gap, scored}
var clouds: Array = []     # {pos, s, speed}
var score := 0
var best := 0
var is_new_best := false
var flash := 0.0
var shake := 0.0
var cam_off := Vector2.ZERO
var death_token := 0

# -------------------------------------------------------------------- ui ----
var ui_theme: Theme
var ui: CanvasLayer
var hud: Control
var score_label: Label
var pause_btn: Button
var hint: VBoxContainer
var menu_panel: Control
var menu_bird_anchor: Control
var menu_best: Label
var pause_panel: Control
var death_panel: Control
var death_score: Label
var death_best: Label
var new_best_label: Label


func _ready() -> void:
	randomize()
	_load_best()
	for i in 5:
		clouds.append({
			"pos": Vector2(randf_range(0, W), randf_range(60, 330)),
			"s": randf_range(0.6, 1.1),
			"speed": randf_range(12, 28),
		})
	_build_ui()
	go_menu()


# ============================================================ game flow ====
func start_game() -> void:
	pipes.clear()
	score = 0
	score_label.text = "0"
	bird_pos = Vector2(BIRD_X, H * 0.42)
	bird_vel = 0.0
	bird_rot = 0.0
	state = State.READY
	menu_panel.hide()
	pause_panel.hide()
	death_panel.hide()
	hud.show()
	pause_btn.show()
	score_label.show()
	_fade_in(hint)


func go_menu() -> void:
	pipes.clear()
	state = State.MENU
	pause_panel.hide()
	death_panel.hide()
	hud.hide()
	menu_best.text = "BEST: %d" % best
	_fade_in(menu_panel)


func pause_game() -> void:
	if state != State.PLAYING and state != State.READY:
		return
	paused_from = state
	state = State.PAUSED
	pause_btn.hide()
	_fade_in(pause_panel)


func resume_game() -> void:
	state = paused_from
	pause_panel.hide()
	pause_btn.show()


func _flap() -> void:
	bird_vel = FLAP_SPEED
	wing_t = 0.0


func _die() -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	flash = 1.0
	shake = 9.0
	bird_vel = maxf(bird_vel, 0.0)
	pause_btn.hide()
	hint.hide()
	is_new_best = score > best
	if is_new_best:
		best = score
		_save_best()
	death_token += 1
	get_tree().create_timer(0.8).timeout.connect(_on_death_timer.bind(death_token))


func _on_death_timer(token: int) -> void:
	if token != death_token or state != State.DEAD:
		return
	score_label.hide()
	death_score.text = str(score)
	death_best.text = str(best)
	new_best_label.visible = is_new_best
	_fade_in(death_panel)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == State.PLAYING:
		pause_game()


# ================================================================ input ====
func _unhandled_input(event: InputEvent) -> void:
	var flap := false
	var confirm := false
	var pause_key := false
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		match k.keycode:
			KEY_SPACE:
				flap = true
				confirm = true
			KEY_UP, KEY_W:
				flap = true
			KEY_ENTER, KEY_KP_ENTER:
				confirm = true
			KEY_ESCAPE, KEY_P:
				pause_key = true
	elif event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		flap = m.pressed and m.button_index == MOUSE_BUTTON_LEFT
	else:
		return

	match state:
		State.MENU:
			if confirm:
				start_game()
		State.READY:
			if pause_key:
				pause_game()
			elif flap:
				state = State.PLAYING
				hint.hide()
				_flap()
		State.PLAYING:
			if pause_key:
				pause_game()
			elif flap:
				_flap()
		State.PAUSED:
			if pause_key or confirm:
				resume_game()
		State.DEAD:
			if death_panel.visible and confirm:
				start_game()


# =============================================================== update ====
func _process(delta: float) -> void:
	time += delta
	if state != State.PAUSED:
		_update_clouds(delta)

	match state:
		State.MENU:
			_scroll(delta)
			wing_t += delta * 12.0
			bird_pos = menu_bird_anchor.get_global_rect().get_center() + Vector2(0, sin(time * 3.0) * 10.0)
			bird_rot = sin(time * 3.0 + 1.2) * 0.12
		State.READY:
			_scroll(delta)
			wing_t += delta * 12.0
			bird_pos = Vector2(BIRD_X, H * 0.42 + sin(time * 3.0) * 8.0)
			bird_rot = 0.0
			hint.modulate.a = 0.6 + 0.4 * sin(time * 5.0)
		State.PLAYING:
			_update_play(delta)
		State.DEAD:
			_update_dead(delta)

	flash = maxf(0.0, flash - delta * 3.0)
	shake = maxf(0.0, shake - delta * 40.0)
	cam_off = Vector2(randf_range(-shake, shake), randf_range(-shake, shake)) if shake > 0.0 else Vector2.ZERO
	queue_redraw()


func _scroll(delta: float) -> void:
	ground_off = fmod(ground_off + SCROLL_SPEED * delta, 1440.0)
	hills_off = fmod(hills_off + 18.0 * delta, 1440.0)
	bush_off = fmod(bush_off + 45.0 * delta, 1440.0)


func _update_clouds(delta: float) -> void:
	for c in clouds:
		c["pos"].x -= float(c["speed"]) * delta
		if c["pos"].x < -110.0:
			c["pos"] = Vector2(W + 110.0, randf_range(60, 330))


func _update_play(delta: float) -> void:
	_scroll(delta)

	# Bird physics
	bird_vel = minf(bird_vel + GRAVITY * delta, MAX_FALL)
	bird_pos.y += bird_vel * delta
	if bird_pos.y < BIRD_R:
		bird_pos.y = BIRD_R
		bird_vel = 0.0
	var target := clampf(bird_vel * 0.0028, -0.45, 1.45)
	bird_rot = lerpf(bird_rot, target, minf(1.0, delta * (12.0 if target < bird_rot else 5.0)))
	wing_t += delta * (22.0 if bird_vel < 0.0 else 7.0)

	# Pipes
	if pipes.is_empty():
		_spawn_pipe(W + 60.0)
	elif float(pipes[-1]["x"]) <= W + 60.0 - PIPE_SPACING:
		_spawn_pipe(float(pipes[-1]["x"]) + PIPE_SPACING)
	for p in pipes:
		p["x"] -= SCROLL_SPEED * delta
		if not p["scored"] and float(p["x"]) + PIPE_W < BIRD_X - BIRD_R:
			p["scored"] = true
			score += 1
			_pop_score()
	pipes = pipes.filter(func(p): return float(p["x"]) > -PIPE_W - 30.0)

	# Collisions
	if bird_pos.y + BIRD_R >= H - GROUND_H:
		bird_pos.y = H - GROUND_H - BIRD_R
		_die()
		return
	for p in pipes:
		for r in _pipe_rects(p):
			if _circle_hits_rect(bird_pos, BIRD_R - 2.0, r):
				_die()
				return


func _update_dead(delta: float) -> void:
	var floor_y := H - GROUND_H - BIRD_R
	if bird_pos.y < floor_y:
		bird_vel = minf(bird_vel + GRAVITY * delta, MAX_FALL)
		bird_pos.y = minf(bird_pos.y + bird_vel * delta, floor_y)
		bird_rot = lerpf(bird_rot, 1.57, minf(1.0, delta * 8.0))


func _spawn_pipe(x: float) -> void:
	var gap := maxf(PIPE_GAP_MIN, PIPE_GAP_START - score * 2.0)
	var min_y := gap / 2.0 + 70.0
	var max_y := H - GROUND_H - gap / 2.0 - 50.0
	var y := randf_range(min_y, max_y)
	if not pipes.is_empty():
		var prev: float = pipes[-1]["gap_y"]
		y = clampf(y, prev - 180.0, prev + 180.0)
	pipes.append({"x": x, "gap_y": y, "gap": gap, "scored": false})


func _pipe_rects(p: Dictionary) -> Array:
	var x: float = p["x"]
	var gy: float = p["gap_y"]
	var g: float = p["gap"]
	var top := gy - g / 2.0
	var bot := gy + g / 2.0
	return [
		Rect2(x, -1000.0, PIPE_W, top + 1000.0),
		Rect2(x - 7.0, top - 30.0, PIPE_W + 14.0, 30.0),
		Rect2(x, bot, PIPE_W, 1000.0),
		Rect2(x - 7.0, bot, PIPE_W + 14.0, 30.0),
	]


func _circle_hits_rect(c: Vector2, r: float, rect: Rect2) -> bool:
	var q := Vector2(clampf(c.x, rect.position.x, rect.end.x), clampf(c.y, rect.position.y, rect.end.y))
	return c.distance_to(q) < r


func _pop_score() -> void:
	score_label.text = str(score)
	score_label.pivot_offset = score_label.size / 2.0
	score_label.scale = Vector2(1.4, 1.4)
	create_tween().tween_property(score_label, "scale", Vector2.ONE, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ============================================================== drawing ====
func _draw() -> void:
	draw_set_transform(cam_off, 0.0, Vector2.ONE)
	_draw_sky()
	_draw_clouds()
	_draw_hills()
	for p in pipes:
		_draw_pipe_pair(p)
	_draw_ground()
	_draw_bird()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if flash > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(1, 1, 1, flash * 0.8))


func _draw_sky() -> void:
	var pts := PackedVector2Array([Vector2(-20, -20), Vector2(W + 20, -20), Vector2(W + 20, H + 20), Vector2(-20, H + 20)])
	draw_polygon(pts, PackedColorArray([SKY_TOP, SKY_TOP, SKY_BOTTOM, SKY_BOTTOM]))
	var sun := Vector2(370, 115)
	draw_circle(sun, 72, Color(1, 1, 0.85, 0.22))
	draw_circle(sun, 54, Color(1, 0.97, 0.7, 0.4))
	draw_circle(sun, 38, Color(1, 0.92, 0.5))


func _draw_clouds() -> void:
	for c in clouds:
		var p: Vector2 = c["pos"]
		var s: float = c["s"]
		for b in CLOUD_BLOBS:
			draw_circle(p + Vector2(b.x, b.y + 7.0) * s, b.z * s, Color(0.80, 0.90, 1.0))
		for b in CLOUD_BLOBS:
			draw_circle(p + Vector2(b.x, b.y) * s, b.z * s, Color.WHITE)


func _draw_hills() -> void:
	var base := H - GROUND_H
	var o := fmod(hills_off, 180.0)
	for i in range(-1, 5):
		var x := i * 180.0 - o + 90.0
		draw_circle(Vector2(x, base + 60.0), 130.0, HILL_FAR)
		draw_circle(Vector2(x - 40.0, base - 30.0), 14.0, Color(1, 1, 1, 0.18))
	o = fmod(bush_off, 180.0)
	for i in range(-1, 9):
		var x := i * 90.0 - o + 45.0
		var r := 38.0 if i % 2 == 0 else 28.0
		draw_circle(Vector2(x, base + 8.0), r + 3.0, HILL_NEAR.darkened(0.25))
		draw_circle(Vector2(x, base + 8.0), r, HILL_NEAR)


func _draw_pipe_pair(p: Dictionary) -> void:
	var x: float = p["x"]
	var gy: float = p["gap_y"]
	var g: float = p["gap"]
	var top := gy - g / 2.0
	var bot := gy + g / 2.0
	_pipe_rect(Rect2(x, -20.0, PIPE_W, top + 20.0))
	_pipe_rect(Rect2(x - 7.0, top - 30.0, PIPE_W + 14.0, 30.0))
	_pipe_rect(Rect2(x, bot, PIPE_W, H - GROUND_H - bot + 10.0))
	_pipe_rect(Rect2(x - 7.0, bot, PIPE_W + 14.0, 30.0))


func _pipe_rect(r: Rect2) -> void:
	draw_rect(r, PIPE_MID)
	draw_rect(Rect2(r.position.x + 8.0, r.position.y, 10.0, r.size.y), PIPE_LIGHT)
	draw_rect(Rect2(r.position.x + 22.0, r.position.y, 5.0, r.size.y), PIPE_LIGHT)
	draw_rect(Rect2(r.end.x - 16.0, r.position.y, 12.0, r.size.y), PIPE_DARK)
	draw_rect(r, OUTLINE, false, 4.0)


func _draw_ground() -> void:
	var gy := H - GROUND_H
	draw_rect(Rect2(-20, gy, W + 40, GROUND_H + 20), DIRT)
	var o := fmod(ground_off, 48.0)
	for i in range(-1, 12):
		var x := i * 48.0 - o
		draw_colored_polygon(_ellipse(Vector2(x + 14, gy + 50), 9, 4), DIRT_DARK)
		draw_colored_polygon(_ellipse(Vector2(x + 38, gy + 76), 6, 3), DIRT_DARK)
	o = fmod(ground_off, 24.0)
	for i in range(-1, 22):
		draw_circle(Vector2(i * 24.0 - o + 12.0, gy + 20.0), 11.0, GRASS.darkened(0.35))
	draw_rect(Rect2(-20, gy, W + 40, 20), GRASS)
	for i in range(-1, 22):
		var x := i * 24.0 - o
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, gy), Vector2(x + 10, gy), Vector2(x + 2, gy + 20), Vector2(x - 8, gy + 20)]), GRASS_LIGHT)
	for i in range(-1, 22):
		draw_circle(Vector2(i * 24.0 - o + 12.0, gy + 20.0), 8.5, GRASS)
	draw_line(Vector2(-20, gy), Vector2(W + 20, gy), OUTLINE, 4.0)


func _draw_bird() -> void:
	draw_set_transform(bird_pos + cam_off, bird_rot, Vector2.ONE)
	# tail + head tuft (drawn first so the body overlaps their roots)
	_poly(PackedVector2Array([Vector2(-12, -2), Vector2(-27, -11), Vector2(-23, 0), Vector2(-28, 9), Vector2(-12, 6)]), BIRD_WING)
	_poly(PackedVector2Array([Vector2(-4, -14), Vector2(-1, -26), Vector2(4, -14)]), BIRD_WING)
	_poly(PackedVector2Array([Vector2(1, -15), Vector2(9, -23), Vector2(8, -12)]), BIRD_WING)
	# body
	draw_circle(Vector2.ZERO, BIRD_R + 3.0, OUTLINE)
	draw_circle(Vector2.ZERO, BIRD_R, BIRD_BODY)
	draw_colored_polygon(_ellipse(Vector2(3, 7), 11, 7), BIRD_BELLY)
	draw_circle(Vector2(-6, -9), 4.0, Color(1, 1, 1, 0.45))  # shine
	draw_circle(Vector2(9, 5), 3.5, Color(1, 0.45, 0.45, 0.55))  # blush
	# eye
	draw_circle(Vector2(7, -6), 9.0, OUTLINE)
	draw_circle(Vector2(7, -6), 7.0, Color.WHITE)
	if state == State.DEAD:
		draw_line(Vector2(4, -9), Vector2(10, -3), OUTLINE, 2.5)
		draw_line(Vector2(10, -9), Vector2(4, -3), OUTLINE, 2.5)
	else:
		draw_circle(Vector2(9.5, -6), 3.3, OUTLINE)
		draw_circle(Vector2(10.5, -7.5), 1.2, Color.WHITE)
	# beak
	_poly(PackedVector2Array([Vector2(14, -1), Vector2(29, 2), Vector2(14, 5)]), BEAK)
	_poly(PackedVector2Array([Vector2(14, 5), Vector2(25, 6), Vector2(14, 10)]), BEAK_DARK)
	# wing
	var wa := sin(wing_t) * 0.7
	var wc := Vector2(-3, 3) + Vector2(-6, 0).rotated(wa)
	_poly(_ellipse(wc, 11, 7, wa), BIRD_WING)
	draw_set_transform(cam_off, 0.0, Vector2.ONE)


func _ellipse(c: Vector2, rx: float, ry: float, ang := 0.0, n := 20) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry).rotated(ang))
	return pts


func _poly(pts: PackedVector2Array, fill: Color, width := 3.0) -> void:
	draw_colored_polygon(pts, fill)
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, OUTLINE, width, true)


# =========================================================== ui builder ====
func _build_ui() -> void:
	ui_theme = Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Comic Sans MS", "Chalkboard SE", "Comic Neue", "Arial Rounded MT Bold", "sans-serif"])
	font.font_weight = 700
	ui_theme.default_font = font
	ui_theme.default_font_size = 28

	ui = CanvasLayer.new()
	ui.layer = 10
	add_child(ui)

	# --- HUD -------------------------------------------------------------
	hud = _full_rect(Control.MOUSE_FILTER_IGNORE)
	score_label = _label("0", 80)
	hud.add_child(score_label)
	score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	score_label.position.y = 30

	pause_btn = _button("II", BTN_ORANGE, pause_game, Vector2(60, 60), 26)
	hud.add_child(pause_btn)
	pause_btn.position = Vector2(W - 76, 16)

	hint = VBoxContainer.new()
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	hint.position.y = 400
	hint.add_child(_label("GET READY!", 50, BTN_ORANGE, 12))
	hint.add_child(_label("Tap, click or SPACE to flap", 24))

	# --- Main menu -------------------------------------------------------
	menu_panel = _full_rect(Control.MOUSE_FILTER_STOP)
	var mv := _center_vbox(menu_panel)
	mv.add_child(_label("FLAPPY\nCHIRP", 74, BIRD_BODY, 16))
	menu_bird_anchor = Control.new()
	menu_bird_anchor.custom_minimum_size = Vector2(0, 110)
	menu_bird_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mv.add_child(menu_bird_anchor)
	mv.add_child(_button("PLAY", BTN_GREEN, start_game))
	mv.add_child(_button("QUIT", BTN_RED, func(): get_tree().quit()))
	menu_best = _label("BEST: 0", 28)
	mv.add_child(menu_best)
	mv.add_child(_label("SPACE / Click: flap     ESC / P: pause", 17, Color.WHITE, 6))

	# --- Pause menu ------------------------------------------------------
	pause_panel = _full_rect(Control.MOUSE_FILTER_STOP, 0.4)
	var pv := _center_vbox(pause_panel)
	pv.add_child(_label("PAUSED", 66, Color.WHITE, 14))
	pv.add_child(_spacer(10))
	pv.add_child(_button("RESUME", BTN_GREEN, resume_game))
	pv.add_child(_button("RESTART", BTN_ORANGE, start_game))
	pv.add_child(_button("MAIN MENU", BTN_BLUE, go_menu))

	# --- Death menu ------------------------------------------------------
	death_panel = _full_rect(Control.MOUSE_FILTER_STOP, 0.3)
	var dv := _center_vbox(death_panel)
	dv.add_child(_label("GAME OVER", 62, Color(1, 0.42, 0.3), 14))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(CREAM, BROWN, 5, 22, 18))
	card.custom_minimum_size = Vector2(270, 0)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	dv.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 0)
	card.add_child(cv)
	cv.add_child(_label("SCORE", 24, Color(0.85, 0.45, 0.15), 0))
	death_score = _label("0", 56, BROWN, 0)
	cv.add_child(death_score)
	cv.add_child(_label("BEST", 24, Color(0.85, 0.45, 0.15), 0))
	death_best = _label("0", 44, BROWN, 0)
	cv.add_child(death_best)
	new_best_label = _label("NEW BEST!", 26, Color(0.95, 0.25, 0.35), 0)
	cv.add_child(new_best_label)
	dv.add_child(_spacer(6))
	dv.add_child(_button("PLAY AGAIN", BTN_GREEN, start_game))
	dv.add_child(_button("MAIN MENU", BTN_BLUE, go_menu))


func _full_rect(filter: Control.MouseFilter, dim := 0.0) -> Control:
	var c := Control.new()
	c.theme = ui_theme
	c.mouse_filter = filter
	ui.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.hide()
	if dim > 0.0:
		var cr := ColorRect.new()
		cr.color = Color(0.05, 0.05, 0.15, dim)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(cr)
		cr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


func _center_vbox(parent: Control) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 14)
	cc.add_child(vb)
	return vb


func _spacer(h: float) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, h)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


func _label(text: String, size: int, color := Color.WHITE, outline := 10) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", OUTLINE)
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_constant_override("line_spacing", -12)
	return l


func _button(text: String, base: Color, on_press: Callable, min_size := Vector2(250, 64), font_size := 30) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", font_size)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, Color.WHITE)
	b.add_theme_color_override("font_outline_color", OUTLINE)
	b.add_theme_constant_override("outline_size", 8)
	b.add_theme_stylebox_override("normal", _btn_box(base, 9))
	b.add_theme_stylebox_override("hover", _btn_box(base.lightened(0.15), 9))
	b.add_theme_stylebox_override("pressed", _btn_box(base.darkened(0.08), 4))
	b.add_theme_stylebox_override("hover_pressed", _btn_box(base.darkened(0.08), 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(on_press)
	return b


func _btn_box(c: Color, depth: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(18)
	s.set_border_width_all(4)
	s.border_width_bottom = depth
	s.border_color = c.darkened(0.45)
	s.content_margin_top = 4 + (9 - depth)
	s.content_margin_bottom = 4
	s.content_margin_left = 12
	s.content_margin_right = 12
	return s


func _box(bg: Color, border: Color, bw: int, radius: int, margin: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin * 0.6
	s.content_margin_bottom = margin * 0.6
	return s


func _fade_in(c: CanvasItem) -> void:
	c.show()
	c.modulate.a = 0.0
	create_tween().tween_property(c, "modulate:a", 1.0, 0.22)


# ================================================================= save ====
func _load_best() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best = int(cfg.get_value("game", "best", 0))


func _save_best() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "best", best)
	cfg.save(SAVE_PATH)
