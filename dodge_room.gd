extends Node2D

const Laser = preload("res://laser.gd")
const Player = preload("res://player.gd")

const FLOOR = preload("res://assets/textures/floor_blue_1.png")
const TURRET_IDLE = preload("res://assets/textures/turret_idle.png")
const TURRET_ACTIVE = preload("res://assets/textures/turret_alert.png")
const MINE = preload("res://assets/textures/proximity_mine.png")
const RETROCROW = preload("res://assets/textures/retrocrow.png")
const LASER_SCENE = preload("res://laser.tscn")
const TOUCH_CONTROLS = preload("res://touch_controls.gd")
const REGULAR_MUSIC = preload("res://assets/audio/game music regular.mp3")
const OVERDRIVE_MUSIC = preload("res://assets/audio/game music overdrive.mp3")
const OVERDRIVE_VOICE = preload("res://assets/audio/CRANKED TO 11.wav")
const CRANK_SOUND = preload("res://assets/audio/cranking thump.wav")
const BOMB_BEEP = preload("res://assets/audio/bomb_beep.wav")
const EXPLOSION_SOUND = preload("res://assets/audio/explosion.wav")
const PLAYER_HIT = preload("res://assets/audio/player_hit.wav")
const HEADING_FONT = preload("res://assets/fonts/ByteBounce.ttf")
const MENU_FONT = preload("res://assets/fonts/Pixel Game.otf")

const PLAYER_SPAWN = Vector2(76, 324)
const MAX_INTENSITY = 11
const REFERENCE_ARENA = Rect2(24, 86, 1104, 476)
const MENU_REFERENCE_SIZE = Vector2(1152, 648)
const HUD_HEIGHT = 40.0
const BLAST_RADIUS = 82.0
const BLAST_DURATION = 0.75
const EXIT_X = 1060.0
const MELTDOWN_TIME = 30.0
const RETROCROW_VISIBLE_TIME = 2.8
const VISUAL_UPDATE_INTERVAL = 1.0 / 30.0
const DEFAULT_ZOOM = 1.45
const MIN_ZOOM = 1.0
const MAX_ZOOM = 2.05
const ZOOM_STEP = 0.15
const ZOOM_BUTTON_RADIUS = 18.0
const ROOM_NAMES = ["Reactor", "Crossfire", "Sweep", "Relay", "Overload"]

var hud_font = ThemeDB.fallback_font
var elapsed := 0.0
var spawn_time := 1.5
var state := "menu"
var level := 1
var room_index = 0
var completed_time := 0.0
var overdrive_age := 0.0
var exit_outcome = ""
var crank_started = false
var displayed_state = ""
var redraw_countdown = 0.0
var screen_size := MENU_REFERENCE_SIZE
var arena := REFERENCE_ARENA
var menu_scale := 1.0
var menu_origin := Vector2.ZERO
var backdrop: SubViewport
var facility: Node2D
var camera := Camera2D.new()
var preferred_zoom := DEFAULT_ZOOM
var effects_layer := Node2D.new()
var ui := CanvasLayer.new()

var options_open = false
var music_percent = 75
var effects_percent = 80
var previous_bombs: Dictionary[Vector2, float] = {}
var previous_blast_locations: Array[Vector2] = []
var previous_health = 3

var bombs: Array[Vector3] = []
var explosions: Array[Vector3] = []
var explosion_frames: Array[Texture2D] = [
	preload("res://assets/explosion/explosion-c1.png"),
	preload("res://assets/explosion/explosion-c2.png"),
	preload("res://assets/explosion/explosion-c3.png"),
	preload("res://assets/explosion/explosion-c4.png"),
	preload("res://assets/explosion/explosion-c5.png"),
	preload("res://assets/explosion/explosion-c6.png"),
	preload("res://assets/explosion/explosion-c7.png"),
	preload("res://assets/explosion/explosion-c8.png"),
	preload("res://assets/explosion/explosion-c9.png"),
	preload("res://assets/explosion/explosion-c10.png"),
]
var lasers: Array[Laser] = []
var overlay = Node2D.new()
var music = AudioStreamPlayer.new()
var voice = AudioStreamPlayer.new()
var touch_controls = TOUCH_CONTROLS.new()

@onready var player: Player = $Player


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	RenderingServer.set_default_clear_color(Color("080e19"))
	player.set_physics_process(false)
	build_arena()
	add_child(camera)
	camera.make_current()
	layout_viewport()
	player.position = arena_point(PLAYER_SPAWN)
	update_camera(0.0, true)
	get_viewport().size_changed.connect(layout_viewport, CONNECT_DEFERRED)
	effects_layer.z_index = 12
	add_child(effects_layer)
	effects_layer.draw.connect(draw_world_effects)
	ui.layer = 20
	add_child(ui)
	ui.add_child(overlay)
	overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	overlay.draw.connect(draw_overlay)
	add_child(music)
	add_child(voice)
	touch_controls.z_index = 21
	touch_controls.available = DisplayServer.is_touchscreen_available()
	ui.add_child(touch_controls)
	touch_controls.hide()
	player.touch_controls = touch_controls
	get_window().focus_exited.connect(touch_controls.reset)
	music.volume_db = -12
	voice.volume_db = -4
	if OS.has_feature("web"):
		prepare_audio_samples()
	play_music(REGULAR_MUSIC)


