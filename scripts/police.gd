extends CharacterBody3D

var target: Node3D
var chase_speed := 29.0
var steering_rate := 3.4
var path_timer := 0.0
var path_points: Array[Vector2] = []
var path_index := 0
static var shared_nav: AStarGrid2D
var nav: AStarGrid2D
var nav_ready := false
var red_light: OmniLight3D
var blue_light: OmniLight3D
var siren_clock := 0.0
var siren_audio: AudioStreamPlayer3D
var police_wheels: Array[Node3D] = []
var police_wheel_base_yaws: Array[float] = []
var police_steering_visual := 0.0
var obstacle_timer := 0.0
var obstacle_factor := 1.0
var siren_phase := 0.0
var siren_sample_rate := 22050.0
var pursuit_mode := "interceptor"
var tactical_timer := 0.0
var flank_sign := 1.0
const WORLD_HALF := 200.0
const WORLD_SIZE := 400.0

func _ready() -> void:
    if shared_nav == null:
        shared_nav = AStarGrid2D.new()
        shared_nav.region = Rect2i(0,0,81,81)
        shared_nav.cell_size = Vector2(5,5)
        shared_nav.offset = Vector2(-200,-200)
        shared_nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
        shared_nav.update()
        for x in range(81):
            for z in range(81):
                var wx := float(x)*5.0-200.0
                var wz := float(z)*5.0-200.0
                var dx := absf(wx-roundf(wx/40.0)*40.0)
                var dz := absf(wz-roundf(wz/40.0)*40.0)
                if dx>6.0 and dz>6.0:
                    shared_nav.set_point_solid(Vector2i(x,z),true)
    nav=shared_nav
    nav_ready=true
    flank_sign=-1.0 if randi()%2==0 else 1.0
    for wheel_name in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
        var wheel := find_child(wheel_name, true, false) as Node3D
        if wheel != null:
            police_wheels.append(wheel)
            police_wheel_base_yaws.append(wheel.rotation.y)
    red_light=_make_beacon(Vector3(-0.42,1.8,0.0),Color(1.0,0.025,0.01))
    blue_light=_make_beacon(Vector3(0.42,1.8,0.0),Color(0.02,0.2,1.0))
    siren_audio=AudioStreamPlayer3D.new()
    siren_audio.name="PoliceSirenAudio"
    var siren_stream:=AudioStreamGenerator.new()
    siren_stream.mix_rate=siren_sample_rate
    siren_stream.buffer_length=0.18
    siren_audio.stream=siren_stream
    siren_audio.volume_db=-10.0
    siren_audio.max_distance=105.0
    siren_audio.unit_size=9.0
    add_child(siren_audio)
    siren_audio.play()

func _physics_process(delta: float) -> void:
    siren_clock += delta
    if is_instance_valid(red_light): red_light.light_energy = 2.8 if fmod(siren_clock,0.5) < 0.25 else 0.12
    if is_instance_valid(blue_light): blue_light.light_energy = 2.8 if fmod(siren_clock,0.5) >= 0.25 else 0.12
    _fill_siren_audio()
    if not nav_ready or not is_instance_valid(target):
        return
    tactical_timer -= delta
    if tactical_timer <= 0.0:
        tactical_timer = 3.2
        flank_sign *= -1.0 if randf() < 0.24 else 1.0
    var target_image := _nearest_target_image(target.global_position, global_position)
    var target_forward := -target.global_transform.basis.z
    var target_right := target.global_transform.basis.x
    var tactical_offset := Vector3.ZERO
    if pursuit_mode == "flanker":
        tactical_offset = target_right * flank_sign * 7.5 - target_forward * 5.0
    elif pursuit_mode == "blocker":
        tactical_offset = -target_forward * 12.0
    var goal := target_image + tactical_offset
    path_timer -= delta
    if path_timer <= 0.0:
        _refresh_path_to(goal)
        path_timer = 0.65
    var destination := goal
    if path_index < path_points.size():
        var p := path_points[path_index]
        destination = Vector3(p.x, global_position.y, p.y)
        if Vector2(global_position.x, global_position.z).distance_to(p) < 6.0:
            path_index += 1
    var to_goal := destination - global_position
    to_goal.y = 0.0
    if to_goal.length() < 0.2:
        return
    var desired := atan2(-to_goal.x, -to_goal.z)
    rotation.y = lerp_angle(rotation.y, desired, clampf(delta * steering_rate, 0.0, 1.0))
    var heading_error := wrapf(desired - rotation.y, -PI, PI)
    police_steering_visual = lerpf(police_steering_visual, clampf(heading_error * 1.8, -0.48, 0.48), delta * 7.0)
    obstacle_timer -= delta
    if obstacle_timer <= 0.0:
        obstacle_timer = 0.18
        var ray_start := global_position + Vector3.UP * 0.7
        var ray_end := ray_start - global_transform.basis.z * 8.5
        var obstacle_query := PhysicsRayQueryParameters3D.create(ray_start, ray_end)
        obstacle_query.exclude = [get_rid()]
        obstacle_query.collide_with_areas = false
        var obstacle_hit := get_world_3d().direct_space_state.intersect_ray(obstacle_query)
        obstacle_factor = 1.0
        if not obstacle_hit.is_empty():
            var obstacle_distance := ray_start.distance_to(obstacle_hit.position)
            obstacle_factor = clampf((obstacle_distance - 2.0) / 6.5, 0.22, 1.0)
    var gap := _wrapped_distance(global_position, target.global_position)
    var tactical_bonus := 4.0 if pursuit_mode == "interceptor" else 0.0
    var speed := clampf(chase_speed + gap * 0.035 + tactical_bonus, 23.0, 42.0) * obstacle_factor
    velocity = -global_transform.basis.z * speed
    for i in range(police_wheels.size()):
        var wheel := police_wheels[i]
        if is_instance_valid(wheel):
            wheel.rotate_x(-speed * delta / 0.37)
            if i < 2 and i < police_wheel_base_yaws.size():
                wheel.rotation.y = police_wheel_base_yaws[i] + police_steering_visual
    velocity.y -= 20.0 * delta
    move_and_slide()
    if is_on_floor():
        velocity.y = -0.5
    if _wrap_own_position():
        path_timer = 0.0

