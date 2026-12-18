extends CharacterBody3D

var target: Node3D
var chase_speed := 29.0
var steering_rate := 3.4
var path_timer := 0.0
var path_points: Array[Vector2] = []
var path_index := 0
var nav := AStarGrid2D.new()
var nav_ready := false
var red_light: OmniLight3D
var blue_light: OmniLight3D
var siren_clock := 0.0
const WORLD_HALF := 280.0
const WORLD_SIZE := 560.0

func _ready() -> void:
    nav.region = Rect2i(0, 0, 113, 113)
    nav.cell_size = Vector2(5, 5)
    nav.offset = Vector2(-280, -280)
    nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
    nav.update()
    for x in range(113):
        for z in range(113):
            var wx := float(x) * 5.0 - 280.0
            var wz := float(z) * 5.0 - 280.0
            var dx := absf(wx - roundf(wx / 70.0) * 70.0)
            var dz := absf(wz - roundf(wz / 70.0) * 70.0)
            if dx > 10.0 and dz > 10.0:
                nav.set_point_solid(Vector2i(x, z), true)
    # The city is a torus: opposite edge road nodes are physically adjacent.
    # Connect only cells that are road nodes on both sides of each seam.
    for i in range(113):
        var edge_a := Vector2i(0, i)
        var edge_b := Vector2i(112, i)
        if not nav.is_point_solid(edge_a) and not nav.is_point_solid(edge_b):
            nav.connect_points(edge_a, edge_b, true)
        var edge_c := Vector2i(i, 0)
        var edge_d := Vector2i(i, 112)
        if not nav.is_point_solid(edge_c) and not nav.is_point_solid(edge_d):
            nav.connect_points(edge_c, edge_d, true)
    nav_ready = true
    red_light = _make_beacon(Vector3(-0.42,1.8,0.0), Color(1.0,0.025,0.01))
    blue_light = _make_beacon(Vector3(0.42,1.8,0.0), Color(0.02,0.2,1.0))

func _physics_process(delta: float) -> void:
    siren_clock += delta
    if is_instance_valid(red_light): red_light.light_energy = 2.8 if fmod(siren_clock,0.5) < 0.25 else 0.12
    if is_instance_valid(blue_light): blue_light.light_energy = 2.8 if fmod(siren_clock,0.5) >= 0.25 else 0.12
    if not nav_ready:
        _ready()
    if not is_instance_valid(target):
        return
    var chase_target := _nearest_target_image(target.global_position, global_position)
    path_timer -= delta
    if path_timer <= 0.0:
        _refresh_path()
        path_timer = 0.7
    var destination := chase_target
    if path_index < path_points.size():
        var p := path_points[path_index]
        destination = Vector3(p.x, global_position.y, p.y)
        if Vector2(global_position.x, global_position.z).distance_to(p) < 6.0:
            path_index += 1
    else:
        destination = target.global_position
    var to_goal := destination - global_position
    to_goal.y = 0.0
    if to_goal.length() < 0.2:
        return
    var desired := atan2(-to_goal.x, -to_goal.z)
    rotation.y = lerp_angle(rotation.y, desired, clampf(delta * steering_rate, 0.0, 1.0))
    var gap := _wrapped_distance(global_position, target.global_position)
    var speed := clampf(chase_speed + gap * 0.035, 27.0, 38.0)
    velocity = -global_transform.basis.z * speed
    velocity.y = -0.5
    move_and_slide()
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
    if not nav_ready:
        return
    var start := _nearest_road_id(global_position)
    var finish := _nearest_road_id(_nearest_target_image(target.global_position, global_position))
    var ids := nav.get_id_path(start, finish)
    path_points.clear()
    path_index = 0
    for id in ids:
        path_points.append(Vector2(float(id.x) * 5.0 - 280.0, float(id.y) * 5.0 - 280.0))

func _nearest_road_id(pos: Vector3) -> Vector2i:
    var x := clampi(roundi((pos.x + 280.0) / 5.0), 0, 112)
    var z := clampi(roundi((pos.z + 280.0) / 5.0), 0, 112)
    var wx := float(x) * 5.0 - 280.0
    var wz := float(z) * 5.0 - 280.0
    var dx := absf(wx - roundf(wx / 70.0) * 70.0)
    var dz := absf(wz - roundf(wz / 70.0) * 70.0)
    if dx > 8.0:
        x = clampi(roundi((roundf(wx / 70.0) * 70.0 + 280.0) / 5.0), 0, 112)
    if dz > 8.0:
        z = clampi(roundi((roundf(wz / 70.0) * 70.0 + 280.0) / 5.0), 0, 112)
    return Vector2i(x, z)


func _nearest_target_image(target_pos: Vector3, from_pos: Vector3) -> Vector3:
    var result := target_pos
    var dx := result.x - from_pos.x
    var dz := result.z - from_pos.z
    if dx > WORLD_HALF:
        result.x -= WORLD_SIZE
    elif dx < -WORLD_HALF:
        result.x += WORLD_SIZE
    if dz > WORLD_HALF:
        result.z -= WORLD_SIZE
    elif dz < -WORLD_HALF:
        result.z += WORLD_SIZE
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
    if changed:
        global_position = p
    return changed
