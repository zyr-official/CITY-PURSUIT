extends CharacterBody3D

var current_speed: float = 0.0
var health: float = 100.0
var nitro: float = 100.0
var crash_cooldown: float = 0.0

const MAX_SPEED: float = 34.0
const NITRO_SPEED: float = 45.0
const ACCELERATION: float = 22.0
const BRAKING: float = 46.0
const DRAG: float = 7.0
const TURN_RATE: float = 2.15

func _physics_process(delta: float) -> void:
    crash_cooldown = maxf(0.0, crash_cooldown - delta)
    var throttle: float = Input.get_action_strength("accelerate")
    var brake_input: float = Input.get_action_strength("brake")
    var nitro_input: float = Input.get_action_strength("nitro")
    var boosting: bool = nitro_input > 0.1 and nitro > 0.0 and current_speed > 3.0

    if boosting:
        nitro = maxf(0.0, nitro - 30.0 * delta)
        current_speed = move_toward(current_speed, NITRO_SPEED, ACCELERATION * 1.65 * delta)
    else:
        nitro = minf(100.0, nitro + 9.0 * delta)
        if throttle > 0.0:
            current_speed = move_toward(current_speed, MAX_SPEED, ACCELERATION * throttle * delta)
        elif brake_input > 0.0:
            current_speed = move_toward(current_speed, 0.0, BRAKING * brake_input * delta)
        else:
            current_speed = move_toward(current_speed, 0.0, DRAG * delta)

    var steering: float = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
    var steer_factor: float = clampf(absf(current_speed) / 8.0, 0.18, 1.0)
    rotate_y(-steering * TURN_RATE * steer_factor * delta)
    velocity = -global_transform.basis.z * current_speed
    velocity.y = 0.0
    move_and_slide()

    if get_slide_collision_count() > 0 and absf(current_speed) > 5.0 and crash_cooldown <= 0.0:
        current_speed *= 0.42
        health = maxf(0.0, health - 14.0)
        crash_cooldown = 0.8
