extends Node

var target: Node3D
var camera: Camera3D

func _process(delta: float) -> void:
    if not is_instance_valid(target) or not is_instance_valid(camera):
        return
    var desired := target.global_position + Vector3(0, 7.5, 13.5)
    camera.global_position = camera.global_position.lerp(desired, clamp(delta * 4.0, 0.0, 1.0))
    camera.look_at(target.global_position + Vector3(0, 0.7, -3.0), Vector3.UP)