func _input(event: InputEvent) -> void:
	if state not in ["running", "exiting"] and event is InputEventMouseMotion:
		overlay.queue_redraw()

	if event is InputEventScreenTouch:
		touch_controls.available = true
		if state == "running":
			if not event.pressed or event.canceled or not handle_zoom_button(event.position):
				touch_controls.handle_touch(event)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and state == "running":
		touch_controls.handle_drag(event)
		get_viewport().set_input_as_handled()

	if event is InputEventMouseButton and event.pressed and state == "running":
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			change_zoom(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			change_zoom(-1)
		elif event.button_index != MOUSE_BUTTON_LEFT or not handle_zoom_button(event.position):
			return
		get_viewport().set_input_as_handled()
		return

	if not event is InputEventKey or not event.pressed or event.echo:
		return

	if event.keycode == KEY_R:
		if state in ["running", "failed", "cleared"]:
			start_run()
		elif state == "escaped":
			activate_primary_action()
	elif event.keycode == KEY_ENTER:
		activate_primary_action()
	elif state == "running":
		match event.keycode:
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				change_zoom(1)
			KEY_MINUS, KEY_KP_SUBTRACT:
				change_zoom(-1)


func _unhandled_input(event: InputEvent) -> void:
	var touch_press = event is InputEventScreenTouch and event.pressed and not event.canceled
	var mouse_click = (
		event is InputEventMouseButton and event.pressed
		and event.button_index == MOUSE_BUTTON_LEFT
	)
	if not touch_press and not mouse_click:
		return

	overlay.queue_redraw()
	var click_position: Vector2 = (event.position - menu_origin) / menu_scale
	if options_open:
		if menu_button_rect(200).has_point(click_position):
			music_percent = (music_percent + 25) % 125
		elif menu_button_rect(268).has_point(click_position):
			effects_percent = (effects_percent + 20) % 120
		elif menu_button_rect(336).has_point(click_position):
			var fullscreen = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			var window_mode := DisplayServer.WINDOW_MODE_FULLSCREEN
			if fullscreen:
				window_mode = DisplayServer.WINDOW_MODE_WINDOWED
			DisplayServer.window_set_mode(window_mode)
		elif menu_button_rect(404).has_point(click_position):
			options_open = false
	elif state == "menu":
		if menu_button_rect(280).has_point(click_position):
			start_run()
		elif menu_button_rect(390).has_point(click_position):
			options_open = true
	elif state in ["failed", "cleared", "escaped"]:
		if menu_button_rect(320).has_point(click_position):
			activate_primary_action()
		elif menu_button_rect(430).has_point(click_position):
			get_tree().call_deferred("reload_current_scene")


func _process(delta: float) -> void:
	update_camera(delta)
	touch_controls.visible = touch_controls.available and state == "running"
	if touch_controls.visible:
		touch_controls.dash_charge = player.dash_charge()
	update_presentation(delta)
	update_explosions(delta)
	redraw_countdown -= delta
	var is_animated := state in ["running", "exiting"]
	if displayed_state != state or (is_animated and redraw_countdown <= 0.0):
		displayed_state = state
		redraw_countdown = VISUAL_UPDATE_INTERVAL
		queue_redraw()
		effects_layer.queue_redraw()
		overlay.queue_redraw()

	if level == MAX_INTENSITY and state in ["running", "exiting"]:
		overdrive_age += delta
	if state == "exiting" and overdrive_age >= exit_cue_duration():
		state = exit_outcome
	if state != "running":
		return

	elapsed += delta
	update_crank()
	var next_level = mini(MAX_INTENSITY, 1 + int(elapsed / 3.0))
	if next_level != level:
		level = next_level
		for laser in lasers:
			laser.intensity = level
			if not laser.enabled and laser.unlock_intensity <= level:
				laser.arm(level)
		if level == MAX_INTENSITY:
			begin_overdrive()

	update_bombs(delta)

	if level < MAX_INTENSITY:
		player.position.x = minf(player.position.x, arena_point(Vector2(EXIT_X - 20.0, 0)).x)
	if player.health <= 0:
		finish_run("failed")
	elif level == MAX_INTENSITY and player.position.x > exit_threshold():
		finish_run("escaped" if room_index == ROOM_NAMES.size() - 1 else "cleared")


func update_camera(delta: float, snap: bool = false) -> void:
	var follow_player := state in ["running", "exiting"]
	var weight := 1.0 if snap else 1.0 - exp(-12.0 * delta)
	var target_zoom := preferred_zoom if follow_player else MIN_ZOOM
	var scale_factor := lerpf(camera.zoom.x, target_zoom, weight)
	camera.zoom = Vector2.ONE * scale_factor

	var half_view := screen_size / (2.0 * scale_factor)
	var focus := player.position if follow_player else screen_size / 2.0
	camera.position = camera.position.lerp(focus, weight).clamp(half_view, screen_size - half_view)
	if snap:
		camera.force_update_scroll()


func change_zoom(direction: int) -> void:
	preferred_zoom = clampf(preferred_zoom + direction * ZOOM_STEP, MIN_ZOOM, MAX_ZOOM)
	overlay.queue_redraw()


func zoom_button_center(direction: int) -> Vector2:
	return Vector2(screen_size.x - (28.0 if direction > 0 else 74.0), 23.0)


func handle_zoom_button(point: Vector2) -> bool:
	for direction in [-1, 1]:
		if point.distance_to(zoom_button_center(direction)) <= ZOOM_BUTTON_RADIUS + 4.0:
			change_zoom(direction)
			return true
	return false


func _draw() -> void:
	draw_gate()
	for laser in lasers:
		draw_turret(laser)

	for bomb in bombs:
		draw_bomb(Vector2(bomb.x, bomb.y), bomb.z)

	if level == MAX_INTENSITY and state in ["running", "exiting"]:
		var pulse = 0.12 + 0.06 * sin(elapsed * 5.0)
		draw_rect(arena, Color(1, 0.07, 0.02, pulse))
		draw_rect(arena, Color(1, 0.20, 0.06, 0.55), false, 5.0)


func build_arena() -> void:
	# Cache the static floor, walls and markings in one texture.
	backdrop = SubViewport.new()
	backdrop.world_2d = World2D.new()
	backdrop.disable_3d = true
	add_child(backdrop)

	facility = Node2D.new()
	facility.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	backdrop.add_child(facility)
	facility.draw.connect(func(): draw_facility(facility))

	var background := Sprite2D.new()
	background.centered = false
	background.z_index = -2
	background.texture = backdrop.get_texture()
	add_child(background)


func layout_viewport() -> void:
	var previous_arena := arena
	screen_size = get_viewport_rect().size
	arena = Rect2(Vector2(14, HUD_HEIGHT + 8.0), screen_size - Vector2(28, HUD_HEIGHT + 22.0))
	menu_scale = minf(1.0, minf((screen_size.x - 24.0) / 770.0, (screen_size.y - 24.0) / 546.0))
	menu_origin = (screen_size - MENU_REFERENCE_SIZE * menu_scale) / 2.0

	var center := arena.get_center()
	set_wall($TopWall, Vector2(center.x, arena.position.y - 8), Vector2(screen_size.x, 16))
	set_wall($BottomWall, Vector2(center.x, arena.end.y + 8), Vector2(screen_size.x, 16))
	set_wall($LeftWall, Vector2(arena.position.x - 8, center.y), Vector2(16, arena.size.y))
	set_wall($RightWall, Vector2(arena.end.x + 8, center.y), Vector2(16, arena.size.y))

	if previous_arena != arena:
		var player_bounds := arena.grow(-19.0)
		player.position = remap_point(player.position, previous_arena).clamp(
			player_bounds.position, player_bounds.end
		)
		remap_effects(previous_arena)
		for laser in lasers:
			layout_laser(laser)
	touch_controls.set_screen_size(screen_size)
	backdrop.size = Vector2i(ceilf(screen_size.x), ceilf(screen_size.y))
	facility.queue_redraw()
	backdrop.render_target_update_mode = SubViewport.UPDATE_ONCE
	update_camera(0.0, true)
	queue_redraw()
	overlay.queue_redraw()


func arena_point(point: Vector2) -> Vector2:
	return remap_point(point, REFERENCE_ARENA)


func exit_threshold() -> float:
	# Leave clearance for the player collider even when the gate is narrow.
	return minf(arena_point(Vector2(EXIT_X + 36.0, 0)).x, arena.end.x - 28.0)


func remap_point(point: Vector2, from: Rect2) -> Vector2:
	return arena.position + (point - from.position) / from.size * arena.size


func remap_effects(from: Rect2) -> void:
	for effects in [bombs, explosions]:
		for index in range(effects.size()):
			var effect: Vector3 = effects[index]
			var point := remap_point(Vector2(effect.x, effect.y), from)
			effects[index] = Vector3(point.x, point.y, effect.z)
	var remapped_bombs: Dictionary[Vector2, float] = {}
	for point in previous_bombs:
		remapped_bombs[remap_point(point, from)] = previous_bombs[point]
	previous_bombs = remapped_bombs
	for index in range(previous_blast_locations.size()):
		previous_blast_locations[index] = remap_point(previous_blast_locations[index], from)


func set_wall(wall: StaticBody2D, center: Vector2, size: Vector2) -> void:
	wall.position = center
	wall.scale = Vector2.ONE
	var collider: CollisionShape2D = wall.get_node("CollisionShape2D")
	var wall_shape := RectangleShape2D.new()
	wall_shape.size = size
	collider.position = Vector2.ZERO
	collider.shape = wall_shape


func build_lasers() -> void:
	for laser in lasers:
		laser.disarm()
		remove_child(laser)
		laser.queue_free()
	lasers.clear()

	match room_index:
		0:
			for x in [284, 468, 652, 836, 984]:
				add_laser(Vector2(x, 324), 440.0)
			add_laser(Vector2(553, 230), 252.0, PI / 2.0).unlock_intensity = 6
			add_laser(Vector2(754, 418), 252.0, PI / 2.0).unlock_intensity = 9
		1:
			add_turret(Vector2(274, 105), Vector2(274, 543), 0.9)
			add_turret(Vector2(419, 185), Vector2(973, 185), 1.4)
			add_turret(Vector2(820, 535), Vector2(445, 143), 1.8)
			add_turret(Vector2(766, 113), Vector2(1038, 487), 1.15)
			add_turret(Vector2(1005, 445), Vector2(463, 445), 1.6).unlock_intensity = 6
		2:
			add_sweep(Vector2(410, 320), 214.0, -0.35, 0.68, 0.95)
			add_sweep(Vector2(758, 325), 215.0, -1.85, -0.82, 1.6)
			add_turret(Vector2(966, 124), Vector2(966, 525), 1.25).unlock_intensity = 5
		3:
			add_turret(Vector2(211, 165), Vector2(1016, 165), 0.85)
			add_turret(Vector2(1016, 275), Vector2(211, 275), 1.23)
			add_turret(Vector2(211, 385), Vector2(1016, 385), 1.61)
			add_turret(Vector2(1016, 495), Vector2(211, 495), 1.99)
			add_turret(Vector2(609, 115), Vector2(609, 525), 1.35).unlock_intensity = 7
		4:
			add_turret(Vector2(254, 106), Vector2(254, 542), 1.1)
			add_turret(Vector2(310, 143), Vector2(784, 517), 1.5)
			add_sweep(Vector2(550, 325), 215.0, 0.4, 0.88, 1.9)
			add_sweep(Vector2(836, 325), 196.0, -1.4, -1.03, 1.4)
			add_turret(Vector2(1004, 406), Vector2(395, 406), 1.0).unlock_intensity = 5
			add_turret(Vector2(1012, 105), Vector2(1012, 543), 1.7).unlock_intensity = 8


func add_laser(origin: Vector2, length: float, angle: float = 0.0, one_way: bool = false) -> Laser:
	var laser := LASER_SCENE.instantiate() as Laser
	add_child(laser)
	laser.reference_origin = origin
	laser.reference_span = Vector2.DOWN.rotated(angle) * length
	laser.one_way = one_way
	lasers.append(laser)
	layout_laser(laser)
	return laser


func layout_laser(laser: Laser) -> void:
	laser.position = arena_point(laser.reference_origin)
	var ratio := arena.size / REFERENCE_ARENA.size
	if laser.sweep_speed != 0.0:
		var wall_distance := (laser.position - arena.position).min(arena.end - laser.position)
		var length := laser.reference_span.length() * minf(ratio.x, ratio.y)
		laser.configure(minf(length, minf(wall_distance.x, wall_distance.y) - 10.0), true)
	else:
		var span := laser.reference_span * ratio
		laser.rotation = Vector2.DOWN.angle_to(span)
		laser.configure(span.length(), laser.one_way)


func add_turret(origin: Vector2, target: Vector2, delay: float) -> Laser:
	var direction = target - origin
	var laser = add_laser(origin, direction.length(), Vector2.DOWN.angle_to(direction), true)
	laser.first_pulse_delay = delay
	return laser


func add_sweep(origin: Vector2, length: float, angle: float, speed: float, delay: float) -> void:
	var laser = add_laser(origin, length, angle, true)
	laser.rotation = angle
	laser.sweep_speed = speed
	laser.first_pulse_delay = delay
	layout_laser(laser)


func start_run() -> void:
	state = "running"
	elapsed = 0.0
	overdrive_age = 0.0
	exit_outcome = ""
	spawn_time = 1.5
	level = 1
	crank_started = false
	options_open = false
	voice.stop()
	bombs.clear()
	explosions.clear()
	previous_bombs.clear()
	previous_blast_locations.clear()
	touch_controls.reset()
	player.reset_for_room(arena_point(PLAYER_SPAWN))
	update_camera(0.0, true)
	previous_health = player.health
	player.set_physics_process(true)
	build_lasers()
	for laser in lasers:
		if laser.unlock_intensity == level:
			laser.arm(level)
	play_music(OVERDRIVE_MUSIC)


func advance_room() -> void:
	completed_time += elapsed
	room_index += 1
	start_run()


func activate_primary_action() -> void:
	if options_open:
		options_open = false
		overlay.queue_redraw()
		return
	match state:
		"menu", "failed":
			start_run()
		"cleared":
			advance_room()
		"escaped":
			room_index = 0
			completed_time = 0.0
			start_run()


func prepare_audio_samples() -> void:
	for stream in [
		REGULAR_MUSIC, OVERDRIVE_MUSIC, CRANK_SOUND, OVERDRIVE_VOICE,
		BOMB_BEEP, EXPLOSION_SOUND, PLAYER_HIT,
	]:
		if not AudioServer.is_stream_registered_as_sample(stream):
			AudioServer.register_stream_as_sample(stream)


func play_music(track: AudioStream) -> void:
	if music.stream != track:
		music.stream = track
		music.play()
	elif not music.playing:
		music.play()


func begin_overdrive() -> void:
	voice.stream = OVERDRIVE_VOICE
	voice.play()


func update_crank() -> void:
	var crank_time := maxf(0.0, MELTDOWN_TIME - CRANK_SOUND.get_length())
	if not crank_started and elapsed >= crank_time:
		crank_started = true
		voice.stream = CRANK_SOUND
		voice.play()


func finish_run(outcome: String) -> void:
	exit_outcome = outcome
	var cue_still_playing := outcome != "failed" and overdrive_age < exit_cue_duration()
	state = "exiting" if cue_still_playing else outcome
	touch_controls.reset()
	player.set_physics_process(false)
	for laser in lasers:
		laser.disarm()
	bombs.clear()
	play_music(REGULAR_MUSIC)
	if state != "exiting":
		voice.stop()


func exit_cue_duration() -> float:
	return maxf(RETROCROW_VISIBLE_TIME, OVERDRIVE_VOICE.get_length())


func update_bombs(delta: float) -> void:
	spawn_time -= delta
	if spawn_time <= 0.0:
		spawn_bomb()
		if level >= 9:
			spawn_bomb()
		spawn_time = lerpf(2.8, 1.25, (level - 1) / 10.0)

	for i in range(bombs.size() - 1, -1, -1):
		var bomb = bombs[i]
		bomb.z -= delta
		if bomb.z <= 0.0:
			detonate(Vector2(bomb.x, bomb.y))
			bombs.remove_at(i)
		else:
			bombs[i] = bomb


func spawn_bomb() -> void:
	var center := arena_point(Vector2(randf_range(140, 1000), randf_range(138, 510)))
	var fuse = lerpf(1.9, 1.05, (level - 1) / 10.0)
	bombs.append(Vector3(center.x, center.y, fuse))


func detonate(center: Vector2) -> void:
	explosions.append(Vector3(center.x, center.y, BLAST_DURATION))
	if player.position.distance_to(center) <= BLAST_RADIUS:
		player.take_damage()


func update_explosions(delta: float) -> void:
	for i in range(explosions.size() - 1, -1, -1):
		var blast = explosions[i]
		blast.z -= delta
		if blast.z <= 0.0:
			explosions.remove_at(i)
		else:
			explosions[i] = blast


func draw_facility(canvas: Node2D) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, screen_size), Color("080e19"))
	canvas.draw_rect(arena.grow(12), Color("192939"))
	canvas.draw_rect(arena, Color("111e2c"))

	const TILE_SIZE = 32
	for row in range(ceili(arena.size.y / TILE_SIZE)):
		for column in range(ceili(arena.size.x / TILE_SIZE)):
			var offset := Vector2(column * TILE_SIZE, row * TILE_SIZE)
			var tile_size := (arena.size - offset).min(Vector2.ONE * TILE_SIZE)
			var tint := Color("a0aab8") if column % 6 == 0 or row > 0 and row % 7 == 0 else Color("7a8593")
			canvas.draw_texture_rect(FLOOR, Rect2(arena.position + offset, tile_size), false, tint)

	canvas.draw_rect(arena.grow(2), Color("465767"), false, 4.0)
	for x in range(int(arena.position.x) + 12, int(arena.end.x) - 24, 48):
		canvas.draw_rect(Rect2(x, arena.position.y - 8, 26, 3), Color("354b5e"))
		canvas.draw_rect(Rect2(x, arena.end.y + 5, 26, 3), Color("354b5e"))

	for lane in range(1, 6):
		var x := arena.position.x + arena.size.x * lane / 6.0
		canvas.draw_rect(Rect2(x - 7, arena.position.y, 14, arena.size.y), Color(0.10, 0.17, 0.23, 0.20))
		for y in range(int(arena.position.y) + 16, int(arena.end.y) - 18, 44):
			canvas.draw_rect(Rect2(x - 1, y, 2, 18), Color("526479"))


