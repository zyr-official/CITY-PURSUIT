extends CharacterBody3D

@export var cruise_speed := 11.0
var travel_direction := Vector3(0, 0, -1)

func _ready() -> void:
    _face_direction()

func _physics_process(delta: float) -> void:
    if travel_direction.length_squared() < 0.5:
        travel_direction = Vector3(0, 0, -1)
    look_at(global_position + travel_direction, Vector3.UP)
    velocity = travel_direction.normalized() * cruise_speed
    velocity.y = -0.5
    move_and_slide()
    if global_position.x > 255.0: global_position.x = -255.0
    if global_position.x < -255.0: global_position.x = 255.0
    if global_position.z > 255.0: global_position.z = -255.0
    if global_position.z < -255.0: global_position.z = 255.0

func _face_direction() -> void:
    if travel_direction.length_squared() > 0.5:
        look_at(global_position + travel_direction, Vector3.UP)
