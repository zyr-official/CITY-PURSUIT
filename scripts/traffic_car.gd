extends CharacterBody3D

@export var cruise_speed := 10.0

func _physics_process(delta: float) -> void:
    velocity = -global_transform.basis.z * cruise_speed
    velocity.y = 0.0
    move_and_slide()
    if global_position.z < -1088.0:
        global_position.z = 88.0
