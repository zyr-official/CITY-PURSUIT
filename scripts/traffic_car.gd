extends CharacterBody3D

@export var cruise_speed := 11.0
var travel_direction := Vector3(0, 0, -1)
var wheel_nodes: Array[Node3D] = []
var moving_speed := 0.0
var obstacle_check_timer := 0.0
var obstacle_speed_factor := 1.0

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
    obstacle_check_timer -= delta
    if obstacle_check_timer <= 0.0:
        obstacle_check_timer = 0.16
        var ray_from := global_position + Vector3.UP * 0.65
        var ray_to := ray_from + travel_direction.normalized() * 10.0
        var query := PhysicsRayQueryParameters3D.create(ray_from,ray_to)
        query.exclude = [get_rid()]
        query.collide_with_areas = false
        var obstacle := get_world_3d().direct_space_state.intersect_ray(query)
        obstacle_speed_factor = 1.0
        if not obstacle.is_empty():
            var hit_distance := ray_from.distance_to(obstacle.position)
            obstacle_speed_factor = clampf((hit_distance - 2.2) / 7.8, 0.0, 1.0)
    var desired_speed := cruise_speed * obstacle_speed_factor
    moving_speed = move_toward(moving_speed,desired_speed,12.0 * delta)
    velocity = travel_direction.normalized() * moving_speed
    velocity.y = -0.5
    move_and_slide()
    for wheel in wheel_nodes:
        wheel.rotate_x(-moving_speed * delta / 0.37)
    var p := global_position
    var wrapped := false
    if p.x >= 280.0:
        p.x -= 560.0
        wrapped = true
    elif p.x < -280.0:
        p.x += 560.0
        wrapped = true
    if p.z >= 280.0:
        p.z -= 560.0
        wrapped = true
    elif p.z < -280.0:
        p.z += 560.0
        wrapped = true
    if wrapped:
        global_position = p

func _face_direction() -> void:
    if travel_direction.length_squared() > 0.5:
        look_at(global_position + travel_direction, Vector3.UP)
