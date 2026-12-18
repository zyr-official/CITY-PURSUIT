extends CharacterBody3D

@export var cruise_speed := 11.0
var travel_direction := Vector3(0, 0, -1)
var wheel_nodes: Array[Node3D] = []
var moving_speed := 0.0

func _ready() -> void:
    _face_direction()
    for wheel_name in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
        var wheel := find_child(wheel_name, true, false) as Node3D
        if wheel != null:
            wheel_nodes.append(wheel)

func _physics_process(delta: float) -> void:
    if travel_direction.length_squared() < 0.5:
        travel_direction = Vector3(0, 0, -1)
    look_at(global_position + travel_direction, Vector3.UP)
    var desired_speed := cruise_speed
    var ray_from := global_position + Vector3.UP * 0.65
    var ray_to := ray_from + travel_direction.normalized() * 8.0
    var query := PhysicsRayQueryParameters3D.create(ray_from,ray_to)
    query.exclude = [get_rid()]
    var obstacle := get_world_3d().direct_space_state.intersect_ray(query)
    if not obstacle.is_empty():
        desired_speed = cruise_speed * 0.18
    moving_speed = move_toward(moving_speed,desired_speed,8.0 * delta)
    velocity = travel_direction.normalized() * moving_speed
    velocity.y = -0.5
    move_and_slide()
    for wheel in wheel_nodes:
        wheel.rotate_x(-moving_speed * delta / 0.37)
    if global_position.x >= 280.0: global_position.x -= 560.0
    elif global_position.x < -280.0: global_position.x += 560.0
    if global_position.z >= 280.0: global_position.z -= 560.0
    elif global_position.z < -280.0: global_position.z += 560.0

func _face_direction() -> void:
    if travel_direction.length_squared() > 0.5:
        look_at(global_position + travel_direction, Vector3.UP)