func draw_gate() -> void:
	var open := level == MAX_INTENSITY
	var gate_color := Color("45d6ab") if open else Color("cc6b3b")
	var left := arena_point(Vector2(1062, 0)).x
	var gate := Rect2(left, arena.position.y + 12, arena.end.x - left - 8, arena.size.y - 24)
	draw_rect(gate, Color("17242c"))
	for y in range(int(gate.position.y) + 8, int(gate.end.y) - 20, 36):
		draw_rect(Rect2(gate.position.x + 4, y, gate.size.x - 10, 25), gate_color.darkened(0.58))
		draw_rect(Rect2(gate.end.x - 8, y + 3, 3, 19), gate_color)
	draw_rect(gate, gate_color, false, 2.0)
	if open:
		for ratio in [0.22, 0.5, 0.78]:
			var center := Vector2(gate.get_center().x, gate.position.y + gate.size.y * ratio)
			var arrow := PackedVector2Array([
				center + Vector2(-6, -10), center + Vector2(4, 0), center + Vector2(-6, 10),
			])
			draw_polyline(arrow, gate_color, 3.0, true)


func draw_turret(laser: Laser) -> void:
	var texture = TURRET_ACTIVE if laser.is_active else TURRET_IDLE
	var offset = Vector2(0, laser.half_length).rotated(laser.rotation)
	var mounts: Array[Vector2] = [laser.position]
	if not laser.one_way:
		mounts = [laser.position - offset, laser.position + offset]
	for end in mounts:
		draw_rect(Rect2(end - Vector2(23, 23), Vector2(46, 46)), Color("142431"))
		draw_texture_rect(texture, Rect2(end - Vector2(20, 20), Vector2(40, 40)), false)
		var light = Color("ff5b38") if laser.is_active else Color("4d8da4")
		if laser.is_warning():
			light = Color("ffcb55")
		draw_circle(end + Vector2(12, -12), 3.5, light)
		if laser.one_way:
			var muzzle = Vector2.DOWN.rotated(laser.rotation)
			draw_line(end + muzzle * 17.0, end + muzzle * 30.0, light, 5.0, true)


