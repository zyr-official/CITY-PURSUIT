extends Node

var target: Node3D
var camera: Camera3D
var smooth_position := Vector3.ZERO
var smooth_look := Vector3.ZERO

func _ready() -> void:
    if is_instance_valid(target):
        smooth_position = target.global_position + Vector3(0, 8, 15)
        smooth_look = target.global_position

func _process(delta: float) -> void:
    if not is_instance_valid(target) or not is_instance_valid(camera):
        return
    var forward := -target.global_transform.basis.z
    var speed := absf(float(target.get("current_speed")))
    var speed_ratio := clampf(speed / 40.0, 0.0, 1.0)
    var desired := target.global_position - forward * (11.5 + speed_ratio * 3.5) + Vector3(0, 5.5 + speed_ratio * 1.5, 0)
    smooth_position = smooth_position.lerp(desired, clampf(delta * (3.8 + speed_ratio), 0.0, 1.0))
    var look_target := target.global_position + forward * (4.0 + speed_ratio * 5.0) + Vector3(0, 1.1, 0)
    smooth_look = smooth_look.lerp(look_target, clampf(delta * 6.0, 0.0, 1.0))
    camera.global_position = smooth_position
    camera.look_at(smooth_look, Vector3.UP)
    camera.fov = lerpf(camera.fov, 72.0 + speed_ratio * 13.0, delta * 2.5)
