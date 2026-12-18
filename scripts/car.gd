extends CharacterBody3D

# Vehicle handling is configured per vehicle profile by main.gd.
var current_speed := 0.0
var health := 100.0
var nitro := 100.0
var fuel := 100.0
var hit_cooldown := 0.0
var steering_visual := 0.0
var max_speed_bonus := 0.0
var acceleration_bonus := 0.0
var wheel_nodes: Array[Node3D] = []
var wheel_base_yaws: Array[float] = []
var wheel_base_positions: Array[Vector3] = []
var wheel_base_rotations: Array[Vector3] = []
var wheel_suspension_offsets: Array[float] = []
var suspension_query_timer := 0.0
var suspension_clock := 0.0
var vehicle_visual: Node3D
var visual_roll := 0.0
var visual_pitch := 0.0
var damage_level := 0
var smoke_particles: CPUParticles3D
var handling_profile := "sport"
var engine_health := 100.0
var wheel_health := [100.0, 100.0, 100.0, 100.0]
var airborne := false
var air_time := 0.0
var last_ground_height := 0.0
var drift_amount := 0.0
var rollover_timer := 0.0
var rollover_direction := 1.0
var detachable_panels: Dictionary = {}
var detached_parts: Dictionary = {}
var jump_cooldown := 0.0
var nitro_exhaust: Array[CPUParticles3D] = []
var drift_particles: Array[CPUParticles3D] = []

const WORLD_HALF := 200.0
const WORLD_SIZE := 400.0
const PROFILES := {
    "sport": {"max": 43.0, "boost": 53.0, "accel": 22.0, "brake": 38.0, "turn": 1.82, "grip": 9.0, "mass": 1.0},
    "muscle": {"max": 39.0, "boost": 49.0, "accel": 25.0, "brake": 34.0, "turn": 1.48, "grip": 7.0, "mass": 1.18},
    "offroad": {"max": 35.0, "boost": 44.0, "accel": 17.0, "brake": 31.0, "turn": 1.62, "grip": 10.5, "mass": 1.12},
    "van": {"max": 31.0, "boost": 38.0, "accel": 13.0, "brake": 27.0, "turn": 1.22, "grip": 6.2, "mass": 1.45},
    "heavy": {"max": 28.0, "boost": 34.0, "accel": 11.0, "brake": 25.0, "turn": 1.05, "grip": 5.8, "mass": 1.8}
}

func _ready() -> void:
    _refresh_vehicle_visual()
    _create_damage_panels()
    smoke_particles = CPUParticles3D.new()
    smoke_particles.name = "DamageSmoke"
    smoke_particles.position = Vector3(0.0, 1.05, 1.35)
    smoke_particles.amount = 24
    smoke_particles.lifetime = 1.25
    smoke_particles.emitting = false
    # CPUParticles3D exposes simulation properties directly; it does not
    # accept a ParticleProcessMaterial (that resource belongs to GPUParticles3D).
    smoke_particles.direction = Vector3(0.0, 1.0, 0.0)
    smoke_particles.spread = 32.0
    smoke_particles.initial_velocity_min = 0.7
    smoke_particles.initial_velocity_max = 2.0
    smoke_particles.gravity = Vector3(0.0, 1.1, 0.0)
    smoke_particles.scale_amount_min = 0.12
    smoke_particles.scale_amount_max = 0.3
    smoke_particles.color = Color(0.19, 0.2, 0.21, 0.58)
    var smoke_mesh := SphereMesh.new()
    smoke_mesh.radius = 0.16
    smoke_mesh.height = 0.32
    smoke_mesh.radial_segments = 6
    smoke_mesh.rings = 3
    smoke_particles.mesh = smoke_mesh
    add_child(smoke_particles)