func draw_bomb(center: Vector2, fuse: float) -> void:
	var pulse = 0.65 + 0.35 * sin(elapsed * (13.0 if fuse < 0.5 else 5.0))
	draw_circle(center, BLAST_RADIUS, Color(1, 0.5, 0.08, 0.055 + 0.035 * pulse))
	draw_arc(center, BLAST_RADIUS, 0, TAU, 64, Color(1, 0.65, 0.17, 0.7 * pulse), 1.5, true)
	var fraction := clampf(fuse / 1.9, 0.0, 1.0)
	var fuse_end_angle := -PI / 2 + TAU * fraction
	draw_arc(center, BLAST_RADIUS - 5, -PI / 2, fuse_end_angle, 48, Color("ffd080"), 3.0, true)
	draw_texture_rect(MINE, Rect2(center - Vector2(20, 20), Vector2(40, 40)), false)
	draw_string(hud_font, center + Vector2(-13, 32), "%.1f" % fuse, 0, -1, 15, Color("ffdda0"))


func draw_blast(canvas: Node2D, blast: Vector3) -> void:
	var center = Vector2(blast.x, blast.y)
	var progress = clampf(1.0 - blast.z / BLAST_DURATION, 0.0, 0.999)
	var flash = maxf(0.0, 1.0 - progress * 3.0)
	if flash > 0.0:
		canvas.draw_circle(center, BLAST_RADIUS, Color(1, 0.65, 0.15, flash * 0.20))
	var blast_color := Color(1, 0.7, 0.25, 0.65 * (1.0 - progress))
	canvas.draw_arc(center, 25.0 + 70.0 * progress, 0.0, TAU, 48, blast_color, 3.0, true)
	var index := int(progress * explosion_frames.size())
	var extent := Vector2(190, 190)
	canvas.draw_texture_rect(explosion_frames[index], Rect2(center - extent / 2.0, extent), false)


