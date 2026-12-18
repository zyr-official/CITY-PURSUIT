extends Node3D
const BLOCK := 70.0
const RADIUS := 3
const ROAD := 17.0
const WORLD_SIZE := 560.0
var rng := RandomNumberGenerator.new()
var player
var police
var speed_label: Label
var police_label: Label
var info_label: Label
var health_label: Label
var nitro_label: Label
var fuel_label: Label
var overlay: ColorRect
var title_label: Label
var message_label: Label
var start_button: Button
var state := "ready"
var clock := 0.0
var objective_label: Label
var cash_label: Label
var service_label: Label
var service_cooldown := 0.0
var cash := 0
var mission_index := 0
var mission_points: Array[Vector3] = [Vector3(0,0,-70), Vector3(70,0,-70), Vector3(140,0,0), Vector3(70,0,140), Vector3(-70,0,140), Vector3(-140,0,0)]
var checkpoint_marker: MeshInstance3D
var progression: Node
var backup_police: Node3D
var special_police: Node3D
var police_helicopter: Node3D
var roadblock_cooldown := 0.0
var mission_titles: Array[String] = ["FIRST RUN","DOWNTOWN DELIVERY","POLICE ROADBLOCK","NIGHT SHIFT","HIGHWAY ESCAPE","FINAL GETAWAY"]
var sky_material: ProceduralSkyMaterial
var sun_light: DirectionalLight3D
var world_environment: WorldEnvironment
var graphics_high := true
var graphics_button: Button
var asphalt_material: ShaderMaterial
var static_world_body: StaticBody3D
var _box_mesh_cache: Dictionary = {}
var _box_material_cache: Dictionary = {}
var _box_shape_cache: Dictionary = {}
var day_clock := 0.0
var escape_timer := 0.0
var wanted_heat := 0.0
var run_started := false
var run_start_cash := 0
var run_distance := 0.0
var run_peak_speed := 0.0
var run_peak_wanted := 0
var run_checkpoints := 0
var run_collisions := 0
var last_run_position := Vector3.ZERO
var last_damage_level := 0
var fps_sample_time := 0.0
var fps_sample_total := 0.0
var fps_sample_frames := 0
var auto_quality := true
var garage_menu_button: Button
var quality_menu_button: Button

func _ready() -> void:
    rng.randomize()
    # One shared static body keeps hundreds of city collision shapes out of
    # hundreds of separate physics bodies on mobile devices.
    static_world_body = StaticBody3D.new()
    static_world_body.name = "WorldStaticCollision"
    add_child(static_world_body)
    _input_setup()
    _environment()
    await get_tree().process_frame
    _make_asphalt_material()
    _city()
    await get_tree().process_frame
    _street_details()
    await get_tree().process_frame
    _special_city_assets()
    _reference_city_props()
    await get_tree().process_frame
    _reference_city_environment()
    var advanced_world := Node3D.new()
    advanced_world.name = "AdvancedDistrictWorld"
    advanced_world.set_script(load("res://scripts/advanced_world.gd"))
    add_child(advanced_world)
    advanced_world.build(self)
    await get_tree().process_frame
    _apply_mobile_visibility_budget()
    _vehicles()
    _mission_setup()
    _camera()
    _hud()
    progression = Node.new()
    progression.set_script(load("res://scripts/progression.gd"))
    add_child(progression)
    progression.setup(self, player, get_node("HUD"))
    _menu()
    _pause_world(true)
    if OS.has_feature("mobile"):
        graphics_high = false
        _apply_graphics_quality()
    title_label.text = "CITY PURSUIT"
    message_label.text = "OPEN WORLD  •  HIGH-SPEED CHASES\nBuild your garage. Escape the patrol. Own the streets."
    start_button.text = "START CHASE"
    if is_instance_valid(garage_menu_button):
        garage_menu_button.text = "VEHICLE COLLECTION"
    overlay.visible = true


func _apply_mobile_visibility_budget() -> void:
    if not OS.has_feature("mobile"):
        return
    # Keep the road network and large building silhouettes visible, but stop
    # drawing tiny street clutter once it is outside the useful chase-camera range.
    var hidden_meshes := 0
    for node in find_children("*", "MeshInstance3D", true, false):
        var mesh_instance := node as MeshInstance3D
        if not is_instance_valid(mesh_instance) or mesh_instance.mesh == null:
            continue
        var bounds := mesh_instance.mesh.get_aabb()
        var largest_axis := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
        if largest_axis <= 12.0:
            mesh_instance.visibility_range_end = 145.0
            mesh_instance.visibility_range_end_margin = 10.0
            mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            hidden_meshes += 1
    print("Mobile visibility budget applied to ", hidden_meshes, " small meshes.")

func _process(delta: float) -> void:
    _quality_monitor(delta)
    if state != "playing": return
    clock += delta
    _day_night(delta)
    var current_pos: Vector3 = player.global_position
    var dx := absf(current_pos.x - last_run_position.x)
    var dz := absf(current_pos.z - last_run_position.z)
    dx = minf(dx, WORLD_SIZE - minf(dx, WORLD_SIZE))
    dz = minf(dz, WORLD_SIZE - minf(dz, WORLD_SIZE))
    run_distance += Vector2(dx, dz).length()
    last_run_position = current_pos
    run_peak_speed = maxf(run_peak_speed, absf(player.current_speed) * 3.6)
    if player.damage_level > last_damage_level:
        run_collisions += player.damage_level - last_damage_level
        last_damage_level = player.damage_level
    speed_label.text = "%03d KM/H" % int(player.current_speed * 3.6)
    health_label.text = "CAR %d%%" % int(player.health)
    nitro_label.text = "NITRO %d%%" % int(player.nitro)
    fuel_label.text = "FUEL %d%%" % int(player.fuel)
    _mission_tick()
    # Distance must respect the wrapped world seam, otherwise the HUD and
    # escape logic think a nearby police car is 560m away after a wrap.
    var d: float = _wrapped_distance(player.global_position, police.global_position)
    if d > 160.0:
        escape_timer += delta
        if escape_timer >= 8.0:
            police.target = null
    elif d < 125.0:
        escape_timer = 0.0
        police.target = player
    police_label.text = "POLICE %dm" % int(d)
    # Heat rises during close pursuit, especially at high speed, and fades
    # gradually after the player creates distance instead of instantly resetting.
    if d < 120.0:
        wanted_heat = minf(100.0, wanted_heat + delta * (0.9 + maxf(player.current_speed, 0.0) * 0.045))
    else:
        wanted_heat = maxf(0.0, wanted_heat - delta * 0.32)
    if player.health < 55.0 and d < 170.0:
        wanted_heat = minf(100.0, wanted_heat + delta * 0.25)
    var stars := 0
    if wanted_heat > 1.0 or d < 150.0: stars = 1
    if wanted_heat > 13.0 or d < 65.0: stars = 2
    if wanted_heat > 30.0 or d < 28.0: stars = 3
    if wanted_heat > 62.0: stars = 4
    run_peak_wanted = maxi(run_peak_wanted, stars)
    info_label.text = ("POLICE LOST" if stars == 0 else "WANTED " + "★".repeat(stars)) + "   %02d:%02d" % [int(clock / 60.0), int(clock) % 60]
    _update_backup_police(stars)
    _update_helicopter(stars, delta)
    _update_roadblock(stars, delta)
    cash_label.text = "$ %d" % cash
    _service_station_tick(delta)
    if d < 3.4 or player.health <= 0.0:
        state = "busted"
        _pause_world(true)
        _show_chase_results("BUSTED")

func _update_backup_police(stars: int) -> void:
    # A second patrol joins only after the chase escalates, avoiding the
    # permanent CPU and navigation cost of extra police on low-end phones.
    if stars < 2:
        if is_instance_valid(backup_police):
            backup_police.queue_free()
            backup_police = null
        if is_instance_valid(special_police):
            special_police.queue_free()
            special_police = null
        return
    if not is_instance_valid(backup_police) and is_instance_valid(player):
        var forward: Vector3 = -player.global_transform.basis.z
        var side: Vector3 = player.global_transform.basis.x
        var spawn: Vector3 = player.global_position + forward * 52.0 + side * 9.0
        spawn.y = 0.03
        spawn.x = wrapf(spawn.x + WORLD_SIZE * 0.5, 0.0, WORLD_SIZE) - WORLD_SIZE * 0.5
        spawn.z = wrapf(spawn.z + WORLD_SIZE * 0.5, 0.0, WORLD_SIZE) - WORLD_SIZE * 0.5
        backup_police = _car(spawn, Color(0.9, 0.92, 0.96), true, "variant_police")
        backup_police.name = "BackupPolice"
        backup_police.set_script(load("res://scripts/police.gd"))
        backup_police.set("target", player)
        backup_police.set("pursuit_mode", "flanker")
    elif is_instance_valid(backup_police):
        backup_police.set("target", player)
        backup_police.set("chase_speed", 32.0 if stars >= 3 else 27.0)
        backup_police.set("pursuit_mode", "flanker")
    if stars >= 3 and not is_instance_valid(special_police):
        var forward: Vector3 = -player.global_transform.basis.z
        var spawn: Vector3 = player.global_position - forward * 42.0
        spawn.y = 0.03
        spawn.x = wrapf(spawn.x + WORLD_SIZE * 0.5, 0.0, WORLD_SIZE) - WORLD_SIZE * 0.5
        spawn.z = wrapf(spawn.z + WORLD_SIZE * 0.5, 0.0, WORLD_SIZE) - WORLD_SIZE * 0.5
        special_police = _car(spawn, Color(0.12,0.16,0.2), true, "variant_suv")
        special_police.name = "HeavyPoliceUnit"
        special_police.set_script(load("res://scripts/police.gd"))
        special_police.set("target", player)
        special_police.set("pursuit_mode", "blocker")
        special_police.set("chase_speed", 25.0)
    elif stars < 3 and is_instance_valid(special_police):
        special_police.queue_free()
        special_police = null

func _update_helicopter(stars: int, delta: float) -> void:
    if stars >= 3 and not is_instance_valid(police_helicopter):
        police_helicopter = Node3D.new()
        police_helicopter.name = "PoliceHelicopter"
        police_helicopter.set_script(load("res://scripts/helicopter.gd"))
        add_child(police_helicopter)
        police_helicopter.set("target", player)
    elif stars < 3 and is_instance_valid(police_helicopter):
        police_helicopter.queue_free()
        police_helicopter = null

func _update_roadblock(stars: int, delta: float) -> void:
    roadblock_cooldown = maxf(0.0, roadblock_cooldown - delta)
    if stars < 3 or roadblock_cooldown > 0.0 or not is_instance_valid(player):
        return
    roadblock_cooldown = 28.0
    var forward: Vector3 = -player.global_transform.basis.z
    var side: Vector3 = player.global_transform.basis.x
    var center: Vector3 = player.global_position + forward * 48.0
    center.y = 0.0
    var root := Node3D.new()
    root.name = "TemporaryPoliceRoadblock"
    root.position = center
    root.rotation.y = player.rotation.y
    add_child(root)
    for i in range(3):
        var barrier := StaticBody3D.new()
        barrier.position = side * (float(i)-1.0) * 5.2
        var shape_node := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = Vector3(4.5, 1.15, 0.55)
        shape_node.shape = shape
        shape_node.position.y = 0.75
        barrier.add_child(shape_node)
        var mesh_node := MeshInstance3D.new()
        var mesh := BoxMesh.new()
        mesh.size = shape.size
        mesh_node.mesh = mesh
        var material := StandardMaterial3D.new()
        material.albedo_color = Color(0.95,0.28,0.035) if i != 1 else Color(0.12,0.18,0.22)
        mesh_node.material_override = material
        mesh_node.position.y = 0.75
        barrier.add_child(mesh_node)
        root.add_child(barrier)
    var cleanup := Timer.new()
    cleanup.one_shot = true
    cleanup.wait_time = 14.0
    cleanup.timeout.connect(root.queue_free)
    root.add_child(cleanup)
    cleanup.start()


