extends CharacterBody3D

var current_speed := 0.0
var crash_cooldown := 0.0
const MAX_SPEED := 34.0
const ACCELERATION := 22.0
const BRAKING := 42.0
const DRAG := 7.0
const TURN_RATE := 2.0

func _physics_process(delta: float) -> void:
    crash_cooldown = maxf(0.0, crash_cooldown - delta)
    var throttle := Input.get_action_strength("accelerate")
    var brake_input := Input.get_action_strength("brake")
    if throttle > 0.0:
        current_speed = move_toward(current_speed, MAX_SPEED, ACCELERATION * throttle * delta)
    elif brake_input > 0.0:
        current_speed = move_toward(current_speed, 0.0, BRAKING * brake_input * delta)
    else:
        current_speed = move_toward(current_speed, 0.0, DRAG * delta)

    var steering := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
    var steer_factor := clampf(absf(current_speed) / 8.0, 0.18, 1.0)
    rotate_y(-steering * TURN_RATE * steer_factor * delta)
    velocity = -global_transform.basis.z * current_speed
    velocity.y = 0.0
    move_and_slide()

    if get_slide_collision_count() > 0 and absf(current_speed) > 5.0 and crash_cooldown <= 0.0:
        current_speed *= 0.38
        crash_cooldown = 0.65