func draw_world_effects() -> void:
	for blast in explosions:
		draw_blast(effects_layer, blast)


func draw_overlay() -> void:
	if state in ["running", "exiting"]:
		draw_hud(overlay)
		if state == "running":
			draw_zoom_buttons()
		if level == MAX_INTENSITY and overdrive_age < RETROCROW_VISIBLE_TIME:
			draw_retrocrow()
		return

	overlay.draw_rect(Rect2(Vector2.ZERO, screen_size), Color("111923"))
	overlay.draw_set_transform(menu_origin, 0.0, Vector2.ONE * menu_scale)
	match state:
		"menu":
			draw_panel("DODGE ROOM")
		"failed":
			var detail := "Survived %.1f seconds  |  Crank %02d / 11" % [elapsed, level]
			draw_panel("MISSION FAILED", detail)
		"cleared":
			var detail := "%s cleared  |  Next: %s" % [ROOM_NAMES[room_index], ROOM_NAMES[room_index + 1]]
			draw_panel("ROOM CLEARED", detail)
		"escaped":
			var detail := "All %d rooms cleared  |  Time %.1fs" % [ROOM_NAMES.size(), completed_time + elapsed]
			draw_panel("ESCAPED", detail)
	overlay.draw_set_transform(Vector2.ZERO)