func _wrapped_distance(a: Vector3, b: Vector3) -> float:
    var dx := absf(a.x - b.x)
    var dz := absf(a.z - b.z)
    dx = minf(dx, WORLD_SIZE - minf(dx, WORLD_SIZE))
    dz = minf(dz, WORLD_SIZE - minf(dz, WORLD_SIZE))
    return Vector2(dx, dz).length()


func _input_setup() -> void:
    _key("accelerate", KEY_W); _key("accelerate", KEY_UP)
    _key("brake", KEY_S); _key("brake", KEY_DOWN)
    _key("steer_left", KEY_A); _key("steer_left", KEY_LEFT)
    _key("steer_right", KEY_D); _key("steer_right", KEY_RIGHT)
    _key("nitro", KEY_SHIFT); _key("handbrake", KEY_SPACE); _key("jump", KEY_E); _key("service", KEY_R)

func _key(action: String, key: Key) -> void:
    if not InputMap.has_action(action): InputMap.add_action(action)
    var e := InputEventKey.new()
    e.physical_keycode = key
    InputMap.action_add_event(action, e)

func _environment() -> void:
    var we := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sm := ProceduralSkyMaterial.new()
    sky_material = sm
    sm.sky_top_color = Color(0.43,0.68,0.91)
    sm.sky_horizon_color = Color(0.86,0.84,0.72)
    sm.ground_bottom_color = Color(0.42,0.57,0.32)
    sm.ground_horizon_color = Color(0.67,0.72,0.56)
    sky.sky_material = sm
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.86,0.89,0.96)
    env.ambient_light_energy = 1.15
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.glow_enabled = true
    env.glow_intensity = 0.18
    env.glow_strength = 0.72
    env.adjustment_enabled = true
    env.adjustment_saturation = 1.12
    env.adjustment_contrast = 1.06
    env.fog_enabled = true
    env.fog_light_color = Color(0.72,0.79,0.83)
    env.fog_density = 0.0012
    we.environment = env
    world_environment = we
    add_child(we)
    var sun := DirectionalLight3D.new()
    sun_light = sun
    sun.rotation_degrees = Vector3(-52,-32,0)
    sun.light_energy = 1.35
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 110
    add_child(sun)
    _box(self, Vector3(0,-0.8,0), Vector3(560,0.8,560), Color(0.48,0.68,0.27), true)


func _make_asphalt_material() -> void:
    var shader := load("res://shaders/asphalt.gdshader") as Shader
    if shader == null:
        return
    asphalt_material = ShaderMaterial.new()
    asphalt_material.shader = shader
    asphalt_material.set_shader_parameter("road_tint", Color(0.115, 0.125, 0.14))

func _road_box(p: Vector3, s: Vector3) -> void:
    var road := _box(self, p, s, Color(0.105,0.135,0.19), true)
    if asphalt_material != null:
        var mesh_instance := road.find_child("MeshInstance3D", true, false) as MeshInstance3D
        if mesh_instance != null:
            mesh_instance.material_override = asphalt_material

func _city() -> void:
    for i in range(-RADIUS,RADIUS+1):
        var p := float(i)*BLOCK
        _road_box(Vector3(p,-0.12,0), Vector3(ROAD,0.22,560))
        _road_box(Vector3(0,-0.12,p), Vector3(560,0.22,ROAD))
        _box(self, Vector3(p-10,0,0), Vector3(2,0.16,560), Color(0.67,0.65,0.58), false)
        _box(self, Vector3(p+10,0,0), Vector3(2,0.16,560), Color(0.32,0.34,0.35), false)
        _box(self, Vector3(0,0,p-10), Vector3(560,0.16,2), Color(0.32,0.34,0.35), false)
        _box(self, Vector3(0,0,p+10), Vector3(560,0.16,2), Color(0.32,0.34,0.35), false)
        for n in range(-13,14):
            var a := float(n)*20.0
            _box(self, Vector3(p,0.015,a), Vector3(0.14,0.025,6), Color(0.93,0.91,0.82), false)
            _box(self, Vector3(a,0.015,p), Vector3(6,0.025,0.14), Color(0.88,0.8,0.58), false)
    # High-contrast pedestrian crossings at every junction.
    for ix in range(-RADIUS, RADIUS+1):
        for iz in range(-RADIUS, RADIUS+1):
            var cx := float(ix) * BLOCK
            var cz := float(iz) * BLOCK
            for stripe in range(7):
                var offset := -6.0 + float(stripe) * 2.0
                for side in [-1.0, 1.0]:
                    _box(self, Vector3(cx + offset, 0.025, cz + side * 10.0), Vector3(0.85, 0.035, 3.2), Color(0.96,0.96,0.91), false)
                    _box(self, Vector3(cx + side * 10.0, 0.025, cz + offset), Vector3(3.2, 0.035, 0.85), Color(0.78,0.81,0.82), false)
    # Bright, toy-like low-poly neighbourhood inspired by the supplied reference.
    var palette := [
        Color(0.98,0.34,0.16), Color(1.0,0.58,0.24),
        Color(0.94,0.76,0.48), Color(0.76,0.84,0.82),
        Color(0.42,0.72,0.68), Color(0.93,0.48,0.36),
        Color(0.95,0.82,0.62), Color(0.64,0.73,0.88)
    ]
    for bx in range(-RADIUS,RADIUS):
        for bz in range(-RADIUS,RADIUS):
            var cx := float(bx)*BLOCK+35
            var cz := float(bz)*BLOCK+35
            for sx in [-1.0,1.0]:
                for sz in [-1.0,1.0]:
                    var w := rng.randf_range(14.0,19.0)
                    var dep := rng.randf_range(14.0,19.0)
                    var h := rng.randf_range(10.0,25.0)
                    if bx >= 0 and bz < 0:
                        h = rng.randf_range(18.0,32.0)
                    elif bx < 0 and bz < 0:
                        h = rng.randf_range(9.0,19.0)
                    elif bx < 0 and bz >= 0:
                        h = rng.randf_range(5.5,12.0)
                    else:
                        h = rng.randf_range(8.0,17.0)
                    var pos := Vector3(cx+sx*rng.randf_range(12.0,15.0),h/2.0,cz+sz*rng.randf_range(12.0,15.0))
                    var district_palette: Array = palette
                    if bx >= 0 and bz < 0:
                        district_palette = [Color(0.36,0.48,0.58),Color(0.52,0.62,0.69),Color(0.74,0.78,0.79),Color(0.26,0.34,0.43)]
                    elif bx < 0 and bz < 0:
                        district_palette = [Color(0.72,0.34,0.21),Color(0.83,0.53,0.31),Color(0.88,0.72,0.48),Color(0.61,0.29,0.2)]
                    elif bx < 0 and bz >= 0:
                        district_palette = [Color(0.76,0.83,0.68),Color(0.84,0.72,0.56),Color(0.68,0.78,0.74),Color(0.87,0.84,0.7)]
                    else:
                        district_palette = [Color(0.48,0.51,0.5),Color(0.62,0.57,0.48),Color(0.38,0.44,0.46),Color(0.72,0.67,0.56)]
                    var col: Color = district_palette[rng.randi_range(0,district_palette.size()-1)]
                    if bx == -2 and bz == -2 and sx < 0.0 and sz < 0.0:
                        _gas_station(pos)
                    elif bx == 1 and bz == 1 and sx > 0.0 and sz < 0.0:
                        _workshop(pos)
                    elif bx == -2 and bz == 1 and sx < 0.0 and sz > 0.0:
                        _suburban_house(pos, true)
                    elif bx == 1 and bz == -2 and sx > 0.0 and sz > 0.0:
                        _suburban_house(pos, false)
                    else:
                        _stylized_building(pos,Vector3(w,h,dep),col)
            # Tiny landscaped corners like the reference's bright green verges.
            if (bx+bz)%2==0:
                _box(self,Vector3(cx,0.08,cz),Vector3(10,0.16,10),Color(0.49,0.78,0.23),false)
                _tree(Vector3(cx-3,0,cz-3))
                _tree(Vector3(cx+3,0,cz+3))
    for i in range(-RADIUS,RADIUS+1):
        for j in range(-RADIUS,RADIUS+1):
            var x := float(i)*BLOCK
            var z := float(j)*BLOCK
            _lamp(Vector3(x+11.5,0,z+17))
            _lamp(Vector3(x-11.5,0,z-17))
            _tree(Vector3(x+12,0,z+30))


func _building_box(p: Vector3, s: Vector3, tint: Color) -> void:
    var building := _box(self,p,s,tint,true)
    var mesh_instance := building.find_child("MeshInstance3D",true,false) as MeshInstance3D
    var shader := load("res://shaders/building_facade.gdshader") as Shader
    if mesh_instance == null or shader == null:
        return
    var material := ShaderMaterial.new()
    material.shader = shader
    material.set_shader_parameter("base_tint",tint)
    material.set_shader_parameter("window_seed",rng.randf_range(0.0,100.0))
    mesh_instance.material_override = material