func _wrapped_distance(a: Vector3, b: Vector3) -> float:
    var dx := absf(a.x - b.x)
    var dz := absf(a.z - b.z)
    dx = minf(dx, WORLD_SIZE - minf(dx, WORLD_SIZE))
    dz = minf(dz, WORLD_SIZE - minf(dz, WORLD_SIZE))
    return Vector2(dx, dz).length()

func _make_beacon(local_pos: Vector3, tint: Color) -> OmniLight3D:
    var light := OmniLight3D.new()
    light.position = local_pos
    light.light_color = tint
    light.light_energy = 2.8
    light.omni_range = 8.0
    light.shadow_enabled = false
    add_child(light)
    return light

func _refresh_path() -> void:
    if is_instance_valid(target):
        _refresh_path_to(_nearest_target_image(target.global_position, global_position))

func _refresh_path_to(goal: Vector3) -> void:
    if not nav_ready:
        return
    if absf(goal.x) > WORLD_HALF or absf(goal.z) > WORLD_HALF:
        path_points.clear()
        path_index = 0
        return
    var start := _nearest_road_id(global_position)
    var finish := _nearest_road_id(goal)
    var ids := nav.get_id_path(start, finish)
    path_points.clear()
    path_index = 0
    for id in ids:
        path_points.append(Vector2(float(id.x) * 5.0 - 200.0, float(id.y) * 5.0 - 200.0))

func _nearest_road_id(pos: Vector3) -> Vector2i:
    var x := clampi(roundi((pos.x+200.0)/5.0),0,80)
    var z := clampi(roundi((pos.z+200.0)/5.0),0,80)
    var wx := float(x)*5.0-200.0
    var wz := float(z)*5.0-200.0
    var road_x := roundf(wx/40.0)*40.0
    var road_z := roundf(wz/40.0)*40.0
    if absf(wx-road_x)>6.0:
        x=clampi(roundi((road_x+200.0)/5.0),0,80)
    if absf(wz-road_z)>6.0:
        z=clampi(roundi((road_z+200.0)/5.0),0,80)
    return Vector2i(x,z)


func _nearest_target_image(target_pos: Vector3, from_pos: Vector3) -> Vector3:
    var result := target_pos
    var dx := result.x - from_pos.x
    var dz := result.z - from_pos.z
    if dx > WORLD_HALF: result.x -= WORLD_SIZE
    elif dx < -WORLD_HALF: result.x += WORLD_SIZE
    if dz > WORLD_HALF: result.z -= WORLD_SIZE
    elif dz < -WORLD_HALF: result.z += WORLD_SIZE
    return result

func _wrap_own_position() -> bool:
    var p := global_position
    var changed := false
    if p.x >= WORLD_HALF:
        p.x -= WORLD_SIZE
        changed = true
    elif p.x < -WORLD_HALF:
        p.x += WORLD_SIZE
        changed = true
    if p.z >= WORLD_HALF:
        p.z -= WORLD_SIZE
        changed = true
    elif p.z < -WORLD_HALF:
        p.z += WORLD_SIZE
        changed = true
    if changed: global_position = p
    return changed

func _fill_siren_audio() -> void:
    if not is_instance_valid(siren_audio) or not siren_audio.playing:
        return
    var playback := siren_audio.get_stream_playback() as AudioStreamGeneratorPlayback
    if playback == null:
        return
    for _i in range(playback.get_frames_available()):
        var sweep := 0.5 + 0.5 * sin(siren_clock * 3.2)
        var frequency := 640.0 + sweep * 430.0
        siren_phase = fposmod(siren_phase + TAU * frequency / siren_sample_rate, TAU)
        var tone := sin(siren_phase) * 0.065
        playback.push_frame(Vector2(tone, tone))