func draw_retrocrow() -> void:
	var size := RETROCROW.get_size()
	var max_size := (screen_size - Vector2(48, 105)).min(Vector2(340, 300))
	size *= minf(max_size.x / size.x, max_size.y / size.y)
	var near := Vector2(24, HUD_HEIGHT + 22)
	var far := screen_size - Vector2(24, 28) - size
	var corners := [near, Vector2(far.x, near.y), Vector2(near.x, far.y), far]
	var best: Vector2 = corners[0]
	var distance := -1.0
	var player_on_screen := player.get_global_transform_with_canvas().origin
	for corner: Vector2 in corners:
		var candidate := player_on_screen.distance_squared_to(corner + size / 2.0)
		if candidate > distance:
			distance = candidate
			best = corner
	var alpha := minf(1.0, (RETROCROW_VISIBLE_TIME - overdrive_age) / 0.25)
	overlay.draw_texture_rect(RETROCROW, Rect2(best, size), false, Color(1, 1, 1, alpha))


func draw_hud(canvas: Node2D) -> void:
	const WIDTH = 432.0
	var left := (screen_size.x - WIDTH) / 2.0
	var panel := Rect2(left, 5.0, WIDTH, 31.0)
	canvas.draw_rect(panel, Color("111d2a"))
	canvas.draw_rect(panel, Color("2c3d4d"), false, 1.0)
	canvas.draw_string(hud_font, Vector2(left + 12, 26), "ROOM %d/%d" % [room_index + 1, ROOM_NAMES.size()],
		0, -1, 15, Color("a9bacb"))

	for index in range(Player.STARTING_HEALTH):
		var health_color := Color("ec7769") if index < player.health else Color("364552")
		canvas.draw_rect(Rect2(left + 112 + index * 15, 16, 11, 10), health_color)

	var level_label := "CRANK %02d/%d" % [level, MAX_INTENSITY]
	canvas.draw_string(hud_font, Vector2(left + 176, 26), level_label, 0, -1, 15, Color("ffce83"))

	var status_label := "%.1fs" % elapsed
	var status_color := Color("e0edf2")
	if level == MAX_INTENSITY:
		status_label = "EXIT OPEN"
		status_color = Color("69e6b2")
	canvas.draw_string(hud_font, Vector2(left + 299, 26), status_label, 0, -1, 15, status_color)
	canvas.draw_rect(Rect2(left + 389, 18, 30, 5), Color("354552"))
	canvas.draw_rect(Rect2(left + 389, 18, 30 * player.dash_charge(), 5), Color("91aabd"))

	var step_width := (WIDTH - 20.0) / MAX_INTENSITY
	for index in range(MAX_INTENSITY):
		var progress := float(index) / (MAX_INTENSITY - 1)
		var color := Color("62d68d").lerp(Color("eac35b"), progress * 2.0)
		if progress >= 0.5:
			color = Color("eac35b").lerp(Color("f05d59"), progress * 2.0 - 1.0)
		if index >= level:
			color = color.darkened(0.75)
		canvas.draw_rect(Rect2(left + 10.0 + index * step_width, 39.0, step_width - 2.0, 4.0), color)


