extends Node2D

const STICK_RADIUS = 68.0
const STICK_TRAVEL = 53.0
const STICK_DEAD_ZONE = 0.17
const DASH_RADIUS = 48.0
const DASH_HIT_RADIUS = 62.0

var available = false
var movement = Vector2.ZERO
var dash_charge := 1.0:
	set(value):
		var was_ready := dash_charge >= 1.0
		dash_charge = value
		if was_ready != (dash_charge >= 1.0):
			queue_redraw()

var screen_size := Vector2(1152, 648)
var dash_center := Vector2(116, 548)
var stick_finger := -1
var dash_finger := -1
var stick_center := Vector2.ZERO
var stick_origin := Vector2.ZERO
var stick_offset := Vector2.ZERO
var dash_requested = false


func set_screen_size(size: Vector2) -> void:
	screen_size = size
	dash_center = Vector2(DASH_RADIUS + 37.0, size.y - DASH_RADIUS - 33.0)
	reset()


func handle_touch(event: InputEventScreenTouch) -> void:
	available = true
	if not event.pressed or event.canceled:
		if event.index == stick_finger:
			reset_stick()
		if event.index == dash_finger:
			dash_finger = -1
	elif event.position.distance_to(dash_center) <= DASH_HIT_RADIUS:
		if dash_finger == -1:
			dash_finger = event.index
			dash_requested = true
	elif event.position.x >= screen_size.x / 2.0 and stick_finger == -1:
		stick_finger = event.index
		stick_origin = event.position
		var inset := STICK_RADIUS + 10.0
		var minimum := Vector2(screen_size.x / 2.0 + inset, inset + 36.0)
		stick_center = event.position.clamp(minimum, screen_size - Vector2(inset, inset))
		update_stick(event.position)
	queue_redraw()


func handle_drag(event: InputEventScreenDrag) -> void:
	if event.index == stick_finger:
		update_stick(event.position)
		queue_redraw()


func update_stick(point: Vector2) -> void:
	stick_offset = (point - stick_origin).limit_length(STICK_TRAVEL)
	var deflection = stick_offset.length() / STICK_TRAVEL
	var strength = clampf(inverse_lerp(STICK_DEAD_ZONE, 1.0, deflection), 0.0, 1.0)
	movement = stick_offset.normalized() * strength


func reset_stick() -> void:
	stick_finger = -1
	stick_offset = Vector2.ZERO
	movement = Vector2.ZERO


func reset() -> void:
	reset_stick()
	dash_finger = -1
	dash_requested = false
	queue_redraw()


func consume_dash() -> bool:
	var requested = dash_requested
	dash_requested = false
	return requested


func _draw() -> void:
	draw_dash()
	if stick_finger != -1:
		draw_stick()


func draw_stick() -> void:
	var thumb := stick_center + stick_offset.limit_length(37.0)
	draw_circle(stick_center, STICK_RADIUS, Color(0.22, 0.24, 0.27, 0.74), true, -1, true)
	draw_circle(stick_center, STICK_RADIUS - 2, Color(0.75, 0.77, 0.80, 0.64), false, 2, true)
	draw_circle(thumb + Vector2(0, 3), 29, Color(0.09, 0.10, 0.11, 0.48), true, -1, true)
	draw_circle(thumb, 28, Color(0.59, 0.61, 0.65, 0.94), true, -1, true)
	draw_circle(thumb, 26, Color(0.83, 0.85, 0.88, 0.7), false, 2, true)


func draw_dash() -> void:
	var pressed := dash_finger != -1
	var ready := dash_charge >= 1.0
	var fill := Color(0.41, 0.43, 0.46, 0.82) if ready else Color(0.29, 0.31, 0.34, 0.71)
	if pressed:
		fill = fill.lightened(0.12)
	draw_circle(dash_center, DASH_RADIUS, fill, true, -1, true)
	draw_circle(dash_center, DASH_RADIUS - 1, Color(0.68, 0.70, 0.73, 0.63), false, 2, true)
	var font := ThemeDB.fallback_font
	var label_size := 30
	var label_width := font.get_string_size("B", HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	var baseline := (font.get_ascent(label_size) - font.get_descent(label_size)) / 2.0
	var label_position := dash_center + Vector2(-label_width / 2.0, baseline)
	draw_string(font, label_position, "B", HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, Color("edf0f4"))