func enable_player_effects() -> void:
    # Lightweight CPU particles are reserved for the player vehicle only.
    # This keeps traffic and parked cars inexpensive on low-end Android phones.
    for side in [-1.0, 1.0]:
        var exhaust := CPUParticles3D.new()
        exhaust.name = "NitroExhaust_%s" % str(side)
        exhaust.position = Vector3(side * 0.38, 0.42, 2.18)
        exhaust.amount = 10
        exhaust.lifetime = 0.22
        exhaust.emitting = false
        exhaust.direction = Vector3(0.0, 0.0, 1.0)
        exhaust.spread = 9.0
        exhaust.initial_velocity_min = 2.0
        exhaust.initial_velocity_max = 4.2
        exhaust.gravity = Vector3.ZERO
        exhaust.scale_amount_min = 0.10
        exhaust.scale_amount_max = 0.22
        exhaust.color = Color(1.0, 0.48, 0.12, 0.92)
        var flame_mesh := SphereMesh.new()
        flame_mesh.radius = 0.12
        flame_mesh.height = 0.24
        flame_mesh.radial_segments = 6
        flame_mesh.rings = 3
        exhaust.mesh = flame_mesh
        add_child(exhaust)
        nitro_exhaust.append(exhaust)

        var tire_smoke := CPUParticles3D.new()
        tire_smoke.name = "DriftSmoke_%s" % str(side)
        tire_smoke.position = Vector3(side * 0.78, 0.24, 1.48)
        tire_smoke.amount = 8
        tire_smoke.lifetime = 0.38
        tire_smoke.emitting = false
        tire_smoke.direction = Vector3(0.0, 1.0, 0.0)
        tire_smoke.spread = 24.0
        tire_smoke.initial_velocity_min = 0.25
        tire_smoke.initial_velocity_max = 0.9
        tire_smoke.gravity = Vector3(0.0, 0.35, 0.0)
        tire_smoke.scale_amount_min = 0.08
        tire_smoke.scale_amount_max = 0.2
        tire_smoke.color = Color(0.42, 0.45, 0.49, 0.42)
        var smoke_mesh := SphereMesh.new()
        smoke_mesh.radius = 0.13
        smoke_mesh.height = 0.26
        smoke_mesh.radial_segments = 6
        smoke_mesh.rings = 3
        tire_smoke.mesh = smoke_mesh
        add_child(tire_smoke)
        drift_particles.append(tire_smoke)


func _refresh_vehicle_visual() -> void:
    vehicle_visual = get_node_or_null("VehicleVisual") as Node3D
    wheel_nodes.clear()
    wheel_base_yaws.clear()
    wheel_base_positions.clear()
    wheel_base_rotations.clear()
    wheel_suspension_offsets.clear()
    for wheel_name in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
        var wheel := find_child(wheel_name, true, false) as Node3D
        if wheel != null:
            wheel_nodes.append(wheel)
            wheel_base_yaws.append(wheel.rotation.y)
            wheel_base_positions.append(wheel.position)
            wheel_base_rotations.append(wheel.rotation)
            wheel_suspension_offsets.append(0.0)