func draw_zoom_buttons() -> void:
	for direction in [-1, 1]:
		var center := zoom_button_center(direction)
		var enabled := preferred_zoom > MIN_ZOOM if direction < 0 else preferred_zoom < MAX_ZOOM
		var icon := Color("edf0f4") if enabled else Color("838b94")
		overlay.draw_circle(center, ZOOM_BUTTON_RADIUS, Color(0.28, 0.3, 0.33, 0.92), true, -1, true)
		overlay.draw_circle(center, ZOOM_BUTTON_RADIUS - 1, Color("79838d"), false, 1.0, true)
		var arm := Vector2(6.0, 0.0)
		overlay.draw_line(center - arm, center + arm, icon, 2.0, true)
		if direction > 0:
			arm = arm.orthogonal()
			overlay.draw_line(center - arm, center + arm, icon, 2.0, true)


func draw_panel(title: String, detail: String = "") -> void:
	overlay.draw_rect(Rect2(0, 0, 1152, 648), Color("111923"))
	for y in range(0, 648, 108):
		for x in range(0, 1152, 144):
			overlay.draw_rect(Rect2(x + 3, y + 3, 138, 102), Color("202c39"))
	overlay.draw_rect(Rect2(205, 65, 742, 518), Color("17212d"))
	overlay.draw_rect(Rect2(205, 65, 742, 518), Color("405366"), false, 3)
	for x in [42, 1010]:
		for y in [45, 495]:
			overlay.draw_texture_rect(FLOOR, Rect2(x, y, 100, 100), false, Color(0.5, 0.6, 0.7))
		overlay.draw_rect(Rect2(x, 170, 100, 12), Color("67b6d5"))
		overlay.draw_rect(Rect2(x, 330, 12, 72), Color("d5813a"))

	if options_open:
		center_text(overlay, "OPTIONS", 576, 150, 48, Color("dce5ee"))
		menu_button("MUSIC: %d%%" % music_percent, 200, false)
		menu_button("EFFECTS: %d%%" % effects_percent, 268, false)
		menu_button("FULLSCREEN", 336, false)
		menu_button("BACK", 404, true)
		return

	if state == "menu":
		var size := 144
		var left_width := HEADING_FONT.get_string_size("DODGE", 0, -1, size).x
		var right_width := HEADING_FONT.get_string_size("ROOM", 0, -1, size).x
		var gap := 20.0
		var start := 576.0 - (left_width + right_width + gap) / 2.0
		center_text(overlay, "DODGE", start + left_width / 2.0, 230, size, Color("e0e8ef"))
		var right_center := start + left_width + gap + right_width / 2.0
		center_text(overlay, "ROOM", right_center, 230, size, Color("f59b42"))
		menu_button("START", 280, true)
		menu_button("OPTIONS", 390, false)
	else:
		var accent = Color("e66b65") if state == "failed" else Color("67d5ad")
		center_text(overlay, title, 576, 220, 110, accent)
		center_text(overlay, detail, 576, 275, 32, Color("b8c5d1"))
		var action = "NEXT ROOM" if state == "cleared" else "RESTART"
		if state == "escaped":
			action = "PLAY AGAIN"
		menu_button(action, 320, true)
		menu_button("MENU", 430, false)