func _street_details() -> void:
    var sidewalk_mat := Color(0.67,0.64,0.57)
    var lane_mat := Color(0.82,0.85,0.84,0.82)
    # Raised sidewalks and broken lane dividers make the road layout read clearly.
    for i in range(-RADIUS,RADIUS+1):
        var road_pos := float(i) * BLOCK
        for side in [-1.0,1.0]:
            _box(self,Vector3(road_pos + side * 11.4,0.015,0),Vector3(2.2,0.12,560),sidewalk_mat,false)
            _box(self,Vector3(0,0.015,road_pos + side * 11.4),Vector3(560,0.12,2.2),sidewalk_mat,false)
    var lane_mesh := BoxMesh.new()
    lane_mesh.size = Vector3(0.13,0.025,4.0)
    var lane_multi := MultiMesh.new()
    lane_multi.transform_format = MultiMesh.TRANSFORM_3D
    lane_multi.mesh = lane_mesh
    var lane_transforms: Array[Transform3D] = []
    for i in range(-RADIUS,RADIUS+1):
        var road_pos := float(i) * BLOCK
        for side in [-1.0,1.0]:
            for segment in range(-27,28):
                var along := float(segment) * 10.0 + 5.0
                if absf(fposmod(along + 35.0, BLOCK) - 35.0) < 11.0:
                    continue
                lane_transforms.append(Transform3D(Basis(),Vector3(road_pos + side * 4.25,0.035,along)))
                lane_transforms.append(Transform3D(Basis(Vector3.UP,PI/2.0),Vector3(along,0.035,road_pos + side * 4.25)))
    lane_multi.instance_count = lane_transforms.size()
    for idx in range(lane_transforms.size()):
        lane_multi.set_instance_transform(idx,lane_transforms[idx])
    var lane_instance := MultiMeshInstance3D.new()
    lane_instance.multimesh = lane_multi
    var lane_material := StandardMaterial3D.new()
    lane_material.albedo_color = lane_mat
    lane_material.roughness = 0.9
    lane_instance.material_override = lane_material
    add_child(lane_instance)
    # Zebra crossings, stop bars and parking-bay markings are instanced
    # in a single draw-friendly batch for mobile rendering.
    var marking_mesh := BoxMesh.new()
    marking_mesh.size = Vector3(1.05,0.035,0.42)
    var marking_multi := MultiMesh.new()
    marking_multi.transform_format = MultiMesh.TRANSFORM_3D
    marking_multi.mesh = marking_mesh
    var marking_transforms: Array[Transform3D] = []
    for ix in range(-RADIUS,RADIUS+1):
        for iz in range(-RADIUS,RADIUS+1):
            var cx := float(ix)*BLOCK
            var cz := float(iz)*BLOCK
            for side in [-1.0,1.0]:
                for stripe in range(7):
                    var across := -6.0 + float(stripe)*2.0
                    marking_transforms.append(Transform3D(Basis(),Vector3(cx+across,0.055,cz+side*10.0)))
                    marking_transforms.append(Transform3D(Basis(Vector3.UP,PI/2.0),Vector3(cx+side*10.0,0.055,cz+across)))
            # Stop lines before each zebra crossing.
            var stop_mesh := BoxMesh.new()
            stop_mesh.size = Vector3(0.18,0.035,13.0)
            var stop_a := MeshInstance3D.new()
            stop_a.mesh = stop_mesh
            stop_a.position = Vector3(cx-10.0,0.055,cz)
            stop_a.material_override = lane_material
            add_child(stop_a)
            var stop_b := MeshInstance3D.new()
            stop_b.mesh = stop_mesh
            stop_b.position = Vector3(cx+10.0,0.055,cz)
            stop_b.material_override = lane_material
            add_child(stop_b)
    marking_multi.instance_count = marking_transforms.size()
    for idx in range(marking_transforms.size()):
        marking_multi.set_instance_transform(idx,marking_transforms[idx])
    var crossing_instance := MultiMeshInstance3D.new()
    crossing_instance.multimesh = marking_multi
    var crossing_material := StandardMaterial3D.new()
    crossing_material.albedo_color = Color(0.88,0.89,0.83)
    crossing_material.roughness = 0.94
    crossing_instance.material_override = crossing_material
    add_child(crossing_instance)

    # Manhole covers and storm-water grates add small but readable road detail.
    var manhole_mesh := CylinderMesh.new()
    manhole_mesh.top_radius = 0.62
    manhole_mesh.bottom_radius = 0.62
    manhole_mesh.height = 0.045
    manhole_mesh.radial_segments = 16
    var manhole_material := StandardMaterial3D.new()
    manhole_material.albedo_color = Color(0.19,0.21,0.22)
    manhole_material.roughness = 0.98
    for ix in range(-RADIUS,RADIUS+1):
        for iz in range(-RADIUS,RADIUS+1):
            var cx := float(ix)*BLOCK
            var cz := float(iz)*BLOCK
            var cover := MeshInstance3D.new()
            cover.mesh = manhole_mesh
            cover.position = Vector3(cx+5.7,0.052,cz+5.7)
            cover.material_override = manhole_material
            add_child(cover)
            for side in [-1.0,1.0]:
                _box(self,Vector3(cx+side*10.1,0.06,cz-17.0),Vector3(0.42,0.045,1.45),Color(0.12,0.14,0.15),false)

    # Raised curb lips and tactile paving at selected sidewalk corners.
    for ix in range(-RADIUS,RADIUS+1):
        for iz in range(-RADIUS,RADIUS+1):
            var cx := float(ix)*BLOCK
            var cz := float(iz)*BLOCK
            for corner in [Vector2(-1,-1),Vector2(1,1)]:
                var curb := Vector3(cx+corner.x*11.4,0.13,cz+corner.y*11.4)
                _box(self,curb,Vector3(2.2,0.16,2.2),Color(0.76,0.73,0.65),false)
                _box(self,curb+Vector3(0,0.095,0),Vector3(1.55,0.025,1.55),Color(0.88,0.69,0.25),false)

    # Signal heads at selected junction corners; emissive lenses remain readable at night.
    for ix in range(-RADIUS,RADIUS+1):
        for iz in range(-RADIUS,RADIUS+1):
            var cx := float(ix) * BLOCK
            var cz := float(iz) * BLOCK
            for corner in [Vector2(-1,-1),Vector2(1,1)]:
                var pole := Vector3(cx + corner.x * 9.3,0,cz + corner.y * 9.3)
                _box(self,pole + Vector3(0,2.7,0),Vector3(0.16,5.4,0.16),Color(0.09,0.11,0.13),false)
                _box(self,pole + Vector3(0,5.25,0),Vector3(0.62,1.35,0.42),Color(0.025,0.03,0.04),false)
                var red := StandardMaterial3D.new()
                red.albedo_color = Color(0.9,0.035,0.02)
                red.emission_enabled = true
                red.emission = Color(0.8,0.012,0.004) * 1.3
                var green := StandardMaterial3D.new()
                green.albedo_color = Color(0.02,0.75,0.16)
                green.emission_enabled = true
                green.emission = Color(0.01,0.5,0.06) * 1.1
                _box_mat(self,pole + Vector3(0,5.62,0.23),Vector3(0.25,0.25,0.035),red)
                _box_mat(self,pole + Vector3(0,4.88,0.23),Vector3(0.25,0.25,0.035),green)
    # A small number of real, shadowless point lights gives night streets local pools of light.
    for i in range(-RADIUS,RADIUS+1):
        for j in range(-RADIUS,RADIUS+1):
            if (i + j) % 2 != 0:
                continue
            var glow := OmniLight3D.new()
            glow.position = Vector3(float(i)*BLOCK + 13.0,5.4,float(j)*BLOCK + 18.0)
            glow.light_color = Color(1.0,0.72,0.43)
            glow.light_energy = 0.65
            glow.omni_range = 13.0
            glow.shadow_enabled = false
            add_child(glow)

