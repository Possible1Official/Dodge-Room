extends Area2D

const WARNING_TIME = 0.45
const GLOW_UPDATE_INTERVAL = 1.0 / 30.0
const ACTIVE_COLOR = Color(1, 0.9, 0.85)
const WARNING_COLOR = Color(1, 0.7, 0.2, 0.75)

var is_active = false
var enabled = false
var intensity = 1
var unlock_intensity = 1
var first_pulse_delay = 0.0
var sweep_speed = 0.0
var one_way = false
var half_length = 220.0
var phase = 0.0
var warning_visible = false
var glow_countdown = 0.0
var reference_origin := Vector2.ZERO
var reference_span := Vector2.ZERO

@onready var beam: Line2D = $Beam
@onready var timer: Timer = $Timer
@onready var collider: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	beam.clear_points()
	beam.add_point(Vector2(0, -half_length))
	beam.add_point(Vector2(0, half_length))
	beam.width = 4.0
	timer.stop()
	monitoring = false
	beam.hide()


func configure(length: float, fires_one_way: bool) -> void:
	one_way = fires_one_way
	half_length = length / 2.0
	beam.set_point_position(0, Vector2.ZERO if one_way else Vector2(0, -half_length))
	beam.set_point_position(1, Vector2(0, length if one_way else half_length))
	collider.position.y = half_length if one_way else 0.0
	var beam_shape := RectangleShape2D.new()
	beam_shape.size = Vector2(12, length)
	collider.shape = beam_shape


func arm(level: int) -> void:
	intensity = level
	enabled = true
	is_active = false
	timer.start(first_pulse_delay if first_pulse_delay > 0.0 else randf_range(0.9, 2.0))
	_update_laser()


func disarm() -> void:
	enabled = false
	is_active = false
	timer.stop()
	_update_laser()


func is_warning() -> bool:
	return enabled and not is_active and timer.time_left < WARNING_TIME


func _update_laser() -> void:
	monitoring = enabled and is_active
	_sync_beam()
	queue_redraw()


func _sync_beam() -> void:
	warning_visible = is_warning()
	beam.visible = is_active or warning_visible
	beam.width = 4.0 if is_active else 2.0
	beam.default_color = ACTIVE_COLOR if is_active else WARNING_COLOR


func _on_timer_timeout() -> void:
	if not enabled:
		return
	is_active = not is_active
	var on_time = lerpf(0.48, 0.82, intensity / 11.0)
	var off_time = lerpf(1.8, 0.65, intensity / 11.0)
	var jitter = randf_range(0.0, 0.35) if first_pulse_delay == 0.0 else 0.0
	timer.start(on_time if is_active else off_time + jitter)
	_update_laser()


func _on_body_entered(body: Node2D) -> void:
	if is_active and body.has_method("take_damage"):
		body.take_damage()


func _process(delta: float) -> void:
	phase += delta
	if is_active:
		for body in get_overlapping_bodies():
			if body.has_method("take_damage"):
				body.take_damage()
		glow_countdown -= delta
		if glow_countdown <= 0.0:
			glow_countdown = GLOW_UPDATE_INTERVAL
			queue_redraw()
	elif warning_visible != is_warning():
		_sync_beam()
		queue_redraw()


func _physics_process(delta: float) -> void:
	if enabled and sweep_speed != 0.0:
		rotation = wrapf(rotation + sweep_speed * delta, -PI, PI)


func _draw() -> void:
	if not enabled:
		return
	var start := beam.get_point_position(0)
	var end := beam.get_point_position(1)
	if is_active:
		var pulse = 0.85 + 0.15 * sin(phase * 24.0)
		draw_line(start, end, Color(1, 0.04, 0.08, 0.12), 30.0)
		draw_line(start, end, Color(1, 0.06, 0.1, 0.35), 18.0)
		draw_line(start, end, Color(1, 0.12, 0.18, pulse), 9.0)
		draw_circle(start, 9.0, Color(1, 0.4, 0.15, 0.8))
		draw_circle(end, 9.0, Color(1, 0.4, 0.15, 0.8))
	elif is_warning():
		draw_dashed_line(start, end, Color(1, 0.62, 0.16, 0.8), 2.0, 12.0)
