extends Node

var target: Node3D
var camera: Camera3D
var smooth_position := Vector3.ZERO

func _ready() -> void:
    if is_instance_valid(target):
        smooth_position = target.global_position + Vector3(0, 8, 15)

func _process(delta: float) -> void:
    if not is_instance_valid(target) or not is_instance_valid(camera):
        return
    var forward := -target.global_transform.basis.z
    var desired := target.global_position - forward * 12.5 + Vector3(0, 6.2, 0)
    smooth_position = smooth_position.lerp(desired, clampf(delta * 4.8, 0.0, 1.0))
    camera.global_position = smooth_position
    camera.look_at(target.global_position + forward * 5.0 + Vector3(0, 1.0, 0), Vector3.UP)
    camera.fov = lerpf(camera.fov, 74.0 + clampf(target.get("current_speed") / 40.0, 0.0, 1.0) * 8.0, delta * 2.0)