func _stylized_building(p: Vector3, s: Vector3, tint: Color) -> void:
    # Main collision volume and saturated, clean low-poly walls.
    _building_box(p,s,tint)
    var roof_colors := [Color(0.96,0.91,0.78),Color(0.95,0.38,0.16),Color(0.22,0.29,0.34)]
    var roof: Color = roof_colors[rng.randi_range(0,roof_colors.size()-1)]
    _box(self,p+Vector3(0,s.y/2.0+0.12,0),Vector3(s.x+0.65,0.24,s.z+0.65),roof,false)
    # Thick corner trims and simple dark inset windows.
    var floors := maxi(1,int(s.y/3.6))
    var cols := 2 if s.x < 17.0 else 3
    for floor_i in range(floors):
        var wy := p.y-s.y/2.0+2.25+float(floor_i)*3.5
        for col_i in range(cols):
            var wx := -s.x/2.0+2.5+float(col_i)*(s.x-5.0)/float(maxi(1,cols-1))
            var ww := 1.15
            var wh := 1.45
            var frame := Color(0.97,0.86,0.67)
            _box(self,p+Vector3(wx,wy, s.z/2.0+0.035),Vector3(ww+0.22,wh+0.2,0.09),frame,false)
            _box(self,p+Vector3(wx,wy, s.z/2.0+0.09),Vector3(ww,wh,0.06),Color(0.035,0.075,0.12),false)
            _box(self,p+Vector3(s.x/2.0+0.035,wy,wx),Vector3(0.09,wh+0.2,ww+0.22),frame,false)
            _box(self,p+Vector3(s.x/2.0+0.09,wy,wx),Vector3(0.06,wh,ww),Color(0.035,0.075,0.12),false)
    # Thin architectural bands, corner stonework and facade-mounted details.
    var trim_color := tint.lightened(0.16)
    var shadow_trim := tint.darkened(0.24)
    for floor_i in range(floors + 1):
        var band_y := p.y - s.y/2.0 + float(floor_i) * 3.5 + 0.18
        if band_y < p.y + s.y/2.0 - 0.25:
            _box(self,p+Vector3(0,band_y,s.z/2.0+0.07),Vector3(s.x+0.12,0.12,0.16),trim_color,false)
            _box(self,p+Vector3(s.x/2.0+0.07,band_y,0),Vector3(0.16,0.12,s.z+0.12),trim_color,false)
    for corner_x in [-1.0,1.0]:
        _box(self,p+Vector3(corner_x*(s.x/2.0-0.18),0,s.z/2.0+0.085),Vector3(0.22,s.y-0.5,0.16),shadow_trim,false)
    # Window mullions and projecting stone sills on both visible elevations.
    for floor_i in range(floors):
        var wy := p.y-s.y/2.0+2.25+float(floor_i)*3.5
        for col_i in range(cols):
            var wx := -s.x/2.0+2.5+float(col_i)*(s.x-5.0)/float(maxi(1,cols-1))
            _box(self,p+Vector3(wx,wy,s.z/2.0+0.132),Vector3(0.055,1.38,0.035),Color(0.48,0.61,0.66),false)
            _box(self,p+Vector3(wx,wy-0.84,s.z/2.0+0.17),Vector3(1.48,0.12,0.22),trim_color,false)
            _box(self,p+Vector3(s.x/2.0+0.132,wy,wx),Vector3(0.035,1.38,0.055),Color(0.48,0.61,0.66),false)
            _box(self,p+Vector3(s.x/2.0+0.17,wy-0.84,wx),Vector3(0.22,0.12,1.48),trim_color,false)
    # Ground-floor shopfront, awning and bright roller shutter.
    var door_mat := Color(0.12,0.17,0.22)
    _box(self,p+Vector3(0,-s.y/2.0+1.15,s.z/2.0+0.08),Vector3(2.0,2.25,0.12),door_mat,false)
    _box(self,p+Vector3(0,-s.y/2.0+2.35,s.z/2.0+0.22),Vector3(s.x*0.72,0.22,0.5),Color(0.98,0.88,0.65),false)
    _box(self,p+Vector3(0.0,-s.y/2.0+0.9,s.z/2.0+0.16),Vector3(1.65,1.25,0.08),Color(0.88,0.22,0.08),false)
    # Layered roofline and equipment create distinct building silhouettes.
    _box(self,p+Vector3(0,s.y/2.0+0.34,0),Vector3(s.x+0.85,0.42,s.z+0.85),tint.darkened(0.12),false)
    var roof_variant := rng.randi_range(0, 3)
    for k in range(2):
        _box(self,p+Vector3(-s.x*0.22+float(k)*s.x*0.42,s.y/2.0+0.62,-s.z*0.18),Vector3(1.1,0.45,0.9),Color(0.72,0.75,0.73),false)
    if roof_variant == 0:
        _box(self,p+Vector3(0.0,s.y/2.0+1.05,0.0),Vector3(1.7,0.22,1.7),Color(0.25,0.29,0.31),false)
        _box(self,p+Vector3(0.0,s.y/2.0+2.0,0.0),Vector3(1.35,1.65,1.35),Color(0.68,0.76,0.78),false)
        _box(self,p+Vector3(0.0,s.y/2.0+2.88,0.0),Vector3(1.48,0.12,1.48),Color(0.2,0.27,0.3),false)
    elif roof_variant == 1:
        for panel_i in range(3):
            var panel := _box(self,p+Vector3(-2.1+float(panel_i)*1.45,s.y/2.0+0.78,-1.0),Vector3(1.25,0.08,1.65),Color(0.045,0.12,0.2),false)
            panel.rotation.x = deg_to_rad(-12.0)
    elif roof_variant == 2:
        _box(self,p+Vector3(0.0,s.y/2.0+1.25,-s.z*0.32),Vector3(minf(s.x*0.72,7.0),1.25,0.18),Color(0.13,0.17,0.2),false)
        _box(self,p+Vector3(0.0,s.y/2.0+1.25,-s.z*0.32-0.11),Vector3(minf(s.x*0.58,5.8),0.78,0.04),Color(0.95,0.42,0.12),false)
    if rng.randf() > 0.28:
        for floor_i in range(1, floors, 2):
            var ac_y := p.y-s.y/2.0+2.1+float(floor_i)*3.5
            _box(self,p+Vector3(s.x/2.0+0.18,ac_y,-s.z*0.2),Vector3(0.34,0.48,0.9),Color(0.68,0.72,0.73),false)
            _box(self,p+Vector3(s.x/2.0+0.37,ac_y,-s.z*0.2),Vector3(0.05,0.28,0.62),Color(0.19,0.24,0.27),false)
    _box(self,p+Vector3(-s.x/2.0-0.06,0.0,s.z/2.0+0.2),Vector3(0.12,s.y,0.12),Color(0.68,0.56,0.35),false)
    var sign_colors := [Color(0.08,0.3,0.48),Color(0.68,0.16,0.08),Color(0.16,0.42,0.25),Color(0.42,0.2,0.48)]
    var sign_color: Color = sign_colors[rng.randi_range(0,3)]
    _box(self,p+Vector3(0,-s.y/2.0+3.0,s.z/2.0+0.3),Vector3(s.x*0.78,0.42,0.16),sign_color,false)
    if s.x > 15.0:
        for stripe_i in range(5):
            _box(self,p+Vector3(-s.x*0.3+float(stripe_i)*s.x*0.15,-s.y/2.0+2.42,s.z/2.0+0.38),Vector3(0.42,0.12,0.62),Color(0.96,0.86,0.64),false)
    if rng.randf() > 0.52 and s.y > 13.0:
        var balcony_y := p.y-s.y/2.0+5.0
        var balcony_width := minf(s.x*0.58,7.0)
        _box(self,p+Vector3(0,balcony_y,s.z/2.0+0.72),Vector3(balcony_width,0.14,1.35),Color(0.55,0.58,0.58),false)
        _box(self,p+Vector3(0,balcony_y+0.58,s.z/2.0+1.32),Vector3(balcony_width,0.1,0.1),Color(0.16,0.2,0.22),false)
        for rail_i in range(5):
            _box(self,p+Vector3(-balcony_width*0.4+float(rail_i)*balcony_width*0.2,balcony_y+0.28,s.z/2.0+1.32),Vector3(0.07,0.55,0.07),Color(0.16,0.2,0.22),false)
    # Rooftop service details vary the skyline between city blocks.
    if s.y > 11.0 and rng.randf() > 0.38:
        var roof_y := p.y+s.y/2.0+0.72
        var roof_x := rng.randf_range(-s.x*0.24,s.x*0.24)
        var roof_z := rng.randf_range(-s.z*0.22,s.z*0.22)
        if rng.randf() > 0.45:
            _box(self,p+Vector3(roof_x,roof_y+0.48,roof_z),Vector3(1.55,0.96,1.55),Color(0.58,0.66,0.68),false)
            _box(self,p+Vector3(roof_x,roof_y+0.98,roof_z),Vector3(1.72,0.12,1.72),Color(0.25,0.31,0.34),false)
        else:
            _box(self,p+Vector3(roof_x,roof_y+0.55,roof_z),Vector3(1.8,1.1,1.25),Color(0.62,0.67,0.66),false)
            for vent_i in range(3):
                _box(self,p+Vector3(roof_x-0.58+float(vent_i)*0.58,roof_y+1.15,roof_z),Vector3(0.18,0.18,0.82),Color(0.25,0.3,0.31),false)
        if rng.randf() > 0.5:
            _box(self,p+Vector3(roof_x+1.4,roof_y+1.5,roof_z),Vector3(0.08,1.5,0.08),Color(0.22,0.25,0.27),false)
            _box(self,p+Vector3(roof_x+1.4,roof_y+2.18,roof_z),Vector3(0.85,0.07,0.07),Color(0.22,0.25,0.27),false)

    # Stronger arcade-readable architecture: projecting shop canopies, vertical piers,
    # window boxes and occasional fire-escape balconies on the street-facing facade.
    var facade_front := s.z/2.0+0.34
    var pier_color := tint.darkened(0.18)
    for pier_x in [-s.x*0.43,s.x*0.43]:
        _box(self,p+Vector3(pier_x,0,facade_front),Vector3(0.28,s.y-0.8,0.22),pier_color,false)
    if s.y > 9.0:
        var awning_color := [Color(0.82,0.16,0.08),Color(0.08,0.34,0.48),Color(0.16,0.42,0.24)][rng.randi_range(0,2)]
        var awning_y := -s.y/2.0+3.0
        _box(self,p+Vector3(0,awning_y,facade_front+0.42),Vector3(minf(s.x*0.82,15.0),0.18,1.05),awning_color,false)
        for stripe_i in range(7):
            var stripe_x := -minf(s.x*0.37,6.2)+float(stripe_i)*minf(s.x*0.74,12.4)/6.0
            _box(self,p+Vector3(stripe_x,awning_y-0.14,facade_front+0.88),Vector3(0.12,0.32,0.08),Color(0.96,0.88,0.68),false)
        # Recessed shop glazing and a bright door handle give the ground floor scale.
        _box(self,p+Vector3(-s.x*0.22,-s.y/2.0+1.35,facade_front+0.2),Vector3(2.2,2.1,0.08),Color(0.035,0.12,0.17),false)
        _box(self,p+Vector3(-s.x*0.22+0.78,-s.y/2.0+1.35,facade_front+0.27),Vector3(0.045,1.9,0.035),Color(0.72,0.78,0.76),false)
        _box(self,p+Vector3(-s.x*0.22+0.92,-s.y/2.0+1.3,facade_front+0.31),Vector3(0.055,0.22,0.045),Color(0.94,0.72,0.25),false)
    if s.y > 15.0 and rng.randf() > 0.3:
        var balcony_floor := rng.randi_range(1,maxi(1,floors-1))
        var balcony_y := p.y-s.y/2.0+2.25+float(balcony_floor)*3.5
        var balcony_w := minf(s.x*0.48,6.8)
        _box(self,p+Vector3(0,balcony_y-0.78,facade_front+0.68),Vector3(balcony_w,0.16,1.15),Color(0.62,0.65,0.62),false)
        _box(self,p+Vector3(0,balcony_y-0.22,facade_front+1.22),Vector3(balcony_w,0.1,0.1),Color(0.12,0.16,0.18),false)
        for rail_i in range(7):
            _box(self,p+Vector3(-balcony_w*0.46+float(rail_i)*balcony_w*0.153,balcony_y-0.5,facade_front+1.22),Vector3(0.055,0.48,0.055),Color(0.12,0.16,0.18),false)
    # A few projecting AC condensers and drain pipes break up large flat walls.
    if s.y > 12.0 and rng.randf() > 0.25:
        for ac_i in range(2):
            var ac_y := p.y-s.y/2.0+4.0+float(ac_i)*5.5
            _box(self,p+Vector3(s.x/2.0+0.34,ac_y,-s.z*0.25),Vector3(0.55,0.72,1.0),Color(0.66,0.72,0.73),false)
            _box(self,p+Vector3(s.x/2.0+0.64,ac_y,-s.z*0.25),Vector3(0.07,0.5,0.72),Color(0.24,0.31,0.34),false)
        _box(self,p+Vector3(-s.x/2.0-0.18,0.0,s.z/2.0+0.32),Vector3(0.09,s.y-0.6,0.09),Color(0.36,0.39,0.37),false)

func _tree(p: Vector3) -> void:
    # Layered low-poly foliage, visible roots and branching silhouettes.
    var trunk := MeshInstance3D.new()
    var trunk_mesh := CylinderMesh.new()
    trunk_mesh.top_radius = 0.18
    trunk_mesh.bottom_radius = 0.39
    trunk_mesh.height = 3.0
    trunk_mesh.radial_segments = 6
    trunk.mesh = trunk_mesh
    trunk.position = p+Vector3(0,1.5,0)
    var bark := StandardMaterial3D.new()
    bark.albedo_color = Color(0.38,0.21,0.11)
    bark.roughness = 1.0
    trunk.material_override = bark
    add_child(trunk)
    # Four short flared roots break up the straight cylinder base.
    for root_i in range(4):
        var root_angle := TAU * float(root_i) / 4.0
        var root := MeshInstance3D.new()
        var root_mesh := CylinderMesh.new()
        root_mesh.top_radius = 0.035
        root_mesh.bottom_radius = 0.16
        root_mesh.height = 0.9
        root_mesh.radial_segments = 5
        root.mesh = root_mesh
        root.position = p + Vector3(cos(root_angle)*0.28,0.28,sin(root_angle)*0.28)
        root.rotation.z = cos(root_angle) * -0.42
        root.rotation.x = sin(root_angle) * 0.42
        root.material_override = bark
        add_child(root)
    var pine := rng.randf() > 0.62
    if pine:
        for layer in range(4):
            var cone_node := MeshInstance3D.new()
            var cone := CylinderMesh.new()
            cone.top_radius = 0.0
            cone.bottom_radius = 1.5-float(layer)*0.25
            cone.height = 2.25
            cone.radial_segments = 6
            cone_node.mesh = cone
            cone_node.position = p+Vector3(0,2.55+float(layer)*0.78,0)
            var green := StandardMaterial3D.new()
            green.albedo_color = [Color(0.14,0.34,0.12),Color(0.20,0.43,0.14),Color(0.25,0.49,0.16),Color(0.12,0.29,0.11)][layer]
            green.roughness = 1.0
            cone_node.material_override = green
            add_child(cone_node)
    else:
        # A taller, uneven branch crown gives each broadleaf tree a less spherical outline.
        for branch_i in range(5):
            var angle := TAU * float(branch_i) / 5.0 + rng.randf_range(-0.22,0.22)
            var branch := MeshInstance3D.new()
            var branch_mesh := CylinderMesh.new()
            branch_mesh.top_radius = 0.055
            branch_mesh.bottom_radius = 0.15
            branch_mesh.height = rng.randf_range(1.45,2.05)
            branch_mesh.radial_segments = 6
            branch.mesh = branch_mesh
            branch.position = p + Vector3(cos(angle)*0.62,2.55+rng.randf_range(-0.12,0.35),sin(angle)*0.62)
            branch.rotation.z = cos(angle) * -0.7
            branch.rotation.x = sin(angle) * 0.7
            branch.material_override = bark
            add_child(branch)
        var crown_colors := [Color(0.25,0.52,0.13),Color(0.36,0.63,0.16),Color(0.18,0.43,0.12),Color(0.48,0.67,0.20),Color(0.30,0.56,0.19)]
        var crown_count := rng.randi_range(9,11)
        var crown_width := rng.randf_range(1.05,1.35)
        for i in range(crown_count):
            var crown := MeshInstance3D.new()
            var blob := SphereMesh.new()
            blob.radial_segments = 7
            blob.rings = 5
            blob.radius = rng.randf_range(0.78,1.22)
            blob.height = blob.radius * rng.randf_range(1.35,1.75)
            crown.mesh = blob
            crown.position = p+Vector3(rng.randf_range(-crown_width,crown_width),3.0+rng.randf_range(-0.25,1.35),rng.randf_range(-crown_width,crown_width))
            crown.scale = Vector3(rng.randf_range(0.85,1.18),rng.randf_range(0.85,1.18),rng.randf_range(0.85,1.18))
            var leaves := StandardMaterial3D.new()
            leaves.albedo_color = crown_colors[rng.randi_range(0,crown_colors.size()-1)]
            leaves.roughness = 1.0
            crown.material_override = leaves
            add_child(crown)

func _lamp(p: Vector3) -> void:
    _box(self,p+Vector3(0,3,0),Vector3(0.16,6,0.16),Color(0.07,0.09,0.12),false)
    _box(self,p+Vector3(0.8,5.9,0),Vector3(1.7,0.12,0.16),Color(0.07,0.09,0.12),false)
    var mat:=StandardMaterial3D.new()
    mat.albedo_color=Color(1,0.75,0.38)
    mat.emission_enabled=true
    mat.emission=Color(1,0.45,0.12) * 0.65
    _box_mat(self,p+Vector3(1.5,5.8,0),Vector3(0.5,0.16,0.4),mat)
    var pool := OmniLight3D.new()
    pool.name = "StreetLampGlow"
    pool.position = p + Vector3(1.35,5.45,0)
    pool.light_color = Color(1.0,0.69,0.39)
    pool.light_energy = 0.0
    pool.omni_range = 11.0
    pool.shadow_enabled = false
    pool.add_to_group("night_lights")
    add_child(pool)



