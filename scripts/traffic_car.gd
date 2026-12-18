extends CharacterBody3D

@export var cruise_speed := 11.0
var travel_direction := Vector3(0, 0, -1)
var wheel_nodes: Array[Node3D] = []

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
    velocity = travel_direction.normalized() * cruise_speed
    velocity.y = -0.5
    move_and_slide()
    for wheel in wheel_nodes:
        wheel.rotate_x(-cruise_speed * delta / 0.37)
    if global_position.x > 255.0: global_position.x = -255.0
    if global_position.x < -255.0: global_position.x = 255.0
    if global_position.z > 255.0: global_position.z = -255.0
    if global_position.z < -255.0: global_position.z = 255.0

func _face_direction() -> void:
    if travel_direction.length_squared() > 0.5:
        look_at(global_position + travel_direction, Vector3.UP)
