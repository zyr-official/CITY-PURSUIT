extends Node

var target: Node3D
var camera: Camera3D
var smooth_position := Vector3.ZERO
var smooth_look := Vector3.ZERO

func _ready() -> void:
    add_to_group("player_camera_follow")
    if is_instance_valid(target):
        var forward := -target.global_transform.basis.z
        smooth_position = target.global_position - forward * 20.0 + Vector3(0, 25.0, 0)
        smooth_look = target.global_position + Vector3(0, 0.6, 0)

func _process(delta: float) -> void:
    if not is_instance_valid(target) or not is_instance_valid(camera):
        return
    var forward := -target.global_transform.basis.z
    var speed := absf(float(target.get("current_speed")))
    var speed_ratio := clampf(speed / 40.0, 0.0, 1.0)
    # Elevated three-quarter chase camera, matching the reference game's readable city view.
    var rear_distance := 20.0 + speed_ratio * 4.0
    var height := 25.0 + speed_ratio * 3.0
    var desired := target.global_position - forward * rear_distance + Vector3(0, height, 0)
    var look_target := target.global_position + forward * (2.5 + speed_ratio * 3.0) + Vector3(0, 0.55, 0)
    # Prevent the chase camera from passing through nearby buildings or props.
    var query := PhysicsRayQueryParameters3D.create(look_target + Vector3.UP * 1.2, desired)
    query.exclude = [target.get_rid()]
    query.collide_with_areas = false
    var obstruction := target.get_world_3d().direct_space_state.intersect_ray(query)
    if not obstruction.is_empty():
        desired = obstruction.position + obstruction.normal * 0.8
    smooth_position = smooth_position.lerp(desired, clampf(delta * (3.0 + speed_ratio * 1.2), 0.0, 1.0))
    smooth_look = smooth_look.lerp(look_target, clampf(delta * 5.0, 0.0, 1.0))
    camera.global_position = smooth_position
    camera.look_at(smooth_look, Vector3.UP)
    camera.fov = lerpf(camera.fov, 54.0 + speed_ratio * 4.0, delta * 2.0)


func snap_to_target() -> void:
    if not is_instance_valid(target) or not is_instance_valid(camera):
        return
    var forward := -target.global_transform.basis.z
    var speed := absf(float(target.get("current_speed")))
    var ratio := clampf(speed / 40.0, 0.0, 1.0)
    smooth_position = target.global_position - forward * (20.0 + ratio * 4.0) + Vector3(0,25.0 + ratio * 3.0,0)
    smooth_look = target.global_position + forward * (2.5 + ratio * 3.0) + Vector3(0,0.55,0)
    camera.global_position = smooth_position
    camera.look_at(smooth_look, Vector3.UP)