func _physics_process(delta: float) -> void:
    hit_cooldown = maxf(0.0, hit_cooldown - delta)
    jump_cooldown = maxf(0.0, jump_cooldown - delta)
    var spec: Dictionary = PROFILES.get(handling_profile, PROFILES["sport"])
    var throttle := Input.get_action_strength("accelerate")
    var braking := Input.get_action_strength("brake")
    var steer := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
    var boost := Input.get_action_strength("nitro") > 0.1 and nitro > 0.0 and current_speed > 5.0
    if throttle > 0.05 or boost:
        fuel = maxf(0.0, fuel - delta * (0.12 + absf(current_speed) * 0.0025))
    if fuel <= 0.0:
        throttle = 0.0
        boost = false
    var handbrake := Input.get_action_strength("handbrake") > 0.1
    if Input.is_action_just_pressed("jump") and is_on_floor() and jump_cooldown <= 0.0:
        velocity.y = 11.5 if handling_profile != "heavy" else 8.5
        jump_cooldown = 0.65
    var engine_factor := lerpf(0.42, 1.0, clampf(engine_health / 100.0, 0.0, 1.0))
    var max_speed := float(spec["max"]) * engine_factor + max_speed_bonus
    var accel := float(spec["accel"]) * engine_factor + acceleration_bonus
    var brake_force := float(spec["brake"]) * (0.55 + 0.45 * minf(wheel_health[0], wheel_health[1]) / 100.0)
    if boost:
        nitro = maxf(0.0, nitro - 28.0 * delta)
        current_speed = move_toward(current_speed, float(spec["boost"]) * engine_factor + max_speed_bonus, accel * 1.4 * delta)
    else:
        nitro = minf(100.0, nitro + 7.5 * delta)
        if throttle > 0.0:
            current_speed = move_toward(current_speed, max_speed, accel * throttle * delta)
        elif braking > 0.0:
            if current_speed > 1.0:
                current_speed = move_toward(current_speed, 0.0, brake_force * braking * delta)
            else:
                current_speed = move_toward(current_speed, -9.0, accel * 0.65 * braking * delta)
        else:
            current_speed = move_toward(current_speed, 0.0, 2.8 * delta)

    var speed_ratio := clampf(absf(current_speed) / maxf(float(spec["max"]), 1.0), 0.0, 1.0)
    var wheel_factor := clampf(minf(float(wheel_health[0]), float(wheel_health[1])) / 100.0, 0.35, 1.0)
    var turn_power := float(spec["turn"]) * (0.28 + speed_ratio * 0.82) * wheel_factor
    var steering_direction := -1.0 if current_speed < -0.5 else 1.0
    if handbrake:
        turn_power *= 1.45
        current_speed = move_toward(current_speed, current_speed * 0.84, 4.0 * delta)
    rotation.y -= steer * turn_power * delta * steering_direction
    steering_visual = lerpf(steering_visual, steer, delta * 8.0)
    var lateral_target := steer * absf(current_speed) * (0.11 if not handbrake else 0.48)
    var grip := float(spec["grip"]) * (0.45 if handbrake else 1.0) * wheel_factor
    var forward := -global_transform.basis.z
    var right := global_transform.basis.x
    var lateral_speed := velocity.dot(right)
    lateral_speed = move_toward(lateral_speed, lateral_target, grip * delta * maxf(absf(current_speed), 4.0))
    drift_amount = lerpf(drift_amount, clampf(absf(lateral_speed) / 12.0, 0.0, 1.0), delta * 5.0)
    for exhaust in nitro_exhaust:
        if is_instance_valid(exhaust):
            exhaust.emitting = boost
    for tire_smoke in drift_particles:
        if is_instance_valid(tire_smoke):
            tire_smoke.emitting = handbrake and absf(current_speed) > 8.0
    rollover_timer = maxf(0.0, rollover_timer - delta)
    var normal_roll := -steer * speed_ratio * 0.09 - signf(lateral_speed) * drift_amount * 0.035
    if rollover_timer > 0.0:
        visual_roll = lerp_angle(visual_roll, rollover_direction * PI * 0.82, delta * 3.2)
        current_speed = move_toward(current_speed, 0.0, 12.0 * delta)
    else:
        visual_roll = lerpf(visual_roll, normal_roll, delta * 4.5)
    visual_pitch = lerpf(visual_pitch, -throttle * 0.025 + braking * 0.035, delta * 3.5)
    if is_instance_valid(vehicle_visual):
        vehicle_visual.rotation.z = visual_roll
        vehicle_visual.rotation.x = visual_pitch
    suspension_clock += delta
    suspension_query_timer -= delta
    for i in range(wheel_nodes.size()):
        var wheel := wheel_nodes[i]
        if not is_instance_valid(wheel):
            continue
        wheel.rotate_x(-current_speed * delta / 0.37)
        if i < 2 and i < wheel_base_yaws.size():
            wheel.rotation.y = wheel_base_yaws[i] + steering_visual * 0.42
        if i < wheel_base_positions.size():
            var condition := clampf(float(wheel_health[i]) / 100.0, 0.0, 1.0)
            var damaged_wobble := (1.0 - condition) * 0.12 * sin(suspension_clock * 18.0 + float(i))
            if i < wheel_base_rotations.size():
                wheel.rotation.z = wheel_base_rotations[i].z + damaged_wobble
            wheel.position.y = wheel_base_positions[i].y + wheel_suspension_offsets[i]

    velocity.x = forward.x * current_speed + right.x * lateral_speed
    velocity.z = forward.z * current_speed + right.z * lateral_speed
    velocity.y -= 24.0 * delta
    var before_y := global_position.y
    move_and_slide()
    airborne = not is_on_floor()
    if is_on_floor():
        var landing_speed := absf(velocity.y)
        if air_time > 0.22 and landing_speed > 8.0:
            health = maxf(0.0, health - landing_speed * 0.75)
            engine_health = maxf(0.0, engine_health - landing_speed * 0.25)
            damage_level = mini(4, damage_level + 1)
            _update_damage_visual()
        air_time = 0.0
        velocity.y = -0.5
        last_ground_height = global_position.y
    else:
        air_time += delta
    _wrap_world_position()
    _update_independent_suspension(delta)

    var hit_wall := false
    var impact_speed := 0.0
    var impact_point := global_position
    var impact_normal := Vector3.UP
    for i in range(get_slide_collision_count()):
        var collision := get_slide_collision(i)
        if absf(collision.get_normal().y) < 0.55:
            hit_wall = true
            if absf(current_speed) > impact_speed:
                impact_point = collision.get_position()
                impact_normal = collision.get_normal()
            impact_speed = maxf(impact_speed, absf(current_speed))
            var side_impact := absf(collision.get_normal().dot(right))
            if side_impact > 0.62 and absf(current_speed) > 17.0 and rollover_timer <= 0.0:
                rollover_timer = 1.65
                rollover_direction = signf(collision.get_normal().dot(right))
                health = maxf(0.0, health - 12.0)
                damage_level = mini(4, damage_level + 1)
    if hit_wall and impact_speed > 6.0 and hit_cooldown <= 0.0:
        var impact := impact_speed
        current_speed *= 0.52
        var damage := clampf((impact - 4.0) * 0.58 / float(spec["mass"]), 5.0, 28.0)
        health = maxf(0.0, health - damage)
        engine_health = maxf(0.0, engine_health - damage * 0.35)
        var local_impact := to_local(impact_point)
        var front_impact := local_impact.z < 0.0
        var left_impact := local_impact.x < 0.0
        var damaged_wheel := 0 if front_impact and left_impact else 1 if front_impact else 2 if left_impact else 3
        wheel_health[damaged_wheel] = maxf(0.0, float(wheel_health[damaged_wheel]) - damage * 2.4)
        _detach_impact_panel(impact_point)
        _spawn_impact_sparks(impact_point, impact_normal)
        hit_cooldown = 0.72
        damage_level = mini(4, damage_level + 1)
        _update_damage_visual()


