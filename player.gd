extends CharacterBody2D

const TouchControls = preload("res://touch_controls.gd")

const SPEED = 250.0
const DASH_SPEED_MULTIPLIER = 2.8
const DASH_DURATION = 0.16
const DASH_COOLDOWN = 1.3
const STARTING_HEALTH = 3
const HIT_COOLDOWN = 0.65

var health = STARTING_HEALTH
var dash_cooldown = 0.0
var dash_time = 0.0
var hit_cooldown = 0.0
var space_held = false
var touch_controls: TouchControls
var last_direction = Vector2.RIGHT
var locked_dash_direction = Vector2.ZERO

@onready var sprite: Sprite2D = $Sprite2D


func reset_for_room(spawn_position: Vector2) -> void:
	position = spawn_position
	velocity = Vector2.ZERO
	health = STARTING_HEALTH
	dash_cooldown = 0.0
	dash_time = 0.0
	hit_cooldown = 0.0
	space_held = Input.is_physical_key_pressed(KEY_SPACE)
	last_direction = Vector2.RIGHT
	locked_dash_direction = Vector2.ZERO
	sprite.modulate = Color.WHITE
	sprite.flip_h = false


func _physics_process(delta: float) -> void:
	var arrow_input := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var horizontal := int(Input.is_physical_key_pressed(KEY_D))
	horizontal -= int(Input.is_physical_key_pressed(KEY_A))
	var vertical := int(Input.is_physical_key_pressed(KEY_S))
	vertical -= int(Input.is_physical_key_pressed(KEY_W))
	var direction := (arrow_input + Vector2(horizontal, vertical)).limit_length()
	var touch_dash = false
	if touch_controls != null:
		direction = (direction + touch_controls.movement).limit_length()
		touch_dash = touch_controls.consume_dash()

	if not direction.is_zero_approx():
		last_direction = direction.normalized()

	dash_cooldown = maxf(0.0, dash_cooldown - delta)
	dash_time = maxf(0.0, dash_time - delta)
	hit_cooldown = maxf(0.0, hit_cooldown - delta)
	var space_pressed := Input.is_physical_key_pressed(KEY_SPACE)
	var keyboard_dash := space_pressed and not space_held and direction != Vector2.ZERO
	space_held = space_pressed

	if dash_cooldown == 0.0 and (touch_dash or keyboard_dash):
		dash_time = DASH_DURATION
		dash_cooldown = DASH_COOLDOWN
		locked_dash_direction = last_direction if touch_dash else Vector2.ZERO

	if dash_time > 0.0 and not locked_dash_direction.is_zero_approx():
		direction = locked_dash_direction
	var speed_multiplier := DASH_SPEED_MULTIPLIER if dash_time > 0.0 else 1.0
	velocity = direction * SPEED * speed_multiplier
	sprite.modulate = Color(1, 0.4, 0.4) if hit_cooldown > 0.0 else Color.WHITE
	if direction.x != 0.0:
		sprite.flip_h = direction.x < 0.0
	move_and_slide()


func dash_charge() -> float:
	return clampf(1.0 - dash_cooldown / DASH_COOLDOWN, 0.0, 1.0)


func take_damage() -> void:
	if health <= 0 or hit_cooldown > 0.0:
		return
	health -= 1
	hit_cooldown = HIT_COOLDOWN
	sprite.modulate = Color(1, 0.4, 0.4)
