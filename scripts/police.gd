extends CharacterBody3D

var target: Node3D
var chase_speed := 19.0

func _physics_process(delta: float) -> void:
    if not is_instance_valid(target):
        return
    var direction := target.global_position - global_position
    direction.y = 0.0
    if direction.length() < 0.1:
        return
    var desired_angle := atan2(-direction.x, -direction.z)
    rotation.y = lerp_angle(rotation.y, desired_angle, delta * 1.8)
    velocity = -global_transform.basis.z * chase_speed
    velocity.y = 0.0
    move_and_slide()
