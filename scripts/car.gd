extends CharacterBody3D

var current_speed := 0.0
var health := 100.0
var nitro := 100.0
var hit_cooldown := 0.0
var steering_visual := 0.0
var max_speed_bonus := 0.0
var acceleration_bonus := 0.0
var wheel_nodes: Array[Node3D] = []
var vehicle_visual: Node3D
var visual_roll := 0.0
var visual_pitch := 0.0
var damage_level := 0
var smoke_particles: CPUParticles3D

const MAX_SPEED := 39.0
const BOOST_SPEED := 49.0
const ACCEL := 19.0
const BRAKE := 34.0
const TURN := 1.9
const GRIP := 7.5
const WORLD_HALF := 280.0
const WORLD_SIZE := 560.0

func _ready() -> void:
    _refresh_vehicle_visual()
    smoke_particles = CPUParticles3D.new()
    smoke_particles.name = "DamageSmoke"
    smoke_particles.position = Vector3(0.0, 1.05, 1.35)
    smoke_particles.amount = 24
    smoke_particles.lifetime = 1.25
    smoke_particles.emitting = false
    var smoke_process := ParticleProcessMaterial.new()
    smoke_process.direction = Vector3(0.0, 1.0, 0.0)
    smoke_process.spread = 32.0
    smoke_process.initial_velocity_min = 0.7
    smoke_process.initial_velocity_max = 2.0
    smoke_process.gravity = Vector3(0.0, 1.1, 0.0)
    smoke_process.scale_min = 0.12
    smoke_process.scale_max = 0.3
    smoke_process.color = Color(0.19, 0.2, 0.21, 0.58)
    smoke_particles.process_material = smoke_process
    var smoke_mesh := SphereMesh.new()
    smoke_mesh.radius = 0.16
    smoke_mesh.height = 0.32
    smoke_mesh.radial_segments = 6
    smoke_mesh.rings = 3
    smoke_particles.draw_pass_1 = smoke_mesh
    add_child(smoke_particles)

func _refresh_vehicle_visual() -> void:
    vehicle_visual = get_node_or_null("VehicleVisual") as Node3D
    wheel_nodes.clear()
    for wheel_name in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
        var wheel := find_child(wheel_name, true, false) as Node3D
        if wheel != null:
            wheel_nodes.append(wheel)


func _physics_process(delta: float) -> void:
    hit_cooldown = maxf(0.0, hit_cooldown - delta)
    var throttle := Input.get_action_strength("accelerate")
    var braking := Input.get_action_strength("brake")
    var steer := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
    var boost := Input.get_action_strength("nitro") > 0.1 and nitro > 0.0 and current_speed > 5.0
    var handbrake := Input.get_action_strength("handbrake") > 0.1

    if boost:
        nitro = maxf(0.0, nitro - 28.0 * delta)
        current_speed = move_toward(current_speed, BOOST_SPEED + max_speed_bonus, (ACCEL + acceleration_bonus) * 1.45 * delta)
    else:
        nitro = minf(100.0, nitro + 7.5 * delta)
        if throttle > 0.0:
            current_speed = move_toward(current_speed, MAX_SPEED + max_speed_bonus, (ACCEL + acceleration_bonus) * throttle * delta)
        elif braking > 0.0:
            if current_speed > 1.0:
                current_speed = move_toward(current_speed, 0.0, BRAKE * braking * delta)
            else:
                current_speed = move_toward(current_speed, -11.0, 12.0 * braking * delta)
        else:
            current_speed = move_toward(current_speed, 0.0, 3.2 * delta)

    var speed_factor := clampf(absf(current_speed) / 9.0, 0.0, 1.0)
    var turn_power := TURN * (0.25 + speed_factor * 0.95)
    if handbrake:
        turn_power *= 1.55
        current_speed = move_toward(current_speed, current_speed * 0.82, 5.0 * delta)
    # Steering reverses naturally while reversing, avoiding counter-intuitive
    # rearward turns at low speed.
    var steering_direction := -1.0 if current_speed < -0.5 else 1.0
    rotation.y -= steer * turn_power * delta * steering_direction
    steering_visual = lerpf(steering_visual, steer, delta * 8.0)
    visual_roll = lerpf(visual_roll, -steer * clampf(absf(current_speed) / 22.0,0.0,1.0) * 0.075, delta * 4.5)
    visual_pitch = lerpf(visual_pitch, -throttle * 0.018 + braking * 0.025, delta * 3.5)
    if is_instance_valid(vehicle_visual):
        vehicle_visual.rotation.z = visual_roll
        vehicle_visual.rotation.x = visual_pitch
    for wheel in wheel_nodes:
        wheel.rotate_x(-current_speed * delta / 0.37)

    var forward := -global_transform.basis.z
    var right := global_transform.basis.x
    var forward_speed := velocity.dot(forward)
    var lateral_speed := velocity.dot(right)
    var desired_lateral := steer * absf(current_speed) * (0.075 if not handbrake else 0.42)
    lateral_speed = move_toward(lateral_speed, desired_lateral, (GRIP if not handbrake else 1.15) * delta * maxf(absf(current_speed), 4.0))
    velocity = forward * current_speed + right * lateral_speed
    velocity.y = -0.5
    move_and_slide()
    _wrap_world_position()

    var hit_wall := false
    for i in range(get_slide_collision_count()):
        var collision := get_slide_collision(i)
        if absf(collision.get_normal().y) < 0.55:
            hit_wall = true
            break
    if hit_wall and current_speed > 6.0 and hit_cooldown <= 0.0:
        var impact := current_speed
        current_speed *= 0.55
        health = maxf(0.0, health - clampf(impact * 0.48, 8.0, 24.0))
        hit_cooldown = 0.75
        damage_level = mini(4, damage_level + 1)
        _update_damage_visual()


func _update_damage_visual() -> void:
    if is_instance_valid(vehicle_visual):
        vehicle_visual.scale = Vector3(1.0 - float(damage_level) * 0.025, 1.0 - float(damage_level) * 0.018, 1.0)
    if is_instance_valid(smoke_particles):
        smoke_particles.emitting = health < 35.0


func _wrap_world_position() -> void:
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
        # Keep the chase camera from interpolating across the entire map.
        for node in get_tree().get_nodes_in_group("player_camera_follow"):
            if node.has_method("snap_to_target"):
                node.snap_to_target()