func _special_city_assets() -> void:
    # Small modular green spaces, bus stop, road signs and construction props.
    _park_patch(Vector3(-105,0,-35), Vector2(13,11))
    _park_patch(Vector3(105,0,105), Vector2(12,10))
    _bus_stop(Vector3(82,0,17), false)
    _bus_stop(Vector3(-152,0,-87), true)
    _road_sign(Vector3(12.0,0,-23.0), "30", Color(0.92,0.12,0.08))
    _road_sign(Vector3(-58.0,0,82.0), "STOP", Color(0.88,0.08,0.06))
    _construction_barrier(Vector3(70,0,8), true)
    _construction_barrier(Vector3(76,0,8), false)
    for i in range(5):
        _traffic_cone(Vector3(62.0 + float(i)*2.0,0,13.0 + (0.8 if i%2==0 else 0.0)))
    # Street furniture: benches, bins and planter boxes.
    _bench(Vector3(5,0,5), 0.0)
    _bench(Vector3(143,0,-137), PI/2.0)
    _planter(Vector3(-7,0,4))
    _planter(Vector3(136,0,-144))

func _reference_city_environment() -> void:
    var environment_props := Node3D.new()
    environment_props.name = "ReferenceLoopRoadAndGreenery"
    environment_props.set_script(load("res://scripts/reference_city.gd"))
    add_child(environment_props)
    environment_props.build(self)

func _reference_city_props() -> void:
    # Detailed modular props matching the supplied multi-angle low-poly reference.
    var props := Node3D.new()
    props.name = "ReferenceStyleCityProps"
    props.set_script(load("res://scripts/city_props.gd"))
    add_child(props)
    props.build(self)

func _park_patch(p: Vector3, size: Vector2) -> void:
    _box(self,p+Vector3(0,-0.04,0),Vector3(size.x,0.22,size.y),Color(0.47,0.78,0.22),false)
    _box(self,p+Vector3(0,0.08,size.y*0.5-0.45),Vector3(size.x,0.18,0.9),Color(0.72,0.68,0.55),false)
    for i in range(5):
        var x := -size.x*0.38 + float(i)*size.x*0.19
        _tree(p+Vector3(x,0,-size.y*0.25))
        if i%2==0:
            _planter(p+Vector3(x+1.0,0,size.y*0.22))
    _bench(p+Vector3(-size.x*0.22,0,0),0.0)
    _bench(p+Vector3(size.x*0.22,0,0),0.0)

func _suburban_house(p: Vector3, two_story: bool) -> void:
    var width := 13.0
    var depth := 12.0
    var height := 7.0 if two_story else 4.5
    var wall := Color(0.78,0.83,0.68) if two_story else Color(0.72,0.31,0.22)
    _box(self,Vector3(p.x,height*0.5,p.z),Vector3(width,height,depth),wall,true)
    # Front door and framed windows on the street-facing side.
    var front := p.z + depth*0.5 + 0.09
    _box(self,Vector3(p.x,height*0.42,front),Vector3(1.15,2.1,0.12),Color(0.20,0.12,0.08),false)
    var floors := 2 if two_story else 1
    for floor_i in range(floors):
        var wy := 1.65 + float(floor_i)*3.25
        for side in [-1.0,1.0]:
            var wx: float = p.x + side*3.65
            _box(self,Vector3(wx,wy,front+0.02),Vector3(2.05,1.8,0.12),Color(0.94,0.88,0.72),false)
            _box(self,Vector3(wx,wy,front+0.10),Vector3(1.65,1.4,0.08),Color(0.055,0.16,0.23),false)
            _box(self,Vector3(wx,wy,front+0.15),Vector3(0.07,1.45,0.05),Color(0.9,0.88,0.78),false)
            _box(self,Vector3(wx,wy,front+0.15),Vector3(1.7,0.07,0.05),Color(0.9,0.88,0.78),false)
    # Matching framed windows on the back and both side walls make the house readable from every driving angle.
    for floor_i in range(floors):
        var wy_side := 1.65 + float(floor_i)*3.25
        for side in [-1.0,1.0]:
            var side_x: float = p.x + side*(width*0.5+0.08)
            var back_z := p.z - depth*0.5 - 0.08
            _box(self,Vector3(side_x,wy_side,p.z),Vector3(0.12,1.55,2.0),Color(0.94,0.88,0.72),false)
            _box(self,Vector3(side_x+side*0.07,wy_side,p.z),Vector3(0.08,1.22,1.66),Color(0.055,0.16,0.23),false)
            _box(self,Vector3(p.x,wy_side,back_z),Vector3(2.0,1.55,0.12),Color(0.94,0.88,0.72),false)
            _box(self,Vector3(p.x,wy_side,back_z-0.07),Vector3(1.66,1.22,0.08),Color(0.055,0.16,0.23),false)
    # A shallow porch canopy and steps echo the supplied suburban-house sheet.
    _box(self,Vector3(p.x,2.55,p.z+depth*0.5+0.72),Vector3(3.2,0.18,1.35),Color(0.96,0.34,0.12) if two_story else Color(0.91,0.52,0.25),false)
    _box(self,Vector3(p.x,0.16,p.z+depth*0.5+0.72),Vector3(2.2,0.28,1.1),Color(0.72,0.68,0.57),false)
    # Two pitched roof slabs create a clear suburban gable silhouette.
    var roof_mat := Color(0.96,0.22,0.08) if two_story else Color(0.91,0.43,0.18)
    var roof_width := sqrt(pow(width*0.58,2.0)+pow(width*0.26,2.0))
    for side in [-1.0,1.0]:
        var panel := MeshInstance3D.new()
        var roof_mesh := BoxMesh.new()
        roof_mesh.size = Vector3(roof_width,0.28,depth+1.0)
        panel.mesh = roof_mesh
        panel.position = Vector3(p.x+side*width*0.22,height+width*0.13,p.z)
        panel.rotation.z = side*deg_to_rad(24.0)
        var roof_material := StandardMaterial3D.new()
        roof_material.albedo_color = roof_mat
        roof_material.roughness = 0.92
        panel.material_override = roof_material
        add_child(panel)
    _box(self,Vector3(p.x,height+0.3,p.z),Vector3(0.75,1.2,0.8),Color(0.62,0.59,0.52),false)
    _box(self,Vector3(p.x,height*0.5-0.18,p.z+depth*0.5+0.18),Vector3(width+0.5,0.32,0.45),Color(0.88,0.81,0.68),false)
    # Front garden and short hedge blocks.
    _box(self,Vector3(p.x-4.1,0.55,p.z+depth*0.5+1.5),Vector3(2.0,1.0,0.8),Color(0.20,0.47,0.13),false)
    _box(self,Vector3(p.x+4.1,0.55,p.z+depth*0.5+1.5),Vector3(2.0,1.0,0.8),Color(0.25,0.54,0.16),false)

func _gas_station(p: Vector3) -> void:
    # Compact convenience store, canopy and two detailed fuel pumps.
    var base := Vector3(p.x,0,p.z)
    _box(self,base+Vector3(0,0.08,0),Vector3(19,0.2,17),Color(0.15,0.18,0.22),true)
    _box(self,base+Vector3(-4.2,2.0,3.8),Vector3(9.0,3.8,7.0),Color(0.38,0.72,0.18),true)
    _box(self,base+Vector3(-4.2,4.0,3.8),Vector3(9.3,0.22,7.3),Color(0.96,0.28,0.08),false)
    _box(self,base+Vector3(-4.2,2.0,7.38),Vector3(8.7,1.45,0.12),Color(0.06,0.19,0.25),false)
    # Flat orange canopy on teal columns.
    _box(self,base+Vector3(4.0,4.2,-1.0),Vector3(10.0,0.38,9.0),Color(1.0,0.34,0.10),false)
    _box(self,base+Vector3(4.0,4.0,-1.0),Vector3(10.3,0.12,9.3),Color(0.98,0.82,0.20),false)
    for x in [-0.1,8.1]:
        for z in [-4.3,2.3]:
            _box(self,base+Vector3(x,2.0,z),Vector3(0.34,4.0,0.34),Color(0.04,0.48,0.47),true)
    for i in range(2):
        var x := 2.0+float(i)*4.0
        _box(self,base+Vector3(x,1.0,-1.0),Vector3(1.05,1.8,0.8),Color(0.95,0.83,0.66),false)
        _box(self,base+Vector3(x,1.25,-1.42),Vector3(0.68,0.42,0.08),Color(0.04,0.12,0.16),false)
        _box(self,base+Vector3(x,1.85,-1.0),Vector3(0.38,0.28,0.42),Color(0.92,0.12,0.06),false)
        _box(self,base+Vector3(x,0.16,-1.0),Vector3(1.2,0.16,0.95),Color(0.08,0.1,0.12),false)
    _sign_board(self,base+Vector3(-4.2,4.65,7.65),"GAS",Color(0.96,0.20,0.07))

func _workshop(p: Vector3) -> void:
    var base := Vector3(p.x,0,p.z)
    _box(self,base+Vector3(0,2.4,0),Vector3(17,4.8,13),Color(0.79,0.78,0.68),true)
    _box(self,base+Vector3(0,4.95,0),Vector3(17.6,0.3,13.6),Color(0.25,0.29,0.32),false)
    _box(self,base+Vector3(0,1.55,6.62),Vector3(5.2,3.0,0.18),Color(0.88,0.20,0.06),false)
    for y in range(6):
        _box(self,base+Vector3(0,0.25+float(y)*0.48,6.75),Vector3(5.0,0.055,0.06),Color(0.52,0.10,0.035),false)
    _box(self,base+Vector3(-5.3,2.0,6.62),Vector3(3.0,2.4,0.14),Color(0.05,0.15,0.22),false)
    _box(self,base+Vector3(-5.3,2.0,6.72),Vector3(2.6,1.8,0.06),Color(0.18,0.42,0.52),false)
    _sign_board(self,base+Vector3(0,5.55,6.8),"AUTO",Color(0.96,0.32,0.08))
    # Tyres and oil drums make the workshop read as a working garage.
    for i in range(3):
        var tire := MeshInstance3D.new()
        var torus := TorusMesh.new()
        torus.inner_radius = 0.28
        torus.outer_radius = 0.48
        tire.mesh = torus
        tire.position = base+Vector3(-6.5+float(i)*1.0,0.5,8.0)
        tire.rotation.x = PI/2.0
        var rubber := StandardMaterial3D.new()
        rubber.albedo_color = Color(0.035,0.04,0.045)
        tire.material_override = rubber
        add_child(tire)

func _bus_stop(p: Vector3, rotated: bool) -> void:
    var shelter := Node3D.new()
    shelter.position = p
    if rotated:
        shelter.rotation.y = PI/2.0
    add_child(shelter)
    _box(shelter,Vector3(0,1.35,0),Vector3(4.8,0.12,1.8),Color(0.12,0.17,0.2),false)
    _box(shelter,Vector3(0,2.55,0),Vector3(4.8,0.12,1.8),Color(0.16,0.2,0.23),false)
    for x in [-2.2,2.2]:
        _box(shelter,Vector3(x,1.95,-0.78),Vector3(0.12,1.2,0.12),Color(0.11,0.15,0.18),false)
        _box(shelter,Vector3(x,1.95,0.78),Vector3(0.12,1.2,0.12),Color(0.11,0.15,0.18),false)
    _box(shelter,Vector3(0,1.95,-0.78),Vector3(4.3,1.15,0.06),Color(0.24,0.55,0.62,0.48),false)
    _box(shelter,Vector3(0,0.58,0.35),Vector3(3.2,0.18,0.72),Color(0.16,0.18,0.2),false)
    _sign_board(shelter,Vector3(-2.7,2.0,0),"BUS",Color(0.06,0.45,0.62))

