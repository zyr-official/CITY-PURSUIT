extends CharacterBody3D

var target: Node3D
var base_chase_speed := 20.0
var steering_response := 2.2

func _physics_process(delta: float) -> void:
    if not is_instance_valid(target):
        return
    var direction := target.global_position - global_position
    direction.y = 0.0
    var distance := direction.length()
    if distance < 0.1:
        return
    var desired_angle := atan2(-direction.x, -direction.z)
    rotation.y = lerp_angle(rotation.y, desired_angle, clampf(delta * steering_response, 0.0, 1.0))
    var catch_up := clampf(distance * 0.12, 0.0, 8.0)
    var speed := base_chase_speed + catch_up
    velocity = -global_transform.basis.z * speed
    velocity.y = 0.0
    move_and_slide()