func _update_independent_suspension(delta: float) -> void:
    if wheel_nodes.is_empty() or not is_inside_tree():
        return
    var query_now := suspension_query_timer <= 0.0
    if query_now:
        suspension_query_timer = 0.035 if OS.has_feature("mobile") else 0.02
    var space := get_world_3d().direct_space_state
    for i in range(mini(wheel_nodes.size(), wheel_base_positions.size())):
        var wheel := wheel_nodes[i]
        if not is_instance_valid(wheel):
            continue
        var target_offset := 0.0
        if query_now and is_on_floor():
            var ray_start := wheel.global_position + Vector3.UP * 0.32
            var ray_end := ray_start - Vector3.UP * 0.88
            var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end)
            query.exclude = [get_rid()]
            query.collide_with_areas = false
            var hit := space.intersect_ray(query)
            if not hit.is_empty():
                var desired_center_y: float = hit.position.y + 0.37
                target_offset = clampf(desired_center_y - wheel.global_position.y, -0.24, 0.20)
        wheel_suspension_offsets[i] = move_toward(wheel_suspension_offsets[i], target_offset, delta * (5.5 if target_offset < wheel_suspension_offsets[i] else 3.8))
        wheel.position.y = wheel_base_positions[i].y + wheel_suspension_offsets[i]

func _update_damage_visual() -> void:
    if is_instance_valid(vehicle_visual):
        vehicle_visual.scale = Vector3(1.0 - float(damage_level) * 0.025, 1.0 - float(damage_level) * 0.018, 1.0)
    for i in range(mini(wheel_nodes.size(), 4)):
        var wheel := wheel_nodes[i]
        if is_instance_valid(wheel):
            var condition := clampf(float(wheel_health[i]) / 100.0, 0.3, 1.0)
            wheel.scale = Vector3(1.0, condition, 1.0)
    if is_instance_valid(smoke_particles):
        smoke_particles.emitting = health < 35.0 or engine_health < 28.0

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
        for node in get_tree().get_nodes_in_group("player_camera_follow"):
            if node.has_method("snap_to_target"):
                node.snap_to_target()