func _road_sign(p: Vector3, label: String, tint: Color) -> void:
    _box(self,p+Vector3(0,1.25,0),Vector3(0.12,2.5,0.12),Color(0.16,0.18,0.19),false)
    _box(self,p+Vector3(0,2.65,0),Vector3(0.95,0.9,0.12),Color(0.94,0.94,0.87),false)
    _box(self,p+Vector3(0,2.65,0.08),Vector3(0.76,0.7,0.04),tint,false)
    _sign_board(self,p+Vector3(0,2.65,0.12),label,tint)

func _sign_board(root: Node3D, p: Vector3, label: String, tint: Color) -> void:
    var board := Label3D.new()
    board.text = label
    board.font_size = 48
    board.pixel_size = 0.012
    board.position = p+Vector3(0,0.0,0.15)
    board.modulate = tint
    board.outline_size = 8
    root.add_child(board)

func _traffic_cone(p: Vector3) -> void:
    var cone := MeshInstance3D.new()
    var mesh := CylinderMesh.new()
    mesh.top_radius = 0.04
    mesh.bottom_radius = 0.36
    mesh.height = 0.82
    mesh.radial_segments = 6
    cone.mesh = mesh
    cone.position = p+Vector3(0,0.42,0)
    var orange := StandardMaterial3D.new()
    orange.albedo_color = Color(1.0,0.28,0.035)
    cone.material_override = orange
    add_child(cone)
    _box(self,p+Vector3(0,0.06,0),Vector3(0.72,0.12,0.72),Color(0.96,0.92,0.82),false)

func _construction_barrier(p: Vector3, blue_white: bool) -> void:
    var base := Color(0.08,0.24,0.62) if blue_white else Color(0.92,0.19,0.045)
    _box(self,p+Vector3(0,0.68,0),Vector3(3.8,1.25,0.35),Color(0.92,0.91,0.82),false)
    for i in range(4):
        _box(self,p+Vector3(-1.35+float(i)*0.9,0.68,0.2),Vector3(0.42,1.3,0.08),base,false)
    for x in [-1.65,1.65]:
        _box(self,p+Vector3(x,0.22,0),Vector3(0.25,0.42,0.55),Color(0.14,0.16,0.17),false)

func _bench(p: Vector3, angle: float) -> void:
    var root := Node3D.new()
    root.position = p
    root.rotation.y = angle
    add_child(root)
    _box(root,Vector3(0,0.65,0),Vector3(2.2,0.16,0.65),Color(0.42,0.22,0.10),false)
    _box(root,Vector3(0,1.15,-0.26),Vector3(2.2,0.9,0.14),Color(0.42,0.22,0.10),false)
    for x in [-0.85,0.85]:
        _box(root,Vector3(x,0.3,0),Vector3(0.12,0.6,0.48),Color(0.12,0.14,0.16),false)

func _planter(p: Vector3) -> void:
    _box(self,p+Vector3(0,0.28,0),Vector3(1.5,0.56,1.5),Color(0.52,0.42,0.30),false)
    _box(self,p+Vector3(0,0.58,0),Vector3(1.3,0.12,1.3),Color(0.18,0.48,0.14),false)
    for i in range(4):
        var flower := MeshInstance3D.new()
        var blossom := SphereMesh.new()
        blossom.radius = 0.16
        blossom.height = 0.28
        flower.mesh = blossom
        flower.position = p+Vector3(-0.4+float(i)*0.27,0.82,0.0)
        var petal := StandardMaterial3D.new()
        petal.albedo_color = [Color(1.0,0.32,0.18),Color(1.0,0.78,0.18),Color(0.9,0.88,0.72),Color(0.75,0.35,0.75)][i]
        flower.material_override = petal
        add_child(flower)


func _vehicles() -> void:
    player=_car(Vector3(-4.2,0.03,24),Color(0.025,0.28,0.9),false,"rally_hatchback_caldeira.glb")
    player.name="PlayerCar"
    player.set_script(load("res://scripts/car.gd"))
    player.set("handling_profile", "sport")
    var engine_audio := AudioStreamPlayer3D.new()
    engine_audio.name = "EngineAudio"
    engine_audio.set_script(load("res://scripts/engine_audio.gd"))
    engine_audio.set("target", player)
    player.add_child(engine_audio)
    _add_player_headlights(player)
    police=_car(Vector3(4.2,0.03,48),Color(0.88,0.9,0.92),true,"variant_police")
    police.name="PoliceCar"
    police.set_script(load("res://scripts/police.gd"))
    police.target=player
    var colors: Array[Color]=[Color(0.7,0.12,0.08),Color(0.85,0.65,0.1),Color(0.1,0.45,0.3),Color(0.65,0.68,0.72),Color(0.3,0.2,0.5),Color(0.08,0.1,0.12),Color(0.9,0.88,0.78),Color(0.12,0.32,0.68)]
    var traffic_count := 12 if OS.has_feature("mobile") else 24
    for i in range(traffic_count):
        var horizontal:=i%2==0
        var road:=float(rng.randi_range(-RADIUS,RADIUS))*BLOCK
        var lane:=rng.randf_range(-5.3,5.3)
        var pos: Vector3
        var dir: Vector3
        if horizontal:
            pos=Vector3(rng.randf_range(-230,230),0.03,road+lane)
            dir=Vector3.RIGHT if i%4==0 else Vector3.LEFT
        else:
            pos=Vector3(road+lane,0.03,rng.randf_range(-230,230))
            dir=Vector3.FORWARD if i%4==1 else Vector3.BACK
        # Reuse the six detailed glTF vehicle assets for moving traffic instead of box-built placeholders.
        var model_names: Array[String] = [
            "rally_coupe_brasa.glb",
            "rally_hatchback_caldeira.glb",
            "rally_hatchback_faisca.glb",
            "rally_sedan_candeia.glb",
            "street_coupe_dengo.glb",
            "street_hatchback_bombom.glb"
        ]
        var traffic_model: String = model_names[rng.randi_range(0,model_names.size()-1)]
        var t:=_car(pos,colors[i%colors.size()],false,traffic_model)
        t.add_to_group("traffic")
        t.set_script(load("res://scripts/traffic_car.gd"))
        t.travel_direction=dir
        t.cruise_speed=rng.randf_range(8,14)

    # Parked vehicles make the sidewalks and curb lanes feel inhabited.
    # Keep a deliberately small fixed set so low-end Android devices stay smooth.
    var parked_slots: Array[Vector3] = [
        Vector3(-11.35,0.03,-205.0),
        Vector3(11.35,0.03,-145.0),
        Vector3(-11.35,0.03,145.0),
        Vector3(11.35,0.03,205.0),
        Vector3(-205.0,0.03,-11.35),
        Vector3(-145.0,0.03,11.35),
        Vector3(145.0,0.03,-11.35),
        Vector3(205.0,0.03,11.35)
    ]
    var parked_colors: Array[Color] = [
        Color(0.82,0.12,0.07), Color(0.08,0.12,0.16),
        Color(0.76,0.72,0.59), Color(0.12,0.34,0.24),
        Color(0.72,0.73,0.76), Color(0.88,0.57,0.08),
        Color(0.16,0.22,0.58), Color(0.32,0.30,0.28)
    ]
    var parked_models: Array[String] = [
        "street_hatchback_bombom.glb","rally_sedan_candeia.glb",
        "rally_coupe_brasa.glb","street_coupe_dengo.glb",
        "rally_hatchback_faisca.glb","rally_hatchback_caldeira.glb",
        "street_hatchback_bombom.glb","rally_coupe_brasa.glb"
    ]
    for i in range(parked_slots.size()):
        var parked := _car(parked_slots[i],parked_colors[i],false,parked_models[i])
        parked.name = "ParkedVehicle_%02d" % i
        parked.rotation.y = PI/2.0 if i >= 4 else 0.0
        parked.set_physics_process(false)
        parked.set_process(false)

func _car(pos: Vector3, col: Color, cop: bool, model_file: String) -> CharacterBody3D:
    var c := CharacterBody3D.new()
    c.position = pos
    var cs := CollisionShape3D.new()
    var sh := BoxShape3D.new()
    sh.size = Vector3(2.0, 1.35, 4.7)
    cs.shape = sh
    cs.position.y = 0.72
    c.add_child(cs)

    # Real textured glTF vehicle model (CC0 asset pack).
    var model_path := "res://assets/cars/" + model_file
    var packed: PackedScene = null
    if not model_file.begins_with("variant_"):
        packed = load(model_path) as PackedScene
    if model_file.begins_with("variant_"):
        _make_lowpoly_vehicle(c, model_file.trim_prefix("variant_"), col)
    elif packed != null:
        var model := packed.instantiate() as Node3D
        model.name = "VehicleVisual"
        model.rotation.y = PI
        c.add_child(model)
    else:
        # Keep a visible fallback if an asset fails to import.
        _make_lowpoly_vehicle(c, "hatch", col)

    var headlamp_mat := StandardMaterial3D.new()
    headlamp_mat.albedo_color = Color(0.92,0.96,1.0)
    headlamp_mat.emission_enabled = true
    headlamp_mat.emission = Color(0.75,0.86,1.0) * 1.5
    var tail_mat := StandardMaterial3D.new()
    tail_mat.albedo_color = Color(0.9,0.025,0.012)
    tail_mat.emission_enabled = true
    tail_mat.emission = Color(0.8,0.008,0.003) * 0.8
    _box_mat(c,Vector3(-0.66,0.78,-2.16),Vector3(0.38,0.16,0.08),headlamp_mat)
    _box_mat(c,Vector3(0.66,0.78,-2.16),Vector3(0.38,0.16,0.08),headlamp_mat)
    _box_mat(c,Vector3(-0.66,0.76,2.16),Vector3(0.34,0.15,0.08),tail_mat)
    _box_mat(c,Vector3(0.66,0.76,2.16),Vector3(0.34,0.15,0.08),tail_mat)

    if cop:
        var base_mat := StandardMaterial3D.new()
        base_mat.albedo_color = Color(0.025, 0.03, 0.04)
        base_mat.roughness = 0.3
        _box_mat(c, Vector3(0, 1.48, 0.0), Vector3(1.05, 0.12, 0.34), base_mat)
        var blue_mat := StandardMaterial3D.new()
        blue_mat.albedo_color = Color(0.02, 0.18, 1.0)
        blue_mat.emission_enabled = true
        blue_mat.emission = Color(0.02, 0.12, 1.0) * 2.0
        var red_mat := StandardMaterial3D.new()
        red_mat.albedo_color = Color(1.0, 0.025, 0.015)
        red_mat.emission_enabled = true
        red_mat.emission = Color(1.0, 0.015, 0.01) * 2.0
        _box_mat(c, Vector3(-0.31, 1.56, 0.0), Vector3(0.42, 0.16, 0.34), blue_mat)
        _box_mat(c, Vector3(0.31, 1.56, 0.0), Vector3(0.42, 0.16, 0.34), red_mat)
        var stripe_mat := StandardMaterial3D.new()
        stripe_mat.albedo_color = Color(0.9, 0.92, 0.94)
        stripe_mat.metallic = 0.25
        _box_mat(c, Vector3(0, 0.55, 0.0), Vector3(2.02, 0.12, 3.1), stripe_mat)

    add_child(c)
    return c



