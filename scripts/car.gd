extends CharacterBody3D

var current_speed := 0.0
const MAX_SPEED := 34.0
const ACCELERATION := 22.0
const BRAKING := 38.0
const DRAG := 10.0
const TURN_RATE := 1.9

func _physics_process(delta: float) -> void:
    var throttle := Input.get_action_strength("accelerate")
    var brake_input := Input.get_action_strength("brake")
    if throttle > 0.0:
        current_speed = move_toward(current_speed, MAX_SPEED, ACCELERATION * throttle * delta)
    elif brake_input > 0.0:
        current_speed = move_toward(current_speed, 0.0, BRAKING * brake_input * delta)
    else:
        current_speed = move_toward(current_speed, 0.0, DRAG * delta)
    var steering := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
    var steer_factor := clamp(abs(current_speed) / 8.0, 0.2, 1.0)
    rotate_y(-steering * TURN_RATE * steer_factor * delta)
    velocity = -global_transform.basis.z * current_speed
    velocity.y = 0.0
    move_and_slide()