func _create_damage_panels() -> void:
    var specs := {
        "front": [Vector3(0.0,0.48,-2.36), Vector3(1.7,0.28,0.16)],
        "rear": [Vector3(0.0,0.48,2.36), Vector3(1.7,0.28,0.16)],
        "left": [Vector3(-1.04,0.62,0.0), Vector3(0.14,0.3,1.35)],
        "right": [Vector3(1.04,0.62,0.0), Vector3(0.14,0.3,1.35)]
    }
    for key in specs:
        var spec: Array = specs[key]
        var panel := MeshInstance3D.new()
        panel.name = "DamagePanel_" + key
        var mesh := BoxMesh.new()
        mesh.size = spec[1]
        panel.mesh = mesh
        panel.position = spec[0]
        var material := StandardMaterial3D.new()
        material.albedo_color = Color(0.025,0.28,0.9)
        material.metallic = 0.45
        material.roughness = 0.42
        panel.material_override = material
        add_child(panel)
        detachable_panels[key] = panel
        detached_parts[key] = false

func _detach_impact_panel(world_impact_point: Vector3) -> void:
    # Select the body panel closest to the actual collision point, rather
    # than guessing from the car's current travel direction.
    var local_impact := to_local(world_impact_point)
    var key := "front"
    if absf(local_impact.z) > absf(local_impact.x):
        key = "rear" if local_impact.z > 0.0 else "front"
    else:
        key = "right" if local_impact.x > 0.0 else "left"
    if bool(detached_parts.get(key, false)):
        for candidate in ["front","rear","left","right"]:
            if not bool(detached_parts.get(candidate, false)):
                key = candidate
                break
    if bool(detached_parts.get(key, false)):
        return
    var panel := detachable_panels.get(key) as MeshInstance3D
    if not is_instance_valid(panel):
        return
    var piece := RigidBody3D.new()
    piece.name = "Detached_" + key
    piece.mass = 2.2
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = (panel.mesh as BoxMesh).size
    collision.shape = shape
    piece.add_child(collision)
    var visual := MeshInstance3D.new()
    visual.mesh = panel.mesh
    visual.material_override = panel.material_override
    piece.add_child(visual)
    get_parent().add_child(piece)
    piece.global_transform = panel.global_transform
    var impulse_dir := (global_transform.basis.x * randf_range(-0.7,0.7) + global_transform.basis.y * 0.8 - global_transform.basis.z * randf_range(0.4,1.0)).normalized()
    piece.apply_central_impulse(impulse_dir * randf_range(3.0,7.0) + velocity * 0.22)
    piece.apply_torque_impulse(Vector3(randf_range(-2.0,2.0),randf_range(-2.0,2.0),randf_range(-2.0,2.0)))
    var cleanup := Timer.new()
    cleanup.one_shot = true
    cleanup.wait_time = 9.0
    cleanup.timeout.connect(piece.queue_free)
    piece.add_child(cleanup)
    cleanup.start()
    panel.visible = false
    detached_parts[key] = true

func _spawn_impact_sparks(point: Vector3, normal: Vector3) -> void:
    var sparks := CPUParticles3D.new()
    sparks.name = "ImpactSparks"
    sparks.position = point
    sparks.amount = 18
    sparks.lifetime = 0.32
    sparks.one_shot = true
    sparks.explosiveness = 1.0
    sparks.emitting = true
    sparks.direction = normal.normalized()
    sparks.spread = 58.0
    sparks.initial_velocity_min = 2.0
    sparks.initial_velocity_max = 6.5
    sparks.gravity = Vector3(0.0, -5.0, 0.0)
    sparks.scale_amount_min = 0.035
    sparks.scale_amount_max = 0.085
    sparks.color = Color(1.0, 0.62, 0.18, 1.0)
    var spark_mesh := SphereMesh.new()
    spark_mesh.radius = 0.055
    spark_mesh.height = 0.11
    spark_mesh.radial_segments = 5
    spark_mesh.rings = 2
    sparks.mesh = spark_mesh
    get_tree().current_scene.add_child(sparks)
    var cleanup := Timer.new()
    cleanup.one_shot = true
    cleanup.wait_time = 0.75
    cleanup.timeout.connect(sparks.queue_free)
    sparks.add_child(cleanup)
    cleanup.start()