func _make_lowpoly_vehicle(root: Node3D, kind: String, paint: Color) -> void:
    var body_len := 3.9
    var body_height := 0.58
    var cabin_len := 1.9
    var cabin_z := -0.22
    var cabin_height := 0.72
    var cabin_width := 1.58
    if kind == "pickup":
        body_len = 4.25
        cabin_len = 1.75
        cabin_z = -0.62
        cabin_width = 1.62
    elif kind == "van" or kind == "foodtruck":
        body_len = 4.25
        cabin_len = 2.55
        cabin_z = -0.05
        cabin_height = 0.92
        cabin_width = 1.72
    elif kind == "police":
        body_len = 4.25
        cabin_len = 2.15
        cabin_z = -0.15
    elif kind == "suv":
        body_len = 4.1
        cabin_len = 2.35
        cabin_height = 0.82
        cabin_width = 1.68
    elif kind == "taxi":
        cabin_len = 2.05
        cabin_z = -0.18
    var paint_mat := StandardMaterial3D.new()
    paint_mat.albedo_color = paint
    paint_mat.roughness = 0.48
    var glass_mat := StandardMaterial3D.new()
    glass_mat.albedo_color = Color(0.035,0.09,0.14)
    glass_mat.metallic = 0.18
    glass_mat.roughness = 0.22
    var trim_mat := StandardMaterial3D.new()
    trim_mat.albedo_color = Color(0.055,0.065,0.075)
    _box_mat(root, Vector3(0,0.62,0.0), Vector3(1.92,body_height,body_len), paint_mat)
    _box_mat(root, Vector3(0,1.18,cabin_z), Vector3(cabin_width,cabin_height,cabin_len), paint_mat)
    _box_mat(root, Vector3(0,1.2,cabin_z-0.04), Vector3(cabin_width+0.025,cabin_height*0.68,cabin_len*0.78), glass_mat)
    _box_mat(root, Vector3(0,1.58,cabin_z), Vector3(cabin_width+0.12,0.10,cabin_len+0.12), paint_mat)
    _box_mat(root, Vector3(0,0.38,-body_len*0.5-0.04), Vector3(1.82,0.18,0.12), trim_mat)
    _box_mat(root, Vector3(0,0.38,body_len*0.5+0.04), Vector3(1.82,0.18,0.12), trim_mat)
    for side in [-1.0,1.0]:
        _box_mat(root, Vector3(side*0.975,0.92,cabin_z), Vector3(0.055,0.48,cabin_len*0.72), glass_mat)
        for axle_z in [-body_len*0.31,body_len*0.31]:
            var wheel := MeshInstance3D.new()
            var wheel_mesh := CylinderMesh.new()
            wheel_mesh.top_radius = 0.39
            wheel_mesh.bottom_radius = 0.39
            wheel_mesh.height = 0.22
            wheel_mesh.radial_segments = 12
            wheel.mesh = wheel_mesh
            wheel.position = Vector3(side*1.0,0.42,axle_z)
            wheel.rotation.z = PI*0.5
            wheel.material_override = trim_mat
            root.add_child(wheel)
            var hub := MeshInstance3D.new()
            var hub_mesh := CylinderMesh.new()
            hub_mesh.top_radius = 0.17
            hub_mesh.bottom_radius = 0.17
            hub_mesh.height = 0.235
            hub_mesh.radial_segments = 10
            hub.mesh = hub_mesh
            hub.position = Vector3(side*1.0,0.42,axle_z)
            hub.rotation.z = PI*0.5
            var hub_mat := StandardMaterial3D.new()
            hub_mat.albedo_color = Color(0.56,0.6,0.64)
            hub.material_override = hub_mat
            root.add_child(hub)
    if kind == "police":
        var black := StandardMaterial3D.new()
        black.albedo_color = Color(0.025,0.03,0.04)
        _box_mat(root,Vector3(0,0.94,-1.45),Vector3(1.9,0.22,1.05),black)
        _box_mat(root,Vector3(0,0.94,1.45),Vector3(1.9,0.22,1.05),black)
        _box_mat(root,Vector3(0,0.72,0.0),Vector3(2.0,0.18,3.0),black)
        _box_mat(root,Vector3(0,1.82,-0.05),Vector3(1.18,0.12,0.42),black)
    elif kind == "pickup":
        _box_mat(root,Vector3(0,0.94,1.25),Vector3(1.7,0.55,1.1),trim_mat)
        _box_mat(root,Vector3(0,1.2,1.25),Vector3(1.5,0.08,0.9),trim_mat)
        _box_mat(root,Vector3(0,1.68,-0.65),Vector3(1.25,0.08,0.08),trim_mat)
    elif kind == "taxi":
        _box_mat(root,Vector3(0,1.78,-0.15),Vector3(0.48,0.15,0.32),paint_mat)
        var checker := StandardMaterial3D.new()
        checker.albedo_color = Color(0.04,0.04,0.04)
        for i in range(5):
            _box_mat(root,Vector3(-0.72+float(i)*0.36,1.2,0.78),Vector3(0.22,0.09,0.08),checker)
    elif kind == "foodtruck":
        _box_mat(root,Vector3(0,1.28,-1.18),Vector3(1.25,0.52,0.08),glass_mat)
        _box_mat(root,Vector3(0,1.58,-1.18),Vector3(1.42,0.12,0.22),paint_mat)
        var pink := StandardMaterial3D.new()
        pink.albedo_color = Color(1.0,0.48,0.64)
        _box_mat(root,Vector3(0,1.93,0.0),Vector3(1.92,0.12,2.2),pink)
        var cone := MeshInstance3D.new()
        var cone_mesh := CylinderMesh.new()
        cone_mesh.top_radius = 0.0
        cone_mesh.bottom_radius = 0.38
        cone_mesh.height = 0.58
        cone.mesh = cone_mesh
        cone.position = Vector3(0,2.28,0.0)
        var cream := StandardMaterial3D.new()
        cream.albedo_color = Color(1.0,0.72,0.78)
        cone.material_override = cream
        root.add_child(cone)
    elif kind == "van":
        _box_mat(root,Vector3(0,1.72,0.0),Vector3(1.45,0.08,2.9),trim_mat)
    elif kind == "suv":
        _box_mat(root,Vector3(0,1.67,0.0),Vector3(1.45,0.12,1.9),trim_mat)
        _box_mat(root,Vector3(0,1.1,2.0),Vector3(0.9,0.55,0.12),trim_mat)

func _add_player_headlights(vehicle: Node3D) -> void:
    for side in [-1.0,1.0]:
        var lamp := SpotLight3D.new()
        lamp.position = Vector3(side * 0.66,0.88,-1.85)
        lamp.rotation.x = deg_to_rad(-7.0)
        lamp.light_color = Color(0.78,0.86,1.0)
        lamp.light_energy = 1.35
        lamp.spot_range = 34.0
        lamp.spot_angle = 27.0
        lamp.shadow_enabled = false
        vehicle.add_child(lamp)

func _box(parent: Node3D,p: Vector3,s: Vector3,col: Color,solid: bool) -> Node3D:
    # Reuse immutable geometry/material resources. This reduces resource
    # allocations and GPU state changes while keeping per-instance transforms.
    var root := Node3D.new()
    if solid:
        var shape_key := s
        var sh := _box_shape_cache.get(shape_key) as BoxShape3D
        if sh == null:
            sh = BoxShape3D.new()
            sh.size = s
            _box_shape_cache[shape_key] = sh
        var cs := CollisionShape3D.new()
        cs.shape = sh
        if parent == self and is_instance_valid(static_world_body):
            cs.position = p
            static_world_body.add_child(cs)
        else:
            var body := StaticBody3D.new()
            body.position = p
            body.add_child(cs)
            parent.add_child(body)
    var mi := MeshInstance3D.new()
    var mesh := _box_mesh_cache.get(s) as BoxMesh
    if mesh == null:
        mesh = BoxMesh.new()
        mesh.size = s
        _box_mesh_cache[s] = mesh
    mi.mesh = mesh
    var material_key := col.to_rgba32()
    var mat := _box_material_cache.get(material_key) as StandardMaterial3D
    if mat == null:
        mat = StandardMaterial3D.new()
        mat.albedo_color = col
        mat.roughness = 0.85
        _box_material_cache[material_key] = mat
    mi.material_override = mat
    if s.x * s.y * s.z < 90.0:
        mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        mi.visibility_range_end = 260.0
        mi.visibility_range_end_margin = 18.0
    root.add_child(mi)
    root.position = p
    parent.add_child(root)
    return root

func _box_mat(parent: Node3D,p: Vector3,s: Vector3,mat: Material) -> void:
    var mi:=MeshInstance3D.new()
    var mesh:=BoxMesh.new()
    mesh.size=s; mi.mesh=mesh; mi.material_override=mat
    mi.position=p; parent.add_child(mi)

func _camera() -> void:
    var cam:=Camera3D.new()
    cam.position=Vector3(0,8,15)
    cam.fov=74
    cam.current=true
    add_child(cam)
    var follow:=Node.new()
    follow.set_script(load("res://scripts/camera_follow.gd"))
    follow.target=player; follow.camera=cam
    add_child(follow)

func _hud() -> void:
    var layer:=CanvasLayer.new()
    layer.name="HUD"; add_child(layer)
    var minimap := Control.new()
    minimap.set_script(load("res://scripts/minimap.gd"))
    minimap.set("target",player)
    minimap.set("police",police)
    minimap.set("objective",checkpoint_marker)
    minimap.position = Vector2(405,14)
    minimap.size = Vector2(140,140)
    layer.add_child(minimap)
    var panel:=ColorRect.new()
    panel.color=Color(0.015,0.025,0.045,0.78)
    panel.position=Vector2(14,14); panel.size=Vector2(315,108)
    layer.add_child(panel)
    speed_label=_label(panel,Vector2(14,7),27,"000 KM/H")
    police_label=_label(panel,Vector2(14,42),16,"POLICE --m")
    info_label=_label(panel,Vector2(14,68),14,"WANTED ★")
    var rp:=ColorRect.new()
    rp.color=Color(0.015,0.025,0.045,0.78)
    rp.anchor_left=1; rp.anchor_right=1
    rp.position=Vector2(-170,14); rp.size=Vector2(156,92)
    layer.add_child(rp)
    health_label=_label(rp,Vector2(10,8),14,"CAR 100%")
    nitro_label=_label(rp,Vector2(10,37),14,"NITRO 100%")
    cash_label=_label(rp,Vector2(10,57),14,"$ 0")
    service_label = Label.new()
    service_label.position = Vector2(220, 205)
    service_label.text = ""
    service_label.add_theme_font_size_override("font_size", 17)
    service_label.add_theme_color_override("font_color", Color(1.0,0.88,0.35))
    layer.add_child(service_label)
    var objective_panel := ColorRect.new()
    objective_panel.color = Color(0.015,0.025,0.045,0.78)
    objective_panel.position = Vector2(14,132)
    objective_panel.size = Vector2(300,42)
    layer.add_child(objective_panel)
    objective_label = _label(objective_panel,Vector2(12,9),15,"FIRST RUN  •  CHECKPOINT 1/6")
    graphics_button = Button.new()
    graphics_button.text = "GFX: HIGH"
    graphics_button.position = Vector2(14, 180)
    graphics_button.size = Vector2(112, 40)
    layer.add_child(graphics_button)
    graphics_button.pressed.connect(_toggle_graphics_quality)
    var pause:=Button.new()
    pause.text="Ⅱ"; pause.position=Vector2(850,105); pause.size=Vector2(82,56)
    layer.add_child(pause); pause.pressed.connect(_pause)
    _touch(layer,"◀",Vector2(22,-96),"steer_left",false)
    _touch(layer,"▶",Vector2(108,-96),"steer_right",false)
    _touch(layer,"▲",Vector2(-96,-102),"accelerate",true)
    _touch(layer,"▼",Vector2(-96,-30),"brake",true)
    _touch(layer,"N₂O",Vector2(-96,-174),"nitro",true)
    _touch(layer,"DRIFT",Vector2(196,-96),"handbrake",false)
    _touch(layer,"JUMP",Vector2(196,-174),"jump",false)
    _touch(layer,"FIX",Vector2(-186,-174),"service",true)