func menu_button_rect(y: float) -> Rect2:
	return Rect2(346, y, 460, 52 if options_open else 88)


func menu_button(label: String, y: float, primary: bool) -> void:
	var rect = menu_button_rect(y)
	var accent = Color("ed9a49") if primary else Color("597087")
	var fill = Color("794719") if primary else Color("263442")
	if rect.has_point((overlay.get_global_mouse_position() - menu_origin) / menu_scale):
		fill = fill.lightened(0.18)
	overlay.draw_rect(rect, fill)
	overlay.draw_rect(rect, accent, false, 2)
	var size = 38 if options_open else 64
	var baseline = y + rect.size.y / 2 + (MENU_FONT.get_ascent(size) - MENU_FONT.get_descent(size)) / 2
	var width = MENU_FONT.get_string_size(label, 0, -1, size).x
	var label_position := Vector2(576 - width / 2, baseline)
	overlay.draw_string(MENU_FONT, label_position, label, 0, -1, size, Color("f0f3f5"))


func center_text(canvas: Node2D, value: String, x: float, y: float, size: int, color: Color) -> void:
	var font: Font = hud_font
	if state != "running":
		font = HEADING_FONT if size >= 40 else MENU_FONT
	var width = font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var text_position := Vector2(x - width / 2, y)
	canvas.draw_string(font, text_position, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func play_effect(stream: AudioStream, base_volume: float) -> void:
	if effects_percent == 0:
		return
	var sound = AudioStreamPlayer.new()
	sound.stream = stream
	sound.volume_db = base_volume + linear_to_db(maxf(0.001, effects_percent / 100.0))
	add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()


func update_presentation(delta: float) -> void:
	var duck = 9.0 if voice.playing and effects_percent > 0 else 0.0
	var target_volume = -10.0 - duck + linear_to_db(maxf(0.001, music_percent / 100.0))
	var volume := -80.0 if music_percent == 0 else move_toward(
		music.volume_db, target_volume, 40.0 * delta
	)
	if not is_equal_approx(music.volume_db, volume):
		music.volume_db = volume
	var voice_volume := -80.0 if effects_percent == 0 else -4.0 + linear_to_db(effects_percent / 100.0)
	if not is_equal_approx(voice.volume_db, voice_volume):
		voice.volume_db = voice_volume

	if player.health < previous_health:
		play_effect(PLAYER_HIT, -7)
	previous_health = player.health

	var blast_locations: Array[Vector2] = []
	for blast in explosions:
		var location := Vector2(blast.x, blast.y)
		if location not in previous_blast_locations:
			play_effect(EXPLOSION_SOUND, -8)
		blast_locations.append(location)
	previous_blast_locations = blast_locations

	if state != "running":
		previous_bombs.clear()
		return

	var current_bombs: Dictionary[Vector2, float] = {}
	for bomb in bombs:
		var location = Vector2(bomb.x, bomb.y)
		if not previous_bombs.has(location):
			play_effect(BOMB_BEEP, -12)
		elif bomb.z <= 0.45 and previous_bombs[location] > 0.45:
			play_effect(BOMB_BEEP, -10)
		current_bombs[location] = bomb.z
	previous_bombs = current_bombs
