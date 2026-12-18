extends CharacterBody3D

@export var cruise_speed := 11.0
var travel_direction := Vector3(0, 0, -1)
var wheel_nodes: Array[Node3D] = []
var moving_speed := 0.0
var obstacle_check_timer := 0.0
var obstacle_speed_factor := 1.0
var intersection_cooldown := 0.0
var traffic_rng := RandomNumberGenerator.new()
const WORLD_HALF := 200.0
const WORLD_SIZE := 400.0

func _ready() -> void:
    traffic_rng.randomize()
    _face_direction()
    for wheel_name in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
        var wheel := find_child(wheel_name, true, false) as Node3D
        if wheel != null:
            wheel_nodes.append(wheel)

func _physics_process(delta: float) -> void:
    if travel_direction.length_squared() < 0.5:
        travel_direction = Vector3(0, 0, -1)
    intersection_cooldown = maxf(0.0, intersection_cooldown - delta)
    _consider_intersection_turn()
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
    if p.x >= WORLD_HALF:
        p.x -= WORLD_SIZE
        wrapped = true
    elif p.x < -WORLD_HALF:
        p.x += WORLD_SIZE
        wrapped = true
    if p.z >= WORLD_HALF:
        p.z -= WORLD_SIZE
        wrapped = true
    elif p.z < -WORLD_HALF:
        p.z += WORLD_SIZE
        wrapped = true
    if wrapped:
        global_position = p

func _face_direction() -> void:
    if travel_direction.length_squared() > 0.5:
        look_at(global_position + travel_direction, Vector3.UP)

func _consider_intersection_turn() -> void:
    if intersection_cooldown > 0.0:
        return
    var grid_x := roundf(global_position.x / 40.0) * 40.0
    var grid_z := roundf(global_position.z / 40.0) * 40.0
    var at_crossing := false
    if absf(travel_direction.x) > 0.5:
        at_crossing = absf(global_position.x - grid_x) < 2.4 and absf(global_position.z - grid_z) < 8.5
    else:
        at_crossing = absf(global_position.z - grid_z) < 2.4 and absf(global_position.x - grid_x) < 8.5
    if not at_crossing:
        return
    # Most traffic continues straight; a smaller share turns at junctions.
    var choice := traffic_rng.randi_range(0, 9)
    if choice <= 1:
        travel_direction = Vector3(-travel_direction.z, 0.0, travel_direction.x)
    elif choice <= 3:
        travel_direction = Vector3(travel_direction.z, 0.0, -travel_direction.x)
    intersection_cooldown = 2.8