func _label(parent: Control,p: Vector2,size: int,value: String) -> Label:
    var l:=Label.new()
    l.position=p; l.text=value
    l.add_theme_font_size_override("font_size",size)
    l.add_theme_color_override("font_color",Color(0.92,0.96,1))
    parent.add_child(l); return l

func _touch(layer: CanvasLayer,txt: String,off: Vector2,action: String,right: bool) -> void:
    var b:=Button.new()
    b.text=txt; b.size=Vector2(74,62)
    b.anchor_top=1; b.anchor_bottom=1
    if right:
        b.anchor_left=1; b.anchor_right=1; b.position=off
    else:
        b.position=Vector2(20,0)+off
    b.add_theme_font_size_override("font_size",19)
    layer.add_child(b)
    b.button_down.connect(func(): Input.action_press(action))
    b.button_up.connect(func(): Input.action_release(action))

func _menu() -> void:
    var layer:=get_node("HUD") as CanvasLayer
    overlay=ColorRect.new()
    overlay.color=Color(0.01,0.02,0.04,0.92)
    overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.add_child(overlay)
    var box:=VBoxContainer.new()
    box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    box.position=Vector2(-225,-190); box.size=Vector2(450,380)
    box.add_theme_constant_override("separation",14)
    overlay.add_child(box)
    title_label=Label.new()
    title_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
    title_label.add_theme_font_size_override("font_size",34)
    box.add_child(title_label)
    message_label=Label.new()
    message_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
    message_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    message_label.add_theme_font_size_override("font_size",17)
    box.add_child(message_label)
    start_button=Button.new()
    start_button.custom_minimum_size=Vector2(0,56)
    box.add_child(start_button); start_button.pressed.connect(_start)
    garage_menu_button = Button.new()
    garage_menu_button.text = "VEHICLE COLLECTION"
    garage_menu_button.custom_minimum_size = Vector2(0, 48)
    box.add_child(garage_menu_button)
    garage_menu_button.pressed.connect(_open_garage_from_menu)
    quality_menu_button = Button.new()
    quality_menu_button.text = "GRAPHICS: AUTO / LOW"
    quality_menu_button.custom_minimum_size = Vector2(0, 44)
    box.add_child(quality_menu_button)
    quality_menu_button.pressed.connect(_toggle_graphics_quality)
    var restart:=Button.new()
    restart.text="RESTART"; restart.custom_minimum_size=Vector2(0,44)
    box.add_child(restart); restart.pressed.connect(_restart)

func _mission_setup() -> void:
    checkpoint_marker = MeshInstance3D.new()
    var ring := TorusMesh.new()
    ring.inner_radius = 3.2
    ring.outer_radius = 4.0
    ring.rings = 24
    ring.ring_segments = 12
    checkpoint_marker.mesh = ring
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.08,0.9,1.0,0.9)
    mat.emission_enabled = true
    mat.emission = Color(0.02,0.65,1.0) * 2.2
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    checkpoint_marker.material_override = mat
    add_child(checkpoint_marker)
    _mission_place_marker()

func _mission_place_marker() -> void:
    if not is_instance_valid(checkpoint_marker):
        return
    var target := mission_points[mission_index]
    # Display the checkpoint on the nearest periodic copy of the world so it
    # remains visible and reachable when the player is near a map seam.
    if is_instance_valid(player):
        var dx: float = target.x - player.global_position.x
        var dz: float = target.z - player.global_position.z
        var world_half: float = WORLD_SIZE * 0.5
        if dx > world_half: target.x -= WORLD_SIZE
        elif dx < -world_half: target.x += WORLD_SIZE
        if dz > world_half: target.z -= WORLD_SIZE
        elif dz < -world_half: target.z += WORLD_SIZE
    checkpoint_marker.global_position = target + Vector3(0,1.6,0)


func _service_station_tick(delta: float) -> void:
    service_cooldown = maxf(0.0, service_cooldown - delta)
    if not is_instance_valid(player) or not is_instance_valid(service_label):
        return
    var station := Vector3(-185.0, 0.0, 175.0)
    var distance := _wrapped_distance(player.global_position, station)
    if distance > 13.0:
        service_label.text = ""
        return
    service_label.text = "SERVICE BAY  •  REPAIR + REFUEL  •  R / FIX  •  $250"
    if Input.is_action_just_pressed("service") and service_cooldown <= 0.0:
        if cash < 250:
            service_label.text = "NOT ENOUGH CASH  •  NEED $250"
            service_cooldown = 1.0
            return
        cash -= 250
        player.health = 100.0
        player.engine_health = 100.0
        player.nitro = 100.0
        player.fuel = 100.0
        for i in range(player.wheel_health.size()):
            player.wheel_health[i] = 100.0
        player.damage_level = 0
        player.rollover_timer = 0.0
        player.visual_roll = 0.0
        for panel_key in player.detachable_panels:
            var panel = player.detachable_panels[panel_key]
            if is_instance_valid(panel):
                panel.visible = true
            player.detached_parts[panel_key] = false
        if player.has_method("_update_damage_visual"):
            player.call("_update_damage_visual")
        if progression != null and progression.has_method("_save"):
            progression.call("_save")
        service_label.text = "VEHICLE REPAIRED  •  TANK FULL"
        service_cooldown = 1.4

func _mission_tick() -> void:
    if not is_instance_valid(player) or not is_instance_valid(checkpoint_marker):
        return
    checkpoint_marker.rotate_y(0.85 * get_process_delta_time())
    var target := mission_points[mission_index]
    if _wrapped_distance(player.global_position, target) < 8.0:
        var reward := 250 + mission_index * 100
        cash += reward
        run_checkpoints += 1
        var unlock_message := ""
        if is_instance_valid(progression) and progression.has_method("award_checkpoint"):
            unlock_message = progression.call("award_checkpoint")
        mission_index += 1
        if mission_index >= mission_points.size():
            mission_index = 0
            cash += 1500
        if is_instance_valid(progression): progression._save()
        _mission_place_marker()
        objective_label.text = "%s  •  CHECKPOINT %d/%d  •  +$%d" % [mission_titles[mission_index],mission_index+1,mission_points.size(),reward]
        if not unlock_message.is_empty():
            objective_label.text = "UNLOCKED: " + unlock_message

func _start() -> void:
    if state == "busted":
        _restart()
        return
    if not run_started:
        _begin_run()
    state = "playing"
    overlay.visible = false
    _pause_world(false)

func _begin_run() -> void:
    run_started = true
    run_start_cash = cash
    run_distance = 0.0
    run_peak_speed = 0.0
    run_peak_wanted = 0
    run_checkpoints = 0
    run_collisions = 0
    clock = 0.0
    last_run_position = player.global_position
    last_damage_level = player.damage_level

func _show_chase_results(result_title: String) -> void:
    title_label.text = result_title
    var earned := maxi(0, cash - run_start_cash)
    message_label.text = "CHASE REPORT\nTIME  %02d:%02d     DISTANCE  %.1f KM\nTOP SPEED  %d KM/H     MAX WANTED  %d/4\nCHECKPOINTS  %d     IMPACTS  %d\nREWARDS EARNED  $%d" % [int(clock / 60.0), int(clock) % 60, run_distance / 1000.0, int(run_peak_speed), run_peak_wanted, run_checkpoints, run_collisions, earned]
    start_button.text = "RUN AGAIN"
    overlay.visible = true
    run_started = false

func _open_garage_from_menu() -> void:
    if not is_instance_valid(progression):
        return
    if not run_started:
        _begin_run()
    state = "playing"
    overlay.visible = false
    progression.call("_open")

func _toggle_graphics_quality() -> void:
    graphics_high = not graphics_high
    auto_quality = false
    _apply_graphics_quality()

func _apply_graphics_quality() -> void:
    if is_instance_valid(world_environment) and world_environment.environment != null:
        world_environment.environment.glow_enabled = graphics_high
        world_environment.environment.ssr_enabled = graphics_high
    if is_instance_valid(sun_light):
        sun_light.shadow_enabled = graphics_high
        sun_light.directional_shadow_max_distance = 85.0 if graphics_high else 38.0
    get_viewport().msaa_3d = Viewport.MSAA_2X if graphics_high else Viewport.MSAA_DISABLED
    if is_instance_valid(graphics_button):
        graphics_button.text = "GFX: HIGH" if graphics_high else "GFX: LOW"
    if is_instance_valid(quality_menu_button):
        quality_menu_button.text = "GRAPHICS: HIGH" if graphics_high else "GRAPHICS: LOW"

func _quality_monitor(delta: float) -> void:
    if not auto_quality:
        return
    fps_sample_time += delta
    fps_sample_total += Engine.get_frames_per_second()
    fps_sample_frames += 1
    if fps_sample_time < 3.0:
        return
    var average_fps := fps_sample_total / maxf(float(fps_sample_frames), 1.0)
    if average_fps < 34.0 and graphics_high:
        graphics_high = false
        _apply_graphics_quality()
    elif average_fps > 54.0 and not graphics_high and not OS.has_feature("mobile"):
        graphics_high = true
        _apply_graphics_quality()
    fps_sample_time = 0.0
    fps_sample_total = 0.0
    fps_sample_frames = 0


func _pause() -> void:
    if state=="playing":
        state="paused"; _pause_world(true)
        title_label.text="PAUSED"; message_label.text="Take a break. The patrol is waiting."
        start_button.text="CONTINUE"; overlay.visible=true
    elif state=="paused":
        _start()

func _restart() -> void:
    get_tree().reload_current_scene()

func _pause_world(paused: bool) -> void:
    if is_instance_valid(player): player.set_physics_process(not paused)
    if is_instance_valid(police): police.set_physics_process(not paused)
    for n in [backup_police, special_police]:
        if is_instance_valid(n):
            n.set_physics_process(not paused)
    if is_instance_valid(police_helicopter):
        police_helicopter.set_process(not paused)
    for n in get_tree().get_nodes_in_group("traffic"):
        n.set_physics_process(not paused)

func _day_night(delta: float) -> void:
    day_clock = fposmod(day_clock + delta * 0.0022, TAU)
    var daylight := clampf(0.5 + sin(day_clock), 0.0, 1.0)
    var night_factor := 1.0 - smoothstep(0.18, 0.62, daylight)
    if is_instance_valid(sun_light):
        sun_light.rotation_degrees = Vector3(-18.0 - daylight * 58.0, -28.0, 0.0)
        sun_light.light_energy = 0.12 + daylight * 1.18
        sun_light.light_color = Color(0.48,0.58,0.82).lerp(Color(1.0,0.88,0.7), daylight)
    if is_instance_valid(world_environment):
        world_environment.environment.ambient_light_energy = lerpf(0.32, 1.15, daylight)
        world_environment.environment.fog_light_color = Color(0.055,0.075,0.13).lerp(Color(0.72,0.79,0.83), daylight)
    if sky_material != null:
        sky_material.sky_top_color = Color(0.008,0.016,0.045).lerp(Color(0.12,0.32,0.62), daylight)
        sky_material.sky_horizon_color = Color(0.045,0.055,0.1).lerp(Color(0.68,0.72,0.78), daylight)
    # Lamps are real local lights, but remain off in daylight to save mobile GPU work.
    for lamp_light in get_tree().get_nodes_in_group("night_lights"):
        if lamp_light is OmniLight3D:
            lamp_light.light_energy = 0.0 if night_factor < 0.08 else night_factor * 0.82
